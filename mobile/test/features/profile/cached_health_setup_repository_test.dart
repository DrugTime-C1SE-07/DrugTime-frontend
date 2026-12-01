import 'package:drugtime_mobile/features/profile/data/repositories/cached_health_setup_repository.dart';
import 'package:drugtime_mobile/features/profile/domain/entities/health_setup.dart';
import 'package:drugtime_mobile/features/profile/domain/repositories/health_setup_repository.dart';
import 'package:flutter_test/flutter_test.dart';

class _CountingRepo implements HealthSetupRepository {
  int allergenCalls = 0;
  int conditionCalls = 0;
  int reads = 0;
  Object? failure;

  @override
  Future<List<HealthSetupOption<String>>> allergens() async {
    allergenCalls++;
    if (failure case final error?) throw error;
    return const [HealthSetupOption('peanut', 'Đậu phộng')];
  }

  @override
  Future<List<HealthSetupOption<int>>> conditions() async {
    conditionCalls++;
    return const [HealthSetupOption(1, 'Tăng huyết áp')];
  }

  @override
  Future<HealthSetupSnapshot> read() async {
    reads++;
    throw UnimplementedError();
  }

  @override
  dynamic noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
}

void main() {
  late _CountingRepo inner;
  late DateTime now;
  late CachedHealthSetupRepository repo;

  setUp(() {
    inner = _CountingRepo();
    now = DateTime.utc(2026, 11, 30, 8);
    repo = CachedHealthSetupRepository(inner, clock: () => now);
  });

  test('two reads within 24h make one request (AC9)', () async {
    await repo.allergens();
    now = now.add(const Duration(hours: 23, minutes: 59));
    final second = await repo.allergens();
    expect(inner.allergenCalls, 1);
    expect(second.single.name, 'Đậu phộng');
  });

  test('a read after 24h calls the server again (AC9)', () async {
    await repo.conditions();
    now = now.add(const Duration(hours: 24));
    await repo.conditions();
    expect(inner.conditionCalls, 2);
  });

  test('a failed read is not cached (AC9)', () async {
    inner.failure = StateError('offline');
    await expectLater(repo.allergens(), throwsStateError);
    inner.failure = null;
    await repo.allergens();
    await repo.allergens();
    expect(inner.allergenCalls, 2);
  });

  test('clear forces the next read to hit the server (AC7)', () async {
    await repo.allergens();
    await repo.conditions();
    repo.clear();
    await repo.allergens();
    await repo.conditions();
    expect(inner.allergenCalls, 2);
    expect(inner.conditionCalls, 2);
  });

  test('profile reads are never cached', () async {
    await expectLater(repo.read(), throwsUnimplementedError);
    await expectLater(repo.read(), throwsUnimplementedError);
    expect(inner.reads, 2);
  });
}
