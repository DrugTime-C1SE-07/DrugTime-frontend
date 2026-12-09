import 'package:flutter/material.dart';

import 'meal_ui.dart';

/// Một mục chọn nhanh: [label] là chuỗi gửi lên server, [emoji] chỉ để trang trí.
typedef DietaryPreset = ({String label, String emoji});

/// Hạn chế ăn uống hay gặp (01 mục 2).
const List<DietaryPreset> kRestrictionPresets = [
  (label: 'Ăn chay', emoji: '🥬'),
  (label: 'Kiêng đường', emoji: '🍬'),
  (label: 'Ít muối', emoji: '🧂'),
  (label: 'Ít dầu mỡ', emoji: '🫒'),
  (label: 'Không sữa', emoji: '🥛'),
  (label: 'Không gluten', emoji: '🌾'),
  (label: 'Kiêng hải sản', emoji: '🦐'),
  (label: 'Kiêng thịt đỏ', emoji: '🥩'),
];

/// Khẩu vị hay gặp (01 mục 2).
const List<DietaryPreset> kPreferencePresets = [
  (label: 'Thanh đạm', emoji: '🍃'),
  (label: 'Đậm đà', emoji: '🍖'),
  (label: 'Ít cay', emoji: '🫑'),
  (label: 'Cay vừa', emoji: '🌶️'),
  (label: 'Ngọt nhẹ', emoji: '🍯'),
  (label: 'Chua nhẹ', emoji: '🍋'),
  (label: 'Món nước', emoji: '🍜'),
  (label: 'Món khô', emoji: '🍚'),
];

Duration _motion(BuildContext context, int ms) =>
    MediaQuery.disableAnimationsOf(context)
        ? Duration.zero
        : Duration(milliseconds: ms);

/// Thẻ lựa chọn lớn: ô emoji, tiêu đề, dòng phụ, vòng chọn bên phải.
///
/// [onTap] `null` thì thẻ chỉ để hiển thị (không có vòng chọn).
class DietaryChoiceCard extends StatelessWidget {
  const DietaryChoiceCard({
    super.key,
    required this.emoji,
    required this.title,
    required this.subtitle,
    this.selected = false,
    this.onTap,
  });

  final String emoji;
  final String title;
  final String subtitle;
  final bool selected;
  final VoidCallback? onTap;

  @override
  Widget build(BuildContext context) {
    final duration = _motion(context, 200);
    final interactive = onTap != null;
    return Semantics(
      button: interactive,
      selected: interactive ? selected : null,
      inMutuallyExclusiveGroup: interactive,
      child: AnimatedContainer(
        duration: duration,
        curve: Curves.easeOutCubic,
        decoration: BoxDecoration(
          color: selected ? MealColors.mint : Colors.white,
          borderRadius: BorderRadius.circular(18),
          border: Border.all(
            color: selected ? MealColors.brand : MealColors.line,
            width: selected ? 1.6 : 1.2,
          ),
          boxShadow: selected
              ? const [
                  BoxShadow(
                      color: Color(0x1400594F),
                      blurRadius: 14,
                      offset: Offset(0, 4)),
                ]
              : const [],
        ),
        child: Material(
          type: MaterialType.transparency,
          child: InkWell(
            borderRadius: BorderRadius.circular(18),
            onTap: onTap,
            child: ConstrainedBox(
              constraints: const BoxConstraints(minHeight: 64),
              child: Padding(
                padding: const EdgeInsets.fromLTRB(12, 10, 14, 10),
                child: Row(children: [
                  AnimatedContainer(
                    duration: duration,
                    width: 42,
                    height: 42,
                    alignment: Alignment.center,
                    decoration: BoxDecoration(
                      color: selected ? Colors.white : MealColors.chip,
                      shape: BoxShape.circle,
                    ),
                    child: ExcludeSemantics(
                        child:
                            Text(emoji, style: const TextStyle(fontSize: 21))),
                  ),
                  const SizedBox(width: 12),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(title,
                            style: TextStyle(
                                fontSize: 16,
                                fontWeight: FontWeight.w700,
                                color: selected
                                    ? MealColors.brandInk
                                    : MealColors.ink)),
                        const SizedBox(height: 2),
                        Text(subtitle,
                            style: const TextStyle(
                                fontSize: 13.5,
                                height: 1.3,
                                color: MealColors.ink2)),
                      ],
                    ),
                  ),
                  if (interactive) ...[
                    const SizedBox(width: 10),
                    _RadioDot(selected: selected, duration: duration),
                  ],
                ]),
              ),
            ),
          ),
        ),
      ),
    );
  }
}

class _RadioDot extends StatelessWidget {
  const _RadioDot({required this.selected, required this.duration});

  final bool selected;
  final Duration duration;

  @override
  Widget build(BuildContext context) => AnimatedContainer(
        duration: duration,
        width: 24,
        height: 24,
        decoration: BoxDecoration(
          shape: BoxShape.circle,
          color: selected ? MealColors.brand : Colors.transparent,
          border: Border.all(
              color: selected ? MealColors.brand : MealColors.line, width: 2),
        ),
        child: AnimatedScale(
          duration: duration,
          curve: kMealSpring,
          scale: selected ? 1 : 0,
          child: const Icon(Icons.check_rounded, size: 16, color: Colors.white),
        ),
      );
}

/// Chip chọn nhiều. [onRemove] khác `null`: chip tự nhập, có nút × để bỏ.
class DietaryPickChip extends StatelessWidget {
  const DietaryPickChip({
    super.key,
    required this.label,
    this.emoji,
    this.selected = false,
    this.enabled = true,
    this.onTap,
    this.onRemove,
  });

  final String label;
  final String? emoji;
  final bool selected;

  /// `false`: đã đủ số mục, chip chưa chọn mờ đi và chạm không có tác dụng.
  final bool enabled;
  final VoidCallback? onTap;
  final VoidCallback? onRemove;

  @override
  Widget build(BuildContext context) {
    final duration = _motion(context, 180);
    final active = enabled || selected;
    final lead = selected ? null : emoji;
    return Semantics(
      button: true,
      selected: selected,
      enabled: active,
      child: AnimatedOpacity(
        duration: duration,
        opacity: active ? 1 : .4,
        child: AnimatedContainer(
          duration: duration,
          curve: Curves.easeOutCubic,
          decoration: BoxDecoration(
            color: selected ? MealColors.mint : MealColors.chip,
            borderRadius: BorderRadius.circular(22),
            border: Border.all(
              color: selected ? MealColors.brand : Colors.transparent,
              width: 1.4,
            ),
          ),
          child: Material(
            type: MaterialType.transparency,
            child: InkWell(
              borderRadius: BorderRadius.circular(22),
              onTap: active ? (onRemove ?? onTap) : null,
              child: ConstrainedBox(
                constraints: const BoxConstraints(minHeight: 44),
                child: Padding(
                  padding:
                      EdgeInsets.fromLTRB(12, 6, onRemove != null ? 8 : 14, 6),
                  child: Row(mainAxisSize: MainAxisSize.min, children: [
                    if (selected)
                      const Padding(
                        padding: EdgeInsets.only(right: 6),
                        child: Icon(Icons.check_rounded,
                            size: 18, color: MealColors.brand),
                      )
                    else if (lead != null)
                      Padding(
                        padding: const EdgeInsets.only(right: 6),
                        child: ExcludeSemantics(
                            child: Text(lead,
                                style: const TextStyle(fontSize: 16))),
                      ),
                    Flexible(
                      child: Text(label,
                          overflow: TextOverflow.ellipsis,
                          style: TextStyle(
                              fontSize: 15,
                              fontWeight:
                                  selected ? FontWeight.w600 : FontWeight.w500,
                              color: selected
                                  ? MealColors.brandInk
                                  : MealColors.ink)),
                    ),
                    if (onRemove != null)
                      const Padding(
                        padding: EdgeInsets.only(left: 4),
                        child: Icon(Icons.close_rounded,
                            size: 18, color: MealColors.ink2),
                      ),
                  ]),
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }
}

/// Chip "＋ Khác" mở ô tự nhập.
class DietaryAddChip extends StatelessWidget {
  const DietaryAddChip({super.key, required this.onTap, this.enabled = true});

  final VoidCallback onTap;
  final bool enabled;

  @override
  Widget build(BuildContext context) => Opacity(
        opacity: enabled ? 1 : .4,
        child: Material(
          color: Colors.white,
          shape: const StadiumBorder(
              side: BorderSide(color: MealColors.brand, width: 1.2)),
          child: InkWell(
            customBorder: const StadiumBorder(),
            onTap: enabled ? onTap : null,
            child: ConstrainedBox(
              constraints: const BoxConstraints(minHeight: 44),
              child: const Padding(
                padding: EdgeInsets.symmetric(horizontal: 14, vertical: 6),
                child: Row(mainAxisSize: MainAxisSize.min, children: [
                  Icon(Icons.add_rounded, size: 18, color: MealColors.brand),
                  SizedBox(width: 4),
                  Text('Khác',
                      style: TextStyle(
                          fontSize: 15,
                          fontWeight: FontWeight.w600,
                          color: MealColors.brand)),
                ]),
              ),
            ),
          ),
        ),
      );
}

/// Tiêu đề nhóm, kèm nhãn phụ và bộ đếm "n/max".
class DietarySectionHeader extends StatelessWidget {
  const DietarySectionHeader({
    super.key,
    required this.title,
    this.tag,
    this.count,
    this.max,
  });

  final String title;
  final String? tag;
  final int? count;
  final int? max;

  @override
  Widget build(BuildContext context) => Row(children: [
        // Tiêu đề lấy hết chỗ còn lại (không chia đôi với khoảng trống), nhãn phụ bám sau.
        Expanded(
          child: Wrap(
            crossAxisAlignment: WrapCrossAlignment.center,
            spacing: 8,
            runSpacing: 4,
            children: [
              Text(title,
                  style: const TextStyle(
                      fontSize: 17,
                      fontWeight: FontWeight.w700,
                      color: MealColors.ink)),
              if (tag case final t?)
                Container(
                  padding:
                      const EdgeInsets.symmetric(horizontal: 8, vertical: 2),
                  decoration: BoxDecoration(
                      color: MealColors.chip,
                      borderRadius: BorderRadius.circular(8)),
                  child: Text(t,
                      style: const TextStyle(
                          fontSize: 12, color: MealColors.ink2)),
                ),
            ],
          ),
        ),
        if (count != null && max != null) ...[
          const SizedBox(width: 8),
          Text('$count/$max',
              style: TextStyle(
                  fontSize: 14,
                  fontWeight: FontWeight.w600,
                  color: count! >= max! ? MealColors.brand : MealColors.ink2)),
        ],
      ]);
}
