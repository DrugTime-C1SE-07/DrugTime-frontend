import 'dart:async';

import 'package:flutter/material.dart';

import '../../../../app/theme/app_theme.dart';
import '../../../../core/motion/shared_axis.dart';
import '../../../../core/widgets/vector_icons.dart';
import '../../../family_link/presentation/garden/care_garden.dart';
import '../../../family_link/presentation/garden/garden_mood.dart';
import '../../../home/presentation/scene/living_banner.dart';
import '../../domain/entities/dose_reminder.dart';
import '../../../medication/presentation/state/medication_controller.dart';
import '../state/dose_reminder_controller.dart';
import '../widgets/dose_reminder_card.dart';
import '../widgets/reminder_mascot.dart';
import '../widgets/reminder_scene.dart';

/// Full-screen reminder for confirming, snoozing, or skipping a dose group.
class DoseReminderScreen extends StatefulWidget {
  const DoseReminderScreen({
    super.key,
    required this.arguments,
  });

  final DoseReminderRouteArguments arguments;

  /// Trần thời gian tự đóng sau khi đã uống đủ (AC5).
  static const maxAutoCloseDelay = Duration(seconds: 5);

  @override
  State<DoseReminderScreen> createState() => _DoseReminderScreenState();
}

class _DoseReminderScreenState extends State<DoseReminderScreen> {
  late final DoseReminderController _controller = DoseReminderController(
    group: widget.arguments.group,
    outbox: widget.arguments.outbox,
    scheduler: widget.arguments.scheduler,
    clock: widget.arguments.clock,
  )..addListener(_onChanged);

  bool _expanded = false;
  late final Set<int> _selectedScheduleIds = <int>{};

  /// Màu chữ theo trời, gán mỗi lần [ReminderScene] dựng lại.
  ReminderInk _style = ReminderInk.brand;
  Key? _groundKey;

  /// Đóng màn sau khi pet ăn mừng xong.
  Timer? _closeTimer;

  DateTime _now() => (widget.arguments.clock ?? DateTime.now)().toUtc();

  /// Nhắc theo lịch có cảnh trời theo giờ; lời nhắc từ người thân giữ cảnh vườn.
  bool get _scenic => _sender == null;

  Color get _ink => _style.strong;
  Color get _inkSoft => _style.soft;

  DoseReminderGroup get _group => widget.arguments.group;

  /// Người thân gửi lời nhắc (P1); null = nhắc theo lịch.
  String? get _sender => widget.arguments.sender;

  String get _nowLabel {
    final now = (widget.arguments.clock ?? DateTime.now)()
        .toUtc()
        .add(const Duration(hours: 7));
    return '${now.hour.toString().padLeft(2, '0')}:'
        '${now.minute.toString().padLeft(2, '0')}';
  }

  @override
  void initState() {
    super.initState();
    _selectedScheduleIds
        .addAll(_group.items.map((i) => i.medicationScheduleId));
    unawaited(widget.arguments.alarm?.start(
      isManualCaregiverReminder: widget.arguments.sender != null,
    ));
  }

  @override
  void dispose() {
    _closeTimer?.cancel();
    unawaited(widget.arguments.alarm?.stop());
    _controller
      ..removeListener(_onChanged)
      ..dispose();
    super.dispose();
  }

  void _onChanged() {
    if (!mounted) return;
    setState(() {});
    if (_controller.allConfirmed && _closeTimer == null) {
      final still = !LivingBanner.autoplay ||
          (MediaQuery.maybeDisableAnimationsOf(context) ?? false);
      final delay = still
          ? ReminderMascot.celebrateStillHold
          : ReminderMascot.celebrateDuration;
      assert(delay <= DoseReminderScreen.maxAutoCloseDelay);
      _closeTimer = Timer(delay, _autoClose);
    }
  }

  /// Đã uống đủ: đợi pet ăn mừng xong rồi tự đóng màn.
  void _autoClose() {
    if (!mounted || ModalRoute.of(context)?.isCurrent == false) return;
    Navigator.of(context).pop(DoseReminderResult.confirmed);
  }

  DateTime get _vietnamTime =>
      _group.scheduledAt.toUtc().add(const Duration(hours: 7));

  String get _timeLabel => '${_vietnamTime.hour.toString().padLeft(2, '0')}:'
      '${_vietnamTime.minute.toString().padLeft(2, '0')}';

  String get _dateLabel {
    const weekdays = [
      'Thứ Hai',
      'Thứ Ba',
      'Thứ Tư',
      'Thứ Năm',
      'Thứ Sáu',
      'Thứ Bảy',
      'Chủ Nhật',
    ];
    return '${weekdays[_vietnamTime.weekday - 1]}, '
        '${_vietnamTime.day.toString().padLeft(2, '0')}/'
        '${_vietnamTime.month.toString().padLeft(2, '0')}';
  }

  Future<void> _confirmItem(DoseReminderItem item) async {
    unawaited(widget.arguments.alarm?.stop());
    await _controller.confirmItem(item);
    // Tồn kho đổi sau khi liều được ghi: lần vào Thuốc của tôi tải lại.
    if (mounted) MedicationScope.maybeOf(context)?.markStale();
  }

  Future<void> _snooze() async {
    unawaited(widget.arguments.alarm?.stop());
    final succeeded = await _controller.snooze();
    if (mounted && succeeded) {
      Navigator.of(context).pop(DoseReminderResult.snoozed);
    }
  }

  void _skip() {
    unawaited(widget.arguments.alarm?.stop());
    final result = _controller.skip();
    if (result != null) Navigator.of(context).pop(result);
  }

  void _closeConfirmed() {
    unawaited(widget.arguments.alarm?.stop());
    _closeTimer?.cancel();
    Navigator.of(context).pop(DoseReminderResult.confirmed);
  }

  @override
  Widget build(BuildContext context) {
    final itemCount = _group.items.length;

    return Scaffold(
      backgroundColor: AppColors.brandStrong,
      body: _scenic
          ? ReminderScene(
              clock: widget.arguments.clock,
              builder: (context, ink, groundKey) {
                _style = ink;
                _groundKey = groundKey;
                return _buildBody(itemCount);
              },
            )
          : _buildBody(itemCount),
    );
  }

  Widget _buildBody(int itemCount) {
    return SafeArea(
      child: Padding(
        padding: const EdgeInsets.fromLTRB(
          AppSpacing.page,
          AppSpacing.md,
          AppSpacing.page,
          AppSpacing.md,
        ),
        child: Column(
          children: [
            Expanded(
              child: SingleChildScrollView(
                child: Column(
                  children: [
                    _buildHeader(itemCount),
                    if (!_expanded || !_group.hasMultipleItems) ...[
                      if (_sender != null) ...[
                        const SizedBox(height: AppSpacing.xl),
                        _buildCaregiverScene(),
                        const SizedBox(height: AppSpacing.xl),
                        const SizedBox(height: AppSpacing.sm),
                      ] else ...[
                        const SizedBox(height: AppSpacing.md),
                        _buildMascotStage(),
                        const SizedBox(height: AppSpacing.lg),
                      ],
                    ] else ...[
                      const SizedBox(height: AppSpacing.md),
                    ],
                    if (_group.hasMultipleItems)
                      // Bung/gộp nhóm nhiều thuốc: chiều cao đổi mượt thay vì nhảy.
                      AnimatedSize(
                        duration: MediaQuery.disableAnimationsOf(context)
                            ? Duration.zero
                            : const Duration(milliseconds: 200),
                        curve: sharedAxisTabCurve,
                        alignment: Alignment.topCenter,
                        child: _expanded
                            ? Column(children: [
                                ..._group.items.map(
                                  (item) => Padding(
                                    padding: const EdgeInsets.only(
                                        bottom: AppSpacing.sm),
                                    child: DoseReminderCard(
                                      item: item,
                                      status: _controller.statusOf(item),
                                      isSelectable: true,
                                      isSelected: _selectedScheduleIds
                                          .contains(item.medicationScheduleId),
                                      onConfirm: _controller.isBusy
                                          ? null
                                          : () => _confirmItem(item),
                                      onToggleSelect: (selected) {
                                        setState(() {
                                          if (selected) {
                                            _selectedScheduleIds
                                                .add(item.medicationScheduleId);
                                          } else {
                                            _selectedScheduleIds.remove(
                                                item.medicationScheduleId);
                                          }
                                        });
                                      },
                                    ),
                                  ),
                                ),
                              ])
                            : _buildStackedCards(_group.items.first, itemCount),
                      )
                    else ...[
                      ..._group.items.map(
                        (item) => Padding(
                          padding: const EdgeInsets.only(bottom: AppSpacing.sm),
                          child: DoseReminderCard(
                            item: item,
                            status: _controller.statusOf(item),
                            onConfirm: _controller.isBusy
                                ? null
                                : () => _confirmItem(item),
                          ),
                        ),
                      ),
                    ],
                  ],
                ),
              ),
            ),
            _buildActionPanel(itemCount),
          ],
        ),
      ),
    );
  }

  /// Thông báo lỗi và các nút; trên cảnh trời có nền đậm riêng để luôn đọc rõ.
  Widget _buildActionPanel(int itemCount) {
    final content = Column(
      mainAxisSize: MainAxisSize.min,
      children: [
        if (_controller.message case final message?)
          Semantics(
            liveRegion: true,
            child: Padding(
              padding: const EdgeInsets.only(bottom: AppSpacing.sm),
              child: Text(
                message,
                style: AppTextStyles.captionStrong.copyWith(
                  color: const Color(0xFFFFD7D7),
                ),
                textAlign: TextAlign.center,
              ),
            ),
          ),
        _buildActions(itemCount),
      ],
    );
    if (!_scenic) return content;
    return Container(
      padding: const EdgeInsets.fromLTRB(
          AppSpacing.md, AppSpacing.md, AppSpacing.md, AppSpacing.xs),
      decoration: BoxDecoration(
        color: AppColors.brandStrong.withValues(alpha: .9),
        borderRadius: BorderRadius.circular(AppRadius.card),
      ),
      child: content,
    );
  }

  Widget _buildHeader(int itemCount) {
    if (_group.hasMultipleItems && _expanded) {
      return Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            '$_timeLabel · $_dateLabel',
            style: AppTextStyles.caption.copyWith(color: _inkSoft),
          ),
          const SizedBox(height: AppSpacing.xs),
          Row(
            mainAxisAlignment: MainAxisAlignment.spaceBetween,
            children: [
              Expanded(
                child: Text(
                  '$itemCount thuốc cần uống',
                  style: AppTextStyles.title.copyWith(
                    color: _ink,
                    fontWeight: FontWeight.bold,
                  ),
                ),
              ),
              Semantics(
                button: true,
                container: true,
                excludeSemantics: true,
                label: 'Thu gọn danh sách thuốc',
                child: InkWell(
                  onTap: () => setState(() => _expanded = false),
                  borderRadius: BorderRadius.circular(999),
                  child: Container(
                    padding: const EdgeInsets.symmetric(
                      horizontal: AppSpacing.md,
                      vertical: 6,
                    ),
                    decoration: BoxDecoration(
                      color: const Color(0xFF1D746E),
                      borderRadius: BorderRadius.circular(999),
                    ),
                    child: const Row(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        Text(
                          'Thu gọn',
                          style: TextStyle(
                            color: Colors.white,
                            fontSize: 13,
                            fontWeight: FontWeight.w500,
                          ),
                        ),
                        SizedBox(width: 4),
                        Icon(
                          Icons.keyboard_arrow_up,
                          size: 16,
                          color: Colors.white,
                        ),
                      ],
                    ),
                  ),
                ),
              ),
            ],
          ),
          const SizedBox(height: 6),
          Text(
            'Bỏ chọn thuốc bạn chưa uống trước khi xác nhận.',
            style: AppTextStyles.caption.copyWith(
              color: _inkSoft,
            ),
          ),
        ],
      );
    }

    return Column(
      children: [
        Container(
          padding: const EdgeInsets.symmetric(
            horizontal: AppSpacing.md,
            vertical: AppSpacing.sm,
          ),
          decoration: BoxDecoration(
            color: const Color(0xFF1D746E),
            borderRadius: BorderRadius.circular(999),
          ),
          child: Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              const Icon(Icons.notifications_none,
                  size: 18, color: Colors.white),
              const SizedBox(width: AppSpacing.sm),
              Flexible(
                child: Text(
                  _sender == null
                      ? 'DrugTime · Đến giờ uống thuốc'
                      : 'DrugTime · $_sender nhắc bạn',
                  key: const Key('dose-reminder-source'),
                  style: const TextStyle(color: Colors.white),
                ),
              ),
            ],
          ),
        ),
        const SizedBox(height: AppSpacing.lg),
        FittedBox(
          child: Text(
            _sender == null ? _timeLabel : _nowLabel,
            style: TextStyle(
              color: _ink,
              fontSize: 64,
              height: 1,
              fontWeight: FontWeight.w600,
              fontFeatures: const [FontFeature.tabularFigures()],
            ),
          ),
        ),
        const SizedBox(height: AppSpacing.sm),
        Text(
          _sender == null
              ? _dateLabel
              : _controller.allConfirmed
                  ? 'Đã ghi nhận liều $_timeLabel'
                  : 'Bạn chưa uống liều $_timeLabel',
          style: AppTextStyles.body.copyWith(color: _inkSoft),
        ),
        if (_sender != null) ...[
          const SizedBox(height: AppSpacing.xs),
          Text(
            'Lời nhắc không phải hướng dẫn uống bù. Hãy kiểm tra lịch của bạn.',
            style:
                AppTextStyles.caption.copyWith(color: const Color(0xFFB2DFDB)),
            textAlign: TextAlign.center,
          ),
        ],
      ],
    );
  }

  /// Cảnh hai linh vật cho lời nhắc từ người thân: rung chuông gọi bạn; uống xong thì
  /// cùng ăn mừng. Chỉ trang trí.
  Widget _buildCaregiverScene() => ClipRRect(
        borderRadius: BorderRadius.circular(AppRadius.card),
        child: CareGarden(
          key: const Key('dose-reminder-garden'),
          height: 170,
          mood: _controller.allConfirmed
              ? GardenMood.recovered
              : GardenMood.nudged,
          showWateringCan: false,
        ),
      );

  Widget _buildStackedCards(DoseReminderItem firstItem, int totalCount) {
    return Semantics(
      container: true,
      label: '$totalCount thuốc cần uống. Nhấn để xem tất cả.',
      child: Column(
        children: [
          GestureDetector(
            onTap: () => setState(() => _expanded = true),
            child: Stack(
              alignment: Alignment.bottomCenter,
              children: [
                // Thẻ lớp 3 (dưới cùng)
                Container(
                  margin: const EdgeInsets.fromLTRB(28, 16, 28, 0),
                  height: 64,
                  decoration: BoxDecoration(
                    color: Colors.white.withValues(alpha: 0.25),
                    borderRadius: BorderRadius.circular(AppRadius.card),
                  ),
                ),
                // Thẻ lớp 2 (ở giữa)
                Container(
                  margin: const EdgeInsets.fromLTRB(14, 8, 14, 8),
                  height: 64,
                  decoration: BoxDecoration(
                    color: Colors.white.withValues(alpha: 0.5),
                    borderRadius: BorderRadius.circular(AppRadius.card),
                  ),
                ),
                // Thẻ chính trên cùng
                Padding(
                  padding: const EdgeInsets.only(bottom: 16),
                  child: DoseReminderCard(
                    item: firstItem,
                    status: _controller.statusOf(firstItem),
                    extraCountBadge: totalCount - 1,
                    onTap: () => setState(() => _expanded = true),
                  ),
                ),
              ],
            ),
          ),
          Semantics(
            button: true,
            container: true,
            excludeSemantics: true,
            label: 'Xem tất cả $totalCount thuốc',
            child: InkWell(
              onTap: () => setState(() => _expanded = true),
              borderRadius: BorderRadius.circular(AppRadius.field),
              child: Padding(
                padding: const EdgeInsets.symmetric(
                  horizontal: AppSpacing.sm,
                  vertical: AppSpacing.xs,
                ),
                child: Row(
                  mainAxisSize: MainAxisSize.min,
                  mainAxisAlignment: MainAxisAlignment.center,
                  children: [
                    Flexible(
                      child: Text(
                        '$totalCount thuốc cần uống · Nhấn để xem tất cả',
                        style: AppTextStyles.caption.copyWith(
                          color: AppColors.onBrand,
                        ),
                      ),
                    ),
                    const SizedBox(width: 4),
                    const Icon(
                      Icons.keyboard_arrow_down,
                      size: 18,
                      color: AppColors.onBrand,
                    ),
                  ],
                ),
              ),
            ),
          ),
        ],
      ),
    );
  }

  /// Pet chibi của Trang chủ nhắc uống thuốc, kèm một câu nói theo trạng thái liều.
  Widget _buildMascotStage() {
    final confirmed = _controller.allConfirmed;
    final hasError = _controller.message != null && !confirmed;
    final count = _group.items.length;
    final line = confirmed
        ? 'Giỏi quá! Hẹn bạn ở liều tiếp theo nhé.'
        : hasError
            ? 'Ôi, có trục trặc rồi. Thử lại giúp mình nhé.'
            : count == 1
                ? 'Đến giờ rồi, uống thuốc thôi nào!'
                : 'Đến giờ rồi, có $count thuốc đang chờ bạn!';
    return Column(
      children: [
        KeyedSubtree(
          key: _groundKey,
          child: ReminderMascot(
            key: const Key('dose-reminder-mascot'),
            scheduledAt: _group.scheduledAt,
            now: _now(),
            confirmed: confirmed,
            hasError: hasError,
          ),
        ),
        const SizedBox(height: AppSpacing.sm),
        Text(
          line,
          key: const Key('dose-reminder-mascot-line'),
          style: AppTextStyles.bodyStrong.copyWith(
            color: Colors.white,
            shadows: const [Shadow(color: Color(0x99000000), blurRadius: 6)],
          ),
          textAlign: TextAlign.center,
        ),
      ],
    );
  }

  Widget _buildActions(int itemCount) {
    final busy = _controller.isBusy;
    final allConfirmed = _controller.allConfirmed;

    final unconfirmedItems = _group.items
        .where(
            (i) => _controller.statusOf(i) != DoseReminderItemStatus.confirmed)
        .toList();
    final selectedUnconfirmed = unconfirmedItems
        .where((i) => _selectedScheduleIds.contains(i.medicationScheduleId))
        .toList();

    String confirmLabel;
    if (itemCount == 1) {
      confirmLabel = 'Đã uống';
    } else if (!_expanded) {
      confirmLabel = 'Đã uống cả $itemCount thuốc';
    } else {
      if (selectedUnconfirmed.length == itemCount) {
        confirmLabel = 'Đã uống cả $itemCount thuốc';
      } else if (selectedUnconfirmed.isNotEmpty) {
        confirmLabel = 'Đã uống ${selectedUnconfirmed.length} thuốc';
      } else {
        confirmLabel = 'Chọn thuốc để xác nhận';
      }
    }

    final bool canConfirm = !busy &&
        !allConfirmed &&
        (itemCount == 1 || selectedUnconfirmed.isNotEmpty);

    Future<void> handleConfirm() async {
      unawaited(widget.arguments.alarm?.stop());
      if (itemCount == 1) {
        await _confirmItem(_group.items.first);
      } else if (selectedUnconfirmed.length == unconfirmedItems.length) {
        await _controller.confirmAll();
        if (mounted) MedicationScope.maybeOf(context)?.markStale();
      } else {
        // Chỉ gửi các thuốc đang được tích chọn (mỗi thuốc enqueue riêng)
        for (final item in selectedUnconfirmed) {
          await _confirmItem(item);
        }
      }
    }

    return Column(
      children: [
        SizedBox(
          width: double.infinity,
          height: AppSizes.primaryButton,
          child: FilledButton.icon(
            style: FilledButton.styleFrom(
              backgroundColor: AppColors.surface,
              foregroundColor: AppColors.brand,
            ),
            onPressed: canConfirm ? handleConfirm : null,
            icon: const Icon(Icons.check),
            label: Text(confirmLabel),
          ),
        ),
        const SizedBox(height: AppSpacing.sm),
        // Lời nhắc từ người thân không có "nhắc lại sau": hoãn chỉ dành cho lịch nhắc của app.
        if (_sender == null)
          SizedBox(
            width: double.infinity,
            height: AppSizes.tapTarget,
            child: OutlinedButton.icon(
              style: OutlinedButton.styleFrom(
                foregroundColor: AppColors.onBrand,
                side: const BorderSide(color: Color(0xFF7AB0AC)),
              ),
              onPressed: busy || allConfirmed ? null : _snooze,
              icon: const ClockIcon(color: AppColors.onBrand, size: 20),
              label: const Text('Nhắc lại sau 10 phút'),
            ),
          ),
        SizedBox(
          width: double.infinity,
          height: AppSizes.tapTarget,
          child: TextButton(
            style: TextButton.styleFrom(
              foregroundColor: const Color(0xFFD9E7E6),
            ),
            onPressed: busy
                ? null
                : allConfirmed
                    ? _closeConfirmed
                    : _skip,
            child: Text(
              allConfirmed ? 'Đóng' : 'Bỏ qua liều này',
            ),
          ),
        ),
      ],
    );
  }
}
