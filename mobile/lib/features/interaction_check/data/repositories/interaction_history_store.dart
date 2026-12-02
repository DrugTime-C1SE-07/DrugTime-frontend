import 'dart:convert';

import 'package:shared_preferences/shared_preferences.dart';

import '../../domain/entities/interaction_history_entry.dart';

abstract interface class InteractionHistoryStore {
  Future<List<InteractionHistoryItem>> read(String patientId);
  Future<void> write(String patientId, List<InteractionHistoryItem> items);
  Future<void> clear(String patientId);
}

class MemoryInteractionHistoryStore implements InteractionHistoryStore {
  final Map<String, List<InteractionHistoryItem>> _byPatient = {};

  @override
  Future<List<InteractionHistoryItem>> read(String patientId) async {
    return List.unmodifiable(_byPatient[patientId] ?? const []);
  }

  @override
  Future<void> write(
    String patientId,
    List<InteractionHistoryItem> items,
  ) async {
    _byPatient[patientId] = List.unmodifiable(items);
  }

  @override
  Future<void> clear(String patientId) async {
    _byPatient.remove(patientId);
  }
}

class SharedPreferencesInteractionHistoryStore
    implements InteractionHistoryStore {
  SharedPreferencesInteractionHistoryStore({
    Future<SharedPreferences> Function()? prefsProvider,
    this.maxEntries = 50,
  }) : _prefsProvider = prefsProvider ?? SharedPreferences.getInstance;

  static const _keyPrefix = 'interaction_history_v1_';

  final Future<SharedPreferences> Function() _prefsProvider;
  final int maxEntries;

  String _storageKey(String patientId) => '$_keyPrefix$patientId';

  @override
  Future<List<InteractionHistoryItem>> read(String patientId) async {
    if (patientId.trim().isEmpty) return const [];
    final prefs = await _prefsProvider();
    final raw = prefs.getString(_storageKey(patientId));
    if (raw == null || raw.trim().isEmpty) return const [];
    try {
      final decoded = jsonDecode(raw);
      if (decoded is! List) return const [];
      final items = <InteractionHistoryItem>[];
      for (final entry in decoded) {
        if (entry is Map<String, dynamic>) {
          try {
            items.add(InteractionHistoryItem.fromJson(entry));
          } on FormatException {
            // Bỏ qua bản ghi hỏng thay vì làm mất toàn bộ lịch sử.
          }
        }
      }
      return List.unmodifiable(items);
    } on FormatException {
      return const [];
    }
  }

  @override
  Future<void> write(
    String patientId,
    List<InteractionHistoryItem> items,
  ) async {
    if (patientId.trim().isEmpty) return;
    final prefs = await _prefsProvider();
    final capped = items.take(maxEntries).toList(growable: false);
    final payload = jsonEncode([for (final item in capped) item.toJson()]);
    await prefs.setString(_storageKey(patientId), payload);
  }

  @override
  Future<void> clear(String patientId) async {
    if (patientId.trim().isEmpty) return;
    final prefs = await _prefsProvider();
    await prefs.remove(_storageKey(patientId));
  }
}
