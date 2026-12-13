import 'dart:async';

import 'package:flutter/material.dart';

import '../../../../app/theme/simple_mode_theme.dart';
import '../../../adherence_history/presentation/utils/adherence_history_format.dart';
import '../../../reminder/domain/entities/dose_reminder.dart';
import '../../../reminder/presentation/state/dose_reminder_controller.dart';
import '../../../reminder/presentation/widgets/reminder_mascot.dart';
import '../widgets/simple_mode_feedback.dart';
import '../widgets/simple_mode_scaling.dart';

/// Simplified reminder confirmation screen opened from notifications or deep links.
class SimpleModeReminderScreen extends StatefulWidget {
  const SimpleModeReminderScreen({
    super.key,
    required this.arguments,
    this.feedback,
    this.autoConfirmOnOpen = false,
  });

  final DoseReminderRouteArguments arguments;
  final SimpleModeFeedback? feedback;
  final bool autoConfirmOnOpen;

  @override
  State<SimpleModeReminderScreen> createState() =>
      _SimpleModeReminderScreenState();
}

class _SimpleModeReminderScreenState extends State<SimpleModeReminderScreen> {
  late final DoseReminderController _controller = DoseReminderController(
    group: widget.arguments.group,
    outbox: widget.arguments.outbox,
    scheduler: widget.arguments.scheduler,
    clock: widget.arguments.clock,
  )..addListener(_onChanged);
  Timer? _closeTimer;

  SimpleModeFeedback get _feedback =>
      widget.feedback ?? const SystemSimpleModeFeedback();

  @override
  void initState() {
    super.initState();
    unawaited(widget.arguments.alarm?.start(
      isManualCaregiverReminder: widget.arguments.sender != null,
    ));
    if (widget.autoConfirmOnOpen) {
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (mounted) unawaited(_confirm());
      });
    }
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
      _closeTimer = Timer(ReminderMascot.celebrateDuration, _autoClose);
    }
  }

  /// Đã uống đủ: tự đóng như màn nhắc thường (AC5, tối đa 5 giây).
  void _autoClose() {
    if (!mounted || ModalRoute.of(context)?.isCurrent == false) return;
    Navigator.of(context).pop(DoseReminderResult.confirmed);
  }

  Future<void> _confirm() async {
    unawaited(widget.arguments.alarm?.stop());
    final group = widget.arguments.group;
    final ok = group.hasMultipleItems
        ? await _controller.confirmAll()
        : await _controller.confirmItem(group.items.first);
    if (ok) {
      await _feedback.confirmSuccess();
    } else {
      await _feedback.confirmError();
    }
  }

  @override
  Widget build(BuildContext context) {
    final group = widget.arguments.group;
    final first = group.items.first;
    final timeStr = HistoryFormat.time(group.scheduledAt);
    final sender = widget.arguments.sender;
    final allConfirmed = _controller.allConfirmed;
    final busy = _controller.isBusy;
    final minH = SimpleModeScaling.scaledTapTarget(context);

    return Scaffold(
      backgroundColor: SimpleModeColors.canvas,
      body: SafeArea(
        child: SingleChildScrollView(
          padding: const EdgeInsets.all(SimpleModeSizes.spacingLg),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              DecoratedBox(
                decoration: BoxDecoration(
                  color: SimpleModeColors.brandTint,
                  borderRadius: BorderRadius.circular(12),
                ),
                child: Padding(
                  padding: const EdgeInsets.symmetric(
                    horizontal: SimpleModeSizes.spacingMd,
                    vertical: SimpleModeSizes.spacingSm,
                  ),
                  child: Row(
                    children: [
                      const Icon(
                        Icons.notifications_active_outlined,
                        size: SimpleModeSizes.iconSize,
                        color: SimpleModeColors.brand,
                      ),
                      const SizedBox(width: SimpleModeSizes.spacingSm),
                      Expanded(
                        child: Text(
                          sender == null
                              ? 'Đến giờ uống thuốc'
                              : '$sender nhắc bạn uống thuốc',
                          softWrap: true,
                          style: SimpleModeTextStyles.bodyStrong.copyWith(
                            color: SimpleModeColors.brand,
                          ),
                        ),
                      ),
                    ],
                  ),
                ),
              ),
              const SizedBox(height: SimpleModeSizes.spacingLg),
              SimpleModeContrastCard(
                backgroundColor: SimpleModeColors.surface,
                borderColor: SimpleModeColors.border,
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    Text(
                      timeStr,
                      style: SimpleModeTextStyles.display.copyWith(
                        fontSize: 40.0,
                        height: 1.2,
                        fontFeatures: const [FontFeature.tabularFigures()],
                        color: SimpleModeColors.ink,
                      ),
                    ),
                    const SizedBox(height: SimpleModeSizes.spacingSm),
                    Text(
                      first.medicationName,
                      softWrap: true,
                      style: SimpleModeTextStyles.title.copyWith(
                        color: SimpleModeColors.ink,
                      ),
                    ),
                    const SizedBox(height: SimpleModeSizes.spacingSm),
                    Text(
                      first.dosageText,
                      softWrap: true,
                      style: SimpleModeTextStyles.bodyStrong.copyWith(
                        color: SimpleModeColors.inkMuted,
                      ),
                    ),
                    if (group.hasMultipleItems) ...[
                      const SizedBox(height: SimpleModeSizes.spacingSm),
                      Text(
                        '+${group.items.length - 1} thuốc khác cùng giờ',
                        softWrap: true,
                        style: SimpleModeTextStyles.body.copyWith(
                          color: SimpleModeColors.inkMuted,
                        ),
                      ),
                    ],
                  ],
                ),
              ),
              if (allConfirmed || _controller.message != null) ...[
                const SizedBox(height: SimpleModeSizes.spacingMd),
                _buildFeedback(allConfirmed),
              ],
              const SizedBox(height: SimpleModeSizes.spacingLg),
              SimpleModeActionButton(
                key: const Key('simple-mode-reminder-confirm'),
                label: allConfirmed
                    ? 'Đã uống xong'
                    : busy
                        ? 'Đang ghi nhận…'
                        : group.hasMultipleItems
                            ? 'Đã uống cả ${group.items.length} thuốc'
                            : 'Đã uống',
                icon: Icons.check,
                onPressed: (busy || allConfirmed) ? null : _confirm,
              ),
              const SizedBox(height: SimpleModeSizes.spacingMd),
              OutlinedButton(
                key: const Key('simple-mode-reminder-close'),
                onPressed: busy
                    ? null
                    : () {
                        unawaited(widget.arguments.alarm?.stop());
                        Navigator.of(context).pop(
                          allConfirmed
                              ? DoseReminderResult.confirmed
                              : DoseReminderResult.skipped,
                        );
                      },
                style: OutlinedButton.styleFrom(
                  foregroundColor: SimpleModeColors.ink,
                  backgroundColor: SimpleModeColors.surface,
                  minimumSize: Size(SimpleModeSizes.minTapTarget, minH),
                  side: const BorderSide(
                    color: SimpleModeColors.border,
                    width: SimpleModeSizes.borderWidth,
                  ),
                ),
                child: Text(
                  'Đóng',
                  style: SimpleModeTextStyles.bodyStrong.copyWith(
                    color: SimpleModeColors.ink,
                  ),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }

  Widget _buildFeedback(bool allConfirmed) {
    final isError = !allConfirmed && _controller.message != null;
    final bg = isError ? SimpleModeColors.dangerBg : SimpleModeColors.safeBg;
    final fg = isError ? SimpleModeColors.danger : SimpleModeColors.safe;
    final text = isError ? _controller.message! : 'Đã ghi nhận đã uống!';

    return Semantics(
      liveRegion: true,
      child: SimpleModeContrastCard(
        key: const Key('simple-mode-reminder-feedback'),
        backgroundColor: bg,
        borderColor: fg,
        padding: const EdgeInsets.all(SimpleModeSizes.spacingMd),
        child: Row(
          children: [
            Icon(
              isError ? Icons.error_outline : Icons.check_circle_outline,
              size: SimpleModeSizes.iconSize,
              color: fg,
            ),
            const SizedBox(width: SimpleModeSizes.spacingSm),
            Expanded(
              child: Text(
                text,
                softWrap: true,
                style: SimpleModeTextStyles.bodyStrong.copyWith(color: fg),
              ),
            ),
          ],
        ),
      ),
    );
  }
}
