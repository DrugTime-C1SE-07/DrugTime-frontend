import '../storage/secure_storage.dart';

/// Tài khoản có liều chưa đồng bộ khi phiên hết hạn (QD-06): chỉ tài khoản này được
/// đăng nhập lại trên máy cho tới khi dữ liệu được gửi đi.
abstract interface class PendingOwnerStore {
  Future<String?> read();
  Future<void> write(String userId);
  Future<void> clear();
}

class SecurePendingOwnerStore implements PendingOwnerStore {
  SecurePendingOwnerStore(this._storage);

  static const _key = 'pending_owner_user_id';
  final SecureStorage _storage;

  @override
  Future<String?> read() => _storage.read(key: _key);

  @override
  Future<void> write(String userId) => _storage.write(key: _key, value: userId);

  @override
  Future<void> clear() => _storage.delete(key: _key);
}

/// Bản lưu trong RAM, dùng cho test.
class MemoryPendingOwnerStore implements PendingOwnerStore {
  MemoryPendingOwnerStore([this.userId]);

  String? userId;

  @override
  Future<String?> read() async => userId;

  @override
  Future<void> write(String userId) async => this.userId = userId;

  @override
  Future<void> clear() async => userId = null;
}
