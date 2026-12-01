import 'dart:typed_data';

import '../../../../core/api/api_client.dart';
import '../../../../core/api/api_exception.dart';
import '../../domain/entities/allergy_profile.dart';
import '../../domain/entities/meal_suggestion.dart';
import '../../domain/repositories/allergy_profile_repository.dart';
import '../../domain/repositories/meal_suggestion_repository.dart';
import '../models/meal_suggestion_mapper.dart';
import 'remote_allergy_profile_repository.dart';
import 'remote_meal_suggestion_repository.dart';

/// Kiểm tra quyền ở trạng thái controller trước khi gọi API (không thay thế kiểm tra DB ở server — CD4).
typedef FamilyMealAccessCheck = MealFailureKind? Function(String patientId);

/// Lời miễn trừ y khoa mặc định (bất biến CD6).
const kDefaultMealDisclaimer =
    'Gợi ý do AI tạo, chỉ mang tính tham khảo, không thay thế tư vấn của bác sĩ hay '
    'chuyên gia dinh dưỡng. Hãy hỏi bác sĩ hoặc dược sĩ trước khi thay đổi chế độ ăn.';

/// Kho gợi ý bữa ăn phía người thân (PB39, `POST /patients/{patient_id}/meal-suggestions`).
///
/// Chạy stateless qua [RemoteMealSuggestionRepository]; mọi request đều kiểm tra quyền
/// trực tiếp ở server (CD1, CD4).
class FamilyMealSuggestionRepository implements MealSuggestionRepository {
  FamilyMealSuggestionRepository({
    required MealSuggestionRepository remote,
    this.accessCheck,
  }) : _remote = remote;

  factory FamilyMealSuggestionRepository.fromApi(
    ApiClient api, {
    FamilyMealAccessCheck? accessCheck,
  }) =>
      FamilyMealSuggestionRepository(
        remote: RemoteMealSuggestionRepository(api),
        accessCheck: accessCheck,
      );

  final MealSuggestionRepository _remote;
  final FamilyMealAccessCheck? accessCheck;

  void _enforceAccess(String patientId) {
    final failure = accessCheck?.call(patientId);
    if (failure != null) {
      throw MealSuggestionFailure(failure);
    }
  }

  @override
  Future<MealSuggestionResult> suggest({
    required String patientId,
    required MealType mealType,
    required DietaryDeclaration allergies,
    required DietaryDeclaration restrictions,
    List<String> preferences = const [],
    int? previousSuggestionId,
  }) async {
    _enforceAccess(patientId);
    return _remote.suggest(
      patientId: patientId,
      mealType: mealType,
      allergies: allergies,
      restrictions: restrictions,
      preferences: preferences,
      previousSuggestionId: previousSuggestionId,
    );
  }

  @override
  Future<List<MealDishImage>> imageStates(List<int> imageIds) =>
      _remote.imageStates(imageIds);

  @override
  Future<Uint8List> imageBytes(MealDishImage image) =>
      _remote.imageBytes(image);
}

/// Hồ sơ dị ứng của người bệnh được theo dõi qua `GET /patients/{patient_id}/health-setup` (PB39).
class FamilyAllergyProfileRepository implements AllergyProfileRepository {
  FamilyAllergyProfileRepository({
    required ApiClient api,
    required this.patientId,
    this.accessCheck,
  }) : _remote = RemoteAllergyProfileRepository(api, patientId: patientId);

  final String patientId;
  final FamilyMealAccessCheck? accessCheck;
  final RemoteAllergyProfileRepository _remote;

  @override
  Future<AllergyProfile> load() async {
    final failure = accessCheck?.call(patientId);
    if (failure != null) {
      throw MealSuggestionFailure(failure);
    }
    try {
      return await _remote.load();
    } on ApiException catch (error) {
      throw MealSuggestionMapper.failureFrom(error);
    }
  }
}
