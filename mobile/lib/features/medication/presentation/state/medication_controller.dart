import 'package:flutter/widgets.dart';

import '../../../drug_food_warning/data/repositories/in_memory_food_interaction_repository.dart';
import '../../../drug_food_warning/domain/entities/drug_food_interaction.dart';
import '../../../drug_food_warning/domain/repositories/food_interaction_repository.dart';
import '../../../interaction_check/data/repositories/in_memory_interaction_check_repository.dart';
import '../../../interaction_check/domain/entities/interaction_check_result.dart';
import '../../../interaction_check/domain/repositories/interaction_check_repository.dart';
import '../../domain/entities/medication.dart';
import '../../domain/entities/medication_failure.dart';
import '../../domain/repositories/medication_repository.dart';
import '../../data/models/medication_api_mapper.dart';

class MedicationController extends ChangeNotifier {
  MedicationController(
    this._repository, {
    InteractionCheckRepository? interactionCheckRepository,
    FoodInteractionRepository? foodInteractionRepository,
    this.onChanged,
    this.onInteractionChecked,
  })  : _interactionRepository =
            interactionCheckRepository ?? InMemoryInteractionCheckRepository(),
        _foodInteractionRepository =
            foodInteractionRepository ?? InMemoryFoodInteractionRepository();

  final MedicationRepository _repository;
  final InteractionCheckRepository _interactionRepository;
  final FoodInteractionRepository _foodInteractionRepository;

  /// Gọi sau mỗi lần thêm/sửa/ngưng/xóa thuốc thành công (lập lại nhắc, QD-22).
  final void Function()? onChanged;

  /// Ghi lịch sử kiểm tra tương tác thuốc khi chạy kiểm tra (S06e).
  final void Function({
    required String patientId,
    required InteractionCheckResult result,
    required List<String> medicationNames,
  })? onInteractionChecked;

  List<Medication> _medications = const [];
  bool _isLoading = false;
  bool _hasLoaded = false;
  MedicationFailure? _loadError;
  bool _stale = false;

  List<Medication> get medications => _medications;
  bool get isLoading => _isLoading;
  bool get hasLoaded => _hasLoaded;

  /// Lỗi của lần tải gần nhất; danh sách cũ (nếu có) vẫn giữ để hiển thị.
  MedicationFailure? get loadError => _loadError;

  Future<void> load() async {
    _isLoading = true;
    _loadError = null;
    notifyListeners();
    try {
      _medications = await _repository.fetchAll();
      _hasLoaded = true;
      // Chỉ bỏ cờ khi tải được: lỗi thì lần vào tab sau thử lại.
      _stale = false;
    } on MedicationFailure catch (failure) {
      _loadError = failure;
    } finally {
      _isLoading = false;
      notifyListeners();
    }
  }

  /// Tồn kho có thể đã đổi (xác nhận liều, app trở lại): lần vào tab sau tải lại.
  void markStale() => _stale = true;

  /// Vào tab Thuốc của tôi: chỉ gọi API khi dữ liệu đã bị đánh dấu cũ.
  Future<void> refreshIfStale() async {
    if (!_stale || !_hasLoaded || _isLoading) return;
    await load();
  }

  /// Đăng xuất: bỏ dữ liệu của người dùng trước.
  void clear() {
    _stale = false;
    _hasLoaded = false;
    _medications = const [];
    _loadError = null;
    _isLoading = false;
    notifyListeners();
  }

  /// Ném [MedicationFailure] khi lỗi; danh sách giữ nguyên.
  Future<Medication> add(Medication draft, {required String clientUuid}) =>
      _mutate(() => _repository.add(draft, clientUuid: clientUuid));

  Future<Medication> update(Medication before, Medication after) =>
      _mutate(() => _repository.update(before, after));

  /// Lưu sửa thuốc theo đúng hợp đồng 2 bước:
  /// 1. Chỉ gọi `PATCH /medications/{id}` khi có trường thuốc/lịch thay đổi.
  /// 2. Nếu người dùng chạm công tắc nhắc nhở, gọi `PATCH /medications/{id}/schedules/{schedule_id}`
  ///    cho các lịch mở có `reminderEnabled` khác lựa chọn mới. Khi lỗi bước 2 vẫn đồng bộ lại danh sách.
  Future<Medication> saveEdit({
    required Medication before,
    required Medication after,
    bool applyReminderToAllSchedules = false,
  }) async {
    var current = before;
    var mutated = false;
    final patch = MedicationApiMapper.patchBody(before, after);
    if (patch.isNotEmpty) {
      current = await _repository.update(before, after);
      mutated = true;
    }

    if (applyReminderToAllSchedules && !after.frequency.isAsNeeded) {
      final repository = _repository;
      if (repository is ScheduleReminderUpdater) {
        final updater = repository as ScheduleReminderUpdater;
        final target = after.reminderEnabled;
        final toUpdate = [
          for (final s in current.schedules)
            if (s.reminderEnabled != target) s,
        ];
        if (toUpdate.isNotEmpty) {
          try {
            for (final s in toUpdate) {
              current = await updater.updateScheduleReminder(
                current.id,
                s.id,
                target,
              );
              mutated = true;
            }
          } catch (_) {
            if (mutated) {
              onChanged?.call();
              await load();
            }
            rethrow;
          }
        } else if (current.schedules.isEmpty &&
            after.reminderEnabled != before.reminderEnabled) {
          current = await _repository.update(current, after);
          mutated = true;
        }
      } else if (patch.isEmpty &&
          after.reminderEnabled != before.reminderEnabled) {
        current = await _repository.update(before, after);
        mutated = true;
      }
    }

    if (mutated) {
      onChanged?.call();
      await load();
    }
    return current;
  }

  Future<Medication> setStopped(String id, bool stopped) =>
      _mutate(() => _repository.setStopped(id, stopped));

  Future<void> delete(String id) => _mutate(() => _repository.delete(id));

  Future<List<DrugCatalogItem>> searchCatalog(String query) =>
      _repository.searchCatalog(query);

  /// Thông tin danh mục của một thuốc (S07-M2i). Repo không hỗ trợ thì coi như không có
  /// thông tin thêm; màn gọi vẫn hiện phần đã có.
  Future<DrugCatalogDetail> fetchCatalogDetail(String catalogId) {
    final repository = _repository;
    if (repository is CatalogDetailSource) {
      return (repository as CatalogDetailSource).fetchCatalogDetail(catalogId);
    }
    return Future.error(
        const MedicationFailure(MedicationFailureKind.notFound));
  }

  /// Kiểm tra tương tác thuốc của người bệnh (PB24, Task 4.02).
  Future<InteractionCheckResult> checkInteractions({
    required String patientId,
    int? candidateMedicationId,
    String? candidateMedicationName,
    double? candidateDoseAmount,
    String? candidateDoseUnit,
    List<int>? medicationIds,
    bool recordHistory = true,
  }) async {
    final result = await _interactionRepository.checkPatientInteractions(
      patientId: patientId,
      candidateMedicationId: candidateMedicationId,
      candidateDoseAmount: candidateDoseAmount,
      candidateDoseUnit: candidateDoseUnit,
      medicationIds: medicationIds,
    );
    if (recordHistory) {
      onInteractionChecked?.call(
        patientId: patientId,
        result: result,
        medicationNames: _checkedMedicationNames(
          candidateMedicationName: candidateMedicationName,
          candidateMedicationId: candidateMedicationId,
          medicationIds: medicationIds,
          result: result,
        ),
      );
    }
    return result;
  }

  List<String> _checkedMedicationNames({
    String? candidateMedicationName,
    int? candidateMedicationId,
    List<int>? medicationIds,
    required InteractionCheckResult result,
  }) {
    final names = <String>[];
    final seen = <String>{};
    void addName(String? value) {
      final trimmed = value?.trim();
      if (trimmed != null && trimmed.isNotEmpty && seen.add(trimmed)) {
        names.add(trimmed);
      }
    }

    String? nameForCatalogId(int id) {
      for (final m in _medications) {
        if (int.tryParse(m.catalogId) == id) return m.name;
      }
      return null;
    }

    addName(candidateMedicationName);
    if (candidateMedicationName == null && candidateMedicationId != null) {
      addName(nameForCatalogId(candidateMedicationId));
    }
    if (medicationIds != null) {
      for (final id in medicationIds) {
        addName(nameForCatalogId(id));
      }
    } else {
      for (final m in _medications) {
        if (m.isActive) addName(m.name);
      }
    }
    for (final m in result.insufficientDataMedications) {
      addName(m.medicationName);
    }
    for (final f in result.interactions) {
      addName(f.medicationAName);
      addName(f.medicationBName);
    }
    return List.unmodifiable(names);
  }

  /// Kiểm tra tương tác thuốc–thức ăn (PB25, Task 4.06).
  Future<DrugFoodInteractionResult> checkFoodInteractions({
    required String patientId,
    String? medicationName,
    String? activeIngredient,
    int? catalogId,
    List<int>? medicationIds,
  }) {
    return _foodInteractionRepository.checkFoodInteractions(
      patientId: patientId,
      medicationName: medicationName,
      activeIngredient: activeIngredient,
      catalogId: catalogId,
      medicationIds: medicationIds,
    );
  }

  /// Ghi xong thì tải lại từ server, không tự sửa danh sách tại chỗ.
  Future<T> _mutate<T>(Future<T> Function() write) async {
    final result = await write();
    onChanged?.call();
    await load();
    return result;
  }

  Medication? getMedicationById(String id) {
    for (final m in _medications) {
      if (m.id == id) return m;
    }
    return null;
  }

  /// Thuốc này đã nằm trong danh sách đang dùng chưa (tránh nhập trùng).
  bool isInUse(String catalogId) =>
      _medications.any((m) => m.catalogId == catalogId && m.isActive);
}

/// Đưa [MedicationController] xuống cây widget, rebuild khi dữ liệu đổi.
class MedicationScope extends InheritedNotifier<MedicationController> {
  const MedicationScope({
    super.key,
    required MedicationController controller,
    required super.child,
  }) : super(notifier: controller);

  /// Lấy controller và đăng ký rebuild khi dữ liệu thay đổi.
  static MedicationController of(BuildContext context) {
    final scope = context.dependOnInheritedWidgetOfExactType<MedicationScope>();
    assert(
        scope != null, 'Không tìm thấy MedicationScope phía trên widget này');
    return scope!.notifier!;
  }

  /// Như [read] nhưng trả `null` khi không có scope (màn mở ngoài app shell).
  static MedicationController? maybeOf(BuildContext context) =>
      context.getInheritedWidgetOfExactType<MedicationScope>()?.notifier;

  /// Lấy controller mà không rebuild — dùng trong callback / initState.
  static MedicationController read(BuildContext context) {
    final scope = context.getInheritedWidgetOfExactType<MedicationScope>();
    assert(
        scope != null, 'Không tìm thấy MedicationScope phía trên widget này');
    return scope!.notifier!;
  }
}
