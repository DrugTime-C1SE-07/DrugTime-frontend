import 'dart:async';
import 'dart:math' as math;

import 'package:flutter/material.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';

import '../../../../app/theme/simple_mode_theme.dart';
import '../../../adherence_history/domain/entities/adherence_history.dart';
import '../../../adherence_history/domain/entities/adherence_history_failure.dart';
import '../../../adherence_history/presentation/state/adherence_history_controller.dart';
import '../../../adherence_history/presentation/utils/adherence_history_format.dart';
import '../widgets/simple_mode_schedule_day.dart';

class SimpleModeScheduleMonthScreen extends StatefulWidget {
  const SimpleModeScheduleMonthScreen({
    super.key,
    required this.history,
    required this.onDate,
  });

  final AdherenceHistoryController history;
  final void Function(BuildContext, DateTime, DateHistoryGroup?) onDate;

  @override
  State<SimpleModeScheduleMonthScreen> createState() =>
      _SimpleModeScheduleMonthScreenState();
}

class _SimpleModeScheduleMonthScreenState
    extends State<SimpleModeScheduleMonthScreen> {
  late DateTime _month;
  AdherenceHistory? _result;
  HistoryFailure? _failure;
  DateTime? _selected;
  int _request = 0;

  DateTime get _today => widget.history.today;
  DateTime get _currentMonth => HistoryFormat.month(_today);

  @override
  void initState() {
    super.initState();
    _month = _currentMonth;
    unawaited(_load());
  }

  Future<void> _load() async {
    final request = ++_request;
    final range = HistoryFormat.period(_month, widget.history.now);
    setState(() {
      _result = null;
      _failure = null;
    });
    try {
      final result = await widget.history.readDateRange(
        from: range.from,
        to: range.to,
      );
      if (!mounted || request != _request || result == null) return;
      setState(() => _result = result);
    } on HistoryFailure catch (failure) {
      if (!mounted || request != _request) return;
      setState(() => _failure = failure);
    }
  }

  void _changeMonth(DateTime month) {
    if (month.year < 1 || month.isAfter(_currentMonth) || month == _month) {
      return;
    }
    _month = month;
    _selected = null;
    unawaited(_load());
  }

  void _selectDay(
      BuildContext context, DateTime date, DateHistoryGroup? group) {
    if (date.isAfter(_today)) return;
    setState(() => _selected = date);
    widget.onDate(context, date, group);
  }

  @override
  Widget build(BuildContext context) {
    final result = _result;
    final failure = _failure;
    return Scaffold(
      backgroundColor: SimpleScheduleListStyle.canvas,
      body: SafeArea(
        child: Center(
          child: ConstrainedBox(
            constraints: const BoxConstraints(maxWidth: 520),
            child: ListView(
              padding: const EdgeInsets.fromLTRB(16, 8, 16, 24),
              children: [
                const SimpleScheduleBack(),
                const SizedBox(height: 8),
                Semantics(
                  header: true,
                  child: const Text('Lịch tháng',
                      style: SimpleModeTextStyles.display),
                ),
                const SizedBox(height: 12),
                _monthNavigation(),
                const SizedBox(height: 12),
                if (failure != null)
                  SimpleScheduleFeedback(
                      message: failure.message, onRetry: _load)
                else if (result == null)
                  const SimpleScheduleFeedback()
                else ...[
                  const Text('Chạm vào một ngày để xem các liều.',
                      style: SimpleModeTextStyles.caption),
                  if (_month == _currentMonth)
                    Padding(
                      padding: const EdgeInsets.only(top: 8),
                      child: Text(
                        'Hôm nay · ${HistoryFormat.shortDay(_today, reference: _today)}',
                        style: SimpleModeTextStyles.bodyStrong
                            .copyWith(color: SimpleModeColors.brand),
                      ),
                    ),
                  const SizedBox(height: 8),
                  _calendar(result),
                  const SizedBox(height: 16),
                  _legend(),
                ],
              ],
            ),
          ),
        ),
      ),
    );
  }

  Widget _monthNavigation() => DecoratedBox(
        decoration: BoxDecoration(
          color: SimpleModeColors.surface,
          borderRadius: BorderRadius.circular(18),
        ),
        child: Padding(
          padding: const EdgeInsets.all(12),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Semantics(
                liveRegion: true,
                header: true,
                child: Text('Tháng ${_month.month}/${_month.year}',
                    textAlign: TextAlign.center,
                    style: SimpleModeTextStyles.title),
              ),
              const SizedBox(height: 10),
              Row(
                children: [
                  Expanded(
                    child: _monthButton(
                      'Tháng trước',
                      LucideIcons.chevronLeft,
                      _month.year == 1 && _month.month == 1
                          ? null
                          : () => _changeMonth(
                              DateTime.utc(_month.year, _month.month - 1)),
                    ),
                  ),
                  const SizedBox(width: 8),
                  Expanded(
                    child: _monthButton(
                      'Tháng sau',
                      LucideIcons.chevronRight,
                      _month == _currentMonth
                          ? null
                          : () => _changeMonth(
                              DateTime.utc(_month.year, _month.month + 1)),
                    ),
                  ),
                ],
              ),
            ],
          ),
        ),
      );

  Widget _monthButton(String label, IconData icon, VoidCallback? onPressed) =>
      Tooltip(
        message: label,
        textStyle:
            SimpleModeTextStyles.bodyStrong.copyWith(color: Colors.white),
        child: IconButton(
          constraints: const BoxConstraints(minWidth: 48, minHeight: 48),
          onPressed: onPressed,
          style: IconButton.styleFrom(
            foregroundColor: SimpleModeColors.brand,
            backgroundColor: SimpleModeColors.brandTint,
            disabledForegroundColor: SimpleScheduleListStyle.grey,
            disabledBackgroundColor: SimpleScheduleListStyle.neutral,
            minimumSize: const Size(48, 48),
            shape:
                RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
          ),
          icon: ExcludeSemantics(
            child: Wrap(
              alignment: WrapAlignment.center,
              crossAxisAlignment: WrapCrossAlignment.center,
              spacing: 4,
              children: [
                if (icon == LucideIcons.chevronLeft) Icon(icon, size: 22),
                Text(label,
                    textAlign: TextAlign.center,
                    style: SimpleModeTextStyles.bodyStrong.copyWith(
                      color: onPressed == null
                          ? SimpleScheduleListStyle.grey
                          : SimpleModeColors.brand,
                    )),
                if (icon == LucideIcons.chevronRight) Icon(icon, size: 22),
              ],
            ),
          ),
        ),
      );

  Widget _legend() => DecoratedBox(
        decoration: BoxDecoration(
          color: SimpleModeColors.surface,
          borderRadius: BorderRadius.circular(18),
        ),
        child: Padding(
          padding: const EdgeInsets.all(14),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Semantics(
                header: true,
                child: const Text('Trạng thái liều',
                    style: SimpleModeTextStyles.heading),
              ),
              const SizedBox(height: 8),
              for (final marker in SimpleScheduleDayMarker.values)
                Padding(
                  padding: EdgeInsets.only(
                    bottom:
                        marker == SimpleScheduleDayMarker.values.last ? 0 : 8,
                  ),
                  child: Row(
                    children: [
                      _statusIcon(marker, size: 24),
                      const SizedBox(width: 10),
                      Expanded(
                        child: Text(marker.label,
                            style: SimpleModeTextStyles.body),
                      ),
                    ],
                  ),
                ),
            ],
          ),
        ),
      );

  Widget _calendar(AdherenceHistory result) {
    final groups = {for (final group in result.dates) group.date: group};
    final daysInMonth = DateTime.utc(_month.year, _month.month + 1, 0).day;
    final firstColumn = _month.weekday - 1;
    final rows = (daysInMonth + firstColumn + 6) ~/ 7;
    return LayoutBuilder(builder: (context, constraints) {
      final scaled = MediaQuery.textScalerOf(context).scale(20);
      final fitGrid =
          constraints.maxWidth / 7 >= math.max(48, scaled * 1.7 + 8);
      return Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          if (fitGrid)
            Row(
              children: [
                for (final weekday in HistoryFormat.weekdays)
                  Expanded(
                      child: Text(weekday,
                          textAlign: TextAlign.center,
                          style: SimpleModeTextStyles.bodyStrong.copyWith(
                            color: SimpleModeColors.brandStrong,
                          ))),
              ],
            ),
          if (fitGrid) const SizedBox(height: 6),
          for (var week = 0; week < rows; week++)
            if (fitGrid)
              Row(
                children: [
                  for (var column = 0; column < 7; column++)
                    Expanded(
                      child: _cell(context, week * 7 + column - firstColumn + 1,
                          daysInMonth, groups),
                    ),
                ],
              )
            else ...[
              Padding(
                padding: const EdgeInsets.only(top: 12, bottom: 8),
                child: Semantics(
                  header: true,
                  child: Text('Tuần ${week + 1}',
                      style: SimpleModeTextStyles.heading),
                ),
              ),
              for (var column = 0; column < 7; column++)
                if (week * 7 + column - firstColumn + 1 case final number
                    when number > 0 && number <= daysInMonth)
                  _dateTile(context,
                      DateTime.utc(_month.year, _month.month, number), groups),
            ],
        ],
      );
    });
  }

  Widget _dateTile(BuildContext context, DateTime date,
      Map<DateTime, DateHistoryGroup> groups) {
    final group = groups[date];
    return Padding(
      padding: const EdgeInsets.only(bottom: 8),
      child: Semantics(
        selected: date == _selected,
        child: DecoratedBox(
          decoration: BoxDecoration(
            borderRadius: BorderRadius.circular(18),
            border: date == _selected || date == _today
                ? Border.all(color: SimpleModeColors.brand, width: 2)
                : null,
          ),
          child: Padding(
            padding: const EdgeInsets.all(2),
            child: SimpleScheduleDateTile(
              key: ValueKey(date),
              date: date,
              today: _today,
              summary: group?.summary,
              onPressed: date.isAfter(_today)
                  ? null
                  : () => _selectDay(context, date, group),
            ),
          ),
        ),
      ),
    );
  }

  Widget _cell(BuildContext context, int number, int lastDay,
      Map<DateTime, DateHistoryGroup> groups) {
    if (number < 1 || number > lastDay) return const SizedBox.shrink();
    final date = DateTime.utc(_month.year, _month.month, number);
    final group = groups[date];
    final marker = SimpleScheduleDayMarker.forSummary(group?.summary);
    final future = date.isAfter(_today);
    final today = date == _today;
    final selected = date == _selected;
    final action = future ? null : () => _selectDay(context, date, group);
    final description =
        future ? 'Chưa đến ngày' : marker?.label ?? 'Chưa có dữ liệu';
    return Semantics(
      key: ValueKey(date),
      label: '${HistoryFormat.dayHeading(date, today: _today)}, $description',
      selected: selected,
      button: true,
      enabled: !future,
      onTap: action,
      excludeSemantics: true,
      child: Material(
        type: MaterialType.transparency,
        borderRadius: BorderRadius.circular(12),
        child: InkWell(
          onTap: action,
          borderRadius: BorderRadius.circular(12),
          child: Padding(
            padding: const EdgeInsets.all(2),
            child: Ink(
              decoration: BoxDecoration(
                color: today
                    ? SimpleModeColors.brand
                    : future
                        ? SimpleScheduleListStyle.neutral
                        : selected
                            ? SimpleModeColors.brandTint
                            : SimpleModeColors.surface,
                borderRadius: BorderRadius.circular(11),
                border: selected
                    ? Border.all(color: SimpleModeColors.brand, width: 2)
                    : null,
              ),
              child: ConstrainedBox(
                constraints: const BoxConstraints(minHeight: 58),
                child: Padding(
                  padding: const EdgeInsets.symmetric(vertical: 3),
                  child: Column(
                    mainAxisAlignment: MainAxisAlignment.center,
                    children: [
                      Text('$number',
                          style: SimpleModeTextStyles.heading.copyWith(
                            color: today
                                ? SimpleModeColors.onBrand
                                : future
                                    ? SimpleScheduleListStyle.grey
                                    : SimpleModeColors.ink,
                            fontWeight:
                                today ? FontWeight.w700 : FontWeight.w600,
                          )),
                      SizedBox(
                        height: 25,
                        child: marker == null ? null : _statusIcon(marker),
                      ),
                    ],
                  ),
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }

  Widget _statusIcon(SimpleScheduleDayMarker marker, {double size = 21}) =>
      ExcludeSemantics(
        child: Center(
          widthFactor: 1,
          heightFactor: 1,
          child: DecoratedBox(
            decoration: BoxDecoration(
              color: marker.fill,
              shape: BoxShape.circle,
            ),
            child: Padding(
              padding: const EdgeInsets.all(2),
              child: Icon(marker.icon, color: marker.color, size: size),
            ),
          ),
        ),
      );
}
