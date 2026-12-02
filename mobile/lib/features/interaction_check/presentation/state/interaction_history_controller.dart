import 'package:flutter/widgets.dart';

import '../../../medication/presentation/state/medication_controller.dart';
import '../../data/repositories/interaction_history_store.dart';
import '../../domain/entities/interaction_check_result.dart';
import '../../domain/entities/interaction_history_entry.dart';

class InteractionHistoryController extends ChangeNotifier {
  InteractionHistoryController(
    this._store, {
    DateTime Function()? clock,
    this.maxEntries = 50,
  }) : _clock = clock ?? DateTime.now;

  final InteractionHistoryStore _store;
  final DateTime Function() _clock;
  final int maxEntries;

  String? _patientId;
  List<InteractionHistoryItem> _items = const [];
  bool _loading = false;
  bool _rechecking = false;
  String? _recheckError;
  int _generation = 0;
  bool _disposed = false;

  String? get patientId => _patientId;
  List<InteractionHistoryItem> get items => _items;
  bool get loading => _loading;
  bool get rechecking => _rechecking;
  String? get recheckError => _recheckError;

  void _notify() {
    if (!_disposed) notifyListeners();
  }

  Future<void> setPatient(String? patientId) async {
    final normalized = patientId?.trim();
    if (_patientId == normalized) return;
    _patientId = (normalized == null || normalized.isEmpty) ? null : normalized;
    final gen = ++_generation;
    _items = const [];
    _rechecking = false;
    _recheckError = null;
    if (_patientId == null) {
      _loading = false;
      _notify();
      return;
    }
    _loading = true;
    _notify();
    try {
      final loaded = await _store.read(_patientId!);
      if (_disposed || gen != _generation) return;
      final sorted = [...loaded]
        ..sort((a, b) => b.checkedAt.compareTo(a.checkedAt));
      _items = List.unmodifiable(sorted);
    } catch (_) {
      if (_disposed || gen != _generation) return;
      _items = const [];
    } finally {
      if (!_disposed && gen == _generation) {
        _loading = false;
        _notify();
      }
    }
  }

  Future<InteractionHistoryItem> recordCheck({
    required String patientId,
    required InteractionCheckResult result,
    required List<String> medicationNames,
    DateTime? checkedAt,
  }) async {
    final now = (checkedAt ?? _clock()).toUtc();
    final uniqueNames = <String>[];
    final seen = <String>{};
    for (final raw in medicationNames) {
      final trimmed = raw.trim();
      if (trimmed.isEmpty) continue;
      if (seen.add(trimmed)) uniqueNames.add(trimmed);
    }
    for (final m in result.insufficientDataMedications) {
      final name = m.medicationName.trim();
      if (name.isNotEmpty && seen.add(name)) uniqueNames.add(name);
    }
    for (final f in result.interactions) {
      final a = f.medicationAName?.trim();
      final b = f.medicationBName?.trim();
      if (a != null && a.isNotEmpty && seen.add(a)) uniqueNames.add(a);
      if (b != null && b.isNotEmpty && seen.add(b)) uniqueNames.add(b);
    }

    final item = InteractionHistoryItem(
      id: 'check-${now.microsecondsSinceEpoch}',
      checkedAt: now,
      medicationCount: uniqueNames.isNotEmpty
          ? uniqueNames.length
          : result.insufficientDataMedications.length,
      status: result.status,
      findings: List.unmodifiable(result.interactions),
      insufficientDataMedications:
          List.unmodifiable(result.insufficientDataMedications),
      allMedicationNames: List.unmodifiable(uniqueNames),
      disclaimer: result.disclaimer.isNotEmpty
          ? result.disclaimer
          : nfr03Disclaimer,
    );

    final targetPatient = patientId.trim();
    if (targetPatient.isEmpty) return item;

    if (targetPatient == _patientId) {
      final updated = [item, ..._items].take(maxEntries).toList();
      _items = List.unmodifiable(updated);
      _notify();
      await _store.write(targetPatient, _items);
    } else {
      final existing = await _store.read(targetPatient);
      final updated = [item, ...existing].take(maxEntries).toList();
      await _store.write(targetPatient, updated);
    }
    return item;
  }

  Future<void> updateUserActions(String itemId, List<String> actions) async {
    final targetPatient = _patientId;
    if (targetPatient == null) return;
    final clean = List<String>.unmodifiable(
      [for (final a in actions) if (a.trim().isNotEmpty) a.trim()],
    );
    var changed = false;
    final updated = [
      for (final item in _items)
        if (item.id == itemId)
          (() {
            changed = true;
            return item.copyWith(userActions: clean);
          })()
        else
          item,
    ];
    if (!changed) return;
    _items = List.unmodifiable(updated);
    _notify();
    await _store.write(targetPatient, _items);
  }

  Future<bool> recheckNow(MedicationController medications) async {
    final targetPatient = _patientId;
    if (targetPatient == null || targetPatient.isEmpty || _rechecking) {
      return false;
    }
    final gen = _generation;
    _rechecking = true;
    _recheckError = null;
    _notify();
    try {
      if (!medications.hasLoaded && medications.medications.isEmpty) {
        await medications.load();
        if (_disposed || gen != _generation) return false;
      }
      final activeMeds =
          medications.medications.where((m) => m.isActive).toList();
      if (activeMeds.isEmpty) {
        _recheckError = 'Chưa có thuốc đang dùng để kiểm tra tương tác.';
        return false;
      }
      final ids = activeMeds
          .map((m) => int.tryParse(m.catalogId))
          .whereType<int>()
          .toList();
      final result = await medications.checkInteractions(
        patientId: targetPatient,
        medicationIds: ids.isEmpty ? null : ids,
        recordHistory: false,
      );
      if (_disposed || gen != _generation) return false;
      await recordCheck(
        patientId: targetPatient,
        result: result,
        medicationNames: [for (final m in activeMeds) m.name],
      );
      return true;
    } catch (_) {
      if (_disposed || gen != _generation) return false;
      _recheckError =
          'Không thể kiểm tra tương tác lúc này. Vui lòng thử lại.';
      return false;
    } finally {
      if (!_disposed && gen == _generation) {
        _rechecking = false;
        _notify();
      }
    }
  }

  @override
  void dispose() {
    _disposed = true;
    _generation++;
    super.dispose();
  }
}

class InteractionHistoryScope
    extends InheritedNotifier<InteractionHistoryController> {
  const InteractionHistoryScope({
    super.key,
    required InteractionHistoryController controller,
    required super.child,
  }) : super(notifier: controller);

  static InteractionHistoryController? maybeOf(BuildContext context) => context
      .dependOnInheritedWidgetOfExactType<InteractionHistoryScope>()
      ?.notifier;

  static InteractionHistoryController? maybeRead(BuildContext context) =>
      context
          .getInheritedWidgetOfExactType<InteractionHistoryScope>()
          ?.notifier;

  static InteractionHistoryController of(BuildContext context) =>
      maybeOf(context)!;

  static InteractionHistoryController read(BuildContext context) =>
      maybeRead(context)!;
}
