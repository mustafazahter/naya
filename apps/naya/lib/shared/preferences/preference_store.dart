import 'package:flutter_riverpod/flutter_riverpod.dart';

import 'preference_store_io.dart'
    if (dart.library.js_interop) 'preference_store_web.dart';

/// Küçük, gizli olmayan tercihler (tema gibi). Web'de tarayıcının yerel
/// deposu, Android'de uygulamanın güvenli deposu.
abstract interface class PreferenceStore {
  Future<String?> read(String key);
  Future<void> write(String key, String value);
}

/// Testler için: bellekte.
class MemoryPreferenceStore implements PreferenceStore {
  final _values = <String, String>{};

  @override
  Future<String?> read(String key) async => _values[key];

  @override
  Future<void> write(String key, String value) async => _values[key] = value;
}

final preferenceStoreProvider = Provider<PreferenceStore>(
  (ref) => platformPreferenceStore(),
);
