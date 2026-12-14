import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';
import 'package:flutter/widgets.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_web_plugins/url_strategy.dart';

import 'app/app.dart';
import 'shared/api/api_client.dart';
import 'shared/api/token_store.dart';
import 'shared/preferences/onboarding_preference.dart';
import 'shared/preferences/theme_preference.dart';

Future<void> main() async {
  // Web'de adresler `#/` olmadan: `/urun/<id>`, `/ayarlar`. Sunucu bilinmeyen
  // adreste index.html veriyor (4D); bu çağrı olmadan Flutter adresi yok
  // sayıp kütüphaneyi açıyordu, yenileme ve paylaşılan bağlantı bozuktu.
  // Android'de etkisi yok.
  // Eski `/#/urun/<id>` bağlantıları da açılsın: hash yol adresine çevrilir.
  if (kIsWeb && Uri.base.fragment.startsWith('/')) {
    BrowserPlatformLocation().replaceState(null, '', Uri.base.fragment);
  }
  usePathUrlStrategy();
  WidgetsFlutterBinding.ensureInitialized();
  // Telefonda uygulama dikey kalır; çalışma alanının model ve sohbet
  // bölmesi yatayda sığmıyor. Tablette (kısa kenar 600 dp ve üstü) döner.
  if (!kIsWeb && defaultTargetPlatform == TargetPlatform.android) {
    final view = WidgetsBinding.instance.platformDispatcher.views.first;
    final size = view.physicalSize / view.devicePixelRatio;
    if (size.shortestSide < 600) {
      await SystemChrome.setPreferredOrientations([
        DeviceOrientation.portraitUp,
      ]);
    }
  }
  // Android'de saklı oturum ilk istekten önce yüklensin; yoksa kütüphane
  // misafir gibi istenir ve kullanıcının dosyaları görünmez.
  // Seçilen tema da ilk kareden önce: açılışta yanlış tema yanıp sönmesin.
  // Tanıtımın izlenip izlenmediği de: ilk adres buna göre seçilir.
  // Üçü paralel okunur; Keystore soğuk açılışta yavaş.
  final container = ProviderContainer();
  final (token, _, _) = await (
    container.read(tokenStoreProvider).read(),
    container.read(themePreferenceProvider.notifier).load(),
    container.read(onboardingPreferenceProvider.notifier).load(),
  ).wait;
  container.read(apiClientProvider).token = token;
  runApp(
    UncontrolledProviderScope(container: container, child: const NayaApp()),
  );
}
