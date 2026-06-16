import 'package:nativee/settings/settings_store.dart';

/// 内存版 SecretStore,供测试使用。
class FakeSecretStore implements SecretStore {
  final Map<String, String> store = {};
  int reads = 0;
  @override
  Future<String?> read(String key) async {
    reads++;
    return store[key];
  }
  @override
  Future<void> write(String key, String value) async => store[key] = value;
  @override
  Future<void> delete(String key) async => store.remove(key);
}
