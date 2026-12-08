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

/// "Thông báo": reminders that already fired, unread ones tinted and bold.
class NotificationInboxScreen extends StatefulWidget {
  const NotificationInboxScreen({super.key, this.clock});

  final DateTime Function()? clock;

  @override
  State<NotificationInboxScreen> createState() =>
      _NotificationInboxScreenState();
}

class _NotificationInboxScreenState extends State<NotificationInboxScreen> {
  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    unawaited(NotificationInboxScope.maybeOf(context)?.load());
    final history = AdherenceHistoryScope.read(context);
    if (history.history == null && !history.loading) unawaited(history.load());
  }

  @override
  Widget build(BuildContext context) {
    final history = AdherenceHistoryScope.of(context);
    final inbox = NotificationInboxScope.maybeOf(context);
    final now = (widget.clock ?? DateTime.now)();
    final items = inboxItemsOf(history, now);
    final unread = inbox?.unreadCount(items) ?? 0;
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
            ? ListView(children: [
                const SizedBox(height: 120),
                Center(
                  child: Text(
                    history.loading
                        ? 'Đang tải thông báo…'
                        : 'Chưa có thông báo trong 7 ngày qua',
                    style:
                        AppTextStyles.body.copyWith(color: AppColors.inkMuted),
                  ),
                ),
              ])
            : ListView.separated(
                padding: const EdgeInsets.fromLTRB(16, 12, 16, 24),
                itemCount: items.length,
                separatorBuilder: (_, __) => const SizedBox(height: 10),
                itemBuilder: (context, i) => _InboxCard(
                  item: items[i],
                  read: inbox?.isRead(items[i]) ?? false,
                  today: HistoryFormat.today(now),
                  onTap: () => unawaited(inbox?.markRead([items[i]])),
                ),
              ),
      ),
    );
  }
}

class _InboxCard extends StatelessWidget {
  const _InboxCard({
    required this.item,
    required this.read,
    required this.today,
    required this.onTap,
  });

  final InboxItem item;
  final bool read;
  final DateTime today;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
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
        '${HistoryFormat.time(dose.scheduledAt)} · ${HistoryFormat.shortDay(HistoryFormat.today(dose.scheduledAt), reference: today)}';
    return Semantics(
      button: true,
      label: '${read ? 'Đã đọc' : 'Chưa đọc'}, $title, $when',
      child: ExcludeSemantics(
        // Chưa đọc → đã đọc: nền đổi màu mượt 180ms (viền đã được Material tự nội suy).
        child: TweenAnimationBuilder<Color?>(
          tween: ColorTween(
              end: read ? ReminderPalette.surface : ReminderPalette.header),
          duration: MediaQuery.disableAnimationsOf(context)
              ? Duration.zero
              : const Duration(milliseconds: 180),
          curve: Curves.easeOut,
          builder: (context, color, child) => Material(
            key: ValueKey('inbox-${item.id}'),
            color: color,
            animationDuration: MediaQuery.disableAnimationsOf(context)
                ? Duration.zero
                : const Duration(milliseconds: 180),
            shape: RoundedRectangleBorder(
              borderRadius: BorderRadius.circular(16),
              side: BorderSide(
                color:
                    read ? ReminderPalette.outline : ink.withValues(alpha: .35),
              ),
            ),
            clipBehavior: Clip.antiAlias,
            child: InkWell(
              onTap: onTap,
              child: Padding(
                padding: const EdgeInsets.all(14),
                child: Row(children: [
                  Container(
                    width: 42,
                    height: 42,
                    decoration: BoxDecoration(
                      color: background,
                      borderRadius: BorderRadius.circular(12),
                    ),
                    child: Icon(icon, color: ink),
                  ),
                  const SizedBox(width: 12),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          title,
                          maxLines: 2,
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
                  if (!read)
                    Container(
                      key: const Key('inbox-unread-dot'),
                      width: 10,
                      height: 10,
                      margin: const EdgeInsets.only(left: 8),
                      decoration: BoxDecoration(
                        color: ink,
                        shape: BoxShape.circle,
                      ),
                    ),
                ]),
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
