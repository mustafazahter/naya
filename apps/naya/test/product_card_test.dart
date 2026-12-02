import 'package:flutter/material.dart';
import 'package:flutter/semantics.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:naya/entities/product/product.dart';
import 'package:naya/entities/product/product_card.dart';
import 'package:naya/shared/ui/theme.dart';

const _product = Product(
  id: 'bisiklet',
  title: 'Dağ Bisikleti',
  subtitle: 'Şablon',
  category: ProductCategory.car,
  partCount: 3,
  faultCount: 2,
  moduleCount: 10,
);

void main() {
  NayaFonts.useGoogleFonts = false;

  Future<void> pump(
    WidgetTester tester, {
    VoidCallback? onOpen,
    VoidCallback? onExport,
  }) async {
    await tester.pumpWidget(
      MaterialApp(
        theme: buildTheme(Brightness.light),
        home: Scaffold(
          body: Center(
            child: SizedBox(
              width: 320,
              height: 420,
              child: ProductCard(
                product: _product,
                index: 0,
                onOpen: onOpen ?? () {},
                onExport: onExport,
              ),
            ),
          ),
        ),
      ),
    );
    await tester.pumpAndSettle();
  }

  testWidgets('⋯ menüsünden indir seçilince indirme çalışır', (tester) async {
    var exported = 0;
    var opened = 0;
    await pump(tester, onOpen: () => opened++, onExport: () => exported++);
    await tester.tap(find.byTooltip('Dosya işlemleri'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('.naya olarak indir'));
    await tester.pumpAndSettle();
    expect(exported, 1);
    // Menüye basmak kartı açmaz.
    expect(opened, 0);
  });

  testWidgets('karta basınca ürün açılır', (tester) async {
    var opened = 0;
    await pump(tester, onOpen: () => opened++, onExport: () {});
    await tester.tap(find.text('Dağ Bisikleti'));
    expect(opened, 1);
  });

  testWidgets('ekran okuyucu kartı ve menüyü ayrı düğme bulur', (tester) async {
    final semantics = tester.ensureSemantics();
    await pump(tester, onExport: () {});
    final card = tester.getSemantics(
      find.bySemanticsLabel(RegExp(r'^Dağ Bisikleti, .*Açmak için dokun\.$')),
    );
    final menu = tester.getSemantics(find.byTooltip('Dosya işlemleri'));
    expect(menu.id, isNot(card.id));
    expect(menu.tooltip, 'Dosya işlemleri');
    expect(menu.getSemanticsData().hasAction(SemanticsAction.tap), isTrue);
    expect(card.getSemanticsData().hasAction(SemanticsAction.tap), isTrue);
    semantics.dispose();
  });

  testWidgets('indirme verilmezse menü yok', (tester) async {
    await pump(tester);
    expect(find.byTooltip('Dosya işlemleri'), findsNothing);
  });
}
