import 'dart:ui' as ui;

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:naya/shared/ui/theme.dart';
import 'package:naya/widgets/chat_panel/chat_panel.dart';

void main() {
  NayaFonts.useGoogleFonts = false;

  testWidgets('tarama işareti cetvelin dışına taşmaz', (tester) async {
    await tester.pumpWidget(
      MaterialApp(
        theme: buildTheme(Brightness.light),
        home: Scaffold(
          body: ChatPanel(
            turns: const [UserTurn('Marş ağır dönüyor')],
            diagnosing: true,
            onCandidateTap: (_) {},
            onSend: (_) {},
          ),
        ),
      ),
    );

    final track = find.byWidgetPredicate(
      (w) =>
          w is CustomPaint && w.painter.runtimeType.toString() == '_ScanTrack',
    );
    final size = tester.getSize(track);
    const margin = 120;

    for (var frame = 0; frame < 24; frame++) {
      await tester.pump(const Duration(milliseconds: 100));
      final painter = tester.widget<CustomPaint>(track).painter!;
      final recorder = ui.PictureRecorder();
      final canvas = Canvas(recorder)..translate(margin * 1.0, 0);
      painter.paint(canvas, size);
      final width = size.width.ceil() + margin * 2;
      final height = size.height.ceil();
      final picture = recorder.endRecording();
      final pixels = await tester.runAsync(() async {
        final image = await picture.toImage(width, height);
        final data = await image.toByteData();
        image.dispose();
        return data!;
      });
      picture.dispose();

      // Uçtaki çentik yarım piksel taşabilir; 1 px pay.
      var outside = 0;
      for (var y = 0; y < height; y++) {
        for (var x = 0; x < width; x++) {
          if (x >= margin - 1 && x <= margin + size.width.ceil()) continue;
          if (pixels!.getUint8((y * width + x) * 4 + 3) > 0) outside++;
        }
      }
      expect(outside, 0, reason: '$frame. karede cetvelin dışına çizildi');
    }
  });
}
