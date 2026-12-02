library;

/// Mô hình DTO truyền dữ liệu JSON cho cảnh báo tương tác thuốc - thức ăn (Task 4.06, chuẩn bị kết nối Task 4.05).
class FoodWarningItemModel {
  const FoodWarningItemModel({
    required this.id,
    required this.medicationName,
    required this.activeIngredient,
    required this.foodName,
    required this.foodCategory,
    required this.severityLevel,
    required this.mechanismAndRisk,
    required this.recommendation,
    this.timingAdvice,
    required this.source,
    this.catalogId,
  });

  final String id;
  final String medicationName;
  final String activeIngredient;
  final String foodName;
  final String foodCategory;
  final int severityLevel;
  final String mechanismAndRisk;
  final String recommendation;
  final String? timingAdvice;
  final String source;
  final int? catalogId;

  factory FoodWarningItemModel.fromJson(Map<String, dynamic> json) {
    return FoodWarningItemModel(
      id: json['id']?.toString() ?? '',
      medicationName: json['medication_name']?.toString() ?? '',
      activeIngredient: json['active_ingredient']?.toString() ?? '',
      foodName: json['food_name']?.toString() ?? '',
      foodCategory: json['food_category']?.toString() ?? '',
      severityLevel: (json['severity_level'] as num?)?.toInt() ?? 1,
      mechanismAndRisk: json['mechanism_and_risk']?.toString() ?? '',
      recommendation: json['recommendation']?.toString() ?? '',
      timingAdvice: json['timing_advice']?.toString(),
      source: json['source']?.toString() ?? '',
      catalogId: (json['catalog_id'] as num?)?.toInt(),
    );
  }

  Map<String, dynamic> toJson() {
    return {
      'id': id,
      'medication_name': medicationName,
      'active_ingredient': activeIngredient,
      'food_name': foodName,
      'food_category': foodCategory,
      'severity_level': severityLevel,
      'mechanism_and_risk': mechanismAndRisk,
      'recommendation': recommendation,
      if (timingAdvice != null) 'timing_advice': timingAdvice,
      'source': source,
      if (catalogId != null) 'catalog_id': catalogId,
    };
  }
}

class DrugFoodInteractionResponseModel {
  const DrugFoodInteractionResponseModel({
    required this.status,
    required this.warnings,
    this.insufficientDataMedications = const [],
    this.disclaimer,
  });

  final String status;
  final List<FoodWarningItemModel> warnings;
  final List<String> insufficientDataMedications;
  final String? disclaimer;

  factory DrugFoodInteractionResponseModel.fromJson(Map<String, dynamic> json) {
    final rawWarnings = json['warnings'] as List<dynamic>? ?? const [];
    final warnings = rawWarnings
        .whereType<Map<String, dynamic>>()
        .map(FoodWarningItemModel.fromJson)
        .toList();

    final rawInsufficient =
        json['insufficient_data_medications'] as List<dynamic>? ?? const [];
    final insufficient = rawInsufficient.map((e) => e.toString()).toList();

    return DrugFoodInteractionResponseModel(
      status: json['status']?.toString() ?? 'da_kiem_tra_khong_thay',
      warnings: warnings,
      insufficientDataMedications: insufficient,
      disclaimer: json['disclaimer']?.toString(),
    );
  }

  Map<String, dynamic> toJson() {
    return {
      'status': status,
      'warnings': warnings.map((w) => w.toJson()).toList(),
      'insufficient_data_medications': insufficientDataMedications,
      if (disclaimer != null) 'disclaimer': disclaimer,
    };
  }
}

/// DTO khớp hợp đồng `CatalogMedicationSummary` trong `FoodInteractionCheckResponse`.
class FoodCheckMedicationSummaryModel {
  const FoodCheckMedicationSummaryModel({
    required this.id,
    required this.name,
    this.activeIngredient,
    this.strengthText,
    this.dosageForm,
  });

  final int id;
  final String name;
  final String? activeIngredient;
  final String? strengthText;
  final String? dosageForm;

  factory FoodCheckMedicationSummaryModel.fromJson(Map<String, dynamic> json) {
    return FoodCheckMedicationSummaryModel(
      id: (json['id'] as num?)?.toInt() ?? 0,
      name: json['name']?.toString() ?? '',
      activeIngredient: json['active_ingredient']?.toString(),
      strengthText: json['strength_text']?.toString(),
      dosageForm: json['dosage_form']?.toString(),
    );
  }
}

/// DTO khớp hợp đồng `ActiveIngredientRef`.
class FoodCheckIngredientRefModel {
  const FoodCheckIngredientRefModel({
    required this.id,
    required this.standardName,
  });

  final int id;
  final String standardName;

  factory FoodCheckIngredientRefModel.fromJson(Map<String, dynamic> json) {
    return FoodCheckIngredientRefModel(
      id: (json['id'] as num?)?.toInt() ?? 0,
      standardName: json['standard_name']?.toString() ?? '',
    );
  }
}

/// DTO khớp hợp đồng `FoodInteractionWarning`.
class FoodCheckApiWarningModel {
  const FoodCheckApiWarningModel({
    required this.ruleId,
    required this.versionId,
    required this.ingredient,
    required this.foodToAvoid,
    required this.severityLevel,
    required this.reason,
    required this.source,
  });

  final int ruleId;
  final int versionId;
  final FoodCheckIngredientRefModel ingredient;
  final String foodToAvoid;
  final int severityLevel;
  final String reason;
  final String source;

  factory FoodCheckApiWarningModel.fromJson(Map<String, dynamic> json) {
    final rawIngredient =
        json['ingredient'] as Map<String, dynamic>? ?? const {};
    return FoodCheckApiWarningModel(
      ruleId: (json['rule_id'] as num?)?.toInt() ?? 0,
      versionId: (json['version_id'] as num?)?.toInt() ?? 0,
      ingredient: FoodCheckIngredientRefModel.fromJson(rawIngredient),
      foodToAvoid: json['food_to_avoid']?.toString() ?? '',
      severityLevel: (json['severity_level'] as num?)?.toInt() ?? 1,
      reason: json['reason']?.toString() ?? '',
      source: json['source']?.toString() ?? '',
    );
  }
}

/// DTO khớp hợp đồng `FoodInteractionCheckMedicationResult`.
class FoodCheckMedicationResultModel {
  const FoodCheckMedicationResultModel({
    required this.medication,
    required this.status,
    required this.ingredients,
    required this.warnings,
  });

  final FoodCheckMedicationSummaryModel medication;
  final String status;
  final List<FoodCheckIngredientRefModel> ingredients;
  final List<FoodCheckApiWarningModel> warnings;

  factory FoodCheckMedicationResultModel.fromJson(Map<String, dynamic> json) {
    final rawMed = json['medication'] as Map<String, dynamic>? ?? const {};
    final rawIngredients = json['ingredients'] as List<dynamic>? ?? const [];
    final rawWarnings = json['warnings'] as List<dynamic>? ?? const [];

    return FoodCheckMedicationResultModel(
      medication: FoodCheckMedicationSummaryModel.fromJson(rawMed),
      status: json['status']?.toString() ?? 'da_kiem_tra_khong_thay',
      ingredients: rawIngredients
          .whereType<Map<String, dynamic>>()
          .map(FoodCheckIngredientRefModel.fromJson)
          .toList(),
      warnings: rawWarnings
          .whereType<Map<String, dynamic>>()
          .map(FoodCheckApiWarningModel.fromJson)
          .toList(),
    );
  }
}

/// DTO khớp hợp đồng `FoodInteractionCheckResponse` trong `api_contract/openapi.json`.
class FoodInteractionCheckResponseModel {
  const FoodInteractionCheckResponseModel({
    required this.patientId,
    required this.asOf,
    required this.status,
    required this.medications,
    this.disclaimer,
  });

  final String patientId;
  final String asOf;
  final String status;
  final List<FoodCheckMedicationResultModel> medications;
  final String? disclaimer;

  factory FoodInteractionCheckResponseModel.fromJson(
      Map<String, dynamic> json) {
    final rawMeds = json['medications'] as List<dynamic>? ?? const [];
    return FoodInteractionCheckResponseModel(
      patientId: json['patient_id']?.toString() ?? '',
      asOf: json['as_of']?.toString() ?? '',
      status: json['status']?.toString() ?? 'da_kiem_tra_khong_thay',
      medications: rawMeds
          .whereType<Map<String, dynamic>>()
          .map(FoodCheckMedicationResultModel.fromJson)
          .toList(),
      disclaimer: json['disclaimer']?.toString(),
    );
  }
}
