import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:naya/entities/product/product.dart';
import 'package:naya/entities/product/product_content.dart';
import 'package:naya/shared/ui/theme.dart';
import 'package:naya/widgets/viewer_panel/book_panel.dart';
import 'package:naya_format/naya_format.dart';
import 'package:naya_s1000d/naya_s1000d.dart';

const _dm1 = 'DMC-X-A-00-00-00-00A-040A-D';
const _dm2 = 'DMC-X-A-11-00-00-00A-040A-D';
const _missing = 'DMC-X-A-99-00-00-00A-040A-D';

String _ref(String sys) =>
    '<dmRef><dmRefIdent><dmCode modelIdentCode="X" systemDiffCode="A" '
    'systemCode="$sys" subSystemCode="0" subSubSystemCode="0" assyCode="00" '
    'disassyCode="00" disassyCodeVariant="A" infoCode="040" '
    'infoCodeVariant="A" itemLocationCode="D"/></dmRefIdent>'
    '<dmRefAddressItems><dmTitle><techName>Sistem $sys</techName>'
    '</dmTitle></dmRefAddressItems></dmRef>';

final _pm = PublicationModule.parse('''
<pm>
  <identAndStatusSection><pmAddress>
    <pmIdent><pmCode modelIdentCode="X" pmIssuer="00000" pmNumber="00001" pmVolume="00"/></pmIdent>
    <pmAddressItems><pmTitle>Kullanım kılavuzu</pmTitle></pmAddressItems>
  </pmAddress></identAndStatusSection>
  <content>
    <pmEntry><pmEntryTitle>Giriş</pmEntryTitle>${_ref('00')}
      <pmEntry><pmEntryTitle>Eksik</pmEntryTitle>${_ref('99')}</pmEntry>
    </pmEntry>
  </content>
</pm>''');

Product _product({String? kind, int faults = 0}) => Product.fromJson({
  'id': 'p',
  'title': 'Araç',
  'kind': ?kind,
  'faultCount': faults,
});

void main() {
  NayaFonts.useGoogleFonts = false;

  group('modelin yerinde kitap', () {
    test('arızasız içe aktarmada kitap', () {
      expect(_product(kind: 'imported').showsBook, isTrue);
    });

    test('arızalı içe aktarmada model', () {
      expect(_product(kind: 'imported', faults: 2).showsBook, isFalse);
    });

    test('şablonda ve eski sunucuda model', () {
      expect(_product(kind: 'template').showsBook, isFalse);
      expect(_product().showsBook, isFalse);
    });
  });

  testWidgets('kitap PM bölümlerini ve yayında olmayan DM\'leri listeler', (
    tester,
  ) async {
    tester.view.physicalSize = const Size(900, 1600);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    final opened = <String>[];
    final content = ProductContent(
      productId: 'p',
      parts: PartsFile(const []),
      entryNames: [
        'csdb/${_dm1}_001-00_EN-CA.XML',
        'csdb/${_dm2}_001-00_EN-CA.XML',
      ],
    );
    await tester.pumpWidget(
      ProviderScope(
        overrides: [
          productContentProvider.overrideWith((ref, id) => content),
          publicationProvider.overrideWith((ref, id) => _pm),
          dataModuleProvider.overrideWith(
            (ref, key) => Future<DmDocument>.error(StateError('yok')),
          ),
        ],
        child: MaterialApp(
          theme: buildTheme(Brightness.dark),
          home: Scaffold(
            body: BookPanel(
              productId: 'p',
              title: 'Araç',
              onOpenModule: opened.add,
            ),
          ),
        ),
      ),
    );
    await tester.pumpAndSettle();

    expect(find.text('Kullanım kılavuzu'), findsOneWidget);
    expect(find.text('Giriş'), findsOneWidget);
    expect(find.text('Sistem 00'), findsOneWidget);
    // PM'de var, dosyada yok: açılamaz.
    expect(find.text('$_missing · bu dosyada yok'), findsOneWidget);
    await tester.tap(find.text('Sistem 99'));
    expect(opened, isEmpty);
    // PM'de geçmeyen DM sonda.
    expect(find.text('Yayında geçmeyenler'), findsOneWidget);
    expect(find.text(_dm2), findsWidgets);

    await tester.tap(find.text('Sistem 00'));
    expect(opened, [_dm1]);
  });

  testWidgets('PM yoksa DM\'ler düz listelenir', (tester) async {
    await tester.pumpWidget(
      ProviderScope(
        overrides: [
          productContentProvider.overrideWith(
            (ref, id) => ProductContent(
              productId: 'p',
              parts: PartsFile(const []),
              entryNames: ['csdb/${_dm1}_001-00_EN-CA.XML'],
            ),
          ),
          publicationProvider.overrideWith((ref, id) => null),
          dataModuleProvider.overrideWith(
            (ref, key) => Future<DmDocument>.error(StateError('yok')),
          ),
        ],
        child: MaterialApp(
          theme: buildTheme(Brightness.dark),
          home: Scaffold(
            body: BookPanel(
              productId: 'p',
              title: 'Araç',
              onOpenModule: (_) {},
            ),
          ),
        ),
      ),
    );
    await tester.pumpAndSettle();
    expect(find.text(_dm1), findsWidgets);
    expect(find.text('Yayında geçmeyenler'), findsNothing);
  });
}
