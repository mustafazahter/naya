import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:naya/pages/sign_in/sign_in_page.dart';
import 'package:naya/shared/ui/theme.dart';

void main() {
  NayaFonts.useGoogleFonts = false;

  // Sahne sürekli döndüğü için pumpAndSettle yerine sabit adımlar.
  Future<void> settle(WidgetTester tester) async {
    for (var i = 0; i < 12; i++) {
      await tester.pump(const Duration(milliseconds: 100));
    }
  }

  Future<void> pump(WidgetTester tester, Size size) async {
    tester.view.physicalSize = size;
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    await tester.pumpWidget(
      ProviderScope(
        child: MaterialApp(
          theme: buildTheme(Brightness.light),
          home: SignInPage(onDone: () {}),
        ),
      ),
    );
    await settle(tester);
  }

  Future<void> openRegister(WidgetTester tester) async {
    await tester.tap(find.text('Hesap aç').first);
    await settle(tester);
  }

  testWidgets('girişte şifre tekrarı yok, kayıtta var', (tester) async {
    await pump(tester, const Size(400, 860));
    expect(find.text('ŞİFRE TEKRAR'), findsNothing);
    await openRegister(tester);
    expect(find.text('ŞİFRE TEKRAR'), findsOneWidget);
  });

  testWidgets('şifreler aynı değilse hesap açılmaz', (tester) async {
    await pump(tester, const Size(400, 860));
    await openRegister(tester);
    final inputs = find.byType(EditableText);
    expect(inputs, findsNWidgets(3));
    await tester.enterText(inputs.at(0), 'yeni@ornek.com');
    await tester.enterText(inputs.at(1), 'uzun-sifre-1');
    await tester.enterText(inputs.at(2), 'uzun-sifre-2');
    await tester.ensureVisible(find.widgetWithText(FilledButton, 'Hesap aç'));
    await settle(tester);
    await tester.tap(find.widgetWithText(FilledButton, 'Hesap aç'));
    await settle(tester);
    expect(find.text('Şifreler aynı değil.'), findsOneWidget);
  });

  testWidgets('kısa şifre istek gitmeden reddedilir', (tester) async {
    await pump(tester, const Size(400, 860));
    await openRegister(tester);
    final inputs = find.byType(EditableText);
    await tester.enterText(inputs.at(0), 'yeni@ornek.com');
    await tester.enterText(inputs.at(1), 'kisa');
    await tester.enterText(inputs.at(2), 'kisa');
    await tester.ensureVisible(find.widgetWithText(FilledButton, 'Hesap aç'));
    await settle(tester);
    await tester.tap(find.widgetWithText(FilledButton, 'Hesap aç'));
    await settle(tester);
    expect(find.text('Şifre en az 8 karakter olmalı.'), findsOneWidget);
  });

  testWidgets('geniş ekranda da şifre tekrarı çıkar', (tester) async {
    await pump(tester, const Size(1280, 860));
    await openRegister(tester);
    expect(find.text('ŞİFRE TEKRAR'), findsOneWidget);
  });
}
