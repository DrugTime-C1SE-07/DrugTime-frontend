import 'package:drugtime_mobile/app/router.dart';
import 'package:drugtime_mobile/features/auth/data/repositories/in_memory_auth_repository.dart';
import 'package:drugtime_mobile/features/auth/presentation/screens/login_mobile_screen.dart';
import 'package:drugtime_mobile/features/auth/presentation/screens/email_otp_screen.dart';
import 'package:drugtime_mobile/features/auth/presentation/screens/phone_otp_screen.dart';
import 'package:drugtime_mobile/features/auth/presentation/state/auth_controller.dart';
import 'package:drugtime_mobile/features/auth/presentation/widgets/email_input_field.dart';
import 'package:drugtime_mobile/features/auth/presentation/widgets/login_segmented_picker.dart';
import 'package:drugtime_mobile/features/auth/presentation/widgets/phone_input_field.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';
import 'package:drugtime_mobile/features/consent/presentation/screens/legal_document_screen.dart';
import 'package:drugtime_mobile/features/consent/presentation/widgets/terms_agreement_row.dart';
import 'package:drugtime_mobile/shared/widgets/mascot/mascot_controller.dart';
import 'package:drugtime_mobile/shared/widgets/mascot/mascot_view.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

/// Màn đăng nhập: icon dòng phụ trợ (AC1, AC2, AC4), ô tick điều khoản (AC5–AC10), TrustCard
/// (AC16b). Task adhoc-20261003-login-medication-ui-fixes.
void main() {
  late InMemoryAuthRepository repo;
  late AuthController auth;

  setUp(() {
    repo = InMemoryAuthRepository(simulatedDelay: Duration.zero);
    auth = AuthController(repo);
  });

  /// Màn đăng nhập mặc định (tab Số điện thoại).
  Future<void> pumpPhoneLogin(WidgetTester tester) async {
    tester.platformDispatcher.accessibilityFeaturesTestValue =
        const FakeAccessibilityFeatures(disableAnimations: true);
    addTearDown(tester.platformDispatcher.clearAccessibilityFeaturesTestValue);
    tester.view.physicalSize = const Size(375, 812);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    await tester.pumpWidget(MaterialApp(
      builder: (context, child) => AuthScope(controller: auth, child: child!),
      onGenerateRoute: onGenerateRoute,
      home: const LoginMobileScreen(),
    ));
    await tester.pumpAndSettle();
  }

  /// Chuyển sang tab Email từ màn đăng nhập.
  Future<void> tapEmailTab(WidgetTester tester) async {
    final tab = find.descendant(
      of: find.byType(LoginSegmentedPicker),
      matching: find.text('Email'),
    );
    await tester.ensureVisible(tab);
    await tester.tap(tab);
    await tester.pumpAndSettle();
  }

  /// Màn đăng nhập có AuthController, route thật của app, đã chuyển sang tab Email.
  Future<void> pumpLogin(WidgetTester tester) async {
    await pumpPhoneLogin(tester);
    await tapEmailTab(tester);
  }

  testWidgets('ẩn thông điệp phụ và giữ điều khoản ở form Email', (tester) async {
    await pumpLogin(tester);
    expect(find.textContaining('Không cần mật khẩu'), findsNothing);
    expect(find.textContaining('Tiếp tục nghĩa là'), findsNothing);
    expect(find.byKey(const Key('terms-checkbox')), findsOneWidget);
  });

  testWidgets('ô nhập Email đổi viền xanh khi nhận focus', (tester) async {
    await pumpLogin(tester);
    final field = find.byType(EmailInputField);
    await tester.ensureVisible(field);
    await tester
        .tap(find.descendant(of: field, matching: find.byType(TextField)));
    await tester.pump();
    final containers =
        find.descendant(of: field, matching: find.byType(Container));
    final focused = tester.widgetList<Container>(containers).any((container) {
      final decoration = container.decoration;
      return decoration is BoxDecoration &&
          decoration.border is Border &&
          (decoration.border! as Border).top.color == const Color(0xFF01554F);
    });
    expect(focused, isTrue);
  });

  final termsCheckbox = find.byKey(const Key('terms-checkbox'));
  final termsError = find.byKey(const Key('terms-error'));
  const consentErrorText =
      'Vui lòng đồng ý Điều khoản dịch vụ và Chính sách quyền riêng tư';

  final emailField = find.descendant(
      of: find.byType(EmailInputField), matching: find.byType(TextField));

  bool checked(WidgetTester tester) =>
      tester.widget<Checkbox>(termsCheckbox).value!;

  Future<void> tapSendOtp(WidgetTester tester) async {
    await tester.pump();
    await tester.ensureVisible(find.text('Nhận mã OTP'));
    await tester.tap(find.text('Nhận mã OTP'));
    await tester.pumpAndSettle();
  }

  Future<void> tick(WidgetTester tester) async {
    await tester.ensureVisible(termsCheckbox);
    await tester.tap(termsCheckbox);
    await tester.pumpAndSettle();
  }

  Future<void> tapLink(WidgetTester tester, String text) async {
    await tester.ensureVisible(termsCheckbox);
    await tester.tapOnText(find.textRange.ofSubstring(text));
    await tester.pumpAndSettle();
  }

  final phoneField = find.descendant(
      of: find.byType(PhoneInputField), matching: find.byType(TextField));

  testWidgets('hiện bộ chọn SĐT/Email, mặc định mở tab Số điện thoại',
      (tester) async {
    await pumpPhoneLogin(tester);
    expect(find.byType(LoginSegmentedPicker), findsOneWidget);
    expect(find.byType(PhoneInputField), findsOneWidget);
    expect(find.byIcon(LucideIcons.phone), findsOneWidget);
    expect(emailField, findsNothing);

    await tapEmailTab(tester);
    expect(emailField, findsOneWidget);
    expect(find.byType(PhoneInputField), findsNothing);
  });

  testWidgets('SĐT không hợp lệ không gọi API', (tester) async {
    await pumpPhoneLogin(tester);
    await tick(tester);
    await tester.enterText(phoneField, '12345');
    await tapSendOtp(tester);
    expect(
        find.text('Số điện thoại không hợp lệ (9-11 chữ số)'), findsOneWidget);
    expect(repo.requestedPhoneOtps, isEmpty);
  });

  testWidgets(
      'SĐT hợp lệ (0912345678 hoặc 912345678) + tick điều khoản → gửi +84 và sang PhoneOtpScreen',
      (tester) async {
    await pumpPhoneLogin(tester);
    await tester.enterText(phoneField, '912345678');
    await tick(tester);

    await tapSendOtp(tester);

    expect(repo.requestedPhoneOtps, ['+84912345678']);
    expect(find.byType(PhoneOtpScreen), findsOneWidget);
  });

  testWidgets('AC13: ô nhập Email rộng bằng nút, sheet bo góc và icon Lucide',
      (tester) async {
    await pumpLogin(tester);
    final button = find.widgetWithText(FilledButton, 'Nhận mã OTP');
    expect(tester.getSize(find.byType(EmailInputField)).width,
        tester.getSize(button).width);
    expect(find.byIcon(LucideIcons.arrowRight), findsOneWidget);
    expect(find.text('Dùng email'), findsNothing);
    final sheet = find.byWidgetPredicate((widget) =>
        widget is Container &&
        widget.decoration is BoxDecoration &&
        (widget.decoration as BoxDecoration).borderRadius ==
            const BorderRadius.vertical(top: Radius.circular(32)));
    expect(sheet, findsOneWidget);
  });

  testWidgets('AC4: email không hợp lệ không gọi API', (tester) async {
    await pumpLogin(tester);
    await tick(tester);
    await tester.enterText(emailField, 'abc');
    await tapSendOtp(tester);
    expect(find.text('Địa chỉ email không đúng định dạng'), findsOneWidget);
    expect(repo.requestedEmailOtps, isEmpty);
  });

  group('ô tick điều khoản', () {
    testWidgets('AC5: có đúng một ô tick, mặc định chưa tick', (tester) async {
      await pumpLogin(tester);

      expect(find.byType(Checkbox), findsOneWidget);
      expect(checked(tester), isFalse);
    });

    testWidgets(
        'AC6: email hợp lệ, chưa tick → không gửi OTP, có lỗi yêu cầu đồng ý',
        (tester) async {
      await pumpLogin(tester);
      await tester.enterText(emailField, 'lan@example.com');

      await tapSendOtp(tester);

      expect(repo.requestedEmailOtps, isEmpty);
      expect(find.byType(EmailOtpScreen), findsNothing);
      expect(termsError, findsOneWidget);
      expect(find.text(consentErrorText), findsOneWidget);
    });

    testWidgets('AC7: đã tick → gửi OTP một lần và sang màn OTP',
        (tester) async {
      await pumpLogin(tester);
      await tester.enterText(emailField, 'lan@example.com');
      await tick(tester);

      await tapSendOtp(tester);

      expect(repo.requestedEmailOtps, ['lan@example.com']);
      expect(find.byType(EmailOtpScreen), findsOneWidget);
      expect(auth.termsAccepted, isTrue);
    });

    // màn OTP cũng có linh vật riêng → chỉ lấy linh vật của màn đăng nhập
    MascotMood mascotMood(WidgetTester tester) => tester
        .widget<MascotView>(find.descendant(
          of: find.byType(LoginMobileScreen, skipOffstage: false),
          matching: find.byType(MascotView, skipOffstage: false),
        ))
        .controller
        .mood;

    testWidgets(
        'adhoc-20261115 AC5: chưa tick → linh vật lo lắng; tick lại → về đứng chờ',
        (tester) async {
      await pumpLogin(tester);
      await tester.enterText(emailField, 'lan@example.com');

      await tapSendOtp(tester);

      expect(repo.requestedEmailOtps, isEmpty);
      expect(termsError, findsOneWidget);
      expect(mascotMood(tester), MascotMood.concerned);

      await tick(tester);
      expect(mascotMood(tester), MascotMood.idle);
    });

    testWidgets(
        'adhoc-20261115 AC7: gửi mã thành công → linh vật ăn mừng rồi sang màn OTP',
        (tester) async {
      await pumpLogin(tester);
      await tester.enterText(emailField, 'lan@example.com');
      await tick(tester);

      await tapSendOtp(tester);

      expect(find.byType(EmailOtpScreen), findsOneWidget);
      expect(mascotMood(tester), MascotMood.celebrate);
    });

    testWidgets(
        'bố cục: ô tick thẳng mép trái ô nhập, dòng lỗi căn giữa và cỡ chữ bằng dòng đồng ý',
        (tester) async {
      await pumpLogin(tester);
      await tester.enterText(emailField, 'lan@example.com');
      await tapSendOtp(tester);

      final field = tester.getRect(find.byType(EmailInputField));
      final box = tester.getRect(termsCheckbox);
      // Ô vuông 18px nằm giữa vùng Checkbox; mép ô vuông lệch mép ô nhập không quá 4px.
      final squareLeft = box.center.dx - 9;
      expect((squareLeft - field.left).abs(), lessThanOrEqualTo(4));

      final error = tester.widget<Text>(termsError);
      expect(error.textAlign, TextAlign.center);
      final errorRect = tester.getRect(termsError);
      expect(errorRect.width, closeTo(field.width, 1));
      expect(errorRect.center.dx, closeTo(field.center.dx, 1));
      final agreement = tester.widget<Text>(find.descendant(
        of: find.byType(TermsAgreementRow),
        matching:
            find.byWidgetPredicate((w) => w is Text && w.textSpan != null),
      ));
      expect(error.style?.fontSize, agreement.textSpan!.style?.fontSize);
    });

    testWidgets(
        'chạm khoảng trống cạnh ô tick cũng đổi trạng thái (cả dòng là vùng chạm)',
        (tester) async {
      await pumpLogin(tester);
      final row = find.byType(TermsAgreementRow);
      await tester.ensureVisible(row);
      final box = tester.getRect(termsCheckbox);

      await tester.tapAt(Offset(box.right + 4, box.center.dy));
      await tester.pumpAndSettle();

      expect(checked(tester), isTrue);
      expect(tester.getSize(row).height, greaterThanOrEqualTo(48));
    });

    testWidgets('tick sau khi báo lỗi thì lỗi biến mất', (tester) async {
      await pumpLogin(tester);
      await tester.enterText(emailField, 'lan@example.com');
      await tapSendOtp(tester);
      expect(termsError, findsOneWidget);

      await tick(tester);

      expect(termsError, findsNothing);
    });

    for (final (link, title) in [
      ('Điều khoản dịch vụ', 'Điều khoản dịch vụ'),
      ('Chính sách quyền riêng tư', 'Chính sách quyền riêng tư'),
    ]) {
      testWidgets(
          'AC8: bấm "$link" mở văn bản có phiên bản; quay lại giữ tick và email',
          (tester) async {
        await pumpLogin(tester);
        await tester.enterText(emailField, 'lan@example.com');
        await tick(tester);

        await tapLink(tester, link);

        expect(find.byType(LegalDocumentScreen), findsOneWidget);
        expect(find.widgetWithText(AppBar, title), findsOneWidget);
        expect(find.textContaining('Phiên bản 2026-10-v1'), findsOneWidget);

        await tester.pageBack();
        await tester.pumpAndSettle();

        expect(find.byType(LoginMobileScreen), findsOneWidget);
        expect(checked(tester), isTrue);
        expect(find.text('lan@example.com'), findsOneWidget);
      });
    }

    testWidgets('AC10: chạm chữ thường đổi tick; chạm link không đổi',
        (tester) async {
      await pumpLogin(tester);
      await tester.ensureVisible(termsCheckbox);

      await tester.tapOnText(find.textRange.ofSubstring('Tôi đồng ý với'));
      await tester.pumpAndSettle();
      expect(checked(tester), isTrue);

      await tester.tapOnText(find.textRange.ofSubstring('Tôi đồng ý với'));
      await tester.pumpAndSettle();
      expect(checked(tester), isFalse);

      await tapLink(tester, 'Điều khoản dịch vụ');
      await tester.pageBack();
      await tester.pumpAndSettle();
      expect(checked(tester), isFalse);
    });

    testWidgets('chạy độc lập (không có AuthScope): chưa tick vẫn chặn gửi OTP',
        (tester) async {
      tester.platformDispatcher.accessibilityFeaturesTestValue =
          const FakeAccessibilityFeatures(disableAnimations: true);
      addTearDown(
          tester.platformDispatcher.clearAccessibilityFeaturesTestValue);
      tester.view.physicalSize = const Size(375, 812);
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.reset);
      final submitted = <String>[];
      await tester.pumpWidget(MaterialApp(
        home:
            LoginMobileScreen(onSubmitOtp: (id, _) async => submitted.add(id)),
      ));
      await tester.pumpAndSettle();
      await tapEmailTab(tester);
      await tester.enterText(emailField, 'lan@example.com');

      await tapSendOtp(tester);
      expect(submitted, isEmpty);
      expect(termsError, findsOneWidget);

      await tick(tester);
      await tapSendOtp(tester);
      expect(submitted, ['lan@example.com']);
    });
  });

  testWidgets('giao diện không hứa quá mức về bảo mật', (tester) async {
    await pumpLogin(tester);

    expect(find.textContaining('mã hóa đầu cuối'), findsNothing);
    expect(find.textContaining('không bao giờ chia sẻ với bên thứ ba'),
        findsNothing);
  });
}
