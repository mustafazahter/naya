import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:naya/shared/ui/status_bar_scrim.dart';
import 'package:naya/shared/ui/theme.dart';

void main() {
  Future<void> pump(WidgetTester tester) => tester.pumpWidget(
    MaterialApp(
      theme: buildTheme(Brightness.dark),
      home: MediaQuery(
        data: const MediaQueryData(
          size: Size(400, 800),
          padding: EdgeInsets.only(top: 32),
        ),
        child: Scaffold(
          body: StatusBarScrim(
            child: ListView(
              children: [
                for (var i = 0; i < 40; i++)
                  SizedBox(height: 60, child: Text('Satır $i')),
              ],
            ),
          ),
        ),
      ),
    ),
  );

  double opacity(WidgetTester tester) => tester
      .widget<AnimatedOpacity>(
        find.descendant(
          of: find.byType(StatusBarScrim),
          matching: find.byType(AnimatedOpacity),
        ),
      )
      .opacity;

  testWidgets('sayfa başında şerit yok, kaydırınca beliriyor', (tester) async {
    await pump(tester);
    expect(opacity(tester), 0);

    await tester.drag(find.byType(ListView), const Offset(0, -300));
    await tester.pumpAndSettle();
    expect(opacity(tester), 1);

    await tester.drag(find.byType(ListView), const Offset(0, 600));
    await tester.pumpAndSettle();
    expect(opacity(tester), 0);
  });
}
