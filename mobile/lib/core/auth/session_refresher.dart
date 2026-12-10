import '../../features/auth/data/sources/auth_api_exception.dart';
import '../../features/auth/data/sources/auth_session_store.dart';
import '../../features/auth/domain/entities/auth_session.dart';

typedef RefreshSessionCall = Future<Map<String, dynamic>> Function(
    String refreshToken);

/// Đổi refresh token lấy phiên mới. Nguồn sự thật là [AuthSessionStore]: app chính và các
/// isolate nền đều đọc lại store trước khi gọi server, để không gửi lại refresh token đã
/// bị xoay (server coi là dùng lại và thu hồi phiên).
class SessionRefresher {
  SessionRefresher({
    required AuthSessionStore store,
    required RefreshSessionCall refresh,
  })  : _store = store,
        _refresh = refresh;

  final AuthSessionStore _store;
  final RefreshSessionCall _refresh;
  Future<AuthSession?>? _inFlight;

  /// Phiên mới; `null` khi phiên đã chết (server 401/422, hết hạn, đã đăng xuất).
  /// Lỗi mạng/5xx: ném [AuthApiException], phiên giữ nguyên.
  Future<AuthSession?> refresh(String? failedAccessToken) =>
      _inFlight ??= _run(failedAccessToken).whenComplete(() => _inFlight = null);

  Future<AuthSession?> _run(String? failedAccessToken) async {
    final stored = await _store.read();
    if (stored == null || stored.isExpired) return null;
    // Nơi khác đã refresh: dùng luôn token mới.
    if (stored.accessToken != failedAccessToken && !stored.isAccessExpired) {
      return stored;
    }
    final Map<String, dynamic> response;
    try {
      response = await _refresh(stored.refreshToken);
    } on AuthApiException catch (e) {
      if (e.kind == AuthErrorKind.invalidCredentials ||
          e.kind == AuthErrorKind.invalidInput) {
        return null;
      }
      rethrow;
    }
    final fresh =
        AuthSession.fromJson(response).copyWith(sessionKey: stored.sessionKey);
    // Đăng xuất hoặc đổi tài khoản trong lúc chờ: không ghi đè phiên mới.
    if ((await _store.read())?.sessionKey != stored.sessionKey) return null;
    await _store.write(fresh);
    return fresh;
  }
}
