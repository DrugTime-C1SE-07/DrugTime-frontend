import '../../domain/entities/health_setup.dart';
import '../../domain/repositories/health_setup_repository.dart';

/// Giữ danh mục dị ứng / bệnh nền (dữ liệu chung, ít đổi) trong RAM tối đa [ttl].
/// Hồ sơ của người dùng ([read], [save]) luôn đi thẳng tới server.
class CachedHealthSetupRepository implements HealthSetupRepository {
  CachedHealthSetupRepository(
    this._inner, {
    DateTime Function()? clock,
    this.ttl = const Duration(hours: 24),
  }) : _clock = clock ?? DateTime.now;

  final HealthSetupRepository _inner;
  final DateTime Function() _clock;
  final Duration ttl;

  _Entry<List<HealthSetupOption<String>>>? _allergens;
  _Entry<List<HealthSetupOption<int>>>? _conditions;

  /// Đăng xuất / đổi tài khoản: lần đọc sau gọi lại server.
  void clear() {
    _allergens = null;
    _conditions = null;
  }

  @override
  Future<List<HealthSetupOption<String>>> allergens() =>
      _cached(() => _allergens, (e) => _allergens = e, _inner.allergens);

  @override
  Future<List<HealthSetupOption<int>>> conditions() =>
      _cached(() => _conditions, (e) => _conditions = e, _inner.conditions);

  Future<T> _cached<T>(_Entry<T>? Function() current,
      void Function(_Entry<T>?) store, Future<T> Function() fetch) {
    final now = _clock();
    final entry = current();
    if (entry != null && now.difference(entry.at) < ttl) return entry.value;
    final fresh = _Entry(fetch(), now);
    store(fresh);
    // Lỗi không được giữ: lần gọi sau thử lại server.
    fresh.value.then((_) {}, onError: (Object _) {
      if (identical(current(), fresh)) store(null);
    });
    return fresh.value;
  }

  @override
  Future<HealthSetupSnapshot> read() => _inner.read();

  @override
  Future<HealthSetupSnapshot> save(
    String revision, {
    HealthSetupStep<String>? allergies,
    HealthSetupStep<int>? conditions,
    HealthSetupStep<int>? physiological,
  }) =>
      _inner.save(revision,
          allergies: allergies,
          conditions: conditions,
          physiological: physiological);
}

class _Entry<T> {
  const _Entry(this.value, this.at);
  final Future<T> value;
  final DateTime at;
}
