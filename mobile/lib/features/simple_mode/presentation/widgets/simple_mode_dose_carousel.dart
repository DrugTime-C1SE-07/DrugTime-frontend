import 'package:flutter/material.dart';

import '../../../../app/theme/simple_mode_theme.dart';
import '../../../adherence_history/domain/entities/adherence_history.dart';
import '../../../adherence_history/presentation/utils/adherence_history_format.dart';
import '../../../home/presentation/widgets/home_dose_timeline.dart';
import '../../domain/simple_mode_next_dose.dart';
import 'simple_mode_scaling.dart';

class SimpleModeDoseCarousel extends StatefulWidget {
  const SimpleModeDoseCarousel({
    super.key,
    required this.doses,
    required this.nextDose,
    required this.saving,
    required this.onConfirm,
  }) : assert(doses.length > 0);

  final List<SimpleModeNextDose> doses;
  final HistoryDose? nextDose;
  final bool saving;
  final ValueChanged<SimpleModeNextDose> onConfirm;

  @override
  State<SimpleModeDoseCarousel> createState() => _SimpleModeDoseCarouselState();
}

class _SimpleModeDoseCarouselState extends State<SimpleModeDoseCarousel> {
  (int, DateTime)? _selection;
  double _drag = 0;

  static (int, DateTime) _key(HistoryDose dose) =>
      (dose.scheduleId, dose.scheduledAt.toUtc());

  int _selectedIndex() {
    final preferred =
        _selection ?? (widget.nextDose == null ? null : _key(widget.nextDose!));
    final index =
        widget.doses.indexWhere((card) => _key(card.dose) == preferred);
    return index < 0 ? 0 : index;
  }

  @override
  void didUpdateWidget(covariant SimpleModeDoseCarousel oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (!widget.doses.any((card) => _key(card.dose) == _selection)) {
      _selection = null;
    }
  }

  void _move(int offset) {
    final index = _selectedIndex() + offset;
    if (index < 0 || index >= widget.doses.length) return;
    setState(() => _selection = _key(widget.doses[index].dose));
  }

  @override
  Widget build(BuildContext context) {
    final index = _selectedIndex();
    final card = widget.doses[index];
    final dose = card.dose;
    final isNext =
        _key(dose) == (widget.nextDose == null ? null : _key(widget.nextDose!));
    final canBrowse = widget.doses.length > 1;
    final status = dose.status;
    final enabled = card.canConfirm && !widget.saving;
    final caption = card.isPendingSync
        ? 'Đang chờ đồng bộ'
        : status != HistoryDoseStatus.pending
            ? status.label
            : isNext
                ? 'Liều tiếp theo'
                : 'Giờ uống';
    final buttonLabel = card.isPendingSync
        ? 'Đã lưu · Đang chờ đồng bộ'
        : widget.saving && card.canConfirm
            ? 'Đang ghi nhận…'
            : status != HistoryDoseStatus.pending
                ? status.label
                : card.canConfirm
                    ? 'Đã uống'
                    : 'Chưa đến giờ uống';
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        GestureDetector(
          key: const Key('simple-mode-dose-carousel'),
          behavior: HitTestBehavior.opaque,
          onHorizontalDragStart: canBrowse ? (_) => _drag = 0 : null,
          onHorizontalDragUpdate:
              canBrowse ? (event) => _drag += event.primaryDelta ?? 0 : null,
          onHorizontalDragEnd: canBrowse
              ? (_) {
                  if (_drag.abs() >= 24) _move(_drag > 0 ? 1 : -1);
                }
              : null,
          child: DecoratedBox(
            decoration: BoxDecoration(
              color: SimpleModeColors.brandTint,
              borderRadius: BorderRadius.circular(24),
              border: Border.all(color: SimpleModeColors.surface, width: 2),
            ),
            child: Padding(
              padding: const EdgeInsets.all(16),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  Text(caption,
                      style: SimpleModeTextStyles.bodyStrong.copyWith(
                        color: SimpleModeColors.brand,
                      )),
                  Text(
                    HistoryFormat.time(dose.scheduledAt),
                    style: SimpleModeTextStyles.display.copyWith(
                      fontSize: 38,
                      fontFeatures: const [FontFeature.tabularFigures()],
                    ),
                  ),
                  const Divider(color: Color(0xFFB2D3CE), height: 22),
                  Row(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      DoseIcon(medication: medicationOfDose(context, dose)),
                      const SizedBox(width: 12),
                      Expanded(
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Text(dose.medicationName,
                                style: SimpleModeTextStyles.title
                                    .copyWith(fontSize: 26)),
                            Text('${card.dosageText} · ${card.mealText}',
                                style: SimpleModeTextStyles.heading.copyWith(
                                  color: SimpleModeColors.inkMuted,
                                  fontWeight: FontWeight.w500,
                                )),
                          ],
                        ),
                      ),
                    ],
                  ),
                  const SizedBox(height: 16),
                  SimpleModeActionButton(
                    key: const Key('simple-mode-confirm-button'),
                    label: buttonLabel,
                    icon: card.isPendingSync
                        ? Icons.cloud_done_outlined
                        : Icons.check,
                    foregroundColor: enabled
                        ? SimpleModeColors.onBrand
                        : SimpleModeColors.inkMuted,
                    onPressed: enabled ? () => widget.onConfirm(card) : null,
                  ),
                ],
              ),
            ),
          ),
        ),
        if (canBrowse)
          Row(
            mainAxisAlignment: MainAxisAlignment.spaceBetween,
            children: [
              IconButton(
                key: const Key('simple-mode-previous-dose'),
                tooltip: 'Liều trước',
                onPressed: index == 0 ? null : () => _move(-1),
                icon: const Icon(Icons.chevron_left),
              ),
              Flexible(
                child: Text('${index + 1} / ${widget.doses.length}',
                    style: SimpleModeTextStyles.bodyStrong),
              ),
              IconButton(
                key: const Key('simple-mode-next-dose'),
                tooltip: 'Liều tiếp theo',
                onPressed:
                    index == widget.doses.length - 1 ? null : () => _move(1),
                icon: const Icon(Icons.chevron_right),
              ),
            ],
          ),
      ],
    );
  }
}
