import 'dart:async';

import 'package:flutter/material.dart';

import '../../../../core/storage/local_db/local_models.dart';
import '../../../home/presentation/home_schedule_controller.dart';
import '../../../medication/domain/entities/medication.dart';
import '../../domain/entities/adherence_history.dart';
import '../utils/adherence_history_format.dart';
import '../widgets/dose_timeline_rail.dart';
import '../widgets/history_motion.dart';

/// Màn hình S09d · Chi tiết liều dùng theo chuẩn Figma Prototype_DrugTime (node-id=74-7713)
class DoseDetailScreen extends StatefulWidget {
  const DoseDetailScreen({
    super.key,
    required this.dose,
    required this.asOf,
    this.schedule,
    this.medication,
    this.recentDoses = const [],
    this.note,
    this.canConfirm,
    this.onConfirm,
  });

  final HistoryDose dose;
  final DateTime asOf;
  final LocalMedicationSchedule? schedule;
  final Medication? medication;
  final List<HistoryDose> recentDoses;
  final String? note;
  final bool? canConfirm;
  final FutureOr<bool> Function()? onConfirm;

  @override
  State<DoseDetailScreen> createState() => _DoseDetailScreenState();
}

class _DoseDetailScreenState extends State<DoseDetailScreen> {
  late bool _confirmed;
  bool _submitting = false;

  @override
  void initState() {
    super.initState();
    _confirmed = widget.dose.status == HistoryDoseStatus.taken ||
        widget.dose.status == HistoryDoseStatus.late;
  }

  bool get _effectiveCanConfirm {
    if (_confirmed) return false;
    if (widget.canConfirm case final explicit?) return explicit;
    return widget.onConfirm != null &&
        HomeScheduleController.canConfirm(widget.dose, widget.asOf);
  }

  Future<void> _handleConfirm() async {
    if (_submitting || !_effectiveCanConfirm) return;
    final callback = widget.onConfirm;
    if (callback == null) return;
    setState(() => _submitting = true);
    var success = false;
    try {
      success = await callback();
    } catch (_) {
      success = false;
    }
    if (!mounted) return;
    final messenger = ScaffoldMessenger.of(context)..hideCurrentSnackBar();
    if (success) {
      setState(() {
        _submitting = false;
        _confirmed = true;
      });
      messenger.showSnackBar(
        SnackBar(
          content: Text('Đã xác nhận uống liều ${widget.dose.medicationName}'),
          backgroundColor: const Color(0xFF01554F),
          duration: const Duration(seconds: 2),
        ),
      );
    } else {
      setState(() => _submitting = false);
      messenger.showSnackBar(
        const SnackBar(
          content: Text('Chưa ghi nhận được liều. Vui lòng thử lại.'),
          duration: Duration(seconds: 3),
        ),
      );
    }
  }

  String _formatAmount(double amount) {
    if (amount == amount.roundToDouble()) return '${amount.toInt()}';
    return amount.toString().replaceAll('.', ',');
  }

  String _heroSubtitle() {
    final med = widget.medication;
    final sched = widget.schedule;
    if (med != null) {
      final dosePart = '${_formatAmount(med.dosePerIntake)} ${med.unit}';
      return '$dosePart · ${med.timing.label}';
    }
    if (sched != null) {
      final dosePart = '${sched.quantityPerDose} viên';
      final strength = sched.strengthText?.trim();
      if (strength != null && strength.isNotEmpty) {
        return '$dosePart · $strength';
      }
      return dosePart;
    }
    return 'Theo lịch nhắc';
  }

  String _instructionText() {
    final med = widget.medication;
    if (med != null) return med.timing.label;
    final dosageForm = widget.schedule?.dosageForm?.trim();
    if (dosageForm != null && dosageForm.isNotEmpty) return dosageForm;
    return 'Theo chỉ định';
  }

  String? _strengthText() {
    final medStrength = widget.medication?.strength.trim();
    if (medStrength != null && medStrength.isNotEmpty) return medStrength;
    final schedStrength = widget.schedule?.strengthText?.trim();
    if (schedStrength != null && schedStrength.isNotEmpty) return schedStrength;
    return null;
  }

  String _recentDayLabel(DateTime scheduledAt) {
    final targetDay = HistoryFormat.today(scheduledAt);
    final refDay = HistoryFormat.today(widget.asOf);
    if (targetDay == refDay) return 'Hôm nay';
    if (targetDay == refDay.subtract(const Duration(days: 1))) {
      return 'Hôm qua';
    }
    return HistoryFormat.shortDay(targetDay, reference: refDay);
  }

  @override
  Widget build(BuildContext context) {
    final dose = widget.dose;
    final scheduledTime = HistoryFormat.time(dose.scheduledAt);
    final upcoming = dose.status == HistoryDoseStatus.pending &&
        dose.scheduledAt.isAfter(widget.asOf);
    final strength = _strengthText();
    final noteText = widget.note?.trim();
    final recent = widget.recentDoses.take(5).toList(growable: false);
    final showConfirmButton = _confirmed || _effectiveCanConfirm;

    return Scaffold(
      backgroundColor: const Color(0xFFFCFCFC),
      appBar: AppBar(
        backgroundColor: const Color(0xFFFCFCFC),
        surfaceTintColor: Colors.transparent,
        elevation: 0,
        centerTitle: true,
        leadingWidth: 72,
        leading: Padding(
          padding: const EdgeInsets.only(left: 20),
          child: Center(
            child: Container(
              width: 40,
              height: 40,
              decoration: const BoxDecoration(
                color: Color(0xFFE7F3F1),
                shape: BoxShape.circle,
              ),
              child: IconButton(
                padding: EdgeInsets.zero,
                icon: const Icon(
                  Icons.chevron_left,
                  color: Color(0xFF01554F),
                  size: 24,
                ),
                onPressed: () => Navigator.maybePop(context),
              ),
            ),
          ),
        ),
        title: const Text(
          'Chi tiết liều dùng',
          style: TextStyle(
            fontSize: 18,
            fontWeight: FontWeight.w700,
            color: Color(0xFF211D1D),
          ),
        ),
      ),
      body: SafeArea(
        child: ListView(
          padding: const EdgeInsets.fromLTRB(20, 8, 20, 24),
          children: [
                  // 1. Hero Medication Card
                  HeroMode(
                    enabled: HistoryMotion.enabled(context),
                    child: Hero(
                      tag: DoseHeroTag(dose.scheduleId, dose.scheduledAt),
                      child: Material(
                        type: MaterialType.transparency,
                        child: Container(
                          width: double.infinity,
                          padding: const EdgeInsets.all(20),
                          decoration: BoxDecoration(
                            color: const Color(0xFFE7F3F1),
                            borderRadius: BorderRadius.circular(16),
                          ),
                          child: Column(
                            mainAxisSize: MainAxisSize.min,
                            children: [
                              Container(
                                width: 56,
                                height: 56,
                                decoration: BoxDecoration(
                                  color: const Color(0xFFFFE8D6),
                                  borderRadius: BorderRadius.circular(14),
                                ),
                                child: const Icon(
                                  Icons.medication_outlined,
                                  color: Color(0xFFD97706),
                                  size: 32,
                                ),
                              ),
                              const SizedBox(height: 12),
                              Text(
                                dose.medicationName,
                                style: const TextStyle(
                                  fontSize: 18,
                                  fontWeight: FontWeight.w700,
                                  color: Color(0xFF211D1D),
                                ),
                                textAlign: TextAlign.center,
                              ),
                              const SizedBox(height: 4),
                              Text(
                                _heroSubtitle(),
                                style: const TextStyle(
                                  fontSize: 14,
                                  color: Color(0xFF5B6169),
                                ),
                                textAlign: TextAlign.center,
                              ),
                              const SizedBox(height: 12),
                              _buildStatusChip(dose, scheduledTime, upcoming),
                            ],
                          ),
                        ),
                      ),
                    ),
                  ),
                  const SizedBox(height: 20),

                  // 2. Section: THÔNG TIN LIỀU DÙNG
                  const Text(
                    'THÔNG TIN LIỀU DÙNG',
                    style: TextStyle(
                      fontSize: 13,
                      fontWeight: FontWeight.w700,
                      letterSpacing: 0.5,
                      color: Color(0xFF254A45),
                    ),
                  ),
                  const SizedBox(height: 8),
                  Container(
                    decoration: BoxDecoration(
                      color: Colors.white,
                      borderRadius: BorderRadius.circular(16),
                      border: Border.all(color: const Color(0xFFE4E4E1)),
                    ),
                    child: Column(
                      children: [
                        Padding(
                          padding: const EdgeInsets.symmetric(
                            horizontal: 16,
                            vertical: 14,
                          ),
                          child: Row(
                            children: [
                              const Icon(
                                Icons.access_time,
                                size: 20,
                                color: Color(0xFF5B6169),
                              ),
                              const SizedBox(width: 10),
                              const Expanded(
                                child: Text(
                                  'Giờ theo lịch',
                                  style: TextStyle(
                                    fontSize: 14,
                                    color: Color(0xFF211D1D),
                                  ),
                                ),
                              ),
                              Text(
                                scheduledTime,
                                style: const TextStyle(
                                  fontSize: 14,
                                  fontWeight: FontWeight.w700,
                                  color: Color(0xFF211D1D),
                                ),
                              ),
                            ],
                          ),
                        ),
                        const Divider(height: 1, color: Color(0xFFE4E4E1)),
                        Padding(
                          padding: const EdgeInsets.symmetric(
                            horizontal: 16,
                            vertical: 14,
                          ),
                          child: Row(
                            children: [
                              const Icon(
                                Icons.restaurant_outlined,
                                size: 20,
                                color: Color(0xFF5B6169),
                              ),
                              const SizedBox(width: 10),
                              const Expanded(
                                child: Text(
                                  'Hướng dẫn dùng',
                                  style: TextStyle(
                                    fontSize: 14,
                                    color: Color(0xFF211D1D),
                                  ),
                                ),
                              ),
                              Flexible(
                                child: Text(
                                  _instructionText(),
                                  textAlign: TextAlign.end,
                                  style: const TextStyle(
                                    fontSize: 14,
                                    fontWeight: FontWeight.w700,
                                    color: Color(0xFF211D1D),
                                  ),
                                ),
                              ),
                            ],
                          ),
                        ),
                        if (strength != null) ...[
                          const Divider(height: 1, color: Color(0xFFE4E4E1)),
                          Padding(
                            padding: const EdgeInsets.symmetric(
                              horizontal: 16,
                              vertical: 14,
                            ),
                            child: Row(
                              children: [
                                const Icon(
                                  Icons.science_outlined,
                                  size: 20,
                                  color: Color(0xFF5B6169),
                                ),
                                const SizedBox(width: 10),
                                const Expanded(
                                  child: Text(
                                    'Hàm lượng',
                                    style: TextStyle(
                                      fontSize: 14,
                                      color: Color(0xFF211D1D),
                                    ),
                                  ),
                                ),
                                Text(
                                  strength,
                                  style: const TextStyle(
                                    fontSize: 14,
                                    fontWeight: FontWeight.w700,
                                    color: Color(0xFF211D1D),
                                  ),
                                ),
                              ],
                            ),
                          ),
                        ],
                      ],
                    ),
                  ),
                  const SizedBox(height: 20),

                  // 3. Section: GHI CHÚ
                  const Text(
                    'GHI CHÚ',
                    style: TextStyle(
                      fontSize: 13,
                      fontWeight: FontWeight.w700,
                      letterSpacing: 0.5,
                      color: Color(0xFF254A45),
                    ),
                  ),
                  const SizedBox(height: 8),
                  Container(
                    width: double.infinity,
                    padding: const EdgeInsets.all(16),
                    decoration: BoxDecoration(
                      color: Colors.white,
                      borderRadius: BorderRadius.circular(16),
                      border: Border.all(color: const Color(0xFFE4E4E1)),
                    ),
                    child: Row(
                      children: [
                        Icon(
                          Icons.description_outlined,
                          size: 20,
                          color: noteText != null && noteText.isNotEmpty
                              ? const Color(0xFF01554F)
                              : const Color(0xFFA6A6A6),
                        ),
                        const SizedBox(width: 10),
                        Expanded(
                          child: Text(
                            noteText != null && noteText.isNotEmpty
                                ? noteText
                                : 'Chưa có ghi chú cho liều này',
                            style: TextStyle(
                              fontSize: 13,
                              color: noteText != null && noteText.isNotEmpty
                                  ? const Color(0xFF211D1D)
                                  : const Color(0xFFA6A6A6),
                            ),
                          ),
                        ),
                      ],
                    ),
                  ),
                  const SizedBox(height: 20),

                  // 4. Section: LỊCH SỬ GẦN ĐÂY
                  const Text(
                    'LỊCH SỬ GẦN ĐÂY',
                    style: TextStyle(
                      fontSize: 13,
                      fontWeight: FontWeight.w700,
                      letterSpacing: 0.5,
                      color: Color(0xFF254A45),
                    ),
                  ),
                  const SizedBox(height: 8),
                  Container(
                    decoration: BoxDecoration(
                      color: Colors.white,
                      borderRadius: BorderRadius.circular(16),
                      border: Border.all(color: const Color(0xFFE4E4E1)),
                    ),
                    child: recent.isEmpty
                        ? const Padding(
                            key: Key('dose-recent-history-empty'),
                            padding: EdgeInsets.all(16),
                            child: Row(
                              children: [
                                Icon(
                                  Icons.history,
                                  size: 20,
                                  color: Color(0xFFA6A6A6),
                                ),
                                SizedBox(width: 10),
                                Expanded(
                                  child: Text(
                                    'Chưa có lịch sử gần đây',
                                    style: TextStyle(
                                      fontSize: 13,
                                      color: Color(0xFFA6A6A6),
                                    ),
                                  ),
                                ),
                              ],
                            ),
                          )
                        : Column(
                            children: [
                              for (int i = 0; i < recent.length; i++) ...[
                                _buildRecentRow(recent[i]),
                                if (i < recent.length - 1)
                                  const Divider(
                                    height: 1,
                                    color: Color(0xFFE4E4E1),
                                  ),
                              ],
                            ],
                          ),
                  ),
          ],
        ),
      ),
      // Bottom CTA (chỉ hiện khi có quyền xác nhận trong cửa sổ hoặc đã xác nhận)
      bottomNavigationBar: showConfirmButton
          ? SafeArea(
              top: false,
              child: Container(
                padding: const EdgeInsets.fromLTRB(20, 12, 20, 16),
                decoration: BoxDecoration(
                  color: Colors.white,
                  boxShadow: [
                    BoxShadow(
                      color: Colors.black.withValues(alpha: 0.05),
                      blurRadius: 10,
                      offset: const Offset(0, -4),
                    ),
                  ],
                ),
                child: SizedBox(
                  width: double.infinity,
                  height: 50,
                  child: FilledButton.icon(
                    key: const Key('dose-confirm-button'),
                    style: FilledButton.styleFrom(
                      backgroundColor: _confirmed
                          ? const Color(0xFF16A34A)
                          : const Color(0xFF01554F),
                      shape: RoundedRectangleBorder(
                        borderRadius: BorderRadius.circular(16),
                      ),
                    ),
                    onPressed:
                        (_confirmed || _submitting) ? null : _handleConfirm,
                    icon: _submitting
                        ? const SizedBox(
                            width: 18,
                            height: 18,
                            child: CircularProgressIndicator(
                              strokeWidth: 2,
                              color: Colors.white,
                            ),
                          )
                        : const Icon(Icons.check, size: 20),
                    label: Text(
                      _confirmed
                          ? 'Đã xác nhận uống'
                          : _submitting
                              ? 'Đang ghi nhận…'
                              : '✓ Xác nhận đã uống',
                      style: const TextStyle(
                        fontSize: 15,
                        fontWeight: FontWeight.w700,
                      ),
                    ),
                  ),
                ),
              ),
            )
          : null,
    );
  }

  Widget _buildRecentRow(HistoryDose item) {
    final timeStr = HistoryFormat.time(item.scheduledAt);
    final title = '${_recentDayLabel(item.scheduledAt)} · $timeStr';
    final (IconData icon, Color color, String subtitle) = switch (item.status) {
      HistoryDoseStatus.taken => (
          Icons.check_circle_outline,
          const Color(0xFF16A34A),
          item.takenAt != null
              ? 'Đã uống lúc ${HistoryFormat.time(item.takenAt!)}'
              : 'Đã uống đúng giờ',
        ),
      HistoryDoseStatus.late => (
          Icons.schedule,
          const Color(0xFFD97706),
          item.takenAt != null
              ? 'Uống trễ lúc ${HistoryFormat.time(item.takenAt!)}'
              : 'Uống trễ',
        ),
      HistoryDoseStatus.missed => (
          Icons.cancel_outlined,
          const Color(0xFFDC2626),
          'Bỏ lỡ liều',
        ),
      HistoryDoseStatus.pending => (
          Icons.access_time,
          const Color(0xFFD97706),
          'Đang chờ xác nhận',
        ),
      HistoryDoseStatus.unverified => (
          Icons.help_outline,
          const Color(0xFF5B6169),
          'Chưa xác minh',
        ),
    };
    return _RecentHistoryRow(
      icon: icon,
      iconColor: color,
      title: title,
      subtitle: subtitle,
      subtitleColor: color,
    );
  }

  Widget _buildStatusChip(
      HistoryDose dose, String scheduledTime, bool upcoming) {
    if (_confirmed) {
      final timeLabel = dose.takenAt != null
          ? HistoryFormat.time(dose.takenAt!)
          : scheduledTime;
      final isLate = dose.status == HistoryDoseStatus.late;
      return Container(
        padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 6),
        decoration: BoxDecoration(
          color: isLate ? const Color(0xFFFEF3E2) : const Color(0xFFE8F7EE),
          borderRadius: BorderRadius.circular(9999),
          border: Border.all(
            color: isLate ? const Color(0xFFFDE68A) : const Color(0xFFB7E4C7),
          ),
        ),
        child: Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            Icon(
              Icons.check_circle,
              size: 16,
              color: isLate ? const Color(0xFFD97706) : const Color(0xFF16A34A),
            ),
            const SizedBox(width: 6),
            Text(
              isLate ? 'Uống trễ lúc $timeLabel' : 'Đã uống lúc $timeLabel',
              style: TextStyle(
                fontSize: 13,
                fontWeight: FontWeight.w600,
                color:
                    isLate ? const Color(0xFFD97706) : const Color(0xFF16A34A),
              ),
            ),
          ],
        ),
      );
    }

    if (dose.status == HistoryDoseStatus.missed) {
      return Container(
        padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 6),
        decoration: BoxDecoration(
          color: const Color(0xFFFDECEC),
          borderRadius: BorderRadius.circular(9999),
          border: Border.all(color: const Color(0xFFFCA5A5)),
        ),
        child: Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            const Icon(Icons.error_outline, size: 16, color: Color(0xFFDC2626)),
            const SizedBox(width: 6),
            Text(
              'Bỏ lỡ · $scheduledTime',
              style: const TextStyle(
                fontSize: 13,
                fontWeight: FontWeight.w600,
                color: Color(0xFFDC2626),
              ),
            ),
          ],
        ),
      );
    }

    if (dose.status == HistoryDoseStatus.unverified) {
      return Container(
        padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 6),
        decoration: BoxDecoration(
          color: const Color(0xFFF2F1ED),
          borderRadius: BorderRadius.circular(9999),
          border: Border.all(color: const Color(0xFFE4E4E1)),
        ),
        child: Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            const Icon(Icons.help_outline, size: 16, color: Color(0xFF5B6169)),
            const SizedBox(width: 6),
            Text(
              'Chưa xác minh · $scheduledTime',
              style: const TextStyle(
                fontSize: 13,
                fontWeight: FontWeight.w600,
                color: Color(0xFF5B6169),
              ),
            ),
          ],
        ),
      );
    }

    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 6),
      decoration: BoxDecoration(
        color: const Color(0xFFFEF3E2),
        borderRadius: BorderRadius.circular(9999),
        border: Border.all(color: const Color(0xFFFDE68A)),
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          const Icon(Icons.access_time, size: 16, color: Color(0xFFD97706)),
          const SizedBox(width: 6),
          Text(
            upcoming
                ? 'Sắp tới · $scheduledTime'
                : 'Chưa uống · $scheduledTime',
            style: const TextStyle(
              fontSize: 13,
              fontWeight: FontWeight.w600,
              color: Color(0xFFD97706),
            ),
          ),
        ],
      ),
    );
  }
}

class _RecentHistoryRow extends StatelessWidget {
  const _RecentHistoryRow({
    required this.icon,
    required this.iconColor,
    required this.title,
    required this.subtitle,
    required this.subtitleColor,
  });

  final IconData icon;
  final Color iconColor;
  final String title;
  final String subtitle;
  final Color subtitleColor;

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 12),
      child: Row(
        children: [
          Icon(icon, size: 20, color: iconColor),
          const SizedBox(width: 12),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  title,
                  style: const TextStyle(
                    fontSize: 14,
                    fontWeight: FontWeight.w700,
                    color: Color(0xFF211D1D),
                  ),
                ),
                const SizedBox(height: 2),
                Text(
                  subtitle,
                  style: TextStyle(
                    fontSize: 12,
                    fontWeight: FontWeight.w500,
                    color: subtitleColor,
                  ),
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }
}
