import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:naya/shared/ui/theme.dart';
import 'package:naya/widgets/workspace_split/workspace_split.dart';

void main() {
  NayaFonts.useGoogleFonts = false;

  Future<SplitController> pump(WidgetTester tester) async {
    tester.view.physicalSize = const Size(400, 828);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    final controller = SplitController();
    addTearDown(controller.dispose);
    await tester.pumpWidget(
      MaterialApp(
        theme: buildTheme(Brightness.dark),
        home: Scaffold(
          body: WorkspaceSplit(
            controller: controller,
            top: const ColoredBox(color: Colors.red, child: Text('model')),
            bottom: const ColoredBox(color: Colors.blue, child: Text('sohbet')),
          ),
        ),
      ),
    );
    return controller;
  }

  double topHeight(WidgetTester tester) =>
      tester.getSize(find.byType(SizedBox).first).height;

  testWidgets('yarı yarıya açılır', (tester) async {
    await pump(tester);
    expect(topHeight(tester), closeTo((828 - 32) * 0.5, 1));
  });

  testWidgets('tutamaç bırakılınca en yakın noktaya oturur', (tester) async {
    final controller = await pump(tester);
    await tester.drag(find.byType(GestureDetector).last, const Offset(0, -330));
    await tester.pumpAndSettle();
    expect(controller.ratio, SplitController.chatOnly);
    expect(find.text('3B modeli aç'), findsOneWidget);
  });

  testWidgets('akış ister; elle tam ekrana alınmışsa dokunmaz', (tester) async {
    final controller = await pump(tester);
    controller.suggest(SplitController.focus);
    await tester.pumpAndSettle();
    expect(topHeight(tester), closeTo((828 - 32) * 0.66, 1));

    await tester.drag(find.byType(GestureDetector).last, const Offset(0, 400));
    await tester.pumpAndSettle();
    expect(controller.ratio, SplitController.viewerOnly);
    controller.suggest(SplitController.compact);
    await tester.pumpAndSettle();
    expect(controller.ratio, SplitController.viewerOnly);
  });

  testWidgets('sohbet tam ekranken tutamaç durum çubuğunun altında kalmaz', (
    tester,
  ) async {
    tester.view.padding = const FakeViewPadding(top: 40);
    final controller = await pump(tester);
    controller.animateTo(SplitController.chatOnly);
    await tester.pumpAndSettle();
    final hint = tester.getTopLeft(find.text('3B modeli aç'));
    expect(hint.dy, greaterThanOrEqualTo(40));
  });

  testWidgets('model tam ekranken tutamaç gezinme çubuğunun üstünde kalır', (
    tester,
  ) async {
    tester.view.padding = const FakeViewPadding(top: 40, bottom: 48);
    final controller = await pump(tester);
    controller.animateTo(SplitController.viewerOnly);
    await tester.pumpAndSettle();
    final handle = tester.getRect(find.byType(GestureDetector).last);
    expect(handle.bottom, lessThanOrEqualTo(828 - 48));
  });
}
