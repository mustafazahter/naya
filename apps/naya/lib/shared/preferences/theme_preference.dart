import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import 'preference_store.dart';

/// Kullanıcının seçtiği tema: cihazınki, açık ya da koyu. Ayarlardan
/// değişir, cihazda saklanır.
class ThemePreference extends Notifier<ThemeMode> {
  static const _key = 'naya.theme';

  @override
  ThemeMode build() => ThemeMode.system;

  /// Uygulama açılırken saklı seçimi okur.
  Future<void> load() async {
    state = switch (await ref.read(preferenceStoreProvider).read(_key)) {
      'light' => ThemeMode.light,
      'dark' => ThemeMode.dark,
      _ => ThemeMode.system,
    };
  }

  Future<void> choose(ThemeMode mode) async {
    state = mode;
    await ref.read(preferenceStoreProvider).write(_key, mode.name);
  }
}

final themePreferenceProvider = NotifierProvider<ThemePreference, ThemeMode>(
  ThemePreference.new,
);
