/// Deep-link actions supported for Simple Mode (`drugtime://simple-mode`, `drugtime://reminder`).
sealed class SimpleModeLink {
  const SimpleModeLink();

  static SimpleModeLink? parse(Uri? uri) {
    if (uri == null || uri.scheme != 'drugtime') return null;
    if (uri.host == 'simple-mode') return const SimpleModeHomeLink();
    if (uri.host == 'reminder') {
      final scheduleId = int.tryParse(uri.queryParameters['schedule_id'] ?? '');
      final rawAt = uri.queryParameters['scheduled_at'];
      final scheduledAt = rawAt == null ? null : DateTime.tryParse(rawAt);
      if (scheduleId == null ||
          scheduleId <= 0 ||
          scheduledAt == null ||
          !scheduledAt.isUtc) {
        return null;
      }
      return SimpleModeReminderLink(
        scheduleId: scheduleId,
        scheduledAt: scheduledAt,
      );
    }
    return null;
  }
}

class SimpleModeHomeLink extends SimpleModeLink {
  const SimpleModeHomeLink();
}

class SimpleModeReminderLink extends SimpleModeLink {
  const SimpleModeReminderLink({
    required this.scheduleId,
    required this.scheduledAt,
  });

  final int scheduleId;
  final DateTime scheduledAt;
}
