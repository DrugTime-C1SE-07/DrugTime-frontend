import 'dart:async';

import 'package:flutter/material.dart';

import '../../app/theme/app_theme.dart';
import '../adherence_history/domain/entities/adherence_history.dart';
import '../adherence_history/presentation/state/adherence_history_controller.dart';
import '../adherence_history/presentation/utils/adherence_history_format.dart';
import '../adherence_history/presentation/utils/reminder_palette.dart';
import 'notification_inbox.dart';

/// Reminders from the history the Reminder tab holds, only when it shows this month's
/// days: medication mode or another month would give a partial list.
List<InboxItem> inboxItemsOf(AdherenceHistoryController? c, DateTime now) {
  final history = c?.history;
  if (c == null ||
      history == null ||
      c.mode != HistoryMode.date ||
      history.mode != HistoryMode.date ||
      c.selectedMonth != HistoryFormat.month(HistoryFormat.today(now))) {
    return const [];
  }
  return buildInbox(history.dates, now);
}

/// Cards shown per page; "Xem thông báo trước đó" reveals this many more.
const _pageSize = 10;
const _listPadding = EdgeInsets.fromLTRB(12, 12, 12, 16);
const _gap = 6.0;
const _olderButtonHeight = 48.0;
const _olderButtonGap = 10.0;
// Cards shrink so a full page fits one screen; below this height the list scrolls.
const _minCardHeight = 60.0;
const _maxCardHeight = 92.0;
const _unreadColor = Color(0xFFEEF0F3);
const _readColor = Colors.white;

Duration _motion(BuildContext context, int ms) =>
    MediaQuery.disableAnimationsOf(context)
        ? Duration.zero
        : Duration(milliseconds: ms);

/// Card height that fits [_pageSize] cards (and the older button) in [viewport].
double _cardHeightFor(double viewport, {required bool hasOlder}) {
  final reserved = _listPadding.vertical +
      _gap * (_pageSize - 1) +
      (hasOlder ? _olderButtonHeight + _olderButtonGap : 0);
  return ((viewport - reserved) / _pageSize)
      .clamp(_minCardHeight, _maxCardHeight);
}

/// "Thông báo": reminders that already fired, unread ones grey, read ones white.
class NotificationInboxScreen extends StatefulWidget {
  const NotificationInboxScreen({super.key, this.clock});

  final DateTime Function()? clock;

  @override
  State<NotificationInboxScreen> createState() =>
      _NotificationInboxScreenState();
}

class _NotificationInboxScreenState extends State<NotificationInboxScreen> {
  final _scroll = ScrollController();
  int _visible = _pageSize;

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    unawaited(NotificationInboxScope.maybeOf(context)?.load());
    final history = AdherenceHistoryScope.read(context);
    if (history.history == null && !history.loading) {
      // load() notifies synchronously; deferring avoids markNeedsBuild during build.
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (history.history == null && !history.loading) {
          unawaited(history.load());
        }
      });
    }
  }

  @override
  void dispose() {
    _scroll.dispose();
    super.dispose();
  }

  /// Reveals the next page and scrolls so the new cards come into view.
  void _showOlder() {
    setState(() => _visible += _pageSize);
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted || !_scroll.hasClients) return;
      final position = _scroll.position;
      final target = (position.pixels + position.viewportDimension * .75)
          .clamp(0.0, position.maxScrollExtent);
      final duration = _motion(context, 420);
      if (duration == Duration.zero) {
        _scroll.jumpTo(target);
      } else {
        unawaited(_scroll.animateTo(target,
            duration: duration, curve: Curves.easeOutCubic));
      }
    });
  }

  @override
  Widget build(BuildContext context) {
    final history = AdherenceHistoryScope.of(context);
    final inbox = NotificationInboxScope.maybeOf(context);
    final now = (widget.clock ?? DateTime.now)();
    final items = inboxItemsOf(history, now);
    final shown = items.take(_visible).toList();
    final older = items.length - shown.length;
    final unread = inbox?.unreadCount(items) ?? 0;
    final today = HistoryFormat.today(now);
    return Scaffold(
      backgroundColor: ReminderPalette.canvas,
      appBar: AppBar(
        backgroundColor: ReminderPalette.headerFor(now),
        surfaceTintColor: Colors.transparent,
        title: const Text('Thông báo'),
        actions: [
          if (unread > 0 && inbox != null)
            TextButton(
              key: const Key('inbox-mark-all'),
              onPressed: () => unawaited(inbox.markRead(items)),
              child: const Text('Đọc hết'),
            ),
        ],
      ),
      body: RefreshIndicator(
        onRefresh: history.refresh,
        child: items.isEmpty
            ? _EmptyInbox(loading: history.loading)
            : LayoutBuilder(builder: (context, box) {
                final cardHeight =
                    _cardHeightFor(box.maxHeight, hasOlder: older > 0);
                return SingleChildScrollView(
                  controller: _scroll,
                  physics: const AlwaysScrollableScrollPhysics(),
                  padding: _listPadding,
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: [
                      for (final (i, item) in shown.indexed) ...[
                        if (i > 0) const SizedBox(height: _gap),
                        _Entrance(
                          key: ValueKey('inbox-enter-${item.id}'),
                          delay: Duration(milliseconds: 40 * (i % _pageSize)),
                          child: _InboxCard(
                            item: item,
                            read: inbox?.isRead(item) ?? false,
                            today: today,
                            minHeight: cardHeight,
                            onTap: () => unawaited(inbox?.markRead([item])),
                          ),
                        ),
                      ],
                      if (older > 0) ...[
                        const SizedBox(height: _olderButtonGap),
                        _Entrance(
                          key: ValueKey('inbox-older-$_visible'),
                          delay: const Duration(milliseconds: 40 * _pageSize),
                          child: SizedBox(
                            height: _olderButtonHeight,
                            child: TextButton.icon(
                              key: const Key('inbox-show-older'),
                              onPressed: _showOlder,
                              icon: const Icon(Icons.expand_more_rounded),
                              label: Text('Xem thông báo trước đó ($older)'),
                            ),
                          ),
                        ),
                      ],
                    ],
                  ),
                );
              }),
      ),
    );
  }
}

class _EmptyInbox extends StatelessWidget {
  const _EmptyInbox({required this.loading});

  final bool loading;

  @override
  Widget build(BuildContext context) => ListView(children: [
        const SizedBox(height: 120),
        _Entrance(
          key: ValueKey('inbox-empty-$loading'),
          delay: Duration.zero,
          child: Column(children: [
            Icon(Icons.notifications_none_rounded,
                size: 56, color: AppColors.inkMuted.withValues(alpha: .5)),
            const SizedBox(height: 12),
            Text(
              loading
                  ? 'Đang tải thông báo…'
                  : 'Chưa có thông báo trong 7 ngày qua',
              style: AppTextStyles.body.copyWith(color: AppColors.inkMuted),
            ),
          ]),
        ),
      ]);
}

/// Fades and slides its child up once, after [delay]; instant under reduced motion.
class _Entrance extends StatefulWidget {
  const _Entrance({super.key, required this.delay, required this.child});

  final Duration delay;
  final Widget child;

  @override
  State<_Entrance> createState() => _EntranceState();
}

class _EntranceState extends State<_Entrance>
    with SingleTickerProviderStateMixin {
  late final _controller = AnimationController(
      vsync: this, duration: const Duration(milliseconds: 320));
  late final _curve =
      CurvedAnimation(parent: _controller, curve: Curves.easeOutCubic);
  late final _offset =
      Tween(begin: const Offset(0, .15), end: Offset.zero).animate(_curve);
  Timer? _timer;
  bool _started = false;

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    if (_started) return;
    _started = true;
    if (MediaQuery.disableAnimationsOf(context)) {
      _controller.value = 1;
      return;
    }
    _timer = Timer(widget.delay, () {
      if (mounted) unawaited(_controller.forward());
    });
  }

  @override
  void dispose() {
    _timer?.cancel();
    _curve.dispose();
    _controller.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => FadeTransition(
        opacity: _curve,
        child: SlideTransition(position: _offset, child: widget.child),
      );
}

class _InboxCard extends StatefulWidget {
  const _InboxCard({
    required this.item,
    required this.read,
    required this.today,
    required this.minHeight,
    required this.onTap,
  });

  final InboxItem item;
  final bool read;
  final DateTime today;
  final double minHeight;
  final VoidCallback onTap;

  @override
  State<_InboxCard> createState() => _InboxCardState();
}

class _InboxCardState extends State<_InboxCard> {
  bool _pressed = false;

  @override
  Widget build(BuildContext context) {
    final item = widget.item;
    final read = widget.read;
    final dose = item.dose;
    final (icon, ink, background, title) = switch (item.kind) {
      InboxKind.due => (
          Icons.alarm,
          ReminderPalette.teal,
          ReminderPalette.surfaceTint,
          'Đến giờ uống ${dose.medicationName}',
        ),
      InboxKind.missed => (
          Icons.error_outline,
          ReminderPalette.missed,
          ReminderPalette.missedBackground,
          'Bỏ lỡ liều ${dose.medicationName}',
        ),
      InboxKind.done => (
          Icons.check_circle_outline,
          ReminderPalette.success,
          ReminderPalette.successBackground,
          'Đã uống ${dose.medicationName}',
        ),
    };
    final when =
        '${HistoryFormat.time(dose.scheduledAt)} · ${HistoryFormat.shortDay(HistoryFormat.today(dose.scheduledAt), reference: widget.today)}';
    final fade = _motion(context, 220);
    return Semantics(
      button: true,
      label: '${read ? 'Đã đọc' : 'Chưa đọc'}, $title, $when',
      child: ExcludeSemantics(
        child: AnimatedScale(
          scale: _pressed ? .97 : 1,
          duration: _motion(context, 120),
          curve: Curves.easeOut,
          // Chưa đọc (xám nhạt) → đã đọc (trắng, nổi nhẹ): nền và bóng đổi mượt.
          child: TweenAnimationBuilder<Color?>(
            tween: ColorTween(end: read ? _readColor : _unreadColor),
            duration: fade,
            curve: Curves.easeOut,
            builder: (context, color, child) => Material(
              key: ValueKey('inbox-${item.id}'),
              color: color,
              elevation: read ? 1.5 : 0,
              shadowColor: Colors.black.withValues(alpha: .12),
              animationDuration: fade,
              borderRadius: BorderRadius.circular(18),
              clipBehavior: Clip.antiAlias,
              child: child,
            ),
            child: InkWell(
              onTap: widget.onTap,
              onHighlightChanged: (pressed) =>
                  setState(() => _pressed = pressed),
              child: ConstrainedBox(
                constraints: BoxConstraints(minHeight: widget.minHeight),
                child: Padding(
                  padding:
                      const EdgeInsets.symmetric(horizontal: 16, vertical: 6),
                  child: Row(children: [
                    Container(
                      width: 44,
                      height: 44,
                      decoration: BoxDecoration(
                        color: background,
                        shape: BoxShape.circle,
                      ),
                      child: Icon(icon, color: ink),
                    ),
                    const SizedBox(width: 14),
                    Expanded(
                      child: Column(
                        mainAxisSize: MainAxisSize.min,
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(
                            title,
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style: AppTextStyles.bodyStrong.copyWith(
                              fontWeight:
                                  read ? FontWeight.w500 : FontWeight.w700,
                              color: read ? AppColors.inkMuted : AppColors.ink,
                            ),
                          ),
                          const SizedBox(height: 2),
                          Text(when,
                              style: AppTextStyles.caption
                                  .copyWith(color: AppColors.inkMuted)),
                        ],
                      ),
                    ),
                    AnimatedSwitcher(
                      duration: fade,
                      transitionBuilder: (child, animation) => ScaleTransition(
                        scale: animation,
                        child: FadeTransition(opacity: animation, child: child),
                      ),
                      child: read
                          ? const SizedBox(key: ValueKey('read'), width: 10)
                          : Container(
                              key: const Key('inbox-unread-dot'),
                              width: 10,
                              height: 10,
                              margin: const EdgeInsets.only(left: 8),
                              decoration: BoxDecoration(
                                color: ink,
                                shape: BoxShape.circle,
                              ),
                            ),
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

/// Home bell: opens "Thông báo"; a red dot marks unread reminders.
class InboxBellButton extends StatelessWidget {
  const InboxBellButton(
      {super.key, required this.icon, required this.onPressed});

  final Widget icon;
  final VoidCallback onPressed;

  @override
  Widget build(BuildContext context) {
    final inbox = NotificationInboxScope.maybeOf(context);
    final history = context
        .dependOnInheritedWidgetOfExactType<AdherenceHistoryScope>()
        ?.notifier;
    if (inbox != null) unawaited(inbox.load());
    final unread =
        inbox?.unreadCount(inboxItemsOf(history, DateTime.now())) ?? 0;
    return Material(
      color: Colors.white,
      shape: const CircleBorder(),
      child: IconButton(
        key: const Key('home-notification-bell'),
        tooltip: unread > 0 ? 'Thông báo, $unread chưa đọc' : 'Thông báo',
        onPressed: onPressed,
        icon: Badge(
          key: const Key('home-notification-badge'),
          isLabelVisible: unread > 0,
          smallSize: 9,
          backgroundColor: ReminderPalette.missed,
          child: icon,
        ),
      ),
    );
  }
}
