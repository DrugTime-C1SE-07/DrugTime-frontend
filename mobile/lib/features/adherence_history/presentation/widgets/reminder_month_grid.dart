import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../../../../app/theme/app_theme.dart';
import '../state/adherence_history_controller.dart';
import '../utils/adherence_history_format.dart';
import '../utils/reminder_palette.dart';
import 'history_motion.dart';

/// Compact month grid of the Reminder tab: one dot per day for its status, the selected day
/// filled teal with its "taken/total" ratio. A horizontal swipe on the grid changes month.
class ReminderMonthGrid extends StatefulWidget {
  const ReminderMonthGrid({super.key, required this.controller});

  final AdherenceHistoryController controller;

  static const weekdays = ['Hai', 'Ba', 'Tư', 'Năm', 'Sáu', 'Bảy', 'CN'];

  /// Monday-first days covering [month], padded with the neighbouring months' days.
  static List<DateTime> days(DateTime month) {
    final first = HistoryFormat.month(month);
    final start = first.subtract(Duration(days: first.weekday - 1));
    final last = DateTime.utc(first.year, first.month + 1, 0);
    final count = last.difference(start).inDays + 1;
    final rows = (count + 6) ~/ 7;
    return List.generate(rows * 7, (i) => start.add(Duration(days: i)));
  }

  @override
  State<ReminderMonthGrid> createState() => _ReminderMonthGridState();
}

class _ReminderMonthGridState extends State<ReminderMonthGrid> {
  static const _minCell = 48.0;
  double _drag = 0;

  void _swipeEnd(DragEndDetails details) {
    final velocity = details.primaryVelocity ?? 0;
    final distance = _drag;
    _drag = 0;
    final slow = velocity.abs() <= HistoryMotion.swipeVelocity;
    final int delta;
    if (velocity < -HistoryMotion.swipeVelocity ||
        (slow && distance < -HistoryMotion.swipeDistance)) {
      delta = 1;
    } else if (velocity > HistoryMotion.swipeVelocity ||
        (slow && distance > HistoryMotion.swipeDistance)) {
      delta = -1;
    } else {
      return;
    }
    final c = widget.controller;
    if (delta > 0 ? !c.canGoNext : !c.canGoPrevious) return;
    unawaited(HapticFeedback.selectionClick());
    unawaited(c.changeMonth(delta));
  }

  @override
  Widget build(BuildContext context) {
    final c = widget.controller;
    final days = ReminderMonthGrid.days(c.selectedMonth);
    return GestureDetector(
      key: const Key('history-month-grid'),
      behavior: HitTestBehavior.translucent,
      onHorizontalDragStart: (_) => _drag = 0,
      onHorizontalDragUpdate: (d) => _drag += d.primaryDelta ?? 0,
      onHorizontalDragEnd: _swipeEnd,
      child: Semantics(
        label:
            'Lịch tháng ${c.selectedMonth.month} năm ${c.selectedMonth.year}',
        child: LayoutBuilder(builder: (context, box) {
          // Ô ngày rộng tối thiểu 48dp (vùng chạm); màn hẹp thì lưới cuộn ngang.
          final width =
              box.maxWidth >= 7 * _minCell ? box.maxWidth : 7 * _minCell;
          final grid = SizedBox(
            width: width,
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                Row(
                  children: [
                    for (final (i, label) in ReminderMonthGrid.weekdays.indexed)
                      Expanded(
                        child: Text(
                          label,
                          textAlign: TextAlign.center,
                          style: AppTextStyles.captionStrong.copyWith(
                            fontSize: 11.5,
                            color: i == 6
                                ? ReminderPalette.morningInk
                                : AppColors.inkMuted,
                          ),
                        ),
                      ),
                  ],
                ),
                const SizedBox(height: 5),
                for (var row = 0; row < days.length ~/ 7; row++)
                  IntrinsicHeight(
                    child: Row(
                      crossAxisAlignment: CrossAxisAlignment.stretch,
                      children: [
                        for (var col = 0; col < 7; col++)
                          Expanded(
                            child: _DayCell(
                              day: days[row * 7 + col],
                              controller: c,
                            ),
                          ),
                      ],
                    ),
                  ),
              ],
            ),
          );
          return width > box.maxWidth
              ? SingleChildScrollView(
                  scrollDirection: Axis.horizontal, child: grid)
              : grid;
        }),
      ),
    );
  }
}

class _DayCell extends StatelessWidget {
  const _DayCell({required this.day, required this.controller});

  final DateTime day;
  final AdherenceHistoryController controller;

  @override
  Widget build(BuildContext context) {
    final c = controller;
    final selected = day == c.selectedDay;
    final outside = HistoryFormat.month(day) != c.selectedMonth;
    final future = day.isAfter(c.today);
    final summary = c.dayGroup(day)?.summary;
    final marker = HistoryFormat.marker(summary);
    final sunday = day.weekday == DateTime.sunday;
    final numberColor = selected
        ? Colors.white
        : sunday
            ? ReminderPalette.morningInk
            : AppColors.ink;
    final Widget below;
    if (selected) {
      final done = (summary?.taken ?? 0) + (summary?.late ?? 0);
      below = Text(
        '$done/${summary?.total ?? 0}',
        maxLines: 1,
        style: AppTextStyles.captionStrong.copyWith(
          fontSize: 9.5,
          height: 1,
          color: Colors.white.withValues(alpha: .92),
        ),
      );
    } else {
      below = _StatusDot(marker: marker);
    }
    final animate = HistoryMotion.enabled(context);
    final cell = AnimatedContainer(
      duration: animate ? HistoryMotion.selection : Duration.zero,
      margin: const EdgeInsets.symmetric(horizontal: 2, vertical: 3),
      padding: const EdgeInsets.symmetric(vertical: 4),
      decoration: BoxDecoration(
        color: selected ? ReminderPalette.teal : Colors.transparent,
        borderRadius: BorderRadius.circular(9),
        border: day == c.today && !selected
            ? Border.all(color: ReminderPalette.surfaceTint, width: 1.5)
            : null,
        boxShadow: selected
            ? [
                BoxShadow(
                  color: ReminderPalette.teal.withValues(alpha: .25),
                  blurRadius: 8,
                  offset: const Offset(0, 3),
                ),
              ]
            : null,
      ),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        mainAxisAlignment: MainAxisAlignment.center,
        children: [
          Text(
            '${day.day}',
            maxLines: 1,
            style: AppTextStyles.bodyStrong.copyWith(
              fontSize: 13.5,
              height: 1,
              color: numberColor,
            ),
          ),
          const SizedBox(height: 3),
          below,
        ],
      ),
    );
    return Semantics(
      button: !future,
      selected: selected,
      label: '${HistoryFormat.weekday(day)}, ${HistoryFormat.day(day)}',
      child: ExcludeSemantics(
        child: Opacity(
          opacity: outside ? .3 : (future ? .55 : 1),
          child: InkWell(
            // Same keys as the former week strip; days of other months stay unkeyed.
            key: outside ? null : ValueKey('history-week-${day.day}'),
            borderRadius: BorderRadius.circular(9),
            onTap: future
                ? null
                : () {
                    unawaited(HapticFeedback.selectionClick());
                    unawaited(c.selectDay(day));
                  },
            child: ConstrainedBox(
              constraints: const BoxConstraints(minHeight: 48),
              child: cell,
            ),
          ),
        ),
      ),
    );
  }
}

class _StatusDot extends StatelessWidget {
  const _StatusDot({required this.marker});

  final HistoryDayMarker? marker;

  @override
  Widget build(BuildContext context) => Container(
        width: 5,
        height: 5,
        decoration: BoxDecoration(
          shape: BoxShape.circle,
          color: switch (marker) {
            HistoryDayMarker.complete => ReminderPalette.success,
            HistoryDayMarker.missed => ReminderPalette.missed,
            HistoryDayMarker.pending => Colors.transparent,
            null => ReminderLegend.noneColor,
          },
          border: marker == HistoryDayMarker.pending
              ? Border.all(color: ReminderPalette.teal, width: 1.5)
              : null,
        ),
      );
}

/// One-row legend for the day dots, shown at the top of the "Hộp thuốc" card.
class ReminderLegend extends StatelessWidget {
  const ReminderLegend({super.key});

  static const noneColor = Color(0xFFD1CDC4);

  @override
  Widget build(BuildContext context) {
    Widget item(HistoryDayMarker? marker, String label) => Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            _StatusDot(marker: marker),
            const SizedBox(width: 4),
            Flexible(
              child: Text(
                label,
                style: AppTextStyles.caption.copyWith(
                  fontSize: 10,
                  color: AppColors.inkMuted,
                ),
              ),
            ),
          ],
        );
    return Wrap(
      key: const Key('history-legend'),
      alignment: WrapAlignment.spaceBetween,
      spacing: 8,
      runSpacing: 4,
      children: [
        item(HistoryDayMarker.complete, 'Đã uống đủ'),
        item(HistoryDayMarker.missed, 'Bỏ lỡ liều'),
        item(HistoryDayMarker.pending, 'Đang chờ uống'),
        item(null, 'Không lịch'),
      ],
    );
  }
}
