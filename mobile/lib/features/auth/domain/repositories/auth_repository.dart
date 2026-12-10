import '../entities/auth_session.dart';

/// Cổng dữ liệu xác thực người dùng. App chạy thật dùng RemoteAuthRepository (Backend Identity API);
/// InMemoryAuthRepository chỉ dùng trong test.
abstract interface class AuthRepository {
  /// Yêu cầu gửi mã OTP qua số điện thoại hoặc email.
  Future<void> requestOtp({String? phone, String? email});

  /// Xác thực mã OTP, lưu và trả về phiên đăng nhập [AuthSession].
  /// Máy còn dữ liệu chưa đồng bộ của tài khoản khác: ném [WrongAccountException], không lưu phiên.
  Future<AuthSession> verifyOtp({
    String? phone,
    String? email,
    required String token,
  });

  /// Lưu hồ sơ cơ bản cho tài khoản đang đăng nhập; trả về phiên đã cập nhật `profileComplete`.
  Future<AuthSession> completeProfile({
    required String fullName,
    required DateTime dateOfBirth,
    required String gender,
  });

  /// Phiên đang lưu nếu chưa hết hạn refresh; phiên hết hạn bị xóa và trả về null.
  Future<AuthSession?> getCurrentSession();

  /// Lấy access token mới sau khi [failedAccessToken] bị 401. `null`: phiên đã chết.
  /// Lỗi mạng/5xx: ném lỗi, phiên giữ nguyên.
  Future<AuthSession?> refreshSession(String? failedAccessToken);

  /// Đăng xuất: thu hồi phiên trên server (lỗi mạng/5xx bỏ qua) rồi xóa phiên đã lưu.
  Future<void> signOut();

  /// Phiên đã chết: chỉ xóa phiên cục bộ, không gọi server. [pendingOwnerUserId] khác null:
  /// máy còn liều chưa đồng bộ, chỉ tài khoản này được đăng nhập lại (QD-06).
  Future<void> clearExpiredSession({String? pendingOwnerUserId});
}

/// Đăng nhập tài khoản khác trong khi máy còn liều chưa đồng bộ của tài khoản trước.
class WrongAccountException implements Exception {
  const WrongAccountException();
}
