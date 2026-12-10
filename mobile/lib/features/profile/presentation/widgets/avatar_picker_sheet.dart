import 'package:flutter/material.dart';
import '../../../../app/theme/app_theme.dart';
import '../../../../app/theme/simple_mode_theme.dart';
import '../../../../core/utils/app_assets.dart';
import '../../../../shared/widgets/two_column_grid.dart';
import '../state/profile_controller.dart';

Future<void> showAvatarPicker(BuildContext context,
        {bool simpleMode = false}) =>
    showModalBottomSheet<void>(
      context: context,
      isScrollControlled: true,
      backgroundColor: AppColors.surface,
      shape: const RoundedRectangleBorder(
          borderRadius: BorderRadius.vertical(top: Radius.circular(24))),
      useSafeArea: true,
      builder: (_) => AvatarPickerSheet(simpleMode: simpleMode),
    );

class AvatarPickerSheet extends StatelessWidget {
  const AvatarPickerSheet({super.key, this.simpleMode = false});
  final bool simpleMode;
  static const _labels = [
    'Bé trai',
    'Bé gái',
    'Ông',
    'Bà',
    'Cô gái',
    'Chàng trai'
  ];
  @override
  Widget build(BuildContext context) {
    final c = ProfileScope.of(context);
    return SingleChildScrollView(
        child: Padding(
      padding: const EdgeInsets.fromLTRB(24, 0, 24, 24),
      child: Column(mainAxisSize: MainAxisSize.min, children: [
        Text('Chọn ảnh đại diện',
            textAlign: TextAlign.center,
            style: simpleMode
                ? SimpleModeTextStyles.heading
                : AppTextStyles.heading),
        if (c.avatarError != null) ...[
          const SizedBox(height: AppSpacing.sm),
          Text(c.avatarError!,
              style: (simpleMode
                      ? SimpleModeTextStyles.bodyStrong
                      : AppTextStyles.captionStrong)
                  .copyWith(color: AppColors.danger)),
        ],
        const SizedBox(height: AppSpacing.lg),
        TwoColumnGrid(children: [
          for (var i = 0; i < AppAssets.profileAvatars.length; i++)
            Semantics(
                selected: c.avatar == AppAssets.profileAvatars[i],
                child: OutlinedButton(
                  key: ValueKey('avatar-$i'),
                  onPressed: () async {
                    final saved =
                        await c.selectAvatar(AppAssets.profileAvatars[i]);
                    if (saved && context.mounted) Navigator.pop(context);
                  },
                  child: Padding(
                      padding: const EdgeInsets.symmetric(vertical: 8),
                      child: Column(children: [
                        ClipOval(
                            child: Image.asset(AppAssets.profileAvatars[i],
                                width: 64,
                                height: 64,
                                fit: BoxFit.cover,
                                excludeFromSemantics: true)),
                        Text(_labels[i],
                            textAlign: TextAlign.center,
                            style: simpleMode
                                ? const TextStyle(fontSize: 18)
                                : null),
                      ])),
                )),
        ]),
        FilledButton.tonal(
            key: const Key('close-avatar-picker'),
            style: FilledButton.styleFrom(
                backgroundColor: AppColors.brandTint,
                foregroundColor: AppColors.brand),
            onPressed: () => Navigator.pop(context),
            child: Text('Đóng',
                style: simpleMode ? const TextStyle(fontSize: 18) : null)),
      ]),
    ));
  }
}
