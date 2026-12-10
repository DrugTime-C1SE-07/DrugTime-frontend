import 'dart:math';

import '../storage/secure_storage.dart';

/// Mã thiết bị gửi kèm khi đăng nhập; server chỉ ghi nhận vào phiên, không dùng để chặn.
/// Sinh một lần và giữ qua các lần đăng xuất.
class DeviceIdStore {
  DeviceIdStore(this._storage);

  static const _key = 'device_id_v1';
  static final _uuidV4 = RegExp(
      r'^[0-9a-f]{8}-[0-9a-f]{4}-4[0-9a-f]{3}-[89ab][0-9a-f]{3}-[0-9a-f]{12}$');

  final SecureStorage _storage;

  Future<String> read() async {
    final saved = await _storage.read(key: _key);
    if (saved != null && _uuidV4.hasMatch(saved)) return saved;
    final id = newUuidV4();
    await _storage.write(key: _key, value: id);
    return id;
  }
}

/// UUID v4 (RFC 4122) từ `Random.secure()`; app chưa có gói `uuid`.
String newUuidV4() {
  final random = Random.secure();
  final bytes = List<int>.generate(16, (_) => random.nextInt(256));
  bytes[6] = (bytes[6] & 0x0f) | 0x40;
  bytes[8] = (bytes[8] & 0x3f) | 0x80;
  final hex = bytes.map((b) => b.toRadixString(16).padLeft(2, '0')).join();
  return '${hex.substring(0, 8)}-${hex.substring(8, 12)}-'
      '${hex.substring(12, 16)}-${hex.substring(16, 20)}-${hex.substring(20)}';
}
