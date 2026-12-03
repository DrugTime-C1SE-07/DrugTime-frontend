import 'package:drugtime_mobile/app/router.dart';
import 'package:drugtime_mobile/app/theme/app_theme.dart';
import 'package:drugtime_mobile/features/profile/presentation/screens/profile_settings_screen.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  testWidgets(
      'T8 AC9: ẩn Chế độ tối, Ngôn ngữ, Đơn vị đo; hiện phiên bản 1.0.0 và giữ các mục thật',
      (t) async {
    await t.pumpWidget(MaterialApp(
      theme: buildAppTheme(),
      onGenerateRoute: onGenerateRoute,
      home: ProfileSettingsScreen(
        args: ProfileSettingsArgs(logout: () async {}),
      ),
    ));
    await t.pumpAndSettle();

    expect(find.text('Chế độ tối'), findsNothing);
    expect(find.text('Chung'), findsNothing);
    expect(find.text('Ngôn ngữ'), findsNothing);
    expect(find.text('Đơn vị đo'), findsNothing);
    expect(find.text('Chưa khả dụng'), findsNothing);

    expect(find.text('Chế độ đơn giản'), findsOneWidget);
    expect(find.text('Phiên bản ứng dụng'), findsOneWidget);
    expect(find.text('1.0.0'), findsOneWidget);
    expect(find.text('Điều khoản sử dụng'), findsOneWidget);
    expect(find.text('Chính sách bảo mật'), findsOneWidget);
    expect(find.byKey(const Key('settings-logout')), findsOneWidget);
    expect(find.byKey(const Key('settings-delete-account')), findsOneWidget);
  });
}
