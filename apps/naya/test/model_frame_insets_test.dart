import 'package:flutter_test/flutter_test.dart';
import 'package:naya/widgets/viewer_panel/model_frame_controller.dart';

void main() {
  test('taşma payı üst ve alt boşluğa eşit eklenir', () {
    final shifted = shiftedInsets({
      'type': 'insets',
      'top': 80.0,
      'right': 60.0,
      'bottom': 50.0,
      'left': 0.0,
    }, 400);
    expect(shifted['top'], 280);
    expect(shifted['bottom'], 250);
    expect(shifted['right'], 60.0);
    expect(shifted['left'], 0.0);
    expect(shifted['overflow'], 400);
  });

  test('taşma yoksa ya da komut boşluk değilse dokunulmaz', () {
    final insets = {'type': 'insets', 'top': 80.0, 'bottom': 50.0};
    expect(shiftedInsets(insets, 0), same(insets));
    final focus = {'type': 'focus', 'part': 'zincir'};
    expect(shiftedInsets(focus, 400), same(focus));
  });
}
