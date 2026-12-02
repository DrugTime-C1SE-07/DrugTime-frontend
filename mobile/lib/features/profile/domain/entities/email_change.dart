class EmailChangeChallenge {
  const EmailChangeChallenge({
    required this.challengeId,
    required this.expiresAt,
  });

  final String challengeId;
  final DateTime expiresAt;
}

enum EmailChangeFailureKind {
  network,
  unauthorized,
  forbidden,
  unavailable,
  invalidOtp,
  validation,
  rateLimited,
  serviceUnavailable,
  unsupported,
  invalidResponse,
}

class EmailChangeFailure implements Exception {
  const EmailChangeFailure(this.kind, {this.retryAfter});

  final EmailChangeFailureKind kind;
  final Duration? retryAfter;

  bool get isUnauthorized => kind == EmailChangeFailureKind.unauthorized;

  String get message => switch (kind) {
        EmailChangeFailureKind.network =>
          'Không thể kết nối. Vui lòng thử lại.',
        EmailChangeFailureKind.unauthorized =>
          'Phiên đăng nhập đã hết hạn. Vui lòng đăng nhập lại.',
        EmailChangeFailureKind.forbidden =>
          'Chỉ tài khoản cá nhân trên ứng dụng di động mới đổi được email.',
        EmailChangeFailureKind.unavailable =>
          'Không thể đổi sang email này. Email có thể đã được sử dụng hoặc trạng thái tài khoản chưa phù hợp.',
        EmailChangeFailureKind.invalidOtp =>
          'Mã OTP không đúng hoặc đã hết hạn. Vui lòng kiểm tra lại.',
        EmailChangeFailureKind.validation =>
          'Email hoặc mã OTP chưa hợp lệ. Vui lòng kiểm tra lại.',
        EmailChangeFailureKind.rateLimited => retryAfter != null
            ? 'Bạn đã thao tác quá nhiều lần. Vui lòng thử lại sau ${retryAfter!.inSeconds} giây.'
            : 'Bạn đã thao tác quá nhiều lần. Vui lòng thử lại sau.',
        EmailChangeFailureKind.serviceUnavailable =>
          'Dịch vụ xác thực email tạm thời gián đoạn. Vui lòng thử lại sau.',
        EmailChangeFailureKind.unsupported =>
          'Đổi email cần kết nối Backend API trên ứng dụng di động.',
        EmailChangeFailureKind.invalidResponse =>
          'Phản hồi từ máy chủ chưa hợp lệ. Vui lòng thử lại.',
      };

  // Không đính kèm OTP, email hay body phản hồi vào log lỗi.
  @override
  String toString() => 'EmailChangeFailure(${kind.name})';
}
