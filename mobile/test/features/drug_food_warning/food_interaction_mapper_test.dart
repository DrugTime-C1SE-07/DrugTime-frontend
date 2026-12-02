import 'package:drugtime_mobile/features/drug_food_warning/data/models/food_interaction_mapper.dart';
import 'package:drugtime_mobile/features/drug_food_warning/domain/entities/drug_food_interaction.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  group('FoodInteractionMapper', () {
    test('fromJson parses FoodInteractionCheckResponse contract payload', () {
      final json = {
        'patient_id': '11111111-1111-4111-8111-111111111111',
        'as_of': '2026-12-02T10:15:00+07:00',
        'status': 'co_tuong_tac',
        'medications': [
          {
            'medication': {
              'id': 1007,
              'name': 'Rodogyl',
              'active_ingredient': 'Spiramycin + Metronidazol',
              'strength_text': '750mg',
              'dosage_form': 'Viên nén',
            },
            'status': 'co_tuong_tac',
            'ingredients': [
              {'id': 11, 'standard_name': 'Metronidazol'},
            ],
            'warnings': [
              {
                'rule_id': 77,
                'version_id': 912,
                'ingredient': {'id': 11, 'standard_name': 'Metronidazol'},
                'food_to_avoid': 'Rượu',
                'severity_level': 4,
                'reason': 'Phản ứng giống disulfiram',
                'source': 'Dược thư Quốc gia',
              },
              {
                'rule_id': 78,
                'version_id': 913,
                'ingredient': {'id': 11, 'standard_name': 'Metronidazol'},
                'food_to_avoid': 'Cà phê',
                'severity_level': 1,
                'reason': 'Theo dõi kích ứng dạ dày',
                'source': 'Dược thư Quốc gia',
              },
            ],
          },
          {
            'medication': {
              'id': 1009,
              'name': 'Thảo dược X',
              'active_ingredient': null,
              'strength_text': null,
              'dosage_form': 'Gói',
            },
            'status': 'khong_du_du_lieu',
            'ingredients': <Map<String, dynamic>>[],
            'warnings': <Map<String, dynamic>>[],
          },
        ],
        'disclaimer': 'Custom disclaimer',
      };

      final result = FoodInteractionMapper.fromJson(json);

      expect(result.status, FoodInteractionStatus.found);
      expect(result.warnings.length, 2);
      expect(result.highestSeverityLevel, 4);
      expect(result.hasContraindication, isTrue);

      final first = result.warnings.first;
      expect(first.id, '77-912');
      expect(first.medicationName, 'Rodogyl');
      expect(first.activeIngredient, 'Metronidazol');
      expect(first.foodName, 'Rượu');
      expect(first.foodCategory, '');
      expect(first.severity, FoodInteractionSeverity.contraindicated);
      expect(first.severityLevel, 4);
      expect(first.mechanismAndRisk, 'Phản ứng giống disulfiram');
      expect(first.recommendation, '');
      expect(first.source, 'Dược thư Quốc gia');
      expect(first.catalogId, 1007);

      expect(result.insufficientDataMedications, ['Thảo dược X']);
      expect(result.disclaimer, 'Custom disclaimer');
    });

    test('fromJson parses noneFound and insufficientData states', () {
      final noneFound = FoodInteractionMapper.fromJson({
        'patient_id': '11111111-1111-4111-8111-111111111111',
        'as_of': '2026-12-02T10:15:00+07:00',
        'status': 'da_kiem_tra_khong_thay',
        'medications': [
          {
            'medication': {
              'id': 1008,
              'name': 'Vitamin D3',
              'active_ingredient': 'Cholecalciferol',
              'strength_text': '1000 IU',
              'dosage_form': 'Viên nang',
            },
            'status': 'da_kiem_tra_khong_thay',
            'ingredients': [
              {'id': 12, 'standard_name': 'Cholecalciferol'},
            ],
            'warnings': <Map<String, dynamic>>[],
          },
        ],
        'disclaimer': nfr03Disclaimer,
      });

      expect(noneFound.status, FoodInteractionStatus.noneFound);
      expect(noneFound.warnings, isEmpty);
      expect(noneFound.insufficientDataMedications, isEmpty);

      final insuff = FoodInteractionMapper.fromJson({
        'patient_id': '11111111-1111-4111-8111-111111111111',
        'as_of': '2026-12-02T10:15:00+07:00',
        'status': 'khong_du_du_lieu',
        'medications': [
          {
            'medication': {
              'id': 1009,
              'name': 'Thảo dược Y',
              'active_ingredient': null,
              'strength_text': null,
              'dosage_form': null,
            },
            'status': 'khong_du_du_lieu',
            'ingredients': <Map<String, dynamic>>[],
            'warnings': <Map<String, dynamic>>[],
          },
        ],
        'disclaimer': nfr03Disclaimer,
      });

      expect(insuff.status, FoodInteractionStatus.insufficientData);
      expect(insuff.isInsufficientData, isTrue);
      expect(insuff.insufficientDataMedications, ['Thảo dược Y']);
    });

    test('fromJson falls back to defaults on empty / null fields', () {
      final result = FoodInteractionMapper.fromJson(<String, dynamic>{});

      expect(result.status, FoodInteractionStatus.noneFound);
      expect(result.warnings, isEmpty);
      expect(result.insufficientDataMedications, isEmpty);
      expect(result.disclaimer, nfr03Disclaimer);
    });

    test('toRequestBody maps candidate_medication_id and medication_ids only', () {
      final body = FoodInteractionMapper.toRequestBody(
        medicationName: 'Metformin',
        activeIngredient: 'Metformin hydrochloride',
        catalogId: 102,
        medicationIds: [101, 102],
      );

      expect(body, {
        'candidate_medication_id': 102,
        'medication_ids': [101, 102],
      });
      expect(body.containsKey('medication_name'), isFalse);
      expect(body.containsKey('active_ingredient'), isFalse);
      expect(body.containsKey('catalog_id'), isFalse);
    });

    test('toRequestBody omits null fields', () {
      final body = FoodInteractionMapper.toRequestBody(
        medicationName: '',
        activeIngredient: null,
      );

      expect(body, isEmpty);
    });
  });
}
