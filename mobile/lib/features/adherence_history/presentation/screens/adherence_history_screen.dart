import 'dart:async';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import '../../../../core/storage/local_db/local_models.dart';
import '../../../../app/theme/app_theme.dart';
import '../../domain/entities/adherence_history.dart';
import '../state/adherence_history_controller.dart';
import '../utils/adherence_history_format.dart';
import '../widgets/dose_history_tile.dart';
import '../widgets/directional_swipe.dart';
import '../widgets/history_motion.dart';
import '../widgets/history_feedback.dart';
import '../widgets/history_summary.dart';
import '../../../../core/preview/app_preview_scope.dart';
import 'dose_detail_screen.dart';
import '../widgets/reminder_day_overview.dart';
import '../widgets/reminder_month_grid.dart';
import '../../../../app/router.dart';
import '../../../../core/utils/app_assets.dart';
import '../utils/reminder_palette.dart';
import 'adherence_month_screen.dart';
import 'medication_history_screen.dart';
import '../../../home/presentation/home_schedule_controller.dart';
import '../../../medication/domain/entities/medication.dart';
import '../../../medication/presentation/state/medication_controller.dart';
import '../../../../shared/widgets/stale_data_notice.dart';

class AdherenceHistoryScreen extends StatefulWidget {
  const AdherenceHistoryScreen(
      {super.key, this.active = true, this.onRetry, this.clock});
  final bool active;
  final Future<void> Function()? onRetry;

  /// Wall clock for the "Bây giờ" line and countdowns; tests inject a fixed time.
  final DateTime Function()? clock;

  @override
  State<AdherenceHistoryScreen> createState() => _AdherenceHistoryScreenState();
}

class _AdherenceHistoryScreenState extends State<AdherenceHistoryScreen>
    with WidgetsBindingObserver {
  AdherenceHistoryController? _controller;
  HomeScheduleController? _homeController;
  int? _seenHomeAccessRevision;
  int _seenConfirmedSeq = 0;
  Route<void>? _detailRoute;
  int? _detailAccessRevision;
  bool _closing = false;
  bool _opening = false;

  /// Ticks on every minute boundary while the tab is active and the app is in front.
  Timer? _minuteTick;
  AppLifecycleState? _lifecycle = WidgetsBinding.instance.lifecycleState;

  /// False while another route (dose detail, month calendar…) covers the tab.
  bool _routeCurrent = true;

  /// Direction of the last day change: +1 later day, -1 earlier day, 0 none yet.
  DateTime? _shownDay;
  int _dayDirection = 0;
  double _drag = 0;

  /// Tab buổi đang mở; null thì chọn lại theo ngày.
  String? _period;

  /// Hướng của lần đổi tab buổi gần nhất: +1 sang phải, -1 sang trái, 0 chưa đổi.
  int _periodDirection = 0;

  /// Khung trên chiếm tối đa phần này của chiều cao; chữ lớn thì khung trên tự cuộn.
  static const _topPaneMaxFraction = 0.66;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    if (widget.active) _queueLoad();
    _scheduleTick();
  }

  DateTime _now() =>
      widget.clock?.call() ??
      AppPreviewScope.maybeOf(context)?.clock ??
      DateTime.now();

  bool get _ticking =>
      widget.active &&
      _routeCurrent &&
      (_lifecycle == null || _lifecycle == AppLifecycleState.resumed);

  void _scheduleTick() {
    _minuteTick?.cancel();
    _minuteTick = null;
    if (!_ticking) return;
    final ms = DateTime.now().millisecondsSinceEpoch;
    _minuteTick = Timer(Duration(milliseconds: 60000 - ms % 60000), () {
      if (!mounted) return;
      setState(() {});
      _scheduleTick();
    });
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    // Depending on the route's "current" flag rebuilds the tab when it is uncovered, so the
    // "Bây giờ" line shows the right minute at once and the timer starts again.
    final routeCurrent = ModalRoute.isCurrentOf(context) ?? true;
    if (routeCurrent != _routeCurrent) {
      _routeCurrent = routeCurrent;
      _scheduleTick();
    }
    final controller = AdherenceHistoryScope.read(context);
    if (_controller != controller) {
      _controller?.removeListener(_changed);
      _controller = controller..addListener(_changed);
    }
    final home = HomeScheduleScope.maybeOf(context);
    if (_homeController != home) {
      _homeController?.removeListener(_homeChanged);
      if (_homeController != null) {
        _controller?.clearHomeConfirmation(notify: false);
      }
      _homeController = home;
      _seenHomeAccessRevision = home?.accessRevision;
      _seenConfirmedSeq = home?.confirmedSeq ?? 0;
      home?.addListener(_homeChanged);
    }
  }

  void _homeChanged() {
    final home = _homeController;
    final controller = _controller;
    if (!mounted || home == null || controller == null) return;
    final accessRevision = home.accessRevision;
    if (_seenHomeAccessRevision != accessRevision) {
      _seenHomeAccessRevision = accessRevision;
      _seenConfirmedSeq = home.confirmedSeq;
      controller.clearHomeConfirmation();
      return;
    }
    if (home.confirmedSeq <= _seenConfirmedSeq) return;
    _seenConfirmedSeq = home.confirmedSeq;
    final occurrence = home.lastConfirmed;
    if (occurrence != null) {
      controller.projectHomeConfirmation(occurrence, accessRevision);
    }
  }

  void _queueLoad() => WidgetsBinding.instance.addPostFrameCallback((_) {
        if (mounted && widget.active) unawaited(_controller!.refresh());
      });

  void _changed() {
    if (_detailRoute != null &&
        (_detailAccessRevision != _controller!.accessRevision ||
            _controller!.error?.removesAccess == true)) {
      _closeDetail();
    }
  }

  void _closeDetail() {
    final route = _detailRoute;
    if (route == null || _closing) return;
    _closing = true;
    WidgetsBinding.instance.addPostFrameCallback((_) {
      final navigator = route.navigator;
      if (route.isActive && navigator != null && navigator.mounted) {
        navigator.removeRoute(route);
      }
      if (_detailRoute == route) _detailRoute = null;
      _closing = false;
    });
  }

  @override
  void didUpdateWidget(AdherenceHistoryScreen oldWidget) {
    super.didUpdateWidget(oldWidget);
    // Rời tab giữ dữ liệu (làm mới ngầm khi quay lại); vào nền mới xoá.
    if (widget.active && !oldWidget.active) _queueLoad();
    if (widget.active != oldWidget.active) _scheduleTick();
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    _lifecycle = state;
    _scheduleTick();
    if (!widget.active) return;
    if (state == AppLifecycleState.resumed) {
      _queueLoad();
      setState(() {});
    }
    if (state == AppLifecycleState.paused ||
        state == AppLifecycleState.hidden) {
      _controller!.deactivate();
    }
  }

  Future<void> _openPage({bool medication = false, HistoryDose? dose}) async {
    final c = _controller!;
    if (!widget.active ||
        _opening ||
        _detailRoute != null ||
        c.error?.removesAccess == true) {
      return;
    }
    _opening = true;
    final revision = c.accessRevision;
    final asOf = c.history?.asOf ?? _now();
    final schedule = dose == null ? null : c.scheduleById(dose.scheduleId);
    final medController = MedicationScope.maybeOf(context);
    final medRecord = dose == null
        ? null
        : _findMedication(medController?.medications, dose, schedule);
    final recentDoses = dose == null
        ? const <HistoryDose>[]
        : _recentDosesFor(c.history?.dates, dose);
    final home = HomeScheduleScope.maybeOf(context);
    final canConfirmDose = dose != null &&
        home != null &&
        HomeScheduleController.canConfirm(dose, _now());
    final route = HistoryPageRoute<void>(
      reduceMotion: MediaQuery.disableAnimationsOf(context),
      settings: RouteSettings(
          name: dose != null
              ? 'adherence-dose'
              : medication
                  ? 'adherence-medication'
                  : 'adherence-month'),
      builder: (_) => dose != null
          ? DoseDetailScreen(
              dose: dose,
              asOf: asOf,
              schedule: schedule,
              medication: medRecord,
              recentDoses: recentDoses,
              canConfirm: canConfirmDose,
              onConfirm: home == null
                  ? null
                  : () => _confirmDoseFromDetail(home, c, dose),
            )
          : medication
              ? MedicationHistoryScreen(onRetry: widget.onRetry)
              : AdherenceMonthScreen(onRetry: widget.onRetry),
    );
    _detailRoute = route;
    _detailAccessRevision = revision;
    unawaited(
        c.changeMode(medication ? HistoryMode.medication : HistoryMode.date));
    try {
      await Navigator.of(context).push(route);
    } finally {
      if (_detailRoute == route) _detailRoute = null;
      _opening = false;
      if (mounted &&
          widget.active &&
          c.accessRevision == revision &&
          c.error?.removesAccess != true &&
          c.mode != HistoryMode.date) {
        await c.changeMode(HistoryMode.date);
      }
    }
  }

  Medication? _findMedication(
    List<Medication>? medications,
    HistoryDose dose,
    LocalMedicationSchedule? schedule,
  ) {
    if (medications == null || medications.isEmpty) return null;
    for (final m in medications) {
      final parsedId = int.tryParse(m.id);
      if (parsedId != null &&
          (parsedId == dose.medicationId ||
              (schedule != null && parsedId == schedule.userMedicationId))) {
        return m;
      }
    }
    for (final m in medications) {
      if (int.tryParse(m.catalogId) == dose.medicationId) return m;
    }
    for (final m in medications) {
      if (m.name == dose.medicationName) return m;
    }
    return null;
  }

  List<HistoryDose> _recentDosesFor(
    List<DateHistoryGroup>? groups,
    HistoryDose current,
  ) {
    if (groups == null || groups.isEmpty) return const [];
    final currentUtc = current.scheduledAt.toUtc();
    final matches = <HistoryDose>[
      for (final group in groups)
        for (final item in group.doses)
          if ((item.scheduleId == current.scheduleId ||
                  item.medicationId == current.medicationId) &&
              item.scheduledAt.toUtc().isBefore(currentUtc))
            item,
    ]..sort((a, b) => b.scheduledAt.compareTo(a.scheduledAt));
    return matches.take(5).toList(growable: false);
  }

  Future<bool> _confirmDoseFromDetail(
    HomeScheduleController home,
    AdherenceHistoryController history,
    HistoryDose dose,
  ) async {
    if (home.day == null) {
      await home.load();
    }
    HistoryDose? target;
    for (final item in home.day?.doses ?? const <HistoryDose>[]) {
      if (item.scheduleId == dose.scheduleId &&
          item.scheduledAt.toUtc() == dose.scheduledAt.toUtc()) {
        target = item;
        break;
      }
    }
    if (target == null) return false;
    final failedBefore = home.confirmFailedSeq;
    final confirmedBefore = home.confirmedSeq;
    await home.confirm(target);
    final ok = home.confirmFailedSeq == failedBefore &&
        (home.confirmedSeq > confirmedBefore || home.isPending(target));
    if (ok) {
      unawaited(history.refresh());
    }
    return ok;
  }

  /// Day swipe over the whole content below the header. It only claims a direction it can
  /// act on (no later day than today, date mode, access not removed); otherwise the swipe
  /// falls through to the tab switcher instead of being swallowed.
  Widget _daySwipe(AdherenceHistoryController c,
          {Key? key, required Widget child}) =>
      DirectionalSwipe(
        key: key,
        allows: (dir) =>
            c.mode == HistoryMode.date &&
            c.error?.removesAccess != true &&
            (dir < 0 || c.selectedDay.isBefore(c.today)),
        onStart: (_) => _drag = 0,
        onUpdate: (d) => _drag += d.primaryDelta ?? 0,
        onEnd: _swipeDay,
        child: child,
      );

  /// Swipe on the content: left → next day, right → previous day. `selectDay` ignores
  /// future days, so a left swipe on today changes nothing (and does not buzz).
  void _swipeDay(DragEndDetails details) {
    final c = _controller!;
    final velocity = details.primaryVelocity ?? 0;
    final distance = _drag;
    _drag = 0;
    final slow = velocity.abs() <= HistoryMotion.swipeVelocity;
    final int step;
    if (velocity < -HistoryMotion.swipeVelocity ||
        (slow && distance < -HistoryMotion.swipeDistance)) {
      step = 1;
    } else if (velocity > HistoryMotion.swipeVelocity ||
        (slow && distance > HistoryMotion.swipeDistance)) {
      step = -1;
    } else {
      return;
    }
    final before = c.selectedDay;
    final target = DateTime.utc(before.year, before.month, before.day + step);
    if (target.isAfter(c.today) || c.error?.removesAccess == true) return;
    unawaited(c.selectDay(target).then((_) {
      if (c.selectedDay != before) unawaited(HapticFeedback.selectionClick());
    }));
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    _minuteTick?.cancel();
    _controller?.removeListener(_changed);
    _homeController?.removeListener(_homeChanged);
    _closeDetail();
    super.dispose();
  }

  static const _weekdays = [
    'Thứ Hai',
    'Thứ Ba',
    'Thứ Tư',
    'Thứ Năm',
    'Thứ Sáu',
    'Thứ Bảy',
    'Chủ nhật',
  ];

  /// Three periods, Vietnam time (QD: Asia/Ho_Chi_Minh): Sáng < 11h, Chiều < 18h, Tối.
  static const _periods = ['BUỔI SÁNG', 'BUỔI CHIỀU', 'BUỔI TỐI'];

  String _timeSection(DateTime scheduledAt) {
    final hour = HistoryFormat.vietnam(scheduledAt).hour;
    return switch (hour) {
      < 11 => 'BUỔI SÁNG',
      < 18 => 'BUỔI CHIỀU',
      _ => 'BUỔI TỐI',
    };
  }

  bool _done(AdherenceHistoryController c, HistoryDose dose) =>
      c.isHomeConfirmed(dose) ||
      dose.status == HistoryDoseStatus.taken ||
      dose.status == HistoryDoseStatus.late;

  /// Opening tab for a day: today's next dose still to take, else the first period with doses.
  String _defaultPeriod(AdherenceHistoryController c, List<HistoryDose> doses) {
    if (c.selectedDay == c.today) {
      for (final dose in doses) {
        if (!_done(c, dose) && dose.status == HistoryDoseStatus.pending) {
          return _timeSection(dose.scheduledAt);
        }
      }
    }
    return doses.isEmpty ? _periods.first : _timeSection(doses.first.scheduledAt);
  }

  /// Opens a period tab; the list slides in from the side of the new tab.
  void _selectPeriod(String value) {
    final from = _periods.indexOf(_period ?? _periods.first);
    final to = _periods.indexOf(value);
    if (from == to) return;
    setState(() {
      _periodDirection = (to - from).sign;
      _period = value;
    });
  }

  /// Dumi's pose for today's progress: all taken → happy, any missed → thinking, else hello.
  String _todayMascot(AdherenceHistoryController c) {
    final summary = c.dayGroup(c.today)?.summary;
    if (summary == null) return AppAssets.mascotHello;
    if (summary.missed > 0) return AppAssets.mascotThinking;
    if (summary.total > 0 && summary.pending == 0) return AppAssets.mascotHappy;
    return AppAssets.mascotHello;
  }

  Future<void> _addReminder() async {
    final c = _controller!;
    await Navigator.of(context).pushNamed(AppRoutes.addMedication);
    if (mounted && widget.active) unawaited(c.refresh());
  }

  @override
  Widget build(BuildContext context) {
    final c = AdherenceHistoryScope.of(context);
    final group = c.selectedGroup;
    final doses = List<HistoryDose>.of(group?.doses ?? const [])
      ..sort((a, b) {
        final order = a.scheduledAt.compareTo(b.scheduledAt);
        return order != 0 ? order : a.scheduleId.compareTo(b.scheduleId);
      });
    if (_shownDay != c.selectedDay) {
      _dayDirection =
          _shownDay == null ? 0 : c.selectedDay.compareTo(_shownDay!).sign;
      _shownDay = c.selectedDay;
      _period = null;
      _periodDirection = 0;
    }
    // Chọn tab mặc định khi dữ liệu của ngày đã có.
    if (_period == null && group != null) {
      _period = _defaultPeriod(c, doses);
    }
    final period = _period ?? _periods.first;
    final entranceOffset = _dayDirection == 0
        ? const Offset(0, 8)
        : HistoryMotion.travel(_dayDirection);
    final sections = {for (final p in _periods) p: <HistoryDose>[]};
    for (final dose in doses) {
      sections[_timeSection(dose.scheduledAt)]!.add(dose);
    }
    final blocked = c.error?.removesAccess == true;
    final asOf = c.history?.asOf;
    final preview = AppPreviewScope.maybeOf(context);
    final now = _now();
    final dateLabel =
        '${_weekdays[c.selectedDay.weekday - 1]}, ${HistoryFormat.shortDay(c.selectedDay, reference: c.today)}';
    final showDay =
        !c.loading && c.error == null && c.history?.mode == HistoryMode.date;
    final header = _CompactHeader(
      dateLabel: dateLabel,
      background: ReminderPalette.headerFor(now),
      trailing: Row(mainAxisSize: MainAxisSize.min, children: [
        if (preview != null) const AppPreviewBadge(),
        IconButton(
          tooltip: 'Thêm lịch nhắc',
          visualDensity: VisualDensity.compact,
          style: IconButton.styleFrom(
            backgroundColor: ReminderPalette.surfaceTint,
            fixedSize: const Size.square(36),
            shape: RoundedRectangleBorder(
                borderRadius: BorderRadius.circular(10)),
          ),
          onPressed: blocked ? null : () => unawaited(_addReminder()),
          icon: const Icon(Icons.edit_calendar_outlined,
              size: 20, color: ReminderPalette.teal),
        ),
        // Dumi thay nút "…": chạm vào mascot mở "Theo thuốc" / "Mở lịch tháng".
        PopupMenuButton<String>(
          tooltip: 'Tùy chọn lịch sử',
          enabled: !blocked,
          padding: EdgeInsets.zero,
          icon: _Mascot(asset: _todayMascot(c)),
          onSelected: (value) =>
              unawaited(_openPage(medication: value == 'medication')),
          itemBuilder: (_) => const [
            PopupMenuItem(value: 'medication', child: Text('Theo thuốc')),
            PopupMenuItem(value: 'month', child: Text('Mở lịch tháng')),
          ],
        ),
      ]),
    );
    final calendar = Container(
      margin: const EdgeInsets.symmetric(horizontal: 12),
      padding: const EdgeInsets.fromLTRB(6, 8, 6, 4),
      decoration: BoxDecoration(
        color: ReminderPalette.surface,
        borderRadius: BorderRadius.circular(16),
        border: Border.all(color: ReminderPalette.outline),
        boxShadow: ReminderPalette.cardShadow,
      ),
      child: ReminderMonthGrid(controller: c),
    );
    final top = Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
      _daySwipe(c,
          key: const Key('history-day-swipe-area'),
          child: header),
      calendar,
      if (showDay)
        Padding(
          padding: const EdgeInsets.fromLTRB(12, 8, 12, 0),
          child: _daySwipe(
            c,
            child: HistoryEntrance(
              key: ValueKey((c, c.contentRevision, 'overview')),
              offset: entranceOffset,
              child: ReminderDayOverview(
                day: c.selectedDay,
                today: c.today,
                group: group,
                onDoseTap: (dose) =>
                    _selectPeriod(_timeSection(dose.scheduledAt)),
              ),
            ),
          ),
        ),
    ]);
    final periodDoses = sections[period]!;
    final list =
        Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
      if (c.stale) StaleDataNotice(onRetry: () => unawaited(c.refresh())),
      if (c.loading || c.error != null)
        HistoryLoadState(controller: c, onRetry: widget.onRetry)
      else if (c.history?.mode == HistoryMode.date)
        KeyedSubtree(
          key: const Key('history-day-swipe'),
          child: HistoryEntrance(
            key: ValueKey((c, c.contentRevision, period)),
            // Đổi buổi: danh sách trượt vào theo hướng tab; đổi ngày: theo hướng ngày.
            offset: _periodDirection != 0
                ? HistoryMotion.travel(_periodDirection)
                : entranceOffset,
            child: Column(
              key: ValueKey(period),
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                if (doses.isEmpty)
                  const HistoryEmpty()
                else if (periodDoses.isEmpty)
                  Padding(
                    padding: const EdgeInsets.symmetric(vertical: 24),
                    child: Text('Không có liều trong buổi này',
                        textAlign: TextAlign.center,
                        style: AppTextStyles.caption
                            .copyWith(color: AppColors.inkMuted)),
                  ),
                for (final dose in periodDoses)
                  _doseTile(c: c, dose: dose, now: now, asOf: asOf),
              ],
            ),
          ),
        ),
    ]);
    final medsCard = Container(
      key: const Key('history-meds-card'),
      margin: const EdgeInsets.fromLTRB(12, 8, 12, 12),
      clipBehavior: Clip.antiAlias,
      decoration: BoxDecoration(
        color: ReminderPalette.surface,
        borderRadius: BorderRadius.circular(16),
        border: Border.all(color: ReminderPalette.outline),
        boxShadow: ReminderPalette.cardShadow,
      ),
      child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
        _PeriodTabs(
          periods: _periods,
          selected: period,
          counts: {
            for (final entry in sections.entries)
              entry.key: (
                entry.value.where((dose) => _done(c, dose)).length,
                entry.value.length
              ),
          },
          onSelect: _selectPeriod,
        ),
        Expanded(
          child: RefreshIndicator(
            onRefresh: c.refresh,
            child: CustomScrollView(
              key: const Key('history-dose-list'),
              physics: const AlwaysScrollableScrollPhysics(),
              slivers: [
                SliverPadding(
                  padding: const EdgeInsets.fromLTRB(10, 10, 10, 10),
                  sliver: SliverToBoxAdapter(child: list),
                ),
              ],
            ),
          ),
        ),
      ]),
    );
    return HistoryMotionScope(
      active: widget.active,
      child: ColoredBox(
        color: ReminderPalette.canvas,
        child: SafeArea(
          child: LayoutBuilder(
            builder: (context, box) => Column(children: [
              // Khung trên cố định: header, lịch tháng và hộp thuốc. Vuốt ngang ở đây chỉ
              // đổi ngày/tháng, không bao giờ lọt sang vuốt chuyển tab.
              ConstrainedBox(
                constraints: BoxConstraints(
                    maxHeight: box.maxHeight * _topPaneMaxFraction),
                child: GestureDetector(
                  key: const Key('history-top-pane'),
                  behavior: HitTestBehavior.translucent,
                  onHorizontalDragStart: (_) {},
                  onHorizontalDragUpdate: (_) {},
                  onHorizontalDragEnd: (_) {},
                  // chỉ cuộn khi chữ lớn làm khung trên tràn
                  child: SingleChildScrollView(child: top),
                ),
              ),
              // Khung dưới: thẻ thuốc theo buổi; vuốt dọc để xem / kéo để tải lại, vuốt
              // ngang để chuyển tab.
              Expanded(child: medsCard),
            ]),
          ),
        ),
      ),
    );
  }

  Widget _doseTile({
    required AdherenceHistoryController c,
    required HistoryDose dose,
    required DateTime now,
    required DateTime? asOf,
  }) {
    final confirmed = c.isHomeConfirmed(dose);
    final upcoming = !confirmed &&
        dose.status == HistoryDoseStatus.pending &&
        dose.scheduledAt.isAfter(now);
    final minutesLeft = upcoming
        ? (dose.scheduledAt.difference(now).inSeconds / 60).ceil()
        : null;
    return DoseHistoryTile(
      key: ValueKey((dose.scheduleId, dose.scheduledAt)),
      dose: dose,
      prototypeStyle: true,
      details: _scheduleDetails(c.scheduleById(dose.scheduleId)),
      locallyConfirmed: confirmed,
      countdownMinutes:
          minutesLeft != null && minutesLeft < 60 ? minutesLeft : null,
      onTap: asOf == null ? null : () => unawaited(_openPage(dose: dose)),
      upcoming: upcoming,
    );
  }

  String? _scheduleDetails(LocalMedicationSchedule? schedule) {
    if (schedule == null) return null;
    final strength = schedule.strengthText?.trim();
    final quantity = schedule.quantityPerDose.trim();
    final parts = [
      if (strength != null && strength.isNotEmpty) strength,
      if (quantity.isNotEmpty) quantity,
    ];
    return parts.isEmpty ? null : parts.join(' · ');
  }
}

class _CompactHeader extends StatelessWidget {
  const _CompactHeader({
    required this.dateLabel,
    required this.background,
    required this.trailing,
  });

  final String dateLabel;

  /// Time-of-day tint, fading into the cream canvas like the former scene header.
  final Color background;
  final Widget trailing;

  @override
  Widget build(BuildContext context) => DecoratedBox(
        decoration: BoxDecoration(
          gradient: LinearGradient(
            begin: Alignment.topCenter,
            end: Alignment.bottomCenter,
            colors: [background, ReminderPalette.canvas],
          ),
        ),
        child: Padding(
          padding: const EdgeInsets.fromLTRB(16, 6, 8, 6),
          child: Row(children: [
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Row(children: [
                    const Icon(Icons.wb_sunny_outlined,
                        size: 14, color: ReminderPalette.morningInk),
                    const SizedBox(width: 5),
                    Flexible(
                      child: Text(dateLabel,
                          key: const Key('history-date-label'),
                          style: AppTextStyles.captionStrong.copyWith(
                              fontSize: 12, color: ReminderPalette.morningInk)),
                    ),
                  ]),
                  const SizedBox(height: 2),
                  Semantics(
                    header: true,
                    child: Text('Lịch nhắc',
                        key: const Key('history-title'),
                        style: AppTextStyles.title.copyWith(
                            fontSize: 22,
                            fontWeight: FontWeight.w700,
                            letterSpacing: -.4)),
                  ),
                ],
              ),
            ),
            trailing,
          ]),
        ),
      );
}

/// Dumi in a soft white bubble; swaps pose with a fade when today's progress changes.
class _Mascot extends StatelessWidget {
  const _Mascot({required this.asset});

  final String asset;

  @override
  Widget build(BuildContext context) => Semantics(
        label: 'Dumi, linh vật DrugTime',
        image: true,
        child: Container(
          width: 44,
          height: 44,
          padding: const EdgeInsets.all(3),
          decoration: BoxDecoration(
            color: ReminderPalette.surface,
            shape: BoxShape.circle,
            border: Border.all(color: ReminderPalette.outline),
            boxShadow: ReminderPalette.cardShadow,
          ),
          child: AnimatedSwitcher(
            duration: HistoryMotion.enabled(context)
                ? HistoryMotion.selection
                : Duration.zero,
            child: Image.asset(asset, key: ValueKey(asset), fit: BoxFit.contain),
          ),
        ),
      );
}

/// Segmented "Sáng | Chiều | Tối" switch: a tinted pill slides under the chosen period.
class _PeriodTabs extends StatelessWidget {
  const _PeriodTabs({
    required this.periods,
    required this.selected,
    required this.counts,
    required this.onSelect,
  });

  final List<String> periods;
  final String selected;
  final Map<String, (int, int)> counts;
  final ValueChanged<String> onSelect;

  static const _slide = Duration(milliseconds: 320);

  static String label(String period) => switch (period) {
        'BUỔI SÁNG' => 'Sáng',
        'BUỔI CHIỀU' => 'Chiều',
        _ => 'Tối',
      };

  @override
  Widget build(BuildContext context) {
    final animate = HistoryMotion.enabled(context);
    final duration = animate ? _slide : Duration.zero;
    final index = periods.indexOf(selected).clamp(0, periods.length - 1);
    final tone = ReminderPalette.period(selected);
    // -1 … 1 trên trục ngang: vị trí viên chọn ứng với tab đang mở.
    final x = periods.length == 1 ? 0.0 : -1 + 2 * index / (periods.length - 1);
    return Container(
      color: ReminderPalette.header,
      padding: const EdgeInsets.all(5),
      child: Stack(children: [
        Positioned.fill(
          child: AnimatedAlign(
            duration: duration,
            curve: Curves.easeOutCubic,
            alignment: Alignment(x, 0),
            child: FractionallySizedBox(
              widthFactor: 1 / periods.length,
              heightFactor: 1,
              child: AnimatedContainer(
                duration: duration,
                curve: Curves.easeOutCubic,
                decoration: BoxDecoration(
                  color: tone.background,
                  borderRadius: BorderRadius.circular(11),
                  border: Border.all(
                      color: tone.foreground.withValues(alpha: .18)),
                  boxShadow: [
                    BoxShadow(
                      color: tone.foreground.withValues(alpha: .16),
                      blurRadius: 8,
                      offset: const Offset(0, 2),
                    ),
                  ],
                ),
              ),
            ),
          ),
        ),
        Row(children: [
          for (final period in periods)
            Expanded(child: _tab(period, duration)),
        ]),
      ]),
    );
  }

  Widget _tab(String period, Duration duration) {
    final active = period == selected;
    final (done, total) = counts[period] ?? (0, 0);
    final tone = ReminderPalette.period(period);
    final color = active ? tone.foreground : ReminderPalette.pending;
    return Semantics(
      button: true,
      selected: active,
      label: '${label(period)}, $done trên $total liều',
      child: ExcludeSemantics(
        child: GestureDetector(
          key: ValueKey('period-$period'),
          behavior: HitTestBehavior.opaque,
          onTap: active ? null : () => onSelect(period),
          child: Padding(
            padding: const EdgeInsets.symmetric(horizontal: 4, vertical: 9),
            // Chữ lớn: thu nhỏ nội dung tab thay vì tràn.
            child: FittedBox(
              fit: BoxFit.scaleDown,
              child: Row(mainAxisSize: MainAxisSize.min, children: [
                Icon(tone.icon, size: 15, color: color),
                const SizedBox(width: 4),
                AnimatedDefaultTextStyle(
                  duration: duration,
                  style: AppTextStyles.captionStrong.copyWith(
                    fontSize: 13,
                    color: color,
                    fontWeight: active ? FontWeight.w700 : FontWeight.w600,
                  ),
                  child: Text(label(period), maxLines: 1),
                ),
                const SizedBox(width: 4),
                AnimatedContainer(
                  duration: duration,
                  padding:
                      const EdgeInsets.symmetric(horizontal: 6, vertical: 1),
                  decoration: BoxDecoration(
                    color: active
                        ? ReminderPalette.surface.withValues(alpha: .85)
                        : ReminderPalette.surface.withValues(alpha: .6),
                    borderRadius: BorderRadius.circular(999),
                  ),
                  child: Text('$done/$total',
                      style: AppTextStyles.captionStrong.copyWith(
                          fontSize: 10.5, color: color)),
                ),
              ]),
            ),
          ),
        ),
      ),
    );
  }
}
