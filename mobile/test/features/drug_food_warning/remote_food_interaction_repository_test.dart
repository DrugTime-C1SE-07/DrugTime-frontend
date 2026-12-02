import 'dart:convert';

import 'package:drugtime_mobile/core/api/api_client.dart';
import 'package:drugtime_mobile/core/api/api_exception.dart';
import 'package:drugtime_mobile/features/drug_food_warning/data/repositories/remote_food_interaction_repository.dart';
import 'package:drugtime_mobile/features/drug_food_warning/domain/entities/drug_food_interaction.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';

void main() {
  group('RemoteFoodInteractionRepository', () {
    test('posts candidate_medication_id and parses found (severity 4) response', () async {
      late http.Request captured;
      final api = ApiClient(
        baseUrl: Uri.parse('https://api.example.test'),
        authTokenProvider: () async => 'jwt-token',
        httpClient: MockClient((request) async {
          captured = request;
          return http.Response(
            jsonEncode({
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
                  ],
                },
              ],
              'disclaimer': 'Thông tin chỉ mang tính tham khảo.',
            }),
            200,
            headers: {'content-type': 'application/json; charset=utf-8'},
          );
        }),
      );

      final repo = RemoteFoodInteractionRepository(api);
      final result = await repo.checkFoodInteractions(
        patientId: '11111111-1111-4111-8111-111111111111',
        medicationName: 'Rodogyl',
        activeIngredient: 'Metronidazol',
        catalogId: 1007,
      );

      expect(captured.method, 'POST');
      expect(
        captured.url.path,
        '/patients/11111111-1111-4111-8111-111111111111/food-interaction-checks',
      );
      expect(jsonDecode(captured.body), {'candidate_medication_id': 1007});
      expect(result.status, FoodInteractionStatus.found);
      expect(result.hasContraindication, isTrue);
      expect(result.highestSeverityLevel, 4);
      expect(result.warnings.single.foodName, 'Rượu');
      expect(result.warnings.single.severity, FoodInteractionSeverity.contraindicated);
      expect(result.disclaimer, 'Thông tin chỉ mang tính tham khảo.');
    });

    test('parses noneFound and insufficientData states', () async {
      var call = 0;
      final api = ApiClient(
        baseUrl: Uri.parse('https://api.example.test'),
        httpClient: MockClient((_) async {
          call++;
          final status = call == 1 ? 'da_kiem_tra_khong_thay' : 'khong_du_du_lieu';
          return http.Response(
            jsonEncode({
              'patient_id': '11111111-1111-4111-8111-111111111111',
              'as_of': '2026-12-02T10:15:00+07:00',
              'status': status,
              'medications': [
                {
                  'medication': {
                    'id': 1008,
                    'name': call == 1 ? 'Vitamin D3' : 'Thảo dược',
                    'active_ingredient': null,
                    'strength_text': null,
                    'dosage_form': null,
                  },
                  'status': status,
                  'ingredients': const [],
                  'warnings': const [],
                },
              ],
              'disclaimer': nfr03Disclaimer,
            }),
            200,
            headers: {'content-type': 'application/json; charset=utf-8'},
          );
        }),
      );

      final repo = RemoteFoodInteractionRepository(api);
      final none = await repo.checkFoodInteractions(
        patientId: '11111111-1111-4111-8111-111111111111',
        catalogId: 1008,
      );
      expect(none.status, FoodInteractionStatus.noneFound);
      expect(none.hasWarnings, isFalse);

      final insuff = await repo.checkFoodInteractions(
        patientId: '11111111-1111-4111-8111-111111111111',
        catalogId: 1009,
      );
      expect(insuff.status, FoodInteractionStatus.insufficientData);
      expect(insuff.isInsufficientData, isTrue);
      expect(insuff.insufficientDataMedications, ['Thảo dược']);
    });

    test('propagates ApiException when server rejects request', () async {
      final api = ApiClient(
        baseUrl: Uri.parse('https://api.example.test'),
        httpClient: MockClient((_) async {
          return http.Response(
            jsonEncode({'detail': 'khong_co_quyen'}),
            403,
            headers: {'content-type': 'application/json'},
          );
        }),
      );

      final repo = RemoteFoodInteractionRepository(api);
      await expectLater(
        () => repo.checkFoodInteractions(
          patientId: '11111111-1111-4111-8111-111111111111',
          catalogId: 1007,
        ),
        throwsA(isA<ApiException>()),
      );
    });
  });
}
