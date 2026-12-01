import 'package:flutter_secure_storage/flutter_secure_storage.dart';

import 'preference_store.dart';

PreferenceStore platformPreferenceStore() => _SecurePreferenceStore();

class _SecurePreferenceStore implements PreferenceStore {
  static const _storage = FlutterSecureStorage();

  @override
  Future<String?> read(String key) async {
    try {
      return await _storage.read(key: key);
    } on Object {
      return null;
    }
  }

  @override
  Future<void> write(String key, String value) async {
    try {
      await _storage.write(key: key, value: value);
    } on Object {
      // Tercih saklanamazsa yalnız bu oturumda geçerli kalır.
    }
  }
}
