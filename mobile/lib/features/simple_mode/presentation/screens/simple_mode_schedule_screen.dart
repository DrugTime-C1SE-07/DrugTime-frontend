import 'dart:async';

import 'package:flutter/material.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';

import '../../../../app/theme/simple_mode_theme.dart';
import '../../../adherence_history/domain/entities/adherence_history.dart';
import '../../../adherence_history/domain/entities/adherence_history_failure.dart';
import '../../../adherence_history/presentation/state/adherence_history_controller.dart';
import '../../../adherence_history/presentation/utils/adherence_history_format.dart';
import '../../../home/presentation/home_schedule_controller.dart';
import '../widgets/simple_mode_schedule_day.dart';
import 'simple_mode_schedule_month_screen.dart';

class SimpleModeScheduleScreen extends StatefulWidget {
  const SimpleModeScheduleScreen({super.key, required this.active});

  final bool active;

  @override
  State<SimpleModeScheduleScreen> createState() =>
      _SimpleModeScheduleScreenState();
}

class _SimpleModeScheduleScreenState extends State<SimpleModeScheduleScreen>
    with WidgetsBindingObserver {
  late AdherenceHistoryController _history;
  AdherenceHistoryController? _observedHistory;
  HomeScheduleController? _home;
  int? _homeRevision;
  int? _confirmationSequence;
  Timer? _clockTick;
  late int _accessRevision;
  late DateTime _today;
  final _routes = <Route<void>>[];
  bool _week = false;
  bool _backgrounded = false;
  int _weekRequest = 0;
  AdherenceHistory? _weekHistory;
  HistoryFailure? _weekError;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    final history = AdherenceHistoryScope.read(context);
    if (_observedHistory != history) {
      _observedHistory?.removeListener(_historyChanged);
      _observedHistory = _history = history;
      _accessRevision = history.accessRevision;
      _today = history.today;
      _history.addListener(_historyChanged);
      _queueRefresh();
      _updateClock();
    }
    final home = HomeScheduleScope.maybeOf(context);
    if (_home != home) {
      _home?.removeListener(_homeChanged);
      _home = home;
      _homeRevision = home?.accessRevision;
      _confirmationSequence = home?.confirmedSeq;
      home?.addListener(_homeChanged);
    }
  }

  @override
  void didUpdateWidget(SimpleModeScheduleScreen oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (widget.active == oldWidget.active) return;
    if (widget.active) _queueRefresh();
    _updateClock();
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (state == AppLifecycleState.resumed) {
      _backgrounded = false;
      if (widget.active) _queueRefresh();
    } else if (!_backgrounded &&
        (state == AppLifecycleState.paused ||
            state == AppLifecycleState.hidden)) {
      _backgrounded = true;
      if (widget.active) _history.deactivate();
    }
    _updateClock();
  }

  void _queueRefresh() {
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (mounted && widget.active && !_backgrounded) _refresh();
    });
  }

  void _updateClock() {
    _clockTick?.cancel();
    if (!widget.active || _backgrounded) return;
    final now = _history.now;
    final toNextMinute = 60000 - now.millisecondsSinceEpoch % 60000;
    _clockTick = Timer(Duration(milliseconds: toNextMinute), () {
      if (!mounted) return;
      final day = _history.today;
      if (day != _today) {
        _today = day;
        _refresh();
      }
      setState(() {});
      _updateClock();
    });
  }

  void _homeChanged() {
    final home = _home;
    if (!mounted || home == null) return;
    if (_homeRevision != home.accessRevision) {
      _homeRevision = home.accessRevision;
      _confirmationSequence = home.confirmedSeq;
      _history.clearHomeConfirmation();
    } else if (_confirmationSequence != home.confirmedSeq) {
      _confirmationSequence = home.confirmedSeq;
      if (home.lastConfirmed case final occurrence?) {
        _history.projectHomeConfirmation(occurrence, home.accessRevision);
      }
    }
  }

  void _historyChanged() {
    if (_accessRevision != _history.accessRevision) {
      _accessRevision = _history.accessRevision;
      _weekRequest++;
      _weekHistory = null;
      _weekError = null;
      _closePages();
      if (_history.error == null && !_backgrounded) _queueRefresh();
    }
    if (mounted && widget.active) setState(() {});
  }

  void _closePages() {
    final closing = _routes.reversed.toList();
    _routes.clear();
    if (closing.isEmpty) return;
    WidgetsBinding.instance.addPostFrameCallback((_) {
      for (final route in closing) {
        if (route.isActive) route.navigator?.removeRoute(route);
      }
    });
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    _observedHistory?.removeListener(_historyChanged);
    _home?.removeListener(_homeChanged);
    _clockTick?.cancel();
    _closePages();
    super.dispose();
  }

  void _refresh() {
    _today = _history.today;
    if (_week) {
      unawaited(
          _history.error?.removesAccess == true ? _retryAccess() : _loadWeek());
    } else {
      unawaited(_history.loadToday());
    }
  }

  Future<void> _loadWeek() async {
    final request = ++_weekRequest;
    final days = HistoryFormat.previousSevenDays(_history.today);
    setState(() {
      _weekHistory = null;
      _weekError = null;
    });
    try {
      final result =
          await _history.readDateRange(from: days.last, to: days.first);
      if (!mounted || request != _weekRequest || result == null) return;
      setState(() => _weekHistory = result);
    } on HistoryFailure catch (failure) {
      if (!mounted || request != _weekRequest) return;
      setState(() => _weekError = failure);
    }
  }

  void _select(bool week) {
    if (_week == week) return;
    setState(() => _week = week);
    _refresh();
  }

  void _push(BuildContext source, WidgetBuilder builder) {
    if (!widget.active ||
        _backgrounded ||
        _history.error?.removesAccess == true ||
        ModalRoute.isCurrentOf(source) == false) {
      return;
    }
    final revision = _history.accessRevision;
    final page = MaterialPageRoute<void>(
      builder: (context) => ListenableBuilder(
        listenable: _history,
        builder: (context, _) => revision == _history.accessRevision
            ? builder(context)
            : const Scaffold(),
      ),
    );
    _routes.add(page);
    unawaited(Navigator.of(source).push(page).whenComplete(() {
      _routes.remove(page);
    }));
  }

  void _openMonth() {
    _push(
        context,
        (_) => SimpleModeScheduleMonthScreen(
              key: const ValueKey('simple-schedule-month'),
              history: _history,
              onDate: _openDay,
            ));
  }

  void _openDay(BuildContext source, DateTime date, DateHistoryGroup? group) {
    final today = date == _history.today;
    _push(
        source,
        (context) => Scaffold(
              backgroundColor: SimpleScheduleListStyle.canvas,
              body: SafeArea(
                child: Padding(
                  padding: const EdgeInsets.fromLTRB(16, 8, 16, 0),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: [
                      const SimpleScheduleBack(),
                      const SizedBox(height: 8),
                      Semantics(
                        header: true,
                        child: Text(
                            HistoryFormat.dayHeading(date,
                                today: _history.today),
                            style: SimpleModeTextStyles.title),
                      ),
                      const SizedBox(height: 8),
                      Expanded(
                          child: ListView(
                        padding: const EdgeInsets.only(bottom: 24),
                        children: [
                          if (today)
                            _todayContent(date, showSummary: true)
                          else
                            SimpleModeScheduleDay(
                              doses: group?.doses ?? const [],
                              summary: group?.summary,
                            ),
                        ],
                      )),
                    ],
                  ),
                ),
              ),
            ));
    if (today &&
        (_history.history == null || _history.selectedDay != date) &&
        !_history.loading) {
      unawaited(_history.loadToday());
    }
  }

  Widget _todayContent(DateTime date, {bool showSummary = false}) {
    final error = _history.error;
    if (error != null) {
      return SimpleScheduleFeedback(
          message: error.message,
          onRetry: () => unawaited(_history.loadToday()));
    }
    if (_history.loading || _history.history == null) {
      return const SimpleScheduleFeedback();
    }
    final group = _history.dayGroup(date);
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        if (_history.stale)
          SimpleScheduleFeedback(
            message: 'Chưa cập nhật được lịch uống thuốc.',
            onRetry: () => unawaited(_history.loadToday()),
          ),
        SimpleModeScheduleDay(
          doses: group?.doses ?? const [],
          summary: showSummary ? group?.summary : null,
          now: _history.now,
          isConfirmed: _history.isHomeConfirmed,
        ),
      ],
    );
  }

  List<Widget> _weekContents() {
    final error = _weekError ??
        (_history.error?.removesAccess == true ? _history.error : null);
    if (error != null) {
      return [
        SimpleScheduleFeedback(
          message: error.message,
          onRetry:
              error.removesAccess ? () => unawaited(_retryAccess()) : _refresh,
        )
      ];
    }
    final history = _weekHistory;
    if (history == null) return [const SimpleScheduleFeedback()];
    final groups = {for (final group in history.dates) group.date: group};
    return [
      for (final day in HistoryFormat.previousSevenDays(_today))
        Padding(
          padding: const EdgeInsets.only(bottom: 8),
          child: SimpleScheduleDateTile(
            key: ValueKey(day),
            date: day,
            today: _today,
            summary: groups[day]?.summary,
            weekLayout: true,
            onPressed: () => _openDay(context, day, groups[day]),
          ),
        ),
    ];
  }

  Future<void> _retryAccess() async {
    await _history.loadToday();
    if (mounted && widget.active && _week && _history.error == null) {
      await _loadWeek();
    }
  }

  @override
  Widget build(BuildContext context) => ColoredBox(
        color: SimpleScheduleListStyle.canvas,
        child: SafeArea(
          bottom: false,
          child: Padding(
            padding: const EdgeInsets.fromLTRB(16, 16, 16, 0),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                Semantics(
                  header: true,
                  child: Padding(
                    padding: const EdgeInsets.symmetric(horizontal: 4),
                    child: Text(
                      'Lịch uống thuốc',
                      style: SimpleModeTextStyles.display.copyWith(
                        color: SimpleScheduleListStyle.ink,
                        fontSize: 34,
                        height: 40 / 34,
                      ),
                    ),
                  ),
                ),
                const SizedBox(height: 20),
                DecoratedBox(
                  decoration: BoxDecoration(
                    color: SimpleScheduleListStyle.neutral,
                    borderRadius: BorderRadius.circular(32),
                    boxShadow: SimpleScheduleListStyle.shadow,
                  ),
                  child: Padding(
                    padding: const EdgeInsets.all(4),
                    child: Row(
                      children: [
                        Expanded(child: _segment('Hôm nay', false)),
                        const SizedBox(width: 4),
                        Expanded(child: _segment('7 ngày qua', true)),
                      ],
                    ),
                  ),
                ),
                Align(
                  alignment: Alignment.centerRight,
                  child: TextButton.icon(
                    onPressed: _history.error?.removesAccess == true
                        ? null
                        : _openMonth,
                    icon: const Icon(LucideIcons.calendar, size: 20),
                    label: const Text('Xem lịch tháng',
                        style: TextStyle(fontSize: 18)),
                  ),
                ),
                const SizedBox(height: 4),
                Expanded(
                  child: ListView(
                    key: PageStorageKey(_week
                        ? 'simple-schedule-week'
                        : 'simple-schedule-today'),
                    padding: const EdgeInsets.only(bottom: 16),
                    children: [
                      if (_week) ..._weekContents() else _todayContent(_today),
                    ],
                  ),
                ),
              ],
            ),
          ),
        ),
      );

  Widget _segment(String label, bool week) => Semantics(
        selected: _week == week,
        child: TextButton(
          style: TextButton.styleFrom(
            backgroundColor:
                _week == week ? SimpleModeColors.surface : Colors.transparent,
            minimumSize: const Size(48, 56),
            padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 8),
            shape: const StadiumBorder(),
          ),
          onPressed: () => _select(week),
          child: Text(label,
              textAlign: TextAlign.center,
              style: SimpleScheduleListStyle.text.copyWith(
                fontWeight: _week == week ? FontWeight.w600 : FontWeight.w400,
              )),
        ),
      );
}
