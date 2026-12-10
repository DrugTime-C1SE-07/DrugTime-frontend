import 'package:drugtime_mobile/features/auth/data/repositories/in_memory_auth_repository.dart';
import 'package:drugtime_mobile/features/auth/data/sources/auth_api_exception.dart';
import 'package:drugtime_mobile/features/auth/domain/entities/auth_session.dart';
import 'package:drugtime_mobile/features/auth/domain/entities/login_method.dart';
import 'package:drugtime_mobile/features/auth/domain/repositories/auth_repository.dart';
import 'package:drugtime_mobile/features/auth/presentation/state/auth_controller.dart';
import 'package:flutter_test/flutter_test.dart';

/// Repository ném lỗi API chỉ định ở mọi thao tác.
class _FailingRepository extends InMemoryAuthRepository {
  _FailingRepository(this.error, {super.initialSession})
      : super(simulatedDelay: Duration.zero);

  final Object error;

  @override
  Future<void> requestOtp({String? phone, String? email}) async => throw error;

  @override
  Future<AuthSession> verifyOtp(
          {String? phone, String? email, required String token}) async =>
      throw error;

  @override
  Future<AuthSession> completeProfile({
    required String fullName,
    required DateTime dateOfBirth,
    required String gender,
  }) async =>
      throw error;
}

/// Gửi mã lỗi theo [error]; ghi lại email được xác thực.
class _RecordingRepository extends InMemoryAuthRepository {
  _RecordingRepository(this.error) : super(simulatedDelay: Duration.zero);

  final Object error;
  String? verifiedEmail;

  @override
  Future<void> requestOtp({String? phone, String? email}) async => throw error;

  @override
  Future<AuthSession> verifyOtp(
      {String? phone, String? email, required String token}) async {
    verifiedEmail = email;
    throw const AuthApiException(AuthErrorKind.invalidCredentials);
  }
}

AuthSession _session({bool profileComplete = false}) => AuthSession(
      userId: 'u-1',
      accessToken: 'app-token',
      expiresAt: DateTime.now().add(const Duration(days: 10)),
      profileComplete: profileComplete,
    );

void main() {
  test('cleanup failure preserves old session and successful retry clears it',
      () async {
    final c = AuthController(InMemoryAuthRepository(
        initialSession: _session(), simulatedDelay: Duration.zero));
    await c.initSession();
    c.beforeSignOut = (_) async => throw StateError('cleanup unavailable');
    await expectLater(c.signOut(), throwsStateError);
    expect(c.isAuthenticated, true);
    expect(c.isSigningOut, false);
    c.beforeSignOut = (_) async {};
    await c.signOut();
    expect(c.currentSession, isNull);
    c.dispose();
  });
  test(
      '401 clears session before expired token cleanup and never calls pre-logout DELETE hook',
      () async {
    final c = AuthController(InMemoryAuthRepository(
        initialSession: _session(), simulatedDelay: Duration.zero));
    await c.initSession();
    var cleaned = false;
    c.beforeSignOut = (_) async => fail('must not DELETE from 401 handler');
    c.onSessionExpired = () async {
      expect(c.currentSession, isNull);
      cleaned = true;
    };
    await c.handleUnauthorized();
    expect(cleaned, true);
    c.dispose();
  });
  group('thông điệp lỗi theo mã', () {
    final cases = <(AuthApiException, String)>[
      (
        const AuthApiException(AuthErrorKind.invalidCredentials),
        'Mã OTP không đúng hoặc đã hết hạn'
      ),
      (
        const AuthApiException(AuthErrorKind.adminMustUseWeb,
            code: 'admin_must_use_web'),
        'Tài khoản quản trị vui lòng đăng nhập trên trang quản trị'
      ),
      (
        const AuthApiException(AuthErrorKind.invalidInput,
            code: 'invalid_phone'),
        'Số điện thoại không hợp lệ'
      ),
      (
        const AuthApiException(AuthErrorKind.invalidInput),
        'Thông tin chưa hợp lệ, vui lòng kiểm tra lại'
      ),
      (
        const AuthApiException(AuthErrorKind.rateLimited, code: 'rate_limited'),
        'Bạn thao tác quá nhanh, vui lòng thử lại sau ít phút'
      ),
      (
        const AuthApiException(AuthErrorKind.unavailable,
            code: 'auth_provider_unavailable'),
        'Hệ thống đang bận, vui lòng thử lại sau'
      ),
      (
        const AuthApiException(AuthErrorKind.network),
        'Không kết nối được máy chủ, vui lòng kiểm tra mạng'
      ),
    ];
    for (final (error, message) in cases) {
      test('verify ${error.kind} ${error.code ?? ''} → "$message"', () async {
        final controller = AuthController(_FailingRepository(error))
          ..setMethod(LoginMethod.email);

        expect(await controller.verifyOtp(token: '123456'), isFalse);
        expect(controller.errorMessage, message);
        expect(controller.isAuthenticated, isFalse);
      });
    }

    test('request OTP 429 → coi như đã gửi, vào màn nhập mã', () async {
      final controller = AuthController(
          _FailingRepository(const AuthApiException(AuthErrorKind.rateLimited)))
        ..setMethod(LoginMethod.email);

      expect(await controller.requestOtp('lan@example.com'), isTrue);
      expect(controller.errorMessage, isNull);
      expect(controller.lastSentIdentifier, 'lan@example.com');
      expect(controller.infoMessage, contains('đã được gửi'));
    });

    test('verify sau 429 dùng đúng email vừa gửi', () async {
      final repo = _RecordingRepository(
          const AuthApiException(AuthErrorKind.rateLimited));
      final controller = AuthController(repo)..setMethod(LoginMethod.email);

      await controller.requestOtp('lan@example.com');
      await controller.verifyOtp(token: '123456');

      expect(repo.verifiedEmail, 'lan@example.com');
    });

    for (final kind in [AuthErrorKind.unavailable, AuthErrorKind.network]) {
      test('request OTP $kind → báo lỗi, cho phép nhập mã đã nhận', () async {
        final repo = _RecordingRepository(AuthApiException(kind));
        final controller = AuthController(repo)..setMethod(LoginMethod.email);

        expect(await controller.requestOtp('lan@example.com'), isFalse);
        expect(controller.errorMessage, isNotNull);
        expect(controller.otpMaybeSent, isTrue);
        expect(controller.lastSentIdentifier, isNull);

        expect(controller.useSentCode(), isTrue);
        expect(controller.otpMaybeSent, isFalse);
        expect(controller.errorMessage, isNull);
        await controller.verifyOtp(token: '123456');
        expect(repo.verifiedEmail, 'lan@example.com');
      });
    }

    test('lỗi nhập liệu khi gửi mã không mở lối nhập mã', () async {
      final controller = AuthController(_FailingRepository(
          const AuthApiException(AuthErrorKind.invalidInput)))
        ..setMethod(LoginMethod.email);

      expect(await controller.requestOtp('lan@example.com'), isFalse);
      expect(controller.otpMaybeSent, isFalse);
      expect(controller.useSentCode(), isFalse);
    });

    test('lỗi không phải AuthApiException không lộ nội dung', () async {
      final controller =
          AuthController(_FailingRepository(Exception('stack trace secret')))
            ..setMethod(LoginMethod.email);

      await controller.verifyOtp(token: '123456');

      expect(controller.errorMessage, 'Đã có lỗi xảy ra, vui lòng thử lại');
    });
  });

  group('completeProfile', () {
    late InMemoryAuthRepository repo;
    late AuthController controller;

    setUp(() async {
      repo = InMemoryAuthRepository(
          initialSession: _session(), simulatedDelay: Duration.zero);
      controller = AuthController(repo);
      await controller.initSession();
    });

    test('người mới: needsProfile = true', () {
      expect(controller.isAuthenticated, isTrue);
      expect(controller.needsProfile, isTrue);
    });

    final invalid = <(String, String, DateTime?, String?, String)>[
      (
        'họ tên rỗng',
        '   ',
        DateTime(1958, 4, 12),
        'nu',
        'Vui lòng nhập họ tên'
      ),
      ('thiếu ngày sinh', 'Lan', null, 'nu', 'Vui lòng chọn ngày sinh'),
      (
        'ngày sinh tương lai',
        'Lan',
        DateTime.now().add(const Duration(days: 1)),
        'nu',
        'Ngày sinh không được sau hôm nay'
      ),
      (
        'thiếu giới tính',
        'Lan',
        DateTime(1958, 4, 12),
        null,
        'Vui lòng chọn giới tính'
      ),
      (
        'giới tính lạ',
        'Lan',
        DateTime(1958, 4, 12),
        'female',
        'Vui lòng chọn giới tính'
      ),
    ];
    for (final (name, fullName, dob, gender, message) in invalid) {
      test('$name → báo lỗi tại chỗ, không gọi repo', () async {
        final ok = await controller.completeProfile(
            fullName: fullName, dateOfBirth: dob, gender: gender);

        expect(ok, isFalse);
        expect(controller.errorMessage, message);
        expect(repo.completedProfiles, isEmpty);
      });
    }

    test('hợp lệ → gọi repo với họ tên đã trim, needsProfile = false',
        () async {
      final ok = await controller.completeProfile(
          fullName: '  Nguyễn Thị Lan ',
          dateOfBirth: DateTime(1958, 4, 12),
          gender: 'nu');

      expect(ok, isTrue);
      expect(repo.completedProfiles.single.$1, 'Nguyễn Thị Lan');
      expect(controller.needsProfile, isFalse);
    });

    test('API trả 401 → xóa phiên, báo hết phiên', () async {
      final failing = _FailingRepository(
          const AuthApiException(AuthErrorKind.invalidCredentials),
          initialSession: _session());
      final c = AuthController(failing);
      await c.initSession();

      final ok = await c.completeProfile(
          fullName: 'Lan', dateOfBirth: DateTime(1958), gender: 'nu');

      expect(ok, isFalse);
      expect(c.isAuthenticated, isFalse);
      expect(
          c.errorMessage, 'Phiên đăng nhập đã hết hạn, vui lòng đăng nhập lại');
    });
  });

  test('handleUnauthorized xóa phiên và báo listener', () async {
    final repo = InMemoryAuthRepository(
        initialSession: _session(profileComplete: true),
        simulatedDelay: Duration.zero);
    final controller = AuthController(repo);
    await controller.initSession();
    var notified = 0;
    controller.addListener(() => notified++);

    await controller.handleUnauthorized();

    expect(controller.isAuthenticated, isFalse);
    expect(await repo.getCurrentSession(), isNull);
    expect(notified, greaterThan(0));
  });

  group('termsAccepted', () {
    Future<AuthController> signedIn() async {
      final controller = AuthController(InMemoryAuthRepository(
          initialSession: _session(profileComplete: true),
          simulatedDelay: Duration.zero));
      await controller.initSession();
      return controller;
    }

    test('mặc định false; setTermsAccepted đổi giá trị và báo listener', () {
      final controller =
          AuthController(InMemoryAuthRepository(simulatedDelay: Duration.zero));
      var notified = 0;
      controller.addListener(() => notified++);

      expect(controller.termsAccepted, isFalse);
      controller.setTermsAccepted(true);
      controller.setTermsAccepted(true);

      expect(controller.termsAccepted, isTrue);
      expect(notified, 1);
    });

    test('signOut đặt lại false', () async {
      final controller = await signedIn();
      controller.setTermsAccepted(true);

      await controller.signOut();

      expect(controller.termsAccepted, isFalse);
    });

    test('handleUnauthorized (401) đặt lại false', () async {
      final controller = await signedIn();
      controller.setTermsAccepted(true);

      await controller.handleUnauthorized();

      expect(controller.termsAccepted, isFalse);
    });
  });

  group('phiên refresh (adhoc-20261209-jwt-session-revocation)', () {
    AuthSession keyed(String access, {String key = 'key-1', Duration? left}) =>
        AuthSession(
          userId: 'u-1',
          accessToken: access,
          expiresAt: DateTime.now().add(const Duration(minutes: 15)),
          refreshToken: 'r',
          refreshExpiresAt: DateTime.now().add(left ?? const Duration(days: 14)),
          sessionKey: key,
          profileComplete: true,
        );

    Future<(AuthController, _RefreshingRepository)> signedIn(
        {AuthSession? fresh}) async {
      final repo = _RefreshingRepository(keyed('a-1'), fresh);
      final c = AuthController(repo);
      await c.initSession();
      return (c, repo);
    }

    test('QD-05: còn liều chưa đồng bộ → signOut ném UnsyncedDataException, giữ phiên',
        () async {
      final (c, repo) = await signedIn();
      c.hasUnsyncedDoses = () async => true;
      var cleaned = 0;
      c.beforeSignOut = (_) async => cleaned++;

      await expectLater(c.signOut(), throwsA(isA<UnsyncedDataException>()));

      expect(c.isAuthenticated, isTrue);
      expect(repo.signOutCalls, 0);
      expect(cleaned, 0);
      expect(c.isSigningOut, isFalse);
    });

    test('không còn liều chờ → signOut gọi repository (thu hồi server)', () async {
      final (c, repo) = await signedIn();
      c.hasUnsyncedDoses = () async => false;

      await c.signOut();

      expect(c.isAuthenticated, isFalse);
      expect(repo.signOutCalls, 1);
    });

    test('QD-06: phiên chết khi còn liều → ghi chủ dữ liệu, không gọi signOut server',
        () async {
      final (c, repo) = await signedIn();
      c.hasUnsyncedDoses = () async => true;

      await c.handleUnauthorized();

      expect(c.isAuthenticated, isFalse);
      expect(repo.pendingOwnerUserId, 'u-1');
      expect(repo.signOutCalls, 0);
    });

    test('phiên chết khi không còn liều → không ghi chủ dữ liệu', () async {
      final (c, repo) = await signedIn();
      c.hasUnsyncedDoses = () async => false;

      await c.handleUnauthorized();

      expect(repo.pendingOwnerUserId, isNull);
    });

    test('đăng nhập tài khoản khác khi còn dữ liệu → báo đúng tài khoản', () async {
      final c = AuthController(
          _FailingRepository(const WrongAccountException()))
        ..setMethod(LoginMethod.email);

      final ok = await c.verifyOtp(token: '123456');

      expect(ok, isFalse);
      expect(c.isAuthenticated, isFalse);
      expect(c.errorMessage,
          'Vui lòng đăng nhập đúng tài khoản trước đó để đồng bộ dữ liệu');
    });

    test('refreshAccessToken cập nhật phiên trong RAM, giữ sessionKey', () async {
      final (c, _) = await signedIn(fresh: keyed('a-2'));

      expect(await c.refreshAccessToken('a-1'), 'a-2');
      expect(c.currentSession?.accessToken, 'a-2');
      expect(c.currentSession?.sessionKey, 'key-1');
    });

    test('cleanup trong signOut (access hết hạn) vẫn refresh được → đăng xuất xong',
        () async {
      final (c, _) = await signedIn(fresh: keyed('a-2'));
      String? cleanupToken;
      c.beforeSignOut = (_) async {
        cleanupToken = await c.refreshAccessToken('a-1');
      };

      await c.signOut();

      expect(cleanupToken, 'a-2');
      expect(c.isAuthenticated, isFalse);
    });

    test('refresh trả phiên khác sessionKey hoặc null → không thay phiên', () async {
      final (c, _) = await signedIn(fresh: keyed('a-2', key: 'other'));
      expect(await c.refreshAccessToken('a-1'), isNull);
      expect(c.currentSession?.accessToken, 'a-1');

      final (dead, _) = await signedIn();
      expect(await dead.refreshAccessToken('a-1'), isNull);
      expect(dead.isAuthenticated, isTrue);
    });

    test('checkSessionExpiry: store còn hạn (đã trượt) → giữ đăng nhập', () async {
      final (c, repo) = await signedIn();
      repo.stored = keyed('a-9', left: const Duration(days: 30));

      await c.checkSessionExpiry();

      expect(c.isAuthenticated, isTrue);
      expect(c.currentSession?.accessToken, 'a-9');
    });

    test('checkSessionExpiry: store đã hết hạn → đăng xuất', () async {
      final (c, repo) = await signedIn();
      repo.stored = null;

      await c.checkSessionExpiry();

      expect(c.isAuthenticated, isFalse);
    });
  });
}

/// Phiên đăng nhập sẵn; [refreshSession] trả [fresh]; [stored] mô phỏng phiên đã lưu.
class _RefreshingRepository extends InMemoryAuthRepository {
  _RefreshingRepository(AuthSession initial, this.fresh)
      : stored = initial,
        super(initialSession: initial, simulatedDelay: Duration.zero);

  final AuthSession? fresh;
  AuthSession? stored;
  bool _loaded = false;

  @override
  Future<AuthSession?> getCurrentSession() async {
    if (!_loaded) {
      _loaded = true;
      return super.getCurrentSession();
    }
    return stored;
  }

  @override
  Future<AuthSession?> refreshSession(String? failedAccessToken) async => fresh;
}
