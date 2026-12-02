import 'interaction_check_result.dart';

/// Bộ lọc hiển thị lịch sử kiểm tra tương tác (S06e).
enum InteractionFilter {
  all('Tất cả'),
  needAttention('Cần theo dõi'),
  safe('An toàn');

  const InteractionFilter(this.label);
  final String label;
}

/// Bản ghi một lần kiểm tra tương tác thuốc (S06e / S06e-1).
class InteractionHistoryItem {
  const InteractionHistoryItem({
    required this.id,
    required this.checkedAt,
    required this.medicationCount,
    required this.status,
    required this.findings,
    required this.allMedicationNames,
    this.insufficientDataMedications = const [],
    this.userActions = const [],
    this.disclaimer = nfr03Disclaimer,
  });

  final String id;
  final DateTime checkedAt;
  final int medicationCount;
  final InteractionCheckStatus status;
  final List<InteractionFinding> findings;
  final List<InsufficientDataMedication> insufficientDataMedications;
  final List<String> allMedicationNames;
  final List<String> userActions;
  final String disclaimer;

  bool get hasIssues =>
      status == InteractionCheckStatus.found || findings.isNotEmpty;

  bool get isInsufficientData =>
      status == InteractionCheckStatus.insufficientData ||
      (!hasIssues && insufficientDataMedications.isNotEmpty);

  /// Chỉ coi là an toàn khi đã kiểm tra, không có tương tác và không thiếu dữ liệu (QD-37).
  bool get isSafe => !hasIssues && !isInsufficientData;

  int get maxSeverity => findings.isEmpty
      ? 0
      : findings.map((f) => f.severityLevel).reduce((a, b) => a > b ? a : b);

  InteractionHistoryItem copyWith({
    List<String>? userActions,
  }) {
    return InteractionHistoryItem(
      id: id,
      checkedAt: checkedAt,
      medicationCount: medicationCount,
      status: status,
      findings: findings,
      insufficientDataMedications: insufficientDataMedications,
      allMedicationNames: allMedicationNames,
      userActions: userActions ?? this.userActions,
      disclaimer: disclaimer,
    );
  }

  Map<String, dynamic> toJson() => {
        'id': id,
        'checked_at': checkedAt.toUtc().toIso8601String(),
        'medication_count': medicationCount,
        'status': status.code,
        'findings': [for (final f in findings) _findingToJson(f)],
        'insufficient_data_medications': [
          for (final m in insufficientDataMedications) _insufficientToJson(m),
        ],
        'all_medication_names': allMedicationNames,
        'user_actions': userActions,
        'disclaimer': disclaimer,
      };

  factory InteractionHistoryItem.fromJson(Map<String, dynamic> json) {
    final id = json['id']?.toString() ?? '';
    final checkedRaw = json['checked_at']?.toString();
    if (id.isEmpty || checkedRaw == null) {
      throw const FormatException('Invalid InteractionHistoryItem');
    }
    final checkedAt = DateTime.parse(checkedRaw);
    final statusCode =
        json['status']?.toString() ?? InteractionCheckStatus.noneFound.code;
    final rawFindings = json['findings'] as List<dynamic>? ?? const [];
    final findings = [
      for (final raw in rawFindings)
        if (raw is Map<String, dynamic>) _findingFromJson(raw),
    ];
    final rawInsufficient =
        json['insufficient_data_medications'] as List<dynamic>? ?? const [];
    final insufficient = [
      for (final raw in rawInsufficient)
        if (raw is Map<String, dynamic>) _insufficientFromJson(raw),
    ];
    final names = [
      for (final n in (json['all_medication_names'] as List<dynamic>? ?? const []))
        if (n != null && n.toString().trim().isNotEmpty) n.toString(),
    ];
    final actions = [
      for (final a in (json['user_actions'] as List<dynamic>? ?? const []))
        if (a != null && a.toString().trim().isNotEmpty) a.toString(),
    ];
    final rawCount = (json['medication_count'] as num?)?.toInt();
    return InteractionHistoryItem(
      id: id,
      checkedAt: checkedAt,
      medicationCount: rawCount ?? names.length,
      status: InteractionCheckStatus.fromCode(statusCode),
      findings: List.unmodifiable(findings),
      insufficientDataMedications: List.unmodifiable(insufficient),
      allMedicationNames: List.unmodifiable(names),
      userActions: List.unmodifiable(actions),
      disclaimer: json['disclaimer']?.toString() ?? nfr03Disclaimer,
    );
  }

  static Map<String, dynamic> _findingToJson(InteractionFinding f) => {
        'ingredient_a_id': f.ingredientAId,
        'ingredient_a_name': f.ingredientAName,
        'ingredient_b_id': f.ingredientBId,
        'ingredient_b_name': f.ingredientBName,
        'medication_a_id': f.medicationAId,
        'medication_a_name': f.medicationAName,
        'medication_b_id': f.medicationBId,
        'medication_b_name': f.medicationBName,
        'severity_level': f.severityLevel,
        'interaction_type': f.interactionType,
        'handling_type': f.handlingType,
        'min_interval_hours': f.minIntervalHours,
        'description': f.description,
        'warning_message': f.warningMessage,
        'source': f.source,
      };

  static InteractionFinding _findingFromJson(Map<String, dynamic> json) =>
      InteractionFinding(
        ingredientAId: (json['ingredient_a_id'] as num?)?.toInt() ?? 0,
        ingredientAName: json['ingredient_a_name']?.toString() ?? '',
        ingredientBId: (json['ingredient_b_id'] as num?)?.toInt(),
        ingredientBName: json['ingredient_b_name']?.toString() ?? '',
        medicationAId: (json['medication_a_id'] as num?)?.toInt(),
        medicationAName: json['medication_a_name']?.toString(),
        medicationBId: (json['medication_b_id'] as num?)?.toInt(),
        medicationBName: json['medication_b_name']?.toString(),
        severityLevel: (json['severity_level'] as num?)?.toInt() ?? 1,
        interactionType: json['interaction_type']?.toString() ?? '',
        handlingType: json['handling_type']?.toString() ?? '',
        minIntervalHours: (json['min_interval_hours'] as num?)?.toDouble(),
        description: json['description']?.toString() ?? '',
        warningMessage: json['warning_message']?.toString() ?? '',
        source: json['source']?.toString() ?? '',
      );

  static Map<String, dynamic> _insufficientToJson(
          InsufficientDataMedication m) =>
      {
        'medication_id': m.medicationId,
        'medication_name': m.medicationName,
        'reason': m.reason,
      };

  static InsufficientDataMedication _insufficientFromJson(
          Map<String, dynamic> json) =>
      InsufficientDataMedication(
        medicationId: (json['medication_id'] as num?)?.toInt() ?? 0,
        medicationName: json['medication_name']?.toString() ?? '',
        reason: json['reason']?.toString() ?? '',
      );
}
