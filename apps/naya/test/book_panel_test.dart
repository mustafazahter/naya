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

  testWidgets('aynı adlı DM\'ler açılır grupta, bilgi adıyla', (tester) async {
    tester.view.physicalSize = const Size(900, 1600);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    const codes = [
      'DMC-X-A-00-00-00-00A-001A-D',
      'DMC-X-A-00-00-00-00A-002A-D',
      'DMC-X-A-00-00-00-00A-009A-D',
      'DMC-X-A-11-00-00-00A-040A-D',
    ];
    DmDocument doc(String tech, String? info) => DmDocument.parse(
      '''
<dmodule><identAndStatusSection><dmAddress><dmIdent>
  <dmCode modelIdentCode="X" systemDiffCode="A" systemCode="00" subSystemCode="0"
    subSubSystemCode="0" assyCode="00" disassyCode="00" disassyCodeVariant="A"
    infoCode="001" infoCodeVariant="A" itemLocationCode="D"/>
  <issueInfo issueNumber="001" inWork="00"/><language languageIsoCode="en" countryIsoCode="US"/>
</dmIdent><dmAddressItems><issueDate year="2026" month="1" day="1"/>
  <dmTitle><techName>$tech</techName>${info == null ? '' : '<infoName>$info</infoName>'}</dmTitle>
</dmAddressItems></dmAddress><dmStatus/></identAndStatusSection>
<content><description><levelledPara><para>x</para></levelledPara></description></content></dmodule>''',
    );
    final docs = {
      codes[0]: doc('Bicycle', 'Title page'),
      codes[1]: doc('Bicycle', null),
      codes[2]: doc('bicycle', 'Highlights'),
      codes[3]: doc('Brake', 'Description'),
    };
    final opened = <String>[];
    await tester.pumpWidget(
      ProviderScope(
        overrides: [
          productContentProvider.overrideWith(
            (ref, id) => ProductContent(
              productId: 'p',
              parts: PartsFile(const []),
              entryNames: [for (final c in codes) 'csdb/${c}_001-00_EN-US.XML'],
            ),
          ),
          publicationProvider.overrideWith((ref, id) => null),
          dataModuleProvider.overrideWith((ref, key) async => docs[key.dmc]!),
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

    // Üç "Bicycle" tek grup; tek "Brake" düz satır.
    expect(find.text('Bicycle'), findsOneWidget);
    expect(find.text('3 veri modülü'), findsOneWidget);
    expect(find.text('Brake'), findsOneWidget);
    expect(find.text('1. Title page'), findsNothing);

    await tester.tap(find.text('Bicycle'));
    await tester.pumpAndSettle();
    expect(find.text('1. Title page'), findsOneWidget);
    expect(find.text('2. Bicycle'), findsOneWidget);
    expect(find.text('3. Highlights'), findsOneWidget);

    await tester.tap(find.text('3. Highlights'));
    expect(opened, [codes[2]]);
  });

  testWidgets('aynı DM listede iki kez geçse de çizilir', (tester) async {
    tester.view.physicalSize = const Size(900, 1600);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    final pm = PublicationModule.parse('''
<pm>
  <identAndStatusSection><pmAddress>
    <pmIdent><pmCode modelIdentCode="X" pmIssuer="00000" pmNumber="00001" pmVolume="00"/></pmIdent>
    <pmAddressItems><pmTitle>Kitap</pmTitle></pmAddressItems>
  </pmAddress></identAndStatusSection>
  <content><pmEntry><pmEntryTitle>Bölüm</pmEntryTitle>${_ref('00')}${_ref('00')}</pmEntry></content>
</pm>''');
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
          publicationProvider.overrideWith((ref, id) => pm),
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
    expect(tester.takeException(), isNull);
    // İki başvuru aynı adla tek grupta.
    await tester.tap(find.text('Sistem 00'));
    await tester.pumpAndSettle();
    expect(tester.takeException(), isNull);
    expect(find.text('1. Sistem 00'), findsOneWidget);
    expect(find.text('2. Sistem 00'), findsOneWidget);
  });
}
