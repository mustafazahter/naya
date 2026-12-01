import 'package:web/web.dart' as web;

import 'preference_store.dart';

PreferenceStore platformPreferenceStore() => _LocalPreferenceStore();

class _LocalPreferenceStore implements PreferenceStore {
  @override
  Future<String?> read(String key) async {
    try {
      return web.window.localStorage.getItem(key);
    } on Object {
      // Gizli pencerede depo kapalı olabilir.
      return null;
    }
  }

  @override
  Future<void> write(String key, String value) async {
    try {
      web.window.localStorage.setItem(key, value);
    } on Object {
      // Saklanamazsa yalnız bu oturumda geçerli kalır.
    }
  }
}
