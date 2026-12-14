import 'package:flutter_riverpod/flutter_riverpod.dart';

import 'preference_store.dart';

/// Tanıtım izlendi mi. İlk açılışta bir kez gösterilir; atlanınca ya da
/// bitince cihazda saklanır. Ayarlardan yeniden açılabilir.
///
/// Saklı değer okunmadan önce "izlendi" sayılır: değer yüklenmemişse
/// (testler, okuma hatası) kullanıcının önüne tanıtım çıkmaz.
class OnboardingPreference extends Notifier<bool> {
  static const _key = 'naya.intro';

  @override
  bool build() => true;

  /// Uygulama açılırken saklı değeri okur.
  Future<void> load() async {
    state = await ref.read(preferenceStoreProvider).read(_key) == 'seen';
  }

  Future<void> markSeen() async {
    state = true;
    await ref.read(preferenceStoreProvider).write(_key, 'seen');
  }
}

final onboardingPreferenceProvider =
    NotifierProvider<OnboardingPreference, bool>(OnboardingPreference.new);
