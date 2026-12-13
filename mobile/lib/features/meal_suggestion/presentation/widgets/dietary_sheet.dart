import 'package:flutter/material.dart';

import '../../domain/entities/meal_suggestion.dart';
import '../state/dietary_session.dart';
import 'dietary_pickers.dart';
import 'meal_ui.dart';

/// Kết quả sheet khai hạn chế ăn uống và sở thích (QD-40). `null` khi người dùng đóng sheet.
class DietaryAnswer {
  const DietaryAnswer({required this.restrictions, required this.preferences});

  /// `null`: người dùng chọn "Chưa biết" → không gọi API gợi ý.
  final DietaryDeclaration? restrictions;
  final List<String> preferences;
}

Future<DietaryAnswer?> showDietarySheet(BuildContext context,
    {DietarySession? session}) {
  return showModalBottomSheet<DietaryAnswer>(
    context: context,
    isScrollControlled: true,
    showDragHandle: true,
    backgroundColor: Colors.white,
    builder: (_) => MealTypography(
      child: DietarySheet(session: session ?? DietarySession.instance),
    ),
  );
}

/// Giới hạn theo contract (`validateDietaryItems`).
const int kMaxRestrictions = 10;
const int kMaxPreferences = 5;

enum _RestrictionMode { none, list, unknown }

class DietarySheet extends StatefulWidget {
  const DietarySheet({
    super.key,
    required this.session,
    this.onSubmit,
    this.showTitle = true,
    this.showUnknownOption = true,
  });

  final DietarySession session;

  /// Khác `null`: sheet được nhúng (sheet "Dumi cần biết"), gọi callback thay vì đóng route.
  final ValueChanged<DietaryAnswer>? onSubmit;
  final bool showTitle;
  final bool showUnknownOption;

  @override
  State<DietarySheet> createState() => _DietarySheetState();
}

class _DietarySheetState extends State<DietarySheet> {
  _RestrictionMode? _mode;
  final _restrictionInput = TextEditingController();
  final _preferenceInput = TextEditingController();
  late List<String> _restrictions;
  late List<String> _preferences;
  bool _restrictionCustomOpen = false;
  bool _preferenceCustomOpen = false;

  @override
  void initState() {
    super.initState();
    final current = widget.session.restrictions;
    _mode = current == null
        ? null
        : current.none
            ? _RestrictionMode.none
            : _RestrictionMode.list;
    _restrictions = _normalize(current?.items ?? const [], kRestrictionPresets);
    _preferences = _normalize(widget.session.preferences, kPreferencePresets);
  }

  @override
  void dispose() {
    _restrictionInput.dispose();
    _preferenceInput.dispose();
    super.dispose();
  }

  /// Mục trùng nhãn có sẵn (không phân biệt hoa thường) đổi về đúng nhãn đó; bỏ mục trùng nhau.
  static List<String> _normalize(
      Iterable<String> items, List<DietaryPreset> presets) {
    final out = <String>[];
    for (final raw in items) {
      final value = _presetLabel(raw.trim(), presets) ?? raw.trim();
      if (value.isEmpty || _containsIgnoreCase(out, value)) continue;
      out.add(value);
    }
    return out;
  }

  static String? _presetLabel(String value, List<DietaryPreset> presets) {
    final lower = value.toLowerCase();
    for (final p in presets) {
      if (p.label.toLowerCase() == lower) return p.label;
    }
    return null;
  }

  static bool _containsIgnoreCase(List<String> items, String value) {
    final lower = value.toLowerCase();
    return items.any((e) => e.toLowerCase() == lower);
  }

  String? get _restrictionError => _mode == _RestrictionMode.list
      ? (_restrictions.isEmpty
          ? 'Chọn ít nhất 1 món bạn cần kiêng.'
          : validateDietaryItems(_restrictions, max: kMaxRestrictions))
      : null;

  String? get _preferenceError =>
      validateDietaryItems(_preferences, max: kMaxPreferences);

  bool get _valid =>
      _mode != null && _restrictionError == null && _preferenceError == null;

  void _toggle(String label, List<String> target, int max) {
    setState(() {
      if (target.contains(label)) {
        target.remove(label);
      } else if (target.length < max) {
        target.add(label);
      }
    });
  }

  void _addCustom(TextEditingController input, List<String> target,
      List<DietaryPreset> presets, int max) {
    final raw = input.text.trim();
    if (raw.isEmpty) return;
    final value = _presetLabel(raw, presets) ?? raw;
    setState(() {
      if (!_containsIgnoreCase(target, value) && target.length < max) {
        target.add(value);
      }
      input.clear();
    });
  }

  void _submit() {
    final restrictions = switch (_mode) {
      _RestrictionMode.none => const DietaryDeclaration.none(),
      _RestrictionMode.list =>
        DietaryDeclaration.items(_restrictions.map((e) => e.trim()).toList()),
      _ => null,
    };
    final answer = DietaryAnswer(
        restrictions: restrictions,
        preferences: _preferences.map((e) => e.trim()).toList());
    final onSubmit = widget.onSubmit;
    if (onSubmit != null) {
      onSubmit(answer);
    } else {
      Navigator.of(context).pop(answer);
    }
  }

  /// Co giãn chiều cao mượt; tắt hiệu ứng thì trả [child] luôn
  /// (`AnimatedSize` với duration 0 tự làm bẩn layout của chính nó).
  Widget _grow(Widget child) => MediaQuery.disableAnimationsOf(context)
      ? child
      : AnimatedSize(
          duration: const Duration(milliseconds: 240),
          curve: Curves.easeOutCubic,
          alignment: Alignment.topCenter,
          child: child,
        );

  Widget _modeCard(
          _RestrictionMode mode, String emoji, String title, String subtitle) =>
      Padding(
        padding: const EdgeInsets.only(bottom: 10),
        child: DietaryChoiceCard(
          key: ValueKey('dietary-mode-${mode.name}'),
          emoji: emoji,
          title: title,
          subtitle: subtitle,
          selected: _mode == mode,
          onTap: () => setState(() => _mode = mode),
        ),
      );

  /// Lưới chip có sẵn + chip tự nhập + "＋ Khác" + ô nhập.
  Widget _picker({
    required List<DietaryPreset> presets,
    required List<String> selected,
    required int max,
    required bool customOpen,
    required VoidCallback onOpenCustom,
    required TextEditingController input,
    required String inputKey,
    required String addKey,
    required String hint,
  }) {
    final full = selected.length >= max;
    final presetLabels = {for (final p in presets) p.label};
    final custom = selected.where((e) => !presetLabels.contains(e)).toList();
    void add() => _addCustom(input, selected, presets, max);
    return Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
      Wrap(spacing: 8, runSpacing: 8, children: [
        for (final p in presets)
          DietaryPickChip(
            key: ValueKey('chip-${p.label}'),
            label: p.label,
            emoji: p.emoji,
            selected: selected.contains(p.label),
            enabled: !full,
            onTap: () => _toggle(p.label, selected, max),
          ),
        for (final c in custom)
          DietaryPickChip(
            key: ValueKey('chip-${c.toLowerCase()}'),
            label: c,
            selected: true,
            onRemove: () => setState(() => selected.remove(c)),
          ),
        if (!customOpen) DietaryAddChip(onTap: onOpenCustom, enabled: !full),
      ]),
      _grow(
        !customOpen
            ? const SizedBox(width: double.infinity)
            : Padding(
                padding: const EdgeInsets.only(top: 12),
                child: TextField(
                  key: ValueKey(inputKey),
                  controller: input,
                  autofocus: true,
                  enabled: !full,
                  maxLength: 40,
                  textInputAction: TextInputAction.done,
                  style: const TextStyle(fontSize: 15, color: MealColors.ink),
                  decoration: InputDecoration(
                    hintText: full ? 'Đã đủ $max mục' : hint,
                    counterText: '',
                    filled: true,
                    fillColor: MealColors.chip,
                    isDense: true,
                    contentPadding: const EdgeInsets.fromLTRB(16, 14, 4, 14),
                    border: OutlineInputBorder(
                        borderRadius: BorderRadius.circular(16),
                        borderSide: BorderSide.none),
                    focusedBorder: OutlineInputBorder(
                        borderRadius: BorderRadius.circular(16),
                        borderSide: const BorderSide(
                            color: MealColors.brand, width: 1.4)),
                    suffixIcon: IconButton(
                      key: ValueKey(addKey),
                      tooltip: 'Thêm',
                      onPressed: full ? null : add,
                      icon: const Icon(Icons.check_circle_rounded,
                          color: MealColors.brand, size: 28),
                    ),
                  ),
                  onSubmitted: (_) => add(),
                ),
              ),
      ),
    ]);
  }

  @override
  Widget build(BuildContext context) {
    final embedded = widget.onSubmit != null;
    final bottomInset =
        embedded ? 0.0 : MediaQuery.viewInsetsOf(context).bottom;
    final hint = _mode == null
        ? 'Chọn một lựa chọn ở trên để tiếp tục.'
        : _restrictionError ?? _preferenceError;

    return Padding(
      padding: EdgeInsets.fromLTRB(embedded ? 0 : 22, 0, embedded ? 0 : 22,
          (embedded ? 0 : 16) + bottomInset),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Flexible(
            child: SingleChildScrollView(
              padding: const EdgeInsets.only(bottom: 8),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  if (widget.showTitle) ...[
                    const Text('Trước khi gợi ý',
                        style: TextStyle(
                            fontSize: 22,
                            fontWeight: FontWeight.w700,
                            color: MealColors.ink)),
                    const SizedBox(height: 12),
                  ],
                  const DietarySectionHeader(
                      title: 'Bạn có cần kiêng gì không?'),
                  const SizedBox(height: 4),
                  const Text('Ví dụ ăn chay, kiêng đường, ít muối.',
                      style: TextStyle(fontSize: 14, color: MealColors.ink2)),
                  const SizedBox(height: 12),
                  _modeCard(_RestrictionMode.none, '🍽️', 'Không có',
                      'Tôi ăn được hầu hết các món'),
                  _modeCard(_RestrictionMode.list, '🥗', 'Có, tôi cần kiêng',
                      'Chọn những món bạn tránh'),
                  if (widget.showUnknownOption)
                    _modeCard(_RestrictionMode.unknown, '🤔', 'Chưa biết',
                        'Mình sẽ khai sau'),
                  _grow(
                    switch (_mode) {
                      _RestrictionMode.list => Padding(
                          padding: const EdgeInsets.only(top: 6),
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.stretch,
                            children: [
                              DietarySectionHeader(
                                title: 'Bạn kiêng gì?',
                                count: _restrictions.length,
                                max: kMaxRestrictions,
                              ),
                              const SizedBox(height: 10),
                              _picker(
                                presets: kRestrictionPresets,
                                selected: _restrictions,
                                max: kMaxRestrictions,
                                customOpen: _restrictionCustomOpen,
                                onOpenCustom: () => setState(
                                    () => _restrictionCustomOpen = true),
                                input: _restrictionInput,
                                inputKey: 'restriction-input',
                                addKey: 'restriction-add',
                                hint: 'Nhập món cần kiêng, ví dụ: Kiêng nấm',
                              ),
                            ],
                          ),
                        ),
                      _RestrictionMode.unknown => Container(
                          margin: const EdgeInsets.only(top: 2),
                          padding: const EdgeInsets.all(12),
                          decoration: BoxDecoration(
                            color: const Color(0xFFFFF6E5),
                            borderRadius: BorderRadius.circular(14),
                          ),
                          child: const Row(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Icon(Icons.info_outline_rounded,
                                  size: 20, color: MealColors.caution),
                              SizedBox(width: 8),
                              Expanded(
                                child: Text(
                                  'Dumi cần biết hạn chế ăn uống để gợi ý an tâm hơn. '
                                  'Bạn khai khi đã rõ nhé.',
                                  style: TextStyle(
                                      fontSize: 14,
                                      height: 1.4,
                                      color: MealColors.ink),
                                ),
                              ),
                            ],
                          ),
                        ),
                      _ => const SizedBox(width: double.infinity),
                    },
                  ),
                  const SizedBox(height: 22),
                  DietarySectionHeader(
                    title: 'Khẩu vị bạn thích',
                    tag: 'Không bắt buộc',
                    count: _preferences.length,
                    max: kMaxPreferences,
                  ),
                  const SizedBox(height: 10),
                  _picker(
                    presets: kPreferencePresets,
                    selected: _preferences,
                    max: kMaxPreferences,
                    customOpen: _preferenceCustomOpen,
                    onOpenCustom: () =>
                        setState(() => _preferenceCustomOpen = true),
                    input: _preferenceInput,
                    inputKey: 'preference-input',
                    addKey: 'preference-add',
                    hint: 'Nhập khẩu vị, ví dụ: Món hấp',
                  ),
                ],
              ),
            ),
          ),
          // Thanh nút dính đáy, ngoài vùng cuộn: luôn thấy khi mở bàn phím (AC7).
          Container(
            padding: const EdgeInsets.only(top: 10),
            decoration: const BoxDecoration(
              border: Border(top: BorderSide(color: MealColors.line)),
            ),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                if (hint case final h?)
                  Padding(
                    padding: const EdgeInsets.only(bottom: 8),
                    child: Text(h,
                        key: const ValueKey('dietary-hint'),
                        textAlign: TextAlign.center,
                        style: TextStyle(
                            fontSize: 13.5,
                            color: _mode == null
                                ? MealColors.ink2
                                : MealColors.danger)),
                  ),
                SizedBox(
                  height: 54,
                  child: FilledButton(
                    key: const ValueKey('dietary-submit'),
                    style: FilledButton.styleFrom(
                      backgroundColor: MealColors.brand,
                      disabledBackgroundColor: MealColors.line,
                      disabledForegroundColor: MealColors.ink2,
                      shape: RoundedRectangleBorder(
                          borderRadius: BorderRadius.circular(16)),
                    ),
                    onPressed: _valid ? _submit : null,
                    child: const Text('Xem gợi ý',
                        style: TextStyle(
                            fontSize: 16, fontWeight: FontWeight.w700)),
                  ),
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }
}
