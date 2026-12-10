import 'package:drugtime_mobile/core/auth/device_id_store.dart';
import 'package:drugtime_mobile/core/auth/pending_owner_store.dart';
import 'package:drugtime_mobile/core/storage/secure_storage.dart';
import 'package:flutter_secure_storage/flutter_secure_storage.dart';
import 'package:flutter_test/flutter_test.dart';

final _uuidV4 = RegExp(
    r'^[0-9a-f]{8}-[0-9a-f]{4}-4[0-9a-f]{3}-[89ab][0-9a-f]{3}-[0-9a-f]{12}$');

void main() {
  setUp(() => FlutterSecureStorage.setMockInitialValues({}));

  SecureStorage storage() =>
      SecureStorage(storage: const FlutterSecureStorage());

  test('device id là UUID v4 và ổn định giữa hai lần đọc', () async {
    final first = await DeviceIdStore(storage()).read();
    final second = await DeviceIdStore(storage()).read();

    expect(first, matches(_uuidV4));
    expect(second, first);
  });

  test('giá trị lưu sai định dạng thì sinh lại', () async {
    FlutterSecureStorage.setMockInitialValues({'device_id_v1': 'not-a-uuid'});

    expect(await DeviceIdStore(storage()).read(), matches(_uuidV4));
  });

  test('newUuidV4 không trùng', () {
    final ids = {for (var i = 0; i < 200; i++) newUuidV4()};
    expect(ids, hasLength(200));
    expect(ids.every(_uuidV4.hasMatch), isTrue);
  });

  test('pending owner ghi, đọc, xóa', () async {
    final store = SecurePendingOwnerStore(storage());
    expect(await store.read(), isNull);
    await store.write('u-1');
    expect(await SecurePendingOwnerStore(storage()).read(), 'u-1');
    await store.clear();
    expect(await store.read(), isNull);
  });
}
