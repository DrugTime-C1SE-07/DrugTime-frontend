/// Thực thể phiên đăng nhập và thông tin xác thực người dùng.
library;

import 'dart:math';

class AuthSession {
  const AuthSession({
    required this.userId,
    required this.accessToken,
    this.tokenType = 'bearer',
    this.sessionType = 'mobile',
    required this.expiresAt,
    this.expiresInSeconds = 0,
    this.profileComplete = false,
    this.refreshToken = '',
    DateTime? refreshExpiresAt,
    String? sessionKey,
  })  : _refreshExpiresAt = refreshExpiresAt,
        _sessionKey = sessionKey;

  final String userId;

  /// Access token ngắn hạn (15 phút); [expiresAt] là hạn của nó.
  final String accessToken;
  final String tokenType;
  final String sessionType;
  final DateTime expiresAt;
  final int expiresInSeconds;
  final bool profileComplete;

  /// Bí mật, chỉ gửi tới `POST /auth/mobile/session/refresh`.
  final String refreshToken;
  final DateTime? _refreshExpiresAt;
  final String? _sessionKey;

  /// Hạn của cả phiên: quá mốc này phải đăng nhập OTP lại.
  DateTime get refreshExpiresAt => _refreshExpiresAt ?? expiresAt;

  /// Khóa nhận diện phiên phía client: sinh lúc đăng nhập, giữ nguyên qua các lần refresh
  /// (access token đổi mỗi 15 phút nên không dùng làm khóa). Không gửi lên server.
  String get sessionKey => _sessionKey ?? accessToken;

  /// Phiên đã chết (refresh hết hạn); access token hết hạn thì vẫn refresh được.
  bool get isExpired => DateTime.now().isAfter(refreshExpiresAt);

  bool get isAccessExpired => DateTime.now().isAfter(expiresAt);

  AuthSession copyWith({bool? profileComplete, String? sessionKey}) =>
      AuthSession(
        userId: userId,
        accessToken: accessToken,
        tokenType: tokenType,
        sessionType: sessionType,
        expiresAt: expiresAt,
        expiresInSeconds: expiresInSeconds,
        profileComplete: profileComplete ?? this.profileComplete,
        refreshToken: refreshToken,
        refreshExpiresAt: _refreshExpiresAt,
        sessionKey: sessionKey ?? _sessionKey,
      );

  Map<String, dynamic> toJson() => {
        'user_id': userId,
        'access_token': accessToken,
        'token_type': tokenType,
        'session_type': sessionType,
        'expires_at': expiresAt.toIso8601String(),
        'expires_in': expiresInSeconds,
        'profile_complete': profileComplete,
        'refresh_token': refreshToken,
        'refresh_expires_at': refreshExpiresAt.toIso8601String(),
        'session_key': sessionKey,
      };

  /// Nhận cả phản hồi API (`{user_id, session: {...}}`) lẫn bản đã lưu ([toJson]).
  /// Thiếu `refresh_token` (phiên lưu từ bản app cũ) → [FormatException].
  factory AuthSession.fromJson(Map<String, dynamic> json) {
    final sessionMap = json['session'] as Map<String, dynamic>? ?? json;
    final refreshToken = sessionMap['refresh_token']?.toString() ?? '';
    if (refreshToken.isEmpty) {
      throw const FormatException('Phiên không có refresh token');
    }
    final expiresAt = _parseTime(sessionMap['expires_at']);
    return AuthSession(
      userId: json['user_id']?.toString() ?? '',
      accessToken: sessionMap['access_token']?.toString() ?? '',
      tokenType: sessionMap['token_type']?.toString() ?? 'bearer',
      sessionType: sessionMap['session_type']?.toString() ?? 'mobile',
      expiresAt: expiresAt,
      expiresInSeconds: (sessionMap['expires_in'] as num?)?.toInt() ?? 0,
      profileComplete: json['profile_complete'] as bool? ?? false,
      refreshToken: refreshToken,
      refreshExpiresAt: _parseTime(sessionMap['refresh_expires_at']),
      sessionKey: json['session_key']?.toString() ?? newSessionKey(),
    );
  }

  static DateTime _parseTime(Object? raw) {
    final parsed = raw == null ? null : DateTime.tryParse(raw.toString());
    if (parsed == null) throw const FormatException('Thời điểm hết hạn sai');
    return parsed;
  }
}

/// 128 bit ngẫu nhiên dạng hex.
String newSessionKey() {
  final random = Random.secure();
  return List.generate(16, (_) => random.nextInt(256).toRadixString(16).padLeft(2, '0'))
      .join();
}
