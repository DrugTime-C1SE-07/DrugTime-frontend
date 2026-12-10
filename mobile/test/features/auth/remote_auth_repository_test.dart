import 'dart:convert';

import 'package:drugtime_mobile/core/auth/pending_owner_store.dart';
import 'package:drugtime_mobile/features/auth/data/repositories/remote_auth_repository.dart';
import 'package:drugtime_mobile/features/auth/data/sources/auth_api_exception.dart';
import 'package:drugtime_mobile/features/auth/data/sources/auth_api_service.dart';
import 'package:drugtime_mobile/features/auth/data/sources/auth_session_store.dart';
import 'package:drugtime_mobile/features/auth/domain/entities/auth_session.dart';
import 'package:drugtime_mobile/features/auth/domain/repositories/auth_repository.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';

Map<String, dynamic> _sessionBody({
  String userId = 'u-1',
  String access = 'app-token',
  String refresh = 'sid.r-1',
  bool profileComplete = false,
  DateTime? expiresAt,
  DateTime? refreshExpiresAt,
}) =>
    {
      'user_id': userId,
      'session': {
        'access_token': access,
        'token_type': 'bearer',
        'session_type': 'mobile',
        'expires_at': (expiresAt ?? DateTime.now().add(const Duration(minutes: 15)))
            .toIso8601String(),
        'expires_in': 900,
        'refresh_token': refresh,
        'refresh_expires_at':
            (refreshExpiresAt ?? DateTime.now().add(const Duration(days: 14)))
                .toIso8601String(),
      },
      'profile_complete': profileComplete,
    };

void main() {
  late MemoryAuthSessionStore store;
  late MemoryPendingOwnerStore pendingOwner;
  late List<http.Request> requests;
  late Map<String, dynamic> verifyBody;
  late Map<String, dynamic> refreshBody;
  late int profileStatus;
  late int logoutStatus;
  late bool logoutOffline;

  RemoteAuthRepository repo() => RemoteAuthRepository(
        apiService: AuthApiService(
          baseUrl: 'http://api.test',
          client: MockClient((request) async {
            requests.add(request);
            final bearer = request.headers['Authorization'];
            switch (request.url.path) {
              case '/auth/mobile/verify':
                return http.Response(jsonEncode(verifyBody), 200);
              case '/auth/mobile/session/refresh':
                return http.Response(jsonEncode(refreshBody), 200);
              case '/auth/profile':
                // Token cũ hết hạn: chỉ token sau refresh được nhận.
                if (profileStatus == 401 && bearer == 'Bearer app-token-2') {
                  return http.Response('', 204);
                }
                return http.Response('', profileStatus);
              case '/auth/logout':
                if (logoutOffline) throw http.ClientException('offline');
                return http.Response('', logoutStatus);
            }
            return http.Response('', 204);
          }),
        ),
        sessionStore: store,
        pendingOwnerStore: pendingOwner,
      );

  setUp(() {
    store = MemoryAuthSessionStore();
    pendingOwner = MemoryPendingOwnerStore();
    requests = [];
    verifyBody = _sessionBody();
    refreshBody = _sessionBody(access: 'app-token-2', refresh: 'sid.r-2');
    profileStatus = 204;
    logoutStatus = 204;
    logoutOffline = false;
  });

  test('verifyOtp lưu phiên (gồm refresh token) vào store', () async {
    final session = await repo().verifyOtp(email: 'a@b.vn', token: '123456');

    expect(session.accessToken, 'app-token');
    expect(session.refreshToken, 'sid.r-1');
    expect(session.profileComplete, isFalse);
    expect(store.session?.accessToken, 'app-token');
    expect(session.sessionKey, isNotEmpty);
  });

  test('repo mới đọc lại phiên đã lưu (mở lại app)', () async {
    await repo().verifyOtp(email: 'a@b.vn', token: '123456');

    final again = await repo().getCurrentSession();

    expect(again?.userId, 'u-1');
    expect(again?.accessToken, 'app-token');
  });

  test('access token hết hạn nhưng refresh còn hạn → vẫn giữ phiên', () async {
    verifyBody =
        _sessionBody(expiresAt: DateTime.now().subtract(const Duration(minutes: 1)));
    await repo().verifyOtp(email: 'a@b.vn', token: '123456');

    final again = await repo().getCurrentSession();

    expect(again, isNotNull);
    expect(again!.isAccessExpired, isTrue);
    expect(again.isExpired, isFalse);
  });

  test('refresh hết hạn → phiên bị xóa và trả null', () async {
    verifyBody = _sessionBody(
        expiresAt: DateTime.now().subtract(const Duration(minutes: 20)),
        refreshExpiresAt: DateTime.now().subtract(const Duration(minutes: 1)));
    await repo().verifyOtp(email: 'a@b.vn', token: '123456');

    expect(await repo().getCurrentSession(), isNull);
    expect(store.session, isNull);
  });

  test('refreshSession xoay token, giữ sessionKey', () async {
    final first = await repo().verifyOtp(email: 'a@b.vn', token: '123456');

    final fresh = await repo().refreshSession('app-token');

    expect(fresh?.accessToken, 'app-token-2');
    expect(fresh?.sessionKey, first.sessionKey);
    expect(store.session?.refreshToken, 'sid.r-2');
    expect(jsonDecode(requests.last.body), {'refresh_token': 'sid.r-1'});
  });

  test('completeProfile gửi token đang lưu và cập nhật cờ profileComplete', () async {
    await repo().verifyOtp(email: 'a@b.vn', token: '123456');

    final updated = await repo().completeProfile(
      fullName: 'Nguyễn Thị Lan',
      dateOfBirth: DateTime(1958, 4, 12),
      gender: 'nu',
    );

    expect(updated.profileComplete, isTrue);
    expect(store.session?.profileComplete, isTrue);
    expect(requests.last.headers['Authorization'], 'Bearer app-token');
  });

  test('completeProfile 401 → refresh rồi gửi lại bằng token mới', () async {
    profileStatus = 401;
    await repo().verifyOtp(email: 'a@b.vn', token: '123456');

    final updated = await repo().completeProfile(
        fullName: 'Lan', dateOfBirth: DateTime(1958), gender: 'nu');

    expect(updated.accessToken, 'app-token-2');
    expect(store.session?.profileComplete, isTrue);
    expect(store.session?.refreshToken, 'sid.r-2');
  });

  test('completeProfile lỗi thì phiên giữ nguyên profileComplete=false', () async {
    profileStatus = 422;
    await repo().verifyOtp(email: 'a@b.vn', token: '123456');

    await expectLater(
      repo().completeProfile(fullName: 'X', dateOfBirth: DateTime(1990), gender: 'nam'),
      throwsA(isA<AuthApiException>()),
    );
    expect(store.session?.profileComplete, isFalse);
  });

  test('completeProfile khi chưa đăng nhập → invalidCredentials, không gọi API', () async {
    await expectLater(
      repo().completeProfile(fullName: 'X', dateOfBirth: DateTime(1990), gender: 'nam'),
      throwsA(isA<AuthApiException>()
          .having((e) => e.kind, 'kind', AuthErrorKind.invalidCredentials)),
    );
    expect(requests, isEmpty);
  });

  test('signOut gọi POST /auth/logout bằng token đang lưu rồi xóa store', () async {
    await repo().verifyOtp(email: 'a@b.vn', token: '123456');

    await repo().signOut();

    expect(requests.last.url.path, '/auth/logout');
    expect(requests.last.headers['Authorization'], 'Bearer app-token');
    expect(store.session, isNull);
    expect(await repo().getCurrentSession(), isNull);
  });

  test('signOut khi mất mạng hoặc 503 vẫn xóa phiên cục bộ', () async {
    for (final offline in [true, false]) {
      logoutOffline = offline;
      logoutStatus = 503;
      await repo().verifyOtp(email: 'a@b.vn', token: '123456');

      await repo().signOut();

      expect(store.session, isNull);
    }
  });

  test('signOut access hết hạn (401) → refresh rồi thu hồi bằng token mới', () async {
    logoutStatus = 401;
    await repo().verifyOtp(email: 'a@b.vn', token: '123456');

    await repo().signOut();

    expect(
        requests.map((r) => r.url.path).toList().sublist(1),
        ['/auth/logout', '/auth/mobile/session/refresh', '/auth/logout']);
    expect(requests.last.headers['Authorization'], 'Bearer app-token-2');
    expect(store.session, isNull);
  });

  test('clearExpiredSession không gọi server, ghi tài khoản còn dữ liệu', () async {
    await repo().verifyOtp(email: 'a@b.vn', token: '123456');
    final before = requests.length;

    await repo().clearExpiredSession(pendingOwnerUserId: 'u-1');

    expect(requests.length, before);
    expect(store.session, isNull);
    expect(pendingOwner.userId, 'u-1');
  });

  test('đăng nhập tài khoản khác khi còn dữ liệu của u-1 → từ chối, thu hồi phiên mới',
      () async {
    pendingOwner.userId = 'u-1';
    verifyBody = _sessionBody(userId: 'u-2', access: 'other-token');

    await expectLater(repo().verifyOtp(email: 'b@b.vn', token: '123456'),
        throwsA(isA<WrongAccountException>()));

    expect(store.session, isNull);
    expect(pendingOwner.userId, 'u-1');
    expect(requests.last.url.path, '/auth/logout');
    expect(requests.last.headers['Authorization'], 'Bearer other-token');
  });

  test('đăng nhập lại đúng tài khoản → lưu phiên và bỏ ghi nhận', () async {
    pendingOwner.userId = 'u-1';

    await repo().verifyOtp(email: 'a@b.vn', token: '123456');

    expect(store.session?.userId, 'u-1');
    expect(pendingOwner.userId, isNull);
  });

  test('toJson/fromJson giữ nguyên mọi field (định dạng lưu)', () {
    final session = AuthSession(
      userId: 'u-1',
      accessToken: 't',
      sessionType: 'mobile',
      expiresAt: DateTime.utc(2026, 10, 12, 2, 15, 2),
      expiresInSeconds: 900,
      profileComplete: true,
      refreshToken: 'sid.r',
      refreshExpiresAt: DateTime.utc(2026, 10, 26, 2, 15, 2),
      sessionKey: 'key-1',
    );

    final restored = AuthSession.fromJson(
        jsonDecode(jsonEncode(session.toJson())) as Map<String, dynamic>);

    expect(restored.toJson(), session.toJson());
  });

  test('phiên lưu từ bản cũ (không có refresh_token) → FormatException', () {
    expect(
        () => AuthSession.fromJson({
              'user_id': 'u-1',
              'access_token': 't',
              'expires_at': '2026-10-12T02:15:02Z',
            }),
        throwsFormatException);
  });

  test('refresh_token rỗng → FormatException', () {
    expect(
        () => AuthSession.fromJson(_sessionBody()..['session'] = {
              ...(_sessionBody()['session'] as Map<String, dynamic>),
              'refresh_token': '',
            }),
        throwsFormatException);
  });
}
