import 'package:flutter/material.dart';

import '../../../../app/app_shell.dart';
import '../../../../app/router.dart';
import '../../../../app/theme/app_theme.dart';
import '../../../../app/theme/simple_mode_theme.dart';
import '../../../adherence_history/presentation/utils/reminder_palette.dart';
import '../../../auth/presentation/state/auth_controller.dart';
import '../../../family_link/presentation/screens/caregivers_screen.dart';
import '../state/profile_controller.dart';
import 'profile_settings_screen.dart';
import '../widgets/profile_avatar.dart';
import '../widgets/profile_form_fields.dart';
import '../widgets/profile_icons.dart';
import '../widgets/profile_notices.dart';

class ProfileScreen extends StatefulWidget {
  const ProfileScreen({super.key, this.active = true, this.simpleMode = false});
  // Cùng nền kem với Thuốc và Lịch nhắc.
  static const canvasColor = ReminderPalette.canvas;
  final bool active;
  final bool simpleMode;
  @override
  State<ProfileScreen> createState() => _ProfileScreenState();
}

class _ProfileScreenState extends State<ProfileScreen>
    with WidgetsBindingObserver {
  bool _loggingOut = false;
  // Chờ cleanup token, khóa thao tác lặp và cho thử lại nếu đăng xuất thất bại.
  Future<void> _logout() async {
    if (_loggingOut) return;
    setState(() => _loggingOut = true);
    try {
      await AuthScope.read(context).signOut();
    } on UnsyncedDataException {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(const SnackBar(
            content: Text(UnsyncedDataException.message)));
      }
    } catch (_) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text('Chưa hoàn tất đăng xuất. Vui lòng thử lại',
                style:
                    widget.simpleMode ? const TextStyle(fontSize: 18) : null),
            action: SnackBarAction(label: 'Thử lại', onPressed: _logout),
          ),
        );
      }
    } finally {
      if (mounted) setState(() => _loggingOut = false);
    }
  }

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    if (widget.active) _queueLoad();
  }

  void _queueLoad() => WidgetsBinding.instance.addPostFrameCallback((_) {
        if (mounted && widget.active) ProfileScope.read(context).load();
      });

  @override
  void didUpdateWidget(ProfileScreen oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (widget.active && !oldWidget.active) _queueLoad();
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (state == AppLifecycleState.resumed &&
        widget.active &&
        ModalRoute.of(context)?.isCurrent == true) {
      _queueLoad();
    }
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    super.dispose();
  }

  Future<void> _open(String route) async {
    await Navigator.pushNamed(context, route);
    if (mounted && widget.active) await ProfileScope.read(context).load();
  }

  /// Màn Người giám sát trống có nút "Mở tab Người thân": khi đó chuyển tab của shell.
  Future<void> _openCaregivers() async {
    final result = await Navigator.pushNamed<CaregiversScreenResult>(
      context,
      AppRoutes.caregivers,
    );
    if (!mounted) return;
    if (result == CaregiversScreen.openFamilyTab) {
      AppShell.showTab(context, AppTab.family);
      return;
    }
    if (widget.active) await ProfileScope.read(context).load();
  }

  @override
  Widget build(BuildContext context) {
    final c = ProfileScope.of(context);
    final simple = widget.simpleMode;
    final content = SafeArea(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          // Dải màu theo giờ trong ngày như header "Thuốc của tôi" và "Lịch nhắc".
          Material(
            type: MaterialType.transparency,
            child: Ink(
              decoration: simple
                  ? null
                  : BoxDecoration(
                      gradient: ReminderPalette.headerGradient(DateTime.now())),
              child: Padding(
                padding: const EdgeInsets.fromLTRB(20, 0, 20, 0),
                child: ConstrainedBox(
                  constraints: const BoxConstraints(minHeight: 64),
                  child: Row(
                    children: [
                      Expanded(
                        child: Text('Hồ sơ',
                            style: simple
                                ? SimpleModeTextStyles.display
                                : AppTextStyles.display),
                      ),
                      PopupMenuButton<String>(
                        tooltip: 'Cài đặt hồ sơ',
                        style: IconButton.styleFrom(
                          backgroundColor: AppColors.brandTint,
                          fixedSize: const Size(
                            AppSizes.tapTarget,
                            AppSizes.tapTarget,
                          ),
                          padding: EdgeInsets.zero,
                        ),
                        icon: const SizedBox(
                          width: 20,
                          height: 20,
                          child:
                              ProfileIcon('h-settings', color: AppColors.brand),
                        ),
                        onSelected: (value) {
                          if (value == 'logout') _logout();
                          if (value == 'settings') {
                            Navigator.pushNamed(
                                context, AppRoutes.profileSettings,
                                arguments:
                                    ProfileSettingsArgs(logout: _logout));
                          }
                        },
                        enabled: !_loggingOut,
                        itemBuilder: (_) => [
                          PopupMenuItem(
                              value: 'settings',
                              child: Text('Cài đặt',
                                  style: simple
                                      ? SimpleModeTextStyles.body
                                      : null)),
                          PopupMenuItem(
                            value: 'logout',
                            child: Text('Đăng xuất',
                                style:
                                    simple ? SimpleModeTextStyles.body : null),
                          ),
                        ],
                      ),
                    ],
                  ),
                ),
              ),
            ),
          ),
          Expanded(
            child: RefreshIndicator(
              onRefresh: c.load,
              child: ListView(
                physics: const AlwaysScrollableScrollPhysics(),
                padding: const EdgeInsets.fromLTRB(20, 8, 20, 28),
                children: [
                  ProfileNotices(simpleMode: simple),
                  _ProfileCard(
                    simpleMode: simple,
                    name: c.profile?.fullName ?? 'Chưa cung cấp',
                    phone: c.profile?.phone == null
                        ? 'Chưa có số điện thoại'
                        : profilePhoneLabel(c.profile!.phone),
                    onEdit: () => _open(AppRoutes.personalProfile),
                  ),
                  const SizedBox(height: 16),
                  Container(
                    decoration: BoxDecoration(
                      color: ReminderPalette.surface,
                      borderRadius: BorderRadius.circular(AppRadius.card),
                      border: simple
                          ? null
                          : Border.all(color: ReminderPalette.outline),
                      boxShadow: ReminderPalette.cardShadow,
                    ),
                    clipBehavior: Clip.antiAlias,
                    child: Column(
                      children: [
                        _menu(
                          'Thông tin cá nhân',
                          'Họ tên, ngày sinh, giới tính',
                          'h-user',
                          () => _open(AppRoutes.personalProfile),
                          key: const Key('personal-profile-tile'),
                        ),
                        _divider(),
                        _menu(
                          'Hồ sơ sức khỏe',
                          c.profile == null
                              ? 'Thông tin bệnh nền'
                              : '${c.profile!.chronicConditions.length} bệnh nền',
                          'h-heart',
                          () => _open(AppRoutes.medicalProfile),
                          key: const Key('medical-profile-tile'),
                        ),
                        _divider(),
                        _menu(
                          'Người giám sát',
                          'Quản lý người giám sát',
                          'h-users',
                          _openCaregivers,
                          key: const Key('supervisors-tile'),
                        ),
                        _divider(),
                        _menu(
                          'Chia sẻ và liên kết',
                          'Kết nối với người thân',
                          'h-share',
                          () => _open(AppRoutes.shareAndLink),
                          key: const Key('share-and-link-tile'),
                        ),
                        _divider(),
                        _menu(
                          'Thông báo & Nhắc nhở',
                          'Âm thanh, giờ nhắc, nhắc lại',
                          'h-bell',
                          () => Navigator.pushNamed(
                              context, AppRoutes.profileNotifications),
                          key: const Key('notifications-tile'),
                        ),
                        _divider(),
                        _menu(
                          'Quyền riêng tư & Bảo mật',
                          'Dữ liệu và quyền truy cập',
                          'h-shield',
                          () => _open(AppRoutes.privacySettings),
                          key: const Key('privacy-settings-tile'),
                        ),
                        _divider(),
                        _menu(
                          'Trợ giúp',
                          'Câu hỏi thường gặp, liên hệ',
                          'h-help-circle',
                          () => Navigator.pushNamed(
                              context, AppRoutes.profileHelp),
                          key: const Key('profile-help-tile'),
                        ),
                      ],
                    ),
                  ),
                ],
              ),
            ),
          ),
        ],
      ),
    );
    return simple
        ? TooltipTheme(
            data: TooltipTheme.of(context).copyWith(
              textStyle: const TextStyle(fontSize: 18, color: Colors.white),
            ),
            child: content,
          )
        : ColoredBox(color: ProfileScreen.canvasColor, child: content);
  }

  Widget _divider() =>
      const Divider(height: 1, thickness: 1, color: ReminderPalette.header);

  Widget _menu(
    String title,
    String? subtitle,
    String icon,
    VoidCallback onTap, {
    Key? key,
  }) {
    final (iconBackground, iconColor) = switch (icon) {
      'h-user' => (const Color(0xFFE6F1FF), const Color(0xFF275A92)),
      'h-heart' => (const Color(0xFFFCE8EC), const Color(0xFFB51F4A)),
      'h-users' => (const Color(0xFFEEE9FA), const Color(0xFF604497)),
      'h-bell' => (const Color(0xFFFFF1DA), const Color(0xFF874607)),
      'h-help-circle' => (const Color(0xFFE7F3ED), const Color(0xFF21684D)),
      _ => (AppColors.brandTint, AppColors.brand),
    };
    return Material(
      color: Colors.transparent,
      child: InkWell(
        key: key,
        onTap: onTap,
        child: ConstrainedBox(
          constraints: const BoxConstraints(minHeight: 72),
          child: Padding(
            padding: const EdgeInsets.fromLTRB(16, 8, 12, 8),
            child: Row(
              children: [
                Container(
                  width: AppSizes.iconTile,
                  height: AppSizes.iconTile,
                  decoration: BoxDecoration(
                    color: iconBackground,
                    borderRadius: BorderRadius.circular(AppRadius.field),
                  ),
                  child: Center(child: ProfileIcon(icon, color: iconColor)),
                ),
                const SizedBox(width: AppSpacing.md),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      Text(title,
                          style: widget.simpleMode
                              ? SimpleModeTextStyles.heading
                              : _profileHeading),
                      if (subtitle != null) ...[
                        const SizedBox(height: 2),
                        Text(subtitle,
                            style: widget.simpleMode
                                ? SimpleModeTextStyles.caption
                                : AppTextStyles.caption),
                      ],
                    ],
                  ),
                ),
                const SizedBox(width: AppSpacing.md),
                const SizedBox(
                  width: 24,
                  height: 24,
                  child: ProfileIcon('h-chevron-right'),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

const _profileHeading = TextStyle(
  color: AppColors.ink,
  fontSize: 17,
  fontWeight: FontWeight.w600,
  height: 24 / 17,
);

class _ProfileCard extends StatelessWidget {
  const _ProfileCard({
    required this.name,
    required this.phone,
    required this.onEdit,
    required this.simpleMode,
  });
  final String name;
  final String phone;
  final VoidCallback onEdit;
  final bool simpleMode;
  @override
  Widget build(BuildContext context) => Container(
        key: const Key('profile-card'),
        constraints: const BoxConstraints(minHeight: 88),
        decoration: BoxDecoration(
          color: ReminderPalette.surfaceTint,
          borderRadius: BorderRadius.circular(AppRadius.card),
          boxShadow: ReminderPalette.cardShadow,
        ),
        // Viền vẽ đè, không cộng vào chiều cao 88 của thẻ.
        foregroundDecoration: BoxDecoration(
          borderRadius: BorderRadius.circular(AppRadius.card),
          border: Border.all(color: ReminderPalette.outline),
        ),
        child: Material(
          type: MaterialType.transparency,
          borderRadius: BorderRadius.circular(AppRadius.card),
          clipBehavior: Clip.antiAlias,
          child: Semantics(
            button: true,
            onTapHint: 'Mở thông tin cá nhân',
            child: InkWell(
              onTap: onEdit,
              child: Padding(
                padding: const EdgeInsets.all(16),
                child: Row(
                  children: [
                    ProfileAvatar(size: simpleMode ? 66 : 56),
                    const SizedBox(width: AppSpacing.lg),
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(name,
                              style: simpleMode
                                  ? SimpleModeTextStyles.heading
                                  : _profileHeading),
                          const SizedBox(height: 2),
                          Text(phone,
                              style: simpleMode
                                  ? SimpleModeTextStyles.caption
                                  : AppTextStyles.caption),
                        ],
                      ),
                    ),
                  ],
                ),
              ),
            ),
          ),
        ),
      );
}
