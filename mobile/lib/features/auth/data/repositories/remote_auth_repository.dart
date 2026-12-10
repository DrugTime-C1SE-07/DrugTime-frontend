import '../../../../core/auth/device_id_store.dart';
import '../../../../core/auth/pending_owner_store.dart';
import '../../../../core/auth/session_refresher.dart';
import '../../domain/entities/auth_session.dart';
import '../../domain/repositories/auth_repository.dart';
import '../sources/auth_api_exception.dart';
import '../sources/auth_api_service.dart';
import '../sources/auth_session_store.dart';

/// Triển khai AuthRepository kết nối Backend REST API; phiên lưu qua [AuthSessionStore].
class RemoteAuthRepository implements AuthRepository {
  RemoteAuthRepository({
    required AuthApiService apiService,
    required AuthSessionStore sessionStore,
    DeviceIdStore? deviceIdStore,
    PendingOwnerStore? pendingOwnerStore,
  })  : _api = apiService,
        _store = sessionStore,
        _deviceIds = deviceIdStore,
        _pendingOwner = pendingOwnerStore ?? MemoryPendingOwnerStore(),
        _refresher = SessionRefresher(
            store: sessionStore, refresh: apiService.refreshMobileSession);

  final AuthApiService _api;
  final AuthSessionStore _store;
  final DeviceIdStore? _deviceIds;
  final PendingOwnerStore _pendingOwner;
  final SessionRefresher _refresher;

  @override
  Future<void> requestOtp({String? phone, String? email}) =>
      _api.requestMobileOtp(phone: phone, email: email);

  @override
  Future<AuthSession> verifyOtp({
    String? phone,
    String? email,
    required String token,
  }) async {
    final response = await _api.verifyMobileOtp(
      phone: phone,
      email: email,
      token: token,
      deviceId: await _deviceIds?.read(),
    );
    final session = AuthSession.fromJson(response);
    final owner = await _pendingOwner.read();
    if (owner != null && owner != session.userId) {
      // Thu hồi ngay phiên vừa cấp; dữ liệu chưa đồng bộ của tài khoản trước được giữ.
      try {
        await _api.logout(session.accessToken);
      } on AuthApiException {
        // Phiên chưa lưu ở máy; server tự hết hạn nếu không thu hồi được.
      }
      throw const WrongAccountException();
    }
    await _store.write(session);
    await _pendingOwner.clear();
    return session;
  }

  @override
  Future<AuthSession> completeProfile({
    required String fullName,
    required DateTime dateOfBirth,
    required String gender,
  }) async {
    var session = await getCurrentSession();
    if (session == null) {
      throw const AuthApiException(AuthErrorKind.invalidCredentials, statusCode: 401);
    }
    session = await _withFreshToken(
      session,
      (token) => _api.completeProfile(
        accessToken: token,
        fullName: fullName,
        dateOfBirth: dateOfBirth,
        gender: gender,
      ),
    );
    final updated = session.copyWith(profileComplete: true);
    await _store.write(updated);
    return updated;
  }

  @override
  Future<AuthSession?> getCurrentSession() async {
    final session = await _store.read();
    if (session == null) return null;
    if (session.isExpired || session.accessToken.isEmpty) {
      await _store.clear();
      return null;
    }
    return session;
  }

  @override
  Future<AuthSession?> refreshSession(String? failedAccessToken) =>
      _refresher.refresh(failedAccessToken);

  @override
  Future<void> signOut() async {
    final session = await _store.read();
    if (session != null && !session.isExpired) {
      try {
        await _withFreshToken(session, _api.logout);
      } on AuthApiException {
        // Contract: lỗi mạng/5xx vẫn xóa phiên cục bộ; 401 nghĩa là phiên đã bị thu hồi.
      }
    }
    await _store.clear();
  }

  @override
  Future<void> clearExpiredSession({String? pendingOwnerUserId}) async {
    if (pendingOwnerUserId != null) {
      await _pendingOwner.write(pendingOwnerUserId);
    }
    await _store.clear();
  }

  /// Gọi [call] với access token; 401 thì refresh một lần rồi gọi lại. Trả phiên đã dùng.
  Future<AuthSession> _withFreshToken(
      AuthSession session, Future<void> Function(String token) call) async {
    try {
      await call(session.accessToken);
      return session;
    } on AuthApiException catch (e) {
      if (e.kind != AuthErrorKind.invalidCredentials) rethrow;
      final fresh = await _refresher.refresh(session.accessToken);
      if (fresh == null) rethrow;
      await call(fresh.accessToken);
      return fresh;
    }
  }
}
