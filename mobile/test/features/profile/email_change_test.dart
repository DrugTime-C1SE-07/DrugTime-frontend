import 'dart:convert';

import 'package:drugtime_mobile/core/api/api_client.dart';
import 'package:drugtime_mobile/features/profile/data/repositories/remote_email_change_repository.dart';
import 'package:drugtime_mobile/features/profile/domain/entities/email_change.dart';
import 'package:drugtime_mobile/features/profile/domain/repositories/email_change_repository.dart';
import 'package:drugtime_mobile/features/profile/presentation/screens/email_change_screen.dart';
import 'package:drugtime_mobile/features/profile/presentation/screens/personal_profile_screen.dart';
import 'package:drugtime_mobile/features/profile/presentation/state/email_change_controller.dart';
import 'package:drugtime_mobile/features/profile/presentation/state/profile_controller.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';

import 'profile_test_helpers.dart';
import 'profile_widget_helpers.dart';

class _FakeEmailChangeRepository implements EmailChangeRepository {
  final List<String> calls = [];
  EmailChangeFailure? nextError;
  String nextChallengeId = 'challenge-1';

  @override
  Future<EmailChangeChallenge> start(String newEmail) async {
    calls.add('start:$newEmail');
    if (nextError case final err?) {
      nextError = null;
      throw err;
    }
    return EmailChangeChallenge(
      challengeId: nextChallengeId,
      expiresAt: DateTime.utc(2026, 12, 2, 14, 0),
    );
  }

  @override
  Future<EmailChangeChallenge> verifyCurrent({
    required String challengeId,
    required String otp,
  }) async {
    calls.add('verifyCurrent:$challengeId:$otp');
    if (nextError case final err?) {
      nextError = null;
      throw err;
    }
    return EmailChangeChallenge(
      challengeId: challengeId,
      expiresAt: DateTime.utc(2026, 12, 2, 14, 5),
    );
  }

  @override
  Future<void> confirm({
    required String challengeId,
    required String otp,
  }) async {
    calls.add('confirm:$challengeId:$otp');
    if (nextError case final err?) {
      nextError = null;
      throw err;
    }
  }
}

void main() {
  group('RemoteEmailChangeRepository', () {
    late RemoteEmailChangeRepository repo;
    late List<(String, String, Object?, String?)> requests;
    int status = 200;
    Object? body;
    Map<String, String> headers = {};

    setUp(() {
      requests = [];
      status = 200;
      body = null;
      headers = {};
      final client = MockClient((request) async {
        requests.add((
          request.method,
          request.url.path,
          request.body.isEmpty ? null : jsonDecode(request.body),
          request.headers['Authorization'],
        ));
        return http.Response(
          status == 204 || body == null ? '' : jsonEncode(body),
          status,
          headers: {
            if (status != 204 && body != null)
              'content-type': 'application/json',
            ...headers,
          },
        );
      });
      repo = RemoteEmailChangeRepository(
        ApiClient(
          baseUrl: Uri.parse('https://api.example.test'),
          httpClient: client,
          authTokenProvider: () async => 'session-token',
        ),
      );
    });

    test('calls all three endpoints with normalized payloads', () async {
      status = 201;
      body = {
        'challenge_id': 'c-123',
        'expires_at': '2026-12-02T10:05:00+07:00',
      };
      final startRes = await repo.start('  NewUser@Example.COM ');
      expect(startRes.challengeId, 'c-123');
      expect(requests.last.$1, 'POST');
      expect(requests.last.$2, '/me/email-change/otp');
      expect(requests.last.$3, {'new_email': 'newuser@example.com'});
      expect(requests.last.$4, 'Bearer session-token');

      status = 200;
      body = {
        'challenge_id': 'c-123',
        'expires_at': '2026-12-02T10:08:00+07:00',
      };
      final verifyRes =
          await repo.verifyCurrent(challengeId: 'c-123', otp: '123456');
      expect(verifyRes.challengeId, 'c-123');
      expect(requests.last.$2, '/me/email-change/verify-current');
      expect(requests.last.$3, {'challenge_id': 'c-123', 'otp': '123456'});

      status = 204;
      body = null;
      await repo.confirm(challengeId: 'c-123', otp: '654321');
      expect(requests.last.$2, '/me/email-change/confirm');
      expect(requests.last.$3, {'challenge_id': 'c-123', 'otp': '654321'});
    });

    test('maps contract error responses accurately', () async {
      status = 422;
      body = {'detail': 'email_change_otp_invalid'};
      await expectLater(
        repo.verifyCurrent(challengeId: 'c-1', otp: '000000'),
        throwsA(isA<EmailChangeFailure>().having(
            (e) => e.kind, 'kind', EmailChangeFailureKind.invalidOtp)),
      );

      status = 409;
      body = {'detail': 'email_change_unavailable'};
      await expectLater(
        repo.start('used@example.com'),
        throwsA(isA<EmailChangeFailure>().having(
            (e) => e.kind, 'kind', EmailChangeFailureKind.unavailable)),
      );

      status = 429;
      headers = {'retry-after': '45'};
      body = {'detail': 'email_change_rate_limited'};
      await expectLater(
        repo.start('new@example.com'),
        throwsA(isA<EmailChangeFailure>()
            .having((e) => e.kind, 'kind', EmailChangeFailureKind.rateLimited)
            .having((e) => e.retryAfter, 'retryAfter',
                const Duration(seconds: 45))),
      );

      headers = {};
      status = 503;
      body = {'detail': 'service_unavailable'};
      await expectLater(
        repo.confirm(challengeId: 'c-1', otp: '123456'),
        throwsA(isA<EmailChangeFailure>().having((e) => e.kind, 'kind',
            EmailChangeFailureKind.serviceUnavailable)),
      );

      status = 401;
      body = {'detail': 'Invalid credentials'};
      await expectLater(
        repo.start('new@example.com'),
        throwsA(isA<EmailChangeFailure>().having(
            (e) => e.kind, 'kind', EmailChangeFailureKind.unauthorized)),
      );

      status = 403;
      body = {'detail': 'khong_co_quyen'};
      await expectLater(
        repo.start('new@example.com'),
        throwsA(isA<EmailChangeFailure>().having(
            (e) => e.kind, 'kind', EmailChangeFailureKind.forbidden)),
      );
    });
  });

  group('EmailChangeController', () {
    test('validates email and transitions through 3 steps', () async {
      final repo = _FakeEmailChangeRepository();
      final controller = EmailChangeController(repo)
        ..reset(currentEmail: 'old@example.com', notify: false);
      addTearDown(controller.dispose);

      expect(await controller.start(''), isFalse);
      expect(controller.errorMessage, isNotNull);

      expect(await controller.start('old@example.com'), isFalse);
      expect(controller.errorMessage, contains('khác email hiện tại'));

      expect(await controller.start('new@example.com'), isTrue);
      expect(controller.step, EmailChangeStep.verifyCurrentOtp);
      expect(controller.pendingNewEmail, 'new@example.com');
      expect(controller.busy, isFalse);

      expect(await controller.verifyCurrentOtp('123'), isFalse);
      expect(controller.errorMessage, contains('6 chữ số'));

      expect(await controller.verifyCurrentOtp('111111'), isTrue);
      expect(controller.step, EmailChangeStep.verifyNewOtp);

      repo.nextError =
          const EmailChangeFailure(EmailChangeFailureKind.invalidOtp);
      expect(await controller.confirmNewOtp('999999'), isFalse);
      expect(controller.busy, isFalse);
      expect(controller.step, EmailChangeStep.verifyNewOtp);
      expect(controller.errorMessage, contains('Mã OTP không đúng'));

      expect(await controller.confirmNewOtp('654321'), isTrue);
      expect(controller.step, EmailChangeStep.completed);
      expect(repo.calls, [
        'start:new@example.com',
        'verifyCurrent:challenge-1:111111',
        'confirm:challenge-1:999999',
        'confirm:challenge-1:654321',
      ]);
    });
  });

  group('PersonalProfileScreen -> EmailChangeScreen flow', () {
    testWidgets('completes OTP email change and refreshes profile',
        (tester) async {
      final profileRepo = FakeProfileRepository();
      final profileController = ProfileController(profileRepo);
      final emailChangeRepo = _FakeEmailChangeRepository();
      final emailChangeController = EmailChangeController(emailChangeRepo);
      addTearDown(profileController.dispose);
      addTearDown(emailChangeController.dispose);

      await tester.pumpWidget(
        EmailChangeScope(
          controller: emailChangeController,
          child: profileApp(profileController, const PersonalProfileScreen()),
        ),
      );
      await tester.pumpAndSettle();

      expect(find.byKey(const Key('change-email-button')), findsOneWidget);
      await tester.ensureVisible(find.byKey(const Key('change-email-button')));
      await tester.tap(find.byKey(const Key('change-email-button')));
      await tester.pumpAndSettle();

      expect(find.byType(EmailChangeScreen), findsOneWidget);
      expect(find.text('old@example.com'), findsOneWidget);

      await tester.enterText(
        find.byKey(const Key('email-change-new-email')),
        'fresh@example.com',
      );
      await tester.tap(find.byKey(const Key('email-change-send-otp')));
      await tester.pumpAndSettle();

      expect(find.text('Xác minh email hiện tại'), findsOneWidget);
      await tester.enterText(
        find.byKey(const Key('email-change-current-otp-input')),
        '123456',
      );
      await tester.tap(find.byKey(const Key('email-change-verify-current')));
      await tester.pumpAndSettle();

      expect(find.text('Xác minh email mới'), findsOneWidget);

      // Simulate server rejecting first OTP then accepting second OTP.
      emailChangeRepo.nextError =
          const EmailChangeFailure(EmailChangeFailureKind.invalidOtp);
      await tester.enterText(
        find.byKey(const Key('email-change-new-otp-input')),
        '000000',
      );
      await tester.tap(find.byKey(const Key('email-change-confirm')));
      await tester.pumpAndSettle();
      expect(find.byKey(const Key('email-change-error')), findsOneWidget);

      // Simulate server profile updated when confirm succeeds.
      profileRepo.value = profileRepo.value; // keep fields
      final oldReads = profileRepo.reads;
      // Update fake server email before confirm completes.
      await tester.enterText(
        find.byKey(const Key('email-change-new-otp-input')),
        '654321',
      );
      await tester.tap(find.byKey(const Key('email-change-confirm')));
      await tester.pumpAndSettle();

      expect(find.byType(PersonalProfileScreen), findsOneWidget);
      expect(profileRepo.reads, greaterThan(oldReads));
      expect(
        find.text('Đã cập nhật email đăng nhập thành fresh@example.com.'),
        findsOneWidget,
      );
      expect(emailChangeRepo.calls, [
        'start:fresh@example.com',
        'verifyCurrent:challenge-1:123456',
        'confirm:challenge-1:000000',
        'confirm:challenge-1:654321',
      ]);
    });
  });
}
