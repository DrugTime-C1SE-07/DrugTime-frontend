import 'dart:convert';

import '../../../../core/api/api_client.dart';
import '../../../../core/api/api_exception.dart';
import '../../domain/entities/email_change.dart';
import '../../domain/repositories/email_change_repository.dart';

class RemoteEmailChangeRepository implements EmailChangeRepository {
  RemoteEmailChangeRepository(this._api);

  final ApiClient _api;

  Future<T> _guard<T>(Future<T> Function() call) async {
    try {
      return await call();
    } on EmailChangeFailure {
      rethrow;
    } on ApiException catch (error) {
      throw mapFailure(error);
    } on FormatException {
      throw const EmailChangeFailure(EmailChangeFailureKind.invalidResponse);
    } on TypeError {
      throw const EmailChangeFailure(EmailChangeFailureKind.invalidResponse);
    }
  }

  @override
  Future<EmailChangeChallenge> start(String newEmail) => _guard(() async {
        final raw = await _api.postJson(
          '/me/email-change/otp',
          body: {'new_email': newEmail.trim().toLowerCase()},
          expectedStatus: 201,
        );
        return _parseChallenge(raw);
      });

  @override
  Future<EmailChangeChallenge> verifyCurrent({
    required String challengeId,
    required String otp,
  }) =>
      _guard(() async {
        final raw = await _api.postJson(
          '/me/email-change/verify-current',
          body: {
            'challenge_id': challengeId,
            'otp': otp.trim(),
          },
          expectedStatus: 200,
        );
        return _parseChallenge(raw);
      });

  @override
  Future<void> confirm({
    required String challengeId,
    required String otp,
  }) =>
      _guard(() async {
        await _api.postJson(
          '/me/email-change/confirm',
          body: {
            'challenge_id': challengeId,
            'otp': otp.trim(),
          },
          expectedStatus: 204,
        );
      });

  static EmailChangeChallenge _parseChallenge(Object? raw) {
    if (raw is! Map<String, dynamic>) {
      throw const FormatException('Invalid challenge shape');
    }
    final id = raw['challenge_id'];
    final expiresRaw = raw['expires_at'];
    if (id is! String || id.trim().isEmpty || expiresRaw is! String) {
      throw const FormatException('Invalid challenge fields');
    }
    return EmailChangeChallenge(
      challengeId: id,
      expiresAt: DateTime.parse(expiresRaw),
    );
  }

  static EmailChangeFailure mapFailure(ApiException error) {
    String? detail;
    try {
      final parsed = jsonDecode(error.message);
      if (parsed is Map && parsed['detail'] is String) {
        detail = parsed['detail'] as String;
      }
    } on FormatException {
      // Không dùng body thô không phải JSON để tránh lộ chi tiết kỹ thuật.
    }

    return switch (error.statusCode) {
      401 => const EmailChangeFailure(EmailChangeFailureKind.unauthorized),
      403 => const EmailChangeFailure(EmailChangeFailureKind.forbidden),
      409 => const EmailChangeFailure(EmailChangeFailureKind.unavailable),
      422 => EmailChangeFailure(
          detail == 'email_change_otp_invalid'
              ? EmailChangeFailureKind.invalidOtp
              : EmailChangeFailureKind.validation,
        ),
      429 => EmailChangeFailure(
          EmailChangeFailureKind.rateLimited,
          retryAfter: error.retryAfter,
        ),
      null => const EmailChangeFailure(EmailChangeFailureKind.network),
      _ => const EmailChangeFailure(EmailChangeFailureKind.serviceUnavailable),
    };
  }
}
