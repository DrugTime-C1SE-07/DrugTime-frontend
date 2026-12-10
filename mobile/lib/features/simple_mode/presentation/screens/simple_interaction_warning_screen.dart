import 'package:flutter/material.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';

import '../../../../app/theme/simple_mode_theme.dart';
import '../../../auth/presentation/state/auth_controller.dart';
import '../../../interaction_check/domain/entities/interaction_check_result.dart';
import '../../../medication/domain/entities/medication.dart';
import '../../../medication/presentation/state/medication_controller.dart';
import '../../../medication/presentation/widgets/medication_labels.dart';

String simpleMedicationSummary(Medication medication,
        {bool includeSchedule = true}) =>
    [
      if (medication.strength.isNotEmpty) medication.strength,
      '${formatQuantity(medication.dosePerIntake)} ${medication.unit}',
      if (includeSchedule && medication.frequency.isAsNeeded) 'Khi cần',
      if (includeSchedule && medication.times.isNotEmpty)
        medication.times.map((time) => time.format()).join(', '),
    ].join(' · ');

List<InteractionFinding> simpleMedicationFindings(
    InteractionCheckResult? result, Medication medication) {
  final catalogId = int.tryParse(medication.catalogId);
  if (result == null || catalogId == null) return const [];
  return result.interactions
      .where((item) =>
          item.medicationAId == catalogId || item.medicationBId == catalogId)
      .toList(growable: false);
}

String simpleFindingPair(InteractionFinding finding) =>
    '${finding.medicationAName ?? finding.ingredientAName} + '
    '${finding.medicationBName ?? finding.ingredientBName}';

/// Read from the current profile and discard snapshots when its medication
/// list is replaced or the signed-in account changes.
class SimpleInteractionLookup extends StatefulWidget {
  const SimpleInteractionLookup({super.key, required this.builder});

  final Widget Function(
          BuildContext, AsyncSnapshot<InteractionCheckResult>, VoidCallback)
      builder;

  @override
  State<SimpleInteractionLookup> createState() =>
      _SimpleInteractionLookupState();
}

class _SimpleInteractionLookupState extends State<SimpleInteractionLookup> {
  (String?, MedicationController?, List<Medication>?)? _request;
  Future<InteractionCheckResult>? _future;

  Future<InteractionCheckResult>? _check(
      String? patient, MedicationController? controller) {
    if (patient == null ||
        controller == null ||
        !controller.medications.any((item) => item.isActive)) {
      return null;
    }
    return controller.checkInteractions(
        patientId: patient, recordHistory: false);
  }

  @override
  Widget build(BuildContext context) {
    final auth = AuthScope.maybeOf(context);
    final patient =
        auth?.isAuthenticated == true ? auth?.currentSession?.userId : null;
    final controller = MedicationScope.maybeOf(context);
    final request = (patient, controller, controller?.medications);
    if (_request != request) {
      _request = request;
      _future = _check(patient, controller);
    }
    return FutureBuilder<InteractionCheckResult>(
      key: ObjectKey(_future),
      future: _future,
      builder: (context, snapshot) => widget.builder(context, snapshot,
          () => setState(() => _future = _check(patient, controller))),
    );
  }
}

class SimpleInteractionWarningScreen extends StatelessWidget {
  const SimpleInteractionWarningScreen({
    super.key,
    required this.findings,
    required this.disclaimer,
  });

  final List<InteractionFinding> findings;
  final String disclaimer;

  @override
  Widget build(BuildContext context) => Scaffold(
        appBar: AppBar(
          title: const Text('Cảnh báo', style: SimpleModeTextStyles.title),
        ),
        body: ListView(
          padding: const EdgeInsets.all(16),
          children: [
            for (final finding in findings)
              Card(
                color: SimpleModeColors.cautionBg,
                child: Padding(
                  padding: const EdgeInsets.all(16),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      const Icon(LucideIcons.triangleAlert,
                          color: SimpleModeColors.caution),
                      Text('Mức ${finding.severityLevel}',
                          style: SimpleModeTextStyles.bodyStrong),
                      Text(simpleFindingPair(finding),
                          style: SimpleModeTextStyles.title),
                      if (finding.description.trim().isNotEmpty) ...[
                        const SizedBox(height: 12),
                        const Text('Nguy cơ',
                            style: SimpleModeTextStyles.heading),
                        Text(finding.description,
                            style: SimpleModeTextStyles.body),
                      ],
                      if (finding.warningMessage.trim().isNotEmpty) ...[
                        const SizedBox(height: 12),
                        const Text('Nên làm',
                            style: SimpleModeTextStyles.heading),
                        Text(finding.warningMessage,
                            style: SimpleModeTextStyles.body),
                      ],
                      if (finding.source.trim().isNotEmpty) ...[
                        const SizedBox(height: 12),
                        Text('Nguồn: ${finding.source}',
                            style: SimpleModeTextStyles.body),
                      ],
                    ],
                  ),
                ),
              ),
            if (disclaimer.trim().isNotEmpty)
              Padding(
                padding: const EdgeInsets.symmetric(vertical: 16),
                child: Text(disclaimer, style: SimpleModeTextStyles.body),
              ),
          ],
        ),
        bottomNavigationBar: SafeArea(
          child: Padding(
            padding: const EdgeInsets.all(16),
            child: FilledButton(
              onPressed: () => Navigator.of(context).pop(),
              child: const Text('Tôi đã hiểu'),
            ),
          ),
        ),
      );
}
