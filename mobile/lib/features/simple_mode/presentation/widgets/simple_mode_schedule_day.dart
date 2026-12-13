import 'package:flutter/material.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';

import '../../../../app/theme/simple_mode_theme.dart';
import '../../../adherence_history/domain/entities/adherence_history.dart';
import '../../../adherence_history/presentation/utils/adherence_history_format.dart';
import '../../../home/presentation/widgets/home_dose_timeline.dart'
    show DoseIcon, medicationOfDose, showScheduledDose;

abstract final class SimpleScheduleListStyle {
  static const canvas = Color(0xFFF7F8F6);
  static const neutral = Color(0xFFF2F1ED);
  static const ink = Color(0xFF211D1D);
  static const greenTint = Color(0xFFE8F7EE);
  static const tealTint = Color(0xFFE7F3F1);
  static const amberTint = Color(0xFFFEF3E2);
  static const green = Color(0xFF0D7C3D);
  static const amber = Color(0xFF983900);
  static const grey = Color(0xFF59616B);

  static const text = TextStyle(color: ink, fontSize: 18, height: 24 / 18);
  static const main = TextStyle(color: ink, fontSize: 20, height: 28 / 20);
  static const shadow = [
    BoxShadow(color: Color(0x0D211D1D), offset: Offset(0, 2), blurRadius: 3),
    BoxShadow(color: Color(0x08211D1D), offset: Offset(0, 8), blurRadius: 16),
  ];
}

class SimpleModeScheduleDay extends StatelessWidget {
  const SimpleModeScheduleDay({
    super.key,
    required this.doses,
    this.summary,
    this.now,
    this.isConfirmed,
  });

  final List<HistoryDose> doses;
  final AdherenceSummary? summary;
  final DateTime? now;
  final bool Function(HistoryDose)? isConfirmed;

  @override
  Widget build(BuildContext context) {
    final visible = doses
        .where((dose) =>
            now == null ||
            showScheduledDose(context, dose, now!,
                confirmed: isConfirmed?.call(dose) ?? false))
        .toList();
    if (visible.isEmpty) {
      return Text(
        now == null
            ? 'Chưa có lịch sử dùng thuốc'
            : 'Hôm nay chưa có lịch uống',
        style: SimpleModeTextStyles.body,
      );
    }
    final sorted = visible
      ..sort((first, second) {
        final time = first.scheduledAt.compareTo(second.scheduledAt);
        return time == 0 ? first.scheduleId.compareTo(second.scheduleId) : time;
      });
    final current = now;
    final upcoming = current == null
        ? const <HistoryDose>[]
        : sorted.where((dose) =>
            dose.status == HistoryDoseStatus.pending &&
            dose.scheduledAt.isAfter(current) &&
            !(isConfirmed?.call(dose) ?? false));
    final next = upcoming.firstOrNull?.scheduledAt;
    final periods = <HistoryDayPeriod, List<HistoryDose>>{};
    for (final dose in sorted) {
      periods
          .putIfAbsent(HistoryFormat.dayPeriod(dose.scheduledAt), () => [])
          .add(dose);
    }

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        if (summary case final totals? when totals.total > 0)
          Padding(
            padding: const EdgeInsets.only(bottom: 4),
            child: Text(
              _doseSummary(
                totals,
                locallyConfirmed: sorted
                    .where((dose) =>
                        dose.status == HistoryDoseStatus.pending &&
                        (isConfirmed?.call(dose) ?? false))
                    .length,
              ),
              style: SimpleModeTextStyles.bodyStrong,
            ),
          ),
        for (final entry in periods.entries) ...[
          Padding(
            padding: const EdgeInsets.only(top: 8, bottom: 8),
            child: _PeriodHeading(entry.key),
          ),
          for (final dose in entry.value)
            Padding(
              key: ValueKey((dose.scheduleId, dose.scheduledAt)),
              padding: const EdgeInsets.only(bottom: 8),
              child: _DoseCard(
                dose: dose,
                status: (isConfirmed?.call(dose) ?? false)
                    ? _DoseLabel.taken
                    : upcoming.contains(dose)
                        ? dose.scheduledAt.isAtSameMomentAs(next!)
                            ? _DoseLabel.next
                            : _DoseLabel.upcoming
                        : _DoseLabel.fromHistory(dose.status),
              ),
            ),
        ],
      ],
    );
  }
}

class _PeriodHeading extends StatelessWidget {
  const _PeriodHeading(this.period);

  final HistoryDayPeriod period;

  @override
  Widget build(BuildContext context) {
    final (label, icon) = switch (period) {
      HistoryDayPeriod.morning => ('Buổi sáng', LucideIcons.sun),
      HistoryDayPeriod.afternoon => ('Buổi chiều', LucideIcons.sunset),
      HistoryDayPeriod.evening => ('Buổi tối', LucideIcons.moon),
    };
    return Semantics(
      header: true,
      child: Row(
        children: [
          Icon(icon,
              size: 24,
              color: period == HistoryDayPeriod.evening
                  ? SimpleScheduleListStyle.grey
                  : const Color(0xFFB24C08)),
          const SizedBox(width: 8),
          Flexible(
            child: Text(
              label,
              style: SimpleModeTextStyles.bodyStrong,
            ),
          ),
        ],
      ),
    );
  }
}

enum _DoseLabel {
  taken('Đã uống', SimpleModeColors.safe, SimpleScheduleListStyle.greenTint),
  late('Uống trễ', SimpleModeColors.caution, SimpleScheduleListStyle.amberTint),
  missed('Bỏ lỡ', SimpleModeColors.danger, SimpleModeColors.dangerBg),
  pending('Chờ xác nhận', SimpleModeColors.caution,
      SimpleScheduleListStyle.amberTint),
  unverified('Chưa xác minh', SimpleModeColors.info, SimpleModeColors.infoBg),
  next('Tiếp theo', SimpleModeColors.brand, SimpleScheduleListStyle.tealTint),
  upcoming(
      'Chưa đến', SimpleModeColors.inkMuted, SimpleScheduleListStyle.neutral);

  const _DoseLabel(this.label, this.foreground, this.background);

  final String label;
  final Color foreground;
  final Color background;

  static _DoseLabel fromHistory(HistoryDoseStatus status) => switch (status) {
        HistoryDoseStatus.taken => taken,
        HistoryDoseStatus.late => late,
        HistoryDoseStatus.missed => missed,
        HistoryDoseStatus.pending => pending,
        HistoryDoseStatus.unverified => unverified,
      };
}

enum SimpleScheduleDayMarker {
  complete('Đã uống đủ', LucideIcons.circleCheck, SimpleModeColors.safe,
      SimpleModeColors.safeBg),
  missed('Có liều bỏ lỡ', LucideIcons.circleAlert, SimpleModeColors.danger,
      SimpleModeColors.dangerBg),
  waiting('Chờ hoặc chưa xác minh', LucideIcons.clock, SimpleModeColors.caution,
      SimpleModeColors.cautionBg);

  const SimpleScheduleDayMarker(this.label, this.icon, this.color, this.fill);

  final String label;
  final IconData icon;
  final Color color;
  final Color fill;

  static SimpleScheduleDayMarker? forSummary(AdherenceSummary? summary) {
    if (summary == null || summary.total == 0) return null;
    if (summary.missed > 0) return missed;
    if (summary.pending > 0 || summary.unverified > 0) return waiting;
    return complete;
  }
}

class SimpleScheduleDateTile extends StatelessWidget {
  const SimpleScheduleDateTile({
    super.key,
    required this.date,
    required this.today,
    required this.summary,
    required this.onPressed,
    this.weekLayout = false,
  });

  final DateTime date;
  final DateTime today;
  final AdherenceSummary? summary;
  final VoidCallback? onPressed;
  final bool weekLayout;

  @override
  Widget build(BuildContext context) {
    if (weekLayout) return _weekTile();
    final summary = this.summary;
    final marker = SimpleScheduleDayMarker.forSummary(summary);
    final heading = HistoryFormat.dayHeading(date, today: today);
    final detail =
        date.isAfter(today) ? 'Chưa đến ngày' : _doseSummary(summary);
    return Material(
      color: SimpleModeColors.surface,
      borderRadius: BorderRadius.circular(16),
      clipBehavior: Clip.antiAlias,
      child: InkWell(
        onTap: onPressed,
        child: Padding(
          padding: const EdgeInsets.all(12),
          child: Row(
            children: [
              Container(
                width: 48,
                height: 48,
                decoration: BoxDecoration(
                  color: marker?.fill ?? SimpleModeColors.surfaceMuted,
                  borderRadius: BorderRadius.circular(12),
                ),
                child: Icon(marker?.icon ?? LucideIcons.calendar,
                    color: marker?.color ?? SimpleModeColors.inkMuted),
              ),
              const SizedBox(width: 12),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(heading, style: SimpleModeTextStyles.caption),
                    Text(detail, style: SimpleModeTextStyles.heading),
                  ],
                ),
              ),
              if (onPressed != null) ...[
                const SizedBox(width: 8),
                const Icon(LucideIcons.chevronRight,
                    color: SimpleModeColors.brand, size: 20),
              ],
            ],
          ),
        ),
      ),
    );
  }

  Widget _weekTile() {
    final summary = this.summary;
    final marker = SimpleScheduleDayMarker.forSummary(summary);
    final (icon, foreground, background) = switch (marker) {
      SimpleScheduleDayMarker.complete => (
          LucideIcons.circleCheck,
          SimpleScheduleListStyle.green,
          SimpleScheduleListStyle.greenTint
        ),
      SimpleScheduleDayMarker.missed => (
          LucideIcons.circleAlert,
          SimpleScheduleListStyle.amber,
          SimpleScheduleListStyle.amberTint
        ),
      SimpleScheduleDayMarker.waiting => (
          LucideIcons.clock,
          SimpleScheduleListStyle.amber,
          SimpleScheduleListStyle.amberTint
        ),
      null => (
          LucideIcons.calendar,
          SimpleScheduleListStyle.grey,
          SimpleScheduleListStyle.neutral
        ),
    };
    const weekdays = [
      'Thứ Hai',
      'Thứ Ba',
      'Thứ Tư',
      'Thứ Năm',
      'Thứ Sáu',
      'Thứ Bảy',
      'Chủ Nhật',
    ];
    final day = HistoryFormat.shortDay(date, reference: today);
    return DecoratedBox(
      decoration: BoxDecoration(
        borderRadius: BorderRadius.circular(16),
        boxShadow: SimpleScheduleListStyle.shadow,
      ),
      child: Material(
        color: SimpleModeColors.surface,
        borderRadius: BorderRadius.circular(16),
        clipBehavior: Clip.antiAlias,
        child: InkWell(
          onTap: onPressed,
          child: Padding(
            padding: const EdgeInsets.all(12),
            child: Row(
              children: [
                _ScheduleStatusIcon(
                    icon: icon, foreground: foreground, background: background),
                const SizedBox(width: 12),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text('${weekdays[date.weekday - 1]}, $day',
                          style: SimpleScheduleListStyle.text.copyWith(
                            fontWeight: FontWeight.w500,
                          )),
                      Text(_doseSummary(summary),
                          style: SimpleScheduleListStyle.main),
                    ],
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

String _doseSummary(AdherenceSummary? summary, {int locallyConfirmed = 0}) {
  if (summary == null || summary.total == 0) return 'Chưa có dữ liệu';
  final taken = summary.taken + summary.late + locallyConfirmed;
  return 'Đã uống $taken/${summary.total} liều';
}

class SimpleScheduleFeedback extends StatelessWidget {
  const SimpleScheduleFeedback({
    super.key,
    this.message,
    this.onRetry,
  });

  final String? message;
  final VoidCallback? onRetry;

  @override
  Widget build(BuildContext context) => Padding(
        padding: const EdgeInsets.symmetric(vertical: 16),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Semantics(
              liveRegion: true,
              child: Text(message ?? 'Đang tải lịch uống thuốc…',
                  style: SimpleModeTextStyles.body),
            ),
            if (onRetry != null) ...[
              const SizedBox(height: 8),
              OutlinedButton(
                onPressed: onRetry,
                child: const Text('Thử lại',
                    style: SimpleModeTextStyles.bodyStrong),
              ),
            ],
          ],
        ),
      );
}

class SimpleScheduleBack extends StatelessWidget {
  const SimpleScheduleBack({super.key});

  @override
  Widget build(BuildContext context) => Align(
        alignment: Alignment.centerLeft,
        child: TextButton.icon(
          onPressed: () => Navigator.of(context).maybePop(),
          icon: const Icon(LucideIcons.chevronLeft),
          label: const Text('Quay lại', style: SimpleModeTextStyles.bodyStrong),
        ),
      );
}

class _DoseCard extends StatelessWidget {
  const _DoseCard({
    required this.dose,
    required this.status,
  });

  final HistoryDose dose;
  final _DoseLabel status;

  @override
  Widget build(BuildContext context) {
    final time = HistoryFormat.time(dose.scheduledAt);
    final info = Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(
          time,
          style: SimpleModeTextStyles.caption,
        ),
        Text(
          dose.medicationName,
          style: SimpleModeTextStyles.heading,
        ),
      ],
    );
    final labelStyle =
        SimpleModeTextStyles.bodyStrong.copyWith(color: status.foreground);
    const badgePadding = EdgeInsets.symmetric(horizontal: 10, vertical: 6);
    const pillSize = 48.0;
    const iconGap = 12.0;
    const badgeGap = 8.0;
    final pill =
        DoseIcon(medication: medicationOfDose(context, dose), size: pillSize);
    final label = DecoratedBox(
      decoration: BoxDecoration(
        color: status.background,
        borderRadius: BorderRadius.circular(12),
      ),
      child: Padding(
        padding: badgePadding,
        child: Text(status.label, style: labelStyle),
      ),
    );
    return Semantics(
      label: '$time, ${dose.medicationName}, ${status.label}',
      excludeSemantics: true,
      child: DecoratedBox(
        decoration: const BoxDecoration(
          color: SimpleModeColors.surface,
          borderRadius: BorderRadius.all(Radius.circular(16)),
          boxShadow: SimpleScheduleListStyle.shadow,
        ),
        child: Padding(
          padding: const EdgeInsets.all(12),
          child: LayoutBuilder(builder: (context, constraints) {
            final textScaler = MediaQuery.textScalerOf(context);
            final badge = TextPainter(
              text: TextSpan(
                text: status.label,
                style: DefaultTextStyle.of(context).style.merge(labelStyle),
              ),
              textDirection: Directionality.of(context),
              textScaler: textScaler,
              maxLines: 1,
            )..layout();
            final inline = constraints.maxWidth >=
                pillSize +
                    iconGap +
                    badgeGap +
                    badgePadding.horizontal +
                    badge.width +
                    textScaler.scale(96);
            badge.dispose();

            if (inline) {
              return Row(
                crossAxisAlignment: CrossAxisAlignment.center,
                children: [
                  pill,
                  const SizedBox(width: iconGap),
                  Expanded(child: info),
                  const SizedBox(width: badgeGap),
                  label,
                ],
              );
            }

            return Column(
              children: [
                Row(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    pill,
                    const SizedBox(width: iconGap),
                    Expanded(child: info),
                  ],
                ),
                const SizedBox(height: 6),
                Align(alignment: Alignment.centerRight, child: label),
              ],
            );
          }),
        ),
      ),
    );
  }
}

class _ScheduleStatusIcon extends StatelessWidget {
  const _ScheduleStatusIcon({
    required this.icon,
    required this.foreground,
    required this.background,
  });

  final IconData icon;
  final Color foreground;
  final Color background;

  @override
  Widget build(BuildContext context) => Container(
        width: 48,
        height: 48,
        decoration: BoxDecoration(color: background, shape: BoxShape.circle),
        child: Icon(icon, color: foreground, size: 24),
      );
}
