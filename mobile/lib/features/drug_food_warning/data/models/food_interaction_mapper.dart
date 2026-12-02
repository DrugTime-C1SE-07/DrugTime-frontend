library;

import '../../domain/entities/drug_food_interaction.dart';
import 'food_interaction_model.dart';

abstract final class FoodInteractionMapper {
  static DrugFoodInteractionResult fromModel(
      DrugFoodInteractionResponseModel model) {
    return DrugFoodInteractionResult(
      status: FoodInteractionStatus.fromCode(model.status),
      warnings: model.warnings.map(itemFromModel).toList(),
      insufficientDataMedications: model.insufficientDataMedications,
      disclaimer: (model.disclaimer != null && model.disclaimer!.isNotEmpty)
          ? model.disclaimer!
          : nfr03Disclaimer,
    );
  }

  static DrugFoodInteractionResult fromCheckResponseModel(
      FoodInteractionCheckResponseModel model) {
    final warnings = <FoodWarningItem>[];
    final insufficient = <String>[];

    for (final med in model.medications) {
      if (med.status == FoodInteractionStatus.insufficientData.code) {
        insufficient.add(med.medication.name);
      }
      for (final w in med.warnings) {
        warnings.add(
          FoodWarningItem(
            id: '${w.ruleId}-${w.versionId}',
            medicationName: med.medication.name,
            activeIngredient: w.ingredient.standardName,
            foodName: w.foodToAvoid,
            foodCategory: '',
            severity: FoodInteractionSeverity.fromLevel(w.severityLevel),
            mechanismAndRisk: w.reason,
            recommendation: '',
            timingAdvice: null,
            source: w.source,
            catalogId: med.medication.id,
          ),
        );
      }
    }

    // Bảo toàn thứ tự giảm dần theo severity_level (4 = Chống chỉ định cao nhất) khi gộp nhiều thuốc.
    warnings.sort((a, b) => b.severityLevel.compareTo(a.severityLevel));

    final disclaimer =
        (model.disclaimer != null && model.disclaimer!.isNotEmpty)
            ? model.disclaimer!
            : nfr03Disclaimer;

    return DrugFoodInteractionResult(
      status: FoodInteractionStatus.fromCode(model.status),
      warnings: warnings,
      insufficientDataMedications: insufficient,
      disclaimer: disclaimer,
    );
  }

  static FoodWarningItem itemFromModel(FoodWarningItemModel model) {
    return FoodWarningItem(
      id: model.id,
      medicationName: model.medicationName,
      activeIngredient: model.activeIngredient,
      foodName: model.foodName,
      foodCategory: model.foodCategory,
      severity: FoodInteractionSeverity.fromLevel(model.severityLevel),
      mechanismAndRisk: model.mechanismAndRisk,
      recommendation: model.recommendation,
      timingAdvice: model.timingAdvice,
      source: model.source,
      catalogId: model.catalogId,
    );
  }

  static DrugFoodInteractionResult fromJson(Map<String, dynamic> json) {
    if (json.containsKey('medications')) {
      final checkModel = FoodInteractionCheckResponseModel.fromJson(json);
      return fromCheckResponseModel(checkModel);
    }
    final model = DrugFoodInteractionResponseModel.fromJson(json);
    return fromModel(model);
  }

  static FoodWarningItem itemFromJson(Map<String, dynamic> json) {
    final model = FoodWarningItemModel.fromJson(json);
    return itemFromModel(model);
  }

  /// Dựng request body theo `FoodInteractionCheckRequest` (`additionalProperties: false`).
  static Map<String, dynamic> toRequestBody({
    String? medicationName,
    String? activeIngredient,
    int? catalogId,
    List<int>? medicationIds,
  }) {
    final body = <String, dynamic>{};
    if (catalogId != null) {
      body['candidate_medication_id'] = catalogId;
    }
    if (medicationIds != null) {
      body['medication_ids'] = medicationIds;
    }
    return body;
  }
}
