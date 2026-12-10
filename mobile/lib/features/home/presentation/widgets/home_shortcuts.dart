import 'dart:math' as math;

import 'package:flutter/material.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';
import '../../../../app/theme/app_theme.dart';
import '../../../../core/utils/app_assets.dart';
import '../../../../app/theme/simple_mode_theme.dart';
import 'home_dose_timeline.dart';

class HomeShortcuts extends StatelessWidget {
  const HomeShortcuts({
    super.key,
    required this.onAdd,
    required this.onMealSuggestion,
    required this.onFamily,
    this.large = false,
  });

  final VoidCallback onAdd, onMealSuggestion, onFamily;
  final bool large;

  @override
  Widget build(BuildContext context) => Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Expanded(
              child: _Shortcut(
                  label: 'Thêm thuốc',
                  icon: LucideIcons.pill,
                  onTap: onAdd,
                  large: large)),
          const SizedBox(width: 10),
          Expanded(
              child: _Shortcut(
                  label: 'Dumi AI',
                  image: AppAssets.mascotCooking,
                  onTap: onMealSuggestion,
                  large: large)),
          const SizedBox(width: 10),
          Expanded(
              child: _Shortcut(
                  label: 'Người thân',
                  icon: LucideIcons.usersRound,
                  onTap: onFamily,
                  large: large)),
        ],
      );
}

class _Shortcut extends StatelessWidget {
  const _Shortcut(
      {required this.label,
      required this.onTap,
      this.icon,
      this.image,
      required this.large});
  final String label;
  final VoidCallback onTap;
  final IconData? icon;
  final String? image;
  final bool large;
  @override
  Widget build(BuildContext context) => PressScale(
        child: Material(
          color: Colors.white,
          elevation: 2,
          borderRadius: BorderRadius.circular(16),
          child: InkWell(
              onTap: onTap,
              borderRadius: BorderRadius.circular(16),
              child: Padding(
                padding: const EdgeInsets.symmetric(vertical: 8, horizontal: 2),
                child: Column(children: [
                  Container(
                      width: 48,
                      height: 48,
                      decoration: BoxDecoration(
                          color: const Color(0xFFFFF0DF),
                          borderRadius: BorderRadius.circular(12)),
                      child: image == null
                          ? icon == LucideIcons.pill
                              ? const _OrangePill()
                              : Icon(icon, color: AppColors.brand, size: 30)
                          : Image.asset(image!, fit: BoxFit.contain)),
                  const SizedBox(height: 4),
                  Text(label,
                      textAlign: TextAlign.center,
                      maxLines: large ? null : 1,
                      overflow: large ? null : TextOverflow.ellipsis,
                      style: large
                          ? SimpleModeTextStyles.bodyStrong
                          : const TextStyle(fontSize: 15))
                ]),
              )),
        ),
      );
}

class _OrangePill extends StatelessWidget {
  const _OrangePill();

  @override
  Widget build(BuildContext context) => Center(
        child: SizedBox.square(
          dimension: 30,
          child: Stack(alignment: Alignment.center, children: [
            Transform.rotate(
              angle: -math.pi / 4,
              child: ClipRRect(
                borderRadius: BorderRadius.circular(8),
                child: const SizedBox(
                  width: 23,
                  height: 11,
                  child: Row(
                      crossAxisAlignment: CrossAxisAlignment.stretch,
                      children: [
                        Expanded(child: ColoredBox(color: Color(0xFFFFAC56))),
                        Expanded(child: ColoredBox(color: Color(0xFFF9FAFA))),
                      ]),
                ),
              ),
            ),
            const Icon(LucideIcons.pill, size: 30, color: Color(0xFF17396F)),
          ]),
        ),
      );
}
