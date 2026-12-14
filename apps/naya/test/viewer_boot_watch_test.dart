import 'package:flutter_test/flutter_test.dart';
import 'package:naya/widgets/viewer_panel/viewer_boot_watch.dart';

// testWidgets'ın saati sahte: tester.pump(süre) zamanlayıcıları ilerletir.
void main() {
  const timeout = Duration(seconds: 15);

  testWidgets('sayfadan ses gelmezse süre dolunca hata verilir', (
    tester,
  ) async {
    var timeouts = 0;
    final watch = ViewerBootWatch(onTimeout: () => timeouts++)..start();
    addTearDown(watch.dispose);
    await tester.pump(timeout - const Duration(milliseconds: 1));
    expect(timeouts, 0);
    await tester.pump(const Duration(milliseconds: 1));
    expect(timeouts, 1);
  });

  testWidgets('vaktinde gelen mesaj beklemeyi bitirir', (tester) async {
    var timeouts = 0;
    final watch = ViewerBootWatch(onTimeout: () => timeouts++)..start();
    addTearDown(watch.dispose);
    await tester.pump(const Duration(seconds: 3));
    expect(watch.heard(), isFalse);
    await tester.pump(timeout * 2);
    expect(timeouts, 0);
  });

  testWidgets('süre dolduktan sonra gelen ilk mesaj yanlış alarmı bildirir', (
    tester,
  ) async {
    final watch = ViewerBootWatch(onTimeout: () {})..start();
    addTearDown(watch.dispose);
    await tester.pump(timeout);
    expect(watch.heard(), isTrue);
    // Sonraki mesajlar yeniden geri almaz.
    expect(watch.heard(), isFalse);
  });

  testWidgets('yeniden başlatınca eski deneme unutulur', (tester) async {
    var timeouts = 0;
    final watch = ViewerBootWatch(onTimeout: () => timeouts++)..start();
    await tester.pump(timeout);
    watch.start();
    expect(watch.heard(), isFalse);

    // Kapatılınca sayaç durur.
    watch
      ..start()
      ..dispose();
    await tester.pump(timeout * 2);
    expect(timeouts, 1);
  });
}
