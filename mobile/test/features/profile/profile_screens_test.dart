import 'dart:async';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:drugtime_mobile/features/profile/domain/entities/email_change.dart';
import 'package:drugtime_mobile/features/profile/domain/repositories/email_change_repository.dart';
import 'package:drugtime_mobile/features/profile/presentation/screens/email_change_screen.dart';
import 'package:drugtime_mobile/features/profile/presentation/screens/personal_profile_screen.dart';
import 'package:drugtime_mobile/features/profile/presentation/screens/profile_screen.dart';
import 'package:drugtime_mobile/features/profile/presentation/state/email_change_controller.dart';
import 'package:drugtime_mobile/features/profile/presentation/state/profile_controller.dart';
import 'package:drugtime_mobile/features/profile/domain/entities/profile_failure.dart';
import 'package:drugtime_mobile/features/profile/presentation/widgets/profile_notices.dart';
import 'package:drugtime_mobile/features/simple_mode/presentation/state/simple_mode_controller.dart';
import 'package:drugtime_mobile/features/consent/data/repositories/in_memory_consent_repository.dart';
import 'package:drugtime_mobile/features/consent/presentation/state/consent_controller.dart';
import 'package:drugtime_mobile/features/family_link/data/repositories/in_memory_caregiver_repository.dart';
import 'package:drugtime_mobile/features/family_link/data/repositories/in_memory_family_link_repository.dart';
import 'package:drugtime_mobile/features/family_link/presentation/screens/caregivers_screen.dart';
import 'package:drugtime_mobile/features/family_link/presentation/state/family_link_scope.dart';
import 'package:drugtime_mobile/features/family_link/presentation/state/invite_link_controller.dart';
import 'package:drugtime_mobile/shared/widgets/coming_soon_view.dart';
import 'profile_test_helpers.dart';
import 'profile_widget_helpers.dart';

void main() {
  testWidgets('simple personal profile keeps fields and picker text at 18',
      (tester) async {
    tester.view.physicalSize = const Size(320, 640);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    final profile = ProfileController(FakeProfileRepository());
    final mode = SimpleModeController();
    final emailChange = EmailChangeController(_NoopEmailChangeRepository());
    await mode.setEnabled(true);
    addTearDown(profile.dispose);
    addTearDown(mode.dispose);
    addTearDown(emailChange.dispose);
    await tester.pumpWidget(SimpleModeScope(
      controller: mode,
      child: EmailChangeScope(
        controller: emailChange,
        child: profileApp(profile, const PersonalProfileScreen(), textScale: 2),
      ),
    ));
    await tester.pumpAndSettle();
    for (final label in [
      'Họ và tên',
      'Ngày sinh',
      'Giới tính',
      'Số điện thoại',
      'Email'
    ]) {
      expect(tester.widget<Text>(find.text(label)).style!.fontSize,
          greaterThanOrEqualTo(18));
    }
    expect(tester.widget<Text>(find.text('Lưu thay đổi')).style!.fontSize, 18);
    expect(
        tester
            .widget<EditableText>(find.descendant(
                of: find.byKey(const Key('profile-name')),
                matching: find.byType(EditableText)))
            .style
            .fontSize,
        18);
    final dob = find.descendant(
      of: find.byType(FormField<DateTime>),
      matching: find.byType(InkWell),
    );
    final gender = find.byType(DropdownButton<String>);
    final dobField =
        find.descendant(of: dob, matching: find.byType(InputDecorator));
    final genderField =
        find.descendant(of: gender, matching: find.byType(InputDecorator));
    expect(tester.getTopLeft(find.text('Ngày sinh')).dy,
        tester.getTopLeft(find.text('Giới tính')).dy);
    expect(tester.getTopLeft(dobField).dy, tester.getTopLeft(genderField).dy);
    final email = find.byKey(const Key('profile-email'));
    final emailAction = find.byKey(const Key('change-email-button'));
    expect(tester.widget(emailAction), isA<OutlinedButton>());
    expect(tester.getTopRight(emailAction).dy,
        greaterThan(tester.getBottomRight(email).dy));
    expect(tester.getTopRight(emailAction).dx, tester.getBottomRight(email).dx);
    await tester.ensureVisible(dob);
    await tester.pumpAndSettle();
    await tester.tap(dob);
    await tester.pumpAndSettle();
    final picker = find.byType(DatePickerDialog);
    expect(picker, findsOneWidget);
    final pickerTheme = Theme.of(tester.element(picker)).datePickerTheme;
    expect(pickerTheme.dayStyle!.fontSize, 18);
    expect(pickerTheme.yearStyle!.fontSize, 18);
    Navigator.of(tester.element(picker)).pop();
    await tester.pumpAndSettle();
    await tester.ensureVisible(gender);
    await tester.pumpAndSettle();
    await tester.tap(gender);
    await tester.pumpAndSettle();
    final other = find.text('Khác').hitTestable();
    expect(tester.widget<Text>(other).style!.fontSize, 18);
    await tester.tap(other);
    await tester.pumpAndSettle();
    await tester.ensureVisible(find.text('Đổi ảnh đại diện'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Đổi ảnh đại diện'));
    await tester.pumpAndSettle();
    expect(tester.widget<Text>(find.text('Chọn ảnh đại diện')).style!.fontSize,
        greaterThanOrEqualTo(18));
    expect(tester.takeException(), isNull);
    await tester.pumpWidget(const SizedBox.shrink());
  });

  testWidgets(
      'form validates name, keeps draft on error and shows success only after ACK',
      (tester) async {
    final repo = FakeProfileRepository();
    final c = ProfileController(repo);
    addTearDown(c.dispose);
    await tester.pumpWidget(profileApp(c, const PersonalProfileScreen()));
    await tester.pumpAndSettle();
    await tester.enterText(find.byKey(const Key('profile-name')), '   ');
    await tester.ensureVisible(find.byKey(const Key('save-profile')));
    await tester.tap(find.byKey(const Key('save-profile')));
    await tester.pump();
    expect(find.text('Vui lòng nhập họ và tên'), findsOneWidget);
    expect(repo.writes, 0);
    await tester.enterText(find.byKey(const Key('profile-name')), 'Tên mới');
    repo.writeFailure = const ProfileFailure(ProfileFailureKind.network);
    await tester.ensureVisible(find.byKey(const Key('save-profile')));
    await tester.tap(find.byKey(const Key('save-profile')));
    await tester.pumpAndSettle();
    expect(find.text('Tên mới'), findsOneWidget);
    expect(find.text('Đã lưu thay đổi'), findsNothing);
    expect(
        find.byKey(const Key('profile-save-success-snackbar')), findsNothing);
    repo.writeFailure = null;
    repo.pendingWrite = Completer();
    await tester.ensureVisible(find.byKey(const Key('save-profile')));
    await tester.tap(find.byKey(const Key('save-profile')));
    await tester.pump();
    expect(find.text('Đang lưu…'), findsOneWidget);
    expect(find.text('Đã lưu thay đổi'), findsNothing);
    repo.pendingWrite!.complete();
    await tester.pumpAndSettle();
    expect(find.text('Đã lưu thay đổi'), findsOneWidget);
    expect(
        find.byKey(const Key('profile-save-success-snackbar')), findsOneWidget);
    expect(
        find.descendant(
            of: find.byType(ProfileNotices),
            matching: find.text('Đã lưu thay đổi')),
        findsNothing);
    expect(repo.value.fullName, 'Tên mới');
  });

  testWidgets('partial save keeps inline warning instead of success snackbar',
      (tester) async {
    final repo = FakeProfileRepository()..failFetchAfterWrite = true;
    final c = ProfileController(repo);
    addTearDown(c.dispose);
    await tester.pumpWidget(profileApp(c, const PersonalProfileScreen()));
    await tester.pumpAndSettle();
    await tester.enterText(find.byKey(const Key('profile-name')), 'Tên mới');
    await tester.ensureVisible(find.byKey(const Key('save-profile')));
    await tester.tap(find.byKey(const Key('save-profile')));
    await tester.pumpAndSettle();

    expect(repo.writes, 1);
    expect(
        find.byKey(const Key('profile-save-success-snackbar')), findsNothing);
    expect(find.text('Đã lưu. Chưa tải lại được hồ sơ, vui lòng tải lại.'),
        findsOneWidget);
    expect(find.text('Không thể kết nối. Vui lòng thử lại.'), findsOneWidget);
  });

  testWidgets(
      'email shows read-only with OTP change button and non-email fields still save',
      (tester) async {
    final repo = FakeProfileRepository();
    final c = ProfileController(repo);
    final emailChange = EmailChangeController(_NoopEmailChangeRepository());
    addTearDown(c.dispose);
    addTearDown(emailChange.dispose);
    await tester.pumpWidget(
      EmailChangeScope(
        controller: emailChange,
        child: profileApp(c, const PersonalProfileScreen()),
      ),
    );
    await tester.pumpAndSettle();

    final email = find.byKey(const Key('profile-email'));
    expect(email, findsOneWidget);
    expect(tester.widget<TextFormField>(email).controller!.text,
        'old@example.com');
    expect(find.byKey(const Key('change-email-button')), findsOneWidget);
    expect(
      find.text(
          'Email đăng nhập hiện tại. Cần xác minh OTP email cũ và mới để đổi.'),
      findsOneWidget,
    );

    // Non-email profile fields can still be updated via PUT /profile.
    await tester.enterText(find.byKey(const Key('profile-name')), 'Mai Mới');
    await tester.ensureVisible(find.byKey(const Key('save-profile')));
    await tester.tap(find.byKey(const Key('save-profile')));
    await tester.pumpAndSettle();
    expect(repo.writes, 1);
    expect(repo.lastDraft!.fullName, 'Mai Mới');
    expect(repo.lastDraft!.email, 'old@example.com');

    // Tapping "Đổi email" navigates to EmailChangeScreen.
    await tester.ensureVisible(find.byKey(const Key('change-email-button')));
    await tester.tap(find.byKey(const Key('change-email-button')));
    await tester.pumpAndSettle();
    expect(find.byType(EmailChangeScreen), findsOneWidget);
  });
  testWidgets('profile only loads when tab is activated, opens personal route',
      (tester) async {
    final repo = FakeProfileRepository();
    final c = ProfileController(repo);
    addTearDown(c.dispose);
    await tester.pumpWidget(profileApp(c, const ProfileScreen(active: false)));
    await tester.pumpAndSettle();
    expect(repo.reads, 0);
    await tester.pumpWidget(profileApp(c, const ProfileScreen(active: true)));
    await tester.pumpAndSettle();
    expect(repo.reads, 1);
    await tester.tap(find.byKey(const Key('profile-card')));
    await tester.pumpAndSettle();
    expect(find.byKey(const Key('profile-name')), findsOneWidget);
    expect(repo.reads, 2);
  });

  testWidgets(
      'AC20: Người giám sát mở màn người giám sát, không còn Sắp ra mắt',
      (tester) async {
    final c = ProfileController(FakeProfileRepository());
    final consents = ConsentController(InMemoryConsentRepository());
    final invites = InviteLinkController();
    final caregivers = InMemoryCaregiverRepository();
    addTearDown(c.dispose);
    addTearDown(consents.dispose);
    addTearDown(invites.dispose);
    await tester.pumpWidget(ConsentScope(
      controller: consents,
      child: FamilyLinkScope(
        repository: InMemoryFamilyLinkRepository(),
        caregivers: caregivers,
        invites: invites,
        child: profileApp(c, const ProfileScreen()),
      ),
    ));
    await tester.pumpAndSettle();

    await tester.ensureVisible(find.byKey(const Key('supervisors-tile')));
    await tester.tap(find.byKey(const Key('supervisors-tile')));
    await tester.pumpAndSettle();

    expect(find.byType(CaregiversScreen), findsOneWidget);
    expect(find.byType(ComingSoonView), findsNothing);
    expect(caregivers.calls, ['listCaregivers']);
  });

  testWidgets('profile shows the six Figma menu rows in design order',
      (tester) async {
    final repo = FakeProfileRepository();
    final c = ProfileController(repo);
    addTearDown(c.dispose);
    await tester.pumpWidget(profileApp(c, const ProfileScreen(active: false)));
    await tester.pumpAndSettle();

    final labels = [
      'Thông tin cá nhân',
      'Hồ sơ sức khỏe',
      'Người giám sát',
      'Thông báo & Nhắc nhở',
      'Quyền riêng tư & Bảo mật',
      'Trợ giúp',
    ];
    for (final label in labels) {
      expect(find.text(label), findsOneWidget);
    }
    expect(find.byKey(const Key('personal-profile-tile')), findsOneWidget);
    expect(find.byKey(const Key('medical-profile-tile')), findsOneWidget);
    expect(find.byKey(const Key('supervisors-tile')), findsOneWidget);
    expect(find.byKey(const Key('notifications-tile')), findsOneWidget);
    expect(find.byKey(const Key('privacy-settings-tile')), findsOneWidget);
    expect(find.byKey(const Key('profile-help-tile')), findsOneWidget);
    final rowKeys = [
      const Key('personal-profile-tile'),
      const Key('medical-profile-tile'),
      const Key('supervisors-tile'),
      const Key('notifications-tile'),
      const Key('privacy-settings-tile'),
      const Key('profile-help-tile'),
    ];
    final rowY =
        rowKeys.map((key) => tester.getTopLeft(find.byKey(key)).dy).toList();
    expect(rowY, orderedEquals([...rowY]..sort()));
    expect(find.text('UI Catalog (Duyệt tất cả màn hình)'), findsNothing);
    expect(find.text('Đăng xuất'), findsNothing);
  });

  testWidgets('email change conflict shows the verification message',
      (tester) async {
    final repo = FakeProfileRepository()
      ..writeFailure =
          const ProfileFailure(ProfileFailureKind.emailChangeVerification);
    final c = ProfileController(repo);
    addTearDown(c.dispose);
    await tester.pumpWidget(profileApp(c, const PersonalProfileScreen()));
    await tester.pumpAndSettle();
    await tester.enterText(
        find.byKey(const Key('profile-email')), 'new@example.com');
    await tester.ensureVisible(find.byKey(const Key('save-profile')));
    await tester.tap(find.byKey(const Key('save-profile')));
    await tester.pumpAndSettle();
    expect(find.textContaining('chưa đổi được tại đây'), findsOneWidget);
    expect(find.text('Bệnh này đã có trong hồ sơ của bạn.'), findsNothing);
  });

  testWidgets('403 removes sensitive form and offers consent action',
      (tester) async {
    final repo = FakeProfileRepository();
    final c = ProfileController(repo);
    addTearDown(c.dispose);
    await tester.pumpWidget(profileApp(c, const PersonalProfileScreen()));
    await tester.pumpAndSettle();
    await tester.enterText(
        find.byKey(const Key('profile-name')), 'Private draft');
    repo.fetchFailure = const ProfileFailure(ProfileFailureKind.consent);
    await c.load();
    await tester.pumpAndSettle();
    expect(find.text('Private draft'), findsNothing);
    expect(find.byKey(const Key('profile-name')), findsNothing);
    expect(find.text('Xem và đồng ý'), findsOneWidget);
  });
}

class _NoopEmailChangeRepository implements EmailChangeRepository {
  @override
  Future<EmailChangeChallenge> start(String newEmail) => Future.error(
      const EmailChangeFailure(EmailChangeFailureKind.unsupported));

  @override
  Future<EmailChangeChallenge> verifyCurrent({
    required String challengeId,
    required String otp,
  }) =>
      Future.error(
          const EmailChangeFailure(EmailChangeFailureKind.unsupported));

  @override
  Future<void> confirm({
    required String challengeId,
    required String otp,
  }) =>
      Future.error(
          const EmailChangeFailure(EmailChangeFailureKind.unsupported));
}
