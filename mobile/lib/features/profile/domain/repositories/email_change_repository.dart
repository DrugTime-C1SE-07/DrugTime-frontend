import '../entities/email_change.dart';

abstract interface class EmailChangeRepository {
  Future<EmailChangeChallenge> start(String newEmail);

  Future<EmailChangeChallenge> verifyCurrent({
    required String challengeId,
    required String otp,
  });

  Future<void> confirm({
    required String challengeId,
    required String otp,
  });
}
