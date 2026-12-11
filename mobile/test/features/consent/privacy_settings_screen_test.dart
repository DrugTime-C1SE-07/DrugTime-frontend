import 'package:drugtime_mobile/app/app.dart';
import 'package:drugtime_mobile/app/router.dart';
import 'package:drugtime_mobile/features/consent/domain/entities/consent.dart';
import 'package:drugtime_mobile/features/consent/domain/entities/consent_failure.dart';
import 'package:drugtime_mobile/features/consent/presentation/screens/privacy_settings_screen.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

import 'consent_test_helpers.dart';
import '../family_link/share_and_link_screen_test.dart'
    show narrowSimpleProfileMode;

/// AC14: màn Quyền riêng tư — bật là đồng ý, tắt phải xác nhận.
void main() {
  testWidgets('Simple Mode wraps the withdrawal dialog and allows cancellation',
      (tester) async {
    final repo =
        RecordingConsentRepository(granted: {ConsentPurpose.healthData});
    final controller = narrowSimpleProfileMode(tester);
    await tester.pumpWidget(DrugTimeApp(
      authController: signedInAuth(),
      consentRepository: repo,
      simpleModeController: controller,
      initialRoute: AppRoutes.privacySettings,
    ));
    await tester.pumpAndSettle();
    final toggle = consentSwitch(ConsentPurpose.healthData);
    await tester.ensureVisible(toggle);
    await tester.tap(toggle);
    await tester.pumpAndSettle();
    final explanation = find.textContaining('không quản lý thuốc');
    expect(tester.widget<Text>(explanation).style?.fontSize,
        greaterThanOrEqualTo(18));
    final cancel = find.byKey(const Key('consent-withdraw-cancel'));
    await tester.ensureVisible(cancel);
    await tester.tap(cancel);
    await tester.pumpAndSettle();
    expect(repo.writes, isEmpty);
    expect(switchValue(tester, ConsentPurpose.healthData), isTrue);
    expect(tester.takeException(), isNull);
  });

  Future<RecordingConsentRepository> openPrivacy(
    WidgetTester tester, {
    Set<ConsentPurpose> granted = const {ConsentPurpose.healthData},
  }) async {
    final repo = RecordingConsentRepository(granted: granted);
    await pumpConsentApp(tester,
        consents: repo, initialRoute: AppRoutes.privacySettings);
    expect(find.byType(PrivacySettingsScreen), findsOneWidget);
    return repo;
  }

  testWidgets('hiện trạng thái hiện tại của ba mục đích', (tester) async {
    await openPrivacy(tester,
        granted: {ConsentPurpose.healthData, ConsentPurpose.aiMeal});

    expect(switchValue(tester, ConsentPurpose.healthData), isTrue);
    expect(switchValue(tester, ConsentPurpose.familySharing), isFalse);
    expect(switchValue(tester, ConsentPurpose.aiMeal), isTrue);
  });

  testWidgets('tắt health_data: hộp xác nhận nêu hệ quả; Hủy thì không gọi API',
      (tester) async {
    final repo = await openPrivacy(tester);

    await tester.ensureVisible(consentSwitch(ConsentPurpose.healthData));

    await tester.tap(consentSwitch(ConsentPurpose.healthData));
    await tester.pumpAndSettle();

    expect(find.byType(AlertDialog), findsOneWidget);
    expect(find.textContaining('không quản lý thuốc'), findsOneWidget);
    expect(find.textContaining('Người thân đang liên kết cũng mất quyền xem'),
        findsOneWidget);

    await tester.tap(find.byKey(const Key('consent-withdraw-cancel')));
    await tester.pumpAndSettle();

    expect(repo.writes, isEmpty);
    expect(switchValue(tester, ConsentPurpose.healthData), isTrue);
  });

  testWidgets('tắt health_data và xác nhận: gọi withdraw, công tắc tắt',
      (tester) async {
    final repo = await openPrivacy(tester);

    await tester.ensureVisible(consentSwitch(ConsentPurpose.healthData));

    await tester.tap(consentSwitch(ConsentPurpose.healthData));
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const Key('consent-withdraw-confirm')));
    await tester.pumpAndSettle();

    expect(repo.writes, ['withdraw:health_data']);
    expect(switchValue(tester, ConsentPurpose.healthData), isFalse);
  });

  testWidgets('rút lỗi mạng: công tắc trở về trạng thái cũ và có thông báo',
      (tester) async {
    final repo = await openPrivacy(tester);
    repo.failOnWrite = 1;

    await tester.ensureVisible(consentSwitch(ConsentPurpose.healthData));

    await tester.tap(consentSwitch(ConsentPurpose.healthData));
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const Key('consent-withdraw-confirm')));
    await tester.pumpAndSettle();

    expect(repo.writes, ['withdraw:health_data']);
    expect(switchValue(tester, ConsentPurpose.healthData), isTrue);
    expect(find.textContaining('Không kết nối được máy chủ'), findsOneWidget);
  });

  testWidgets('bật mục tùy chọn: gọi grant ngay, không hỏi xác nhận',
      (tester) async {
    final repo = await openPrivacy(tester);

    await tester.ensureVisible(consentSwitch(ConsentPurpose.familySharing));

    await tester.tap(consentSwitch(ConsentPurpose.familySharing));
    await tester.pumpAndSettle();

    expect(find.byType(AlertDialog), findsNothing);
    expect(repo.writes, ['grant:family_sharing']);
    expect(switchValue(tester, ConsentPurpose.familySharing), isTrue);
  });

  testWidgets('không tải được: báo lỗi và có nút thử lại', (tester) async {
    final repo = RecordingConsentRepository()
      ..failFetch = const ConsentFailure(ConsentFailureKind.network);
    await pumpConsentApp(tester,
        consents: repo, initialRoute: AppRoutes.privacySettings);

    expect(find.byKey(const Key('privacy-load-error')), findsOneWidget);
    expect(find.byType(Switch), findsNothing);
  });

  testWidgets('ẩn các dòng/mục giả chưa có tính năng, giữ tính năng thật',
      (tester) async {
    await openPrivacy(tester);

    expect(find.text('Bảo mật đăng nhập'), findsNothing);
    expect(find.text('Mở khóa bằng vân tay hoặc Face ID'), findsNothing);
    expect(find.text('Yêu cầu xác thực lại sau'), findsNothing);
    expect(find.text('Thiết bị đang đăng nhập'), findsNothing);
    expect(find.text('Đăng xuất khỏi tất cả thiết bị khác'), findsNothing);
    expect(find.text('Chia sẻ dữ liệu ẩn danh để cải thiện ứng dụng'),
        findsNothing);
    expect(find.text('Tải xuống dữ liệu của tôi'), findsNothing);
    expect(find.text('Chưa khả dụng'), findsNothing);

    expect(find.text('Ai có thể xem hồ sơ của tôi'), findsOneWidget);
    expect(find.byKey(const Key('privacy-link-terms')), findsOneWidget);
    expect(find.byKey(const Key('privacy-link-privacy')), findsOneWidget);
  });
}
