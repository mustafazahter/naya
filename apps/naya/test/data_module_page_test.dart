import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:naya/entities/product/product_content.dart';
import 'package:naya/pages/data_module/data_module_page.dart';
import 'package:naya/shared/ui/theme.dart';
import 'package:naya_s1000d/naya_s1000d.dart';

const _xml = '''
<dmodule>
  <identAndStatusSection>
    <dmAddress>
      <dmIdent>
        <dmCode modelIdentCode="X" systemDiffCode="A" systemCode="00"
          subSystemCode="0" subSubSystemCode="0" assyCode="00"
          disassyCode="00" disassyCodeVariant="A" infoCode="040"
          infoCodeVariant="A" itemLocationCode="D"/>
        <issueInfo issueNumber="001" inWork="00"/>
        <language languageIsoCode="tr" countryIsoCode="TR"/>
      </dmIdent>
      <dmAddressItems>
        <issueDate year="2026" month="12" day="2"/>
        <dmTitle><techName>Araç</techName></dmTitle>
      </dmAddressItems>
    </dmAddress>
    <dmStatus/>
  </identAndStatusSection>
  <content><description>
    <levelledPara><title>Kullanım</title>
      <para><verbatimText>arac [secenekler]</verbatimText></para>
      <para><definitionList>
        <definitionListItem><listItemTerm>-a, --all</listItemTerm>
          <listItemDefinition><para>Hepsini dener.</para></listItemDefinition>
        </definitionListItem>
      </definitionList></para>
      <table><title>Değerler</title><tgroup cols="2">
        <thead><row><entry>Ad</entry><entry>Anlam</entry></row></thead>
        <tbody><row><entry>act</entry><entry>ACT kodu</entry></row></tbody>
      </tgroup></table>
    </levelledPara>
  </description></content>
</dmodule>
''';

void main() {
  NayaFonts.useGoogleFonts = false;

  testWidgets('tanım listesi, kod ve tablo ayrı ayrı çizilir', (tester) async {
    await tester.pumpWidget(
      ProviderScope(
        overrides: [
          dataModuleProvider.overrideWith((ref, key) => DmDocument.parse(_xml)),
        ],
        child: MaterialApp(
          theme: buildTheme(Brightness.dark),
          home: DataModulePage(
            productId: 'p',
            dmc: 'DMC-X',
            onOpenModule: (_) {},
          ),
        ),
      ),
    );
    await tester.pumpAndSettle();
    // Kod ve terim ayrı satır; açıklama terimle tek paragrafa yapışmaz.
    expect(find.text('arac [secenekler]'), findsOneWidget);
    expect(find.text('-a, --all'), findsOneWidget);
    expect(find.text('Hepsini dener.'), findsOneWidget);
    expect(find.text('Değerler'), findsOneWidget);
    expect(find.text('ACT kodu'), findsOneWidget);
    expect(find.byType(Table), findsOneWidget);
    expect(tester.takeException(), isNull);
  });
}
