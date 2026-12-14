import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:go_router/go_router.dart';
import 'package:naya/app/app.dart';
import 'package:naya/app/router.dart';
import 'package:naya/pages/onboarding/onboarding_scenes.dart';
import 'package:naya/shared/api/api_client.dart';
import 'package:naya/shared/api/token_store.dart';
import 'package:naya/shared/preferences/onboarding_preference.dart';
import 'package:naya/shared/preferences/preference_store.dart';
import 'package:naya/shared/ui/theme.dart';

import 'fake_api.dart';

const _cover = 'Bakım kitabı, artık üç boyutlu.';
const _firstStep = 'Ne olduğunu yaz.';
const _lastStep = 'Kendi dokümanın ya da hazır şablon.';

/// Uygulamayı gerçek açılış gibi başlatır: saklı tercih okunur, ilk adres
/// ona göre seçilir.
Future<MemoryPreferenceStore> _launch(
  WidgetTester tester, {
  Size size = const Size(390, 844),
  bool seen = false,
}) async {
  tester.view.physicalSize = size;
  tester.view.devicePixelRatio = 1;
  addTearDown(tester.view.reset);
  final store = MemoryPreferenceStore();
  if (seen) await store.write('naya.intro', 'seen');
  final container = ProviderContainer(
    overrides: [
      preferenceStoreProvider.overrideWithValue(store),
      apiClientProvider.overrideWithValue(fakeApi()),
      tokenStoreProvider.overrideWithValue(MemoryTokenStore()),
    ],
  );
  addTearDown(container.dispose);
  await container.read(onboardingPreferenceProvider.notifier).load();
  await tester.pumpWidget(
    UncontrolledProviderScope(container: container, child: const NayaApp()),
  );
  await _step(tester);
  return store;
}

/// Sahneler döngüde; `pumpAndSettle` bitmez. Geçişlerin bitmesi yeter.
Future<void> _step(WidgetTester tester) async {
  await tester.pump();
  await tester.pump(const Duration(milliseconds: 700));
}

Future<void> _tap(WidgetTester tester, String text) async {
  await tester.tap(find.text(text));
  await _step(tester);
}

void main() {
  NayaFonts.useGoogleFonts = false;

  testWidgets('ilk açılışta çıkar, adım adım ilerler, şablonla biter', (
    tester,
  ) async {
    final store = await _launch(tester);
    expect(find.text(_cover), findsOneWidget);
    expect(find.textContaining('S1000D teknik dokümanlarını'), findsOneWidget);

    await _tap(tester, 'Nasıl çalışır');
    expect(find.text(_firstStep), findsOneWidget);
    expect(find.text('01 / 04'), findsOneWidget);

    await _tap(tester, 'İleri');
    expect(find.text('Model tarar, parçayı gösterir.'), findsOneWidget);
    await _tap(tester, 'İleri');
    expect(find.text('Kart açılır, prosedür hazır.'), findsOneWidget);
    await _tap(tester, 'İleri');
    expect(find.text(_lastStep), findsOneWidget);
    expect(find.text('04 / 04'), findsOneWidget);
    expect(find.text('İleri'), findsNothing);

    // Geri düğmesi bir önceki adıma döner.
    await tester.tap(find.byTooltip('Önceki adım'));
    await _step(tester);
    expect(find.text('Kart açılır, prosedür hazır.'), findsOneWidget);
    await _tap(tester, 'İleri');

    expect(await store.read('naya.intro'), isNull);
    await _tap(tester, 'Hazır şablonla başla');
    expect(_path(tester), AppRoutes.library);
    expect(await store.read('naya.intro'), 'seen');
  });

  testWidgets('geçiş bitince sahne baştan kurulmaz', (tester) async {
    await _launch(tester);
    await tester.tap(find.text('Nasıl çalışır'));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 100));
    final scene = find.byWidgetPredicate(
      (w) => w is OnboardingScene && w.step == 1,
    );
    final during = tester.state(scene);
    await tester.pump(const Duration(milliseconds: 900));
    // Aynı State: animasyon kaldığı yerden sürer, başa sarmaz.
    expect(identical(tester.state(scene), during), isTrue);
  });

  testWidgets('atlanınca kütüphane açılır ve bir daha çıkmaz', (tester) async {
    final store = await _launch(tester);
    await _tap(tester, 'ATLA');
    expect(find.text(_cover), findsNothing);
    expect(_path(tester), AppRoutes.library);
    expect(await store.read('naya.intro'), 'seen');
  });

  testWidgets('izlendiyse kütüphaneden başlar', (tester) async {
    await _launch(tester, seen: true);
    expect(find.text(_cover), findsNothing);
    expect(_path(tester), AppRoutes.library);
  });

  testWidgets('son adımda zip içe aktarma açılır', (tester) async {
    await _launch(tester, size: const Size(1440, 900));
    for (var i = 0; i < 4; i++) {
      await tester.sendKeyEvent(LogicalKeyboardKey.arrowRight);
      await _step(tester);
    }
    expect(find.text(_lastStep), findsOneWidget);
    await _tap(tester, 'S1000D zip\'ini içe aktar');
    expect(find.text(_lastStep), findsNothing);
    expect(_path(tester), AppRoutes.import);
  });

  testWidgets('klavyeyle gezilir, Esc atlar', (tester) async {
    final store = await _launch(tester, size: const Size(1280, 800));
    await tester.sendKeyEvent(LogicalKeyboardKey.arrowRight);
    await _step(tester);
    expect(find.text(_firstStep), findsOneWidget);
    await tester.sendKeyEvent(LogicalKeyboardKey.arrowLeft);
    await _step(tester);
    expect(find.text(_cover), findsOneWidget);
    await tester.sendKeyEvent(LogicalKeyboardKey.escape);
    await _step(tester);
    expect(_path(tester), AppRoutes.library);
    expect(await store.read('naya.intro'), 'seen');
  });

  testWidgets('kaydırarak adım değişir', (tester) async {
    await _launch(tester);
    await tester.fling(find.text(_cover), const Offset(-300, 0), 1200);
    await _step(tester);
    expect(find.text(_firstStep), findsOneWidget);
    await tester.fling(find.text(_firstStep), const Offset(300, 0), 1200);
    await _step(tester);
    expect(find.text(_cover), findsOneWidget);
  });

  testWidgets('hareket azaltılınca sahneler durur', (tester) async {
    tester.platformDispatcher.accessibilityFeaturesTestValue =
        const FakeAccessibilityFeatures(disableAnimations: true);
    addTearDown(tester.platformDispatcher.clearAccessibilityFeaturesTestValue);
    await _launch(tester);
    // Döngü olsaydı bu çağrı zaman aşımına düşerdi.
    await tester.pumpAndSettle();
    await tester.tap(find.text('Nasıl çalışır'));
    await tester.pumpAndSettle();
    expect(find.text(_firstStep), findsOneWidget);
    expect(find.text(_cover), findsNothing);
  });

  testWidgets('ekran okuyucu adımı ve çizimi okur', (tester) async {
    final semantics = tester.ensureSemantics();
    await _launch(tester);
    await _tap(tester, 'Nasıl çalışır');
    expect(find.bySemanticsLabel('Adım 1 / 4'), findsOneWidget);
    expect(
      find.bySemanticsLabel(RegExp('Frene basınca tıkırtı geliyor')),
      findsOneWidget,
    );
    expect(find.bySemanticsLabel('Tanıtımı atla'), findsOneWidget);
    semantics.dispose();
  });

  testWidgets('dar ve geniş ekranda taşma yok, iki tema', (tester) async {
    for (final size in const [
      Size(390, 844),
      Size(1440, 900),
      Size(844, 390),
    ]) {
      for (final brightness in Brightness.values) {
        tester.platformDispatcher.platformBrightnessTestValue = brightness;
        await _launch(tester, size: size);
        for (var i = 0; i < 4; i++) {
          await tester.sendKeyEvent(LogicalKeyboardKey.arrowRight);
          await _step(tester);
        }
        expect(tester.takeException(), isNull);
        await tester.pumpWidget(const SizedBox());
      }
    }
    tester.platformDispatcher.clearPlatformBrightnessTestValue();
  });

  testWidgets('ayarlardan yeniden açılır, atlayınca ayarlara döner', (
    tester,
  ) async {
    await _launch(tester, seen: true, size: const Size(1400, 1000));
    unawaited(router(tester).push(AppRoutes.settings));
    await _step(tester);
    await _tap(tester, 'Tanıtımı gör');
    expect(find.text(_cover), findsOneWidget);
    await _tap(tester, 'ATLA');
    expect(find.text(_cover), findsNothing);
    expect(find.text('Ayarlar'), findsOneWidget);
  });
}

GoRouter router(WidgetTester tester) {
  final container = ProviderScope.containerOf(
    tester.element(find.byType(NayaApp)),
  );
  return container.read(routerProvider);
}

String _path(WidgetTester tester) =>
    router(tester).routerDelegate.currentConfiguration.uri.path;
