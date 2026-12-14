import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:naya/shared/ui/theme.dart';
import 'package:naya/widgets/viewer_panel/model_frame_controller.dart';
import 'package:naya/widgets/viewer_panel/part_tap_gate.dart';
import 'package:naya/widgets/viewer_panel/view_switch_button.dart';
import 'package:naya/widgets/viewer_panel/viewer_top_bar.dart';

void main() {
  NayaFonts.useGoogleFonts = false;

  group('iki dokunuş', () {
    test('ilk dokunuş seçer, aynı parçaya ikincisi açar', () {
      final gate = PartTapGate();
      expect(gate.tap('zincir'), PartTapAction.select);
      expect(gate.armed, 'zincir');
      expect(gate.tap('zincir'), PartTapAction.open);
      expect(gate.armed, isNull);
      // Açıldıktan sonra yeniden ilk dokunuş.
      expect(gate.tap('zincir'), PartTapAction.select);
    });

    test('başka parça ya da boşluk yeniden ilk dokunuştur', () {
      final gate = PartTapGate();
      gate.tap('zincir');
      expect(gate.tap('pedal'), PartTapAction.select);
      expect(gate.tap(null), PartTapAction.clear);
      expect(gate.tap('pedal'), PartTapAction.select);
    });

    test('seçim başka yoldan değişince bekleyen dokunuş düşer', () {
      final gate = PartTapGate()..tap('zincir');
      gate.selectionChanged('zincir');
      expect(gate.armed, 'zincir');
      gate.selectionChanged('pedal');
      expect(gate.tap('zincir'), PartTapAction.select);
    });
  });

  testWidgets('üst çubukta kılavuz düğmesi', (tester) async {
    var shown = false;
    await tester.pumpWidget(
      MaterialApp(
        theme: buildTheme(Brightness.dark),
        home: Scaffold(
          body: ViewerTopBar(
            title: 'publication including all BRAKE data modules',
            onBack: () {},
            trailing: ViewSwitchButton(
              icon: Icons.menu_book_outlined,
              label: 'Kılavuz',
              tooltip: 'Kılavuz görünümüne geç',
              onPressed: () => shown = true,
            ),
          ),
        ),
      ),
    );
    await tester.tap(find.text('Kılavuz'));
    expect(shown, isTrue);
    expect(tester.takeException(), isNull);
  });

  test('yeni viewer kurulunca hazır olması yeniden beklenir', () async {
    final controller = ModelFrameController();
    controller.attach((_) {});
    controller.markReady();
    await controller.whenReady();

    // Kılavuzdan modele dönüş: eski viewer gider, yenisi kurulur.
    controller.detach();
    controller.attach((_) {});
    var ready = false;
    unawaited(controller.whenReady().then((_) => ready = true));
    await Future<void>.delayed(Duration.zero);
    expect(ready, isFalse);
    controller.markReady();
    await Future<void>.delayed(Duration.zero);
    expect(ready, isTrue);
  });
}
