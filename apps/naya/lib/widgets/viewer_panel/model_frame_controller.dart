import 'dart:async';

import 'package:flutter/foundation.dart';
import 'package:flutter/painting.dart' show EdgeInsets;

/// Viewer'a komut göndermek için. Komutların biçimi
/// `packages/viewer_web/src/bridge.ts` içindeki `ViewerCommand` ile aynı.
///
/// Parça kimlikleri modeldeki düğüm adlarıdır (`drive_chain`); `parts.json`
/// kimliklerinden (`drive.chain`) çeviri `meshNodes` ile yapılır.
class ModelFrameController {
  void Function(Map<String, Object?> command)? _send;

  /// Model parçalarına ayrılmış mı? Düğme ve teşhis animasyonu aynı
  /// durumu görsün diye burada.
  final exploded = ValueNotifier<bool>(false);

  /// Diğer parçalar saydam mı (X-ışını ya da teşhis vurgusu)?
  final xrayOn = ValueNotifier<bool>(false);

  /// Yalnız gösterilen parça (düğüm adı); null bütün model.
  final isolated = ValueNotifier<String?>(null);

  /// Viewer'da seçili parça (düğüm adı).
  final selected = ValueNotifier<String?>(null);

  /// Viewer'ın bildirdiği gerçek durum. Düğmeler kendi tahminini değil
  /// bunu gösterir; sıfırlama ve teşhis vurgusu da düğmelere yansır.
  void applyState(Map<String, Object?> state) {
    exploded.value = state['exploded'] == true;
    xrayOn.value = state['xray'] == true;
    isolated.value = state['isolated'] as String?;
    selected.value = state['selected'] as String?;
  }

  /// Süren taramanın numarası ve bitince tamamlanacak olan.
  int _scanId = 0;
  Completer<bool>? _scan;

  /// Viewer hiç cevap vermezse (model yüklenmedi) taramayı beklemeyi bırak.
  static const scanTimeout = Duration(seconds: 6);

  /// Model yüklenip viewer komut almaya hazır olunca tamamlanır.
  /// Yeni viewer kurulunca (kılavuzdan modele dönüş, yeniden deneme)
  /// [detach] bunu yeniler; yoksa eski viewer'ın hazırlığı yenisi için
  /// sayılır, açılırken gönderilen komutlar kaybolurdu.
  var _ready = Completer<void>();

  /// Viewer'a odaklıyken Esc'e basıldı (web'de iframe klavyeyi alır).
  VoidCallback? onEscape;

  void escapePressed() => onEscape?.call();

  /// Viewer `ready` gönderdi.
  void markReady() {
    if (!_ready.isCompleted) _ready.complete();
  }

  /// Model yüklenene kadar bekler. Adresten açılan bir teşhiste tarama
  /// komutu, iframe ya da WebView daha açılmadan gönderilip kaybolmasın.
  /// Viewer yoksa (bağlanmadıysa) ya da [readyTimeout] içinde hazır
  /// olmazsa beklemez; komutlar o zaman zaten bir şey yapmaz.
  Future<void> whenReady() async {
    if (_send == null || _ready.isCompleted) return;
    await _ready.future.timeout(readyTimeout, onTimeout: () {});
  }

  static const readyTimeout = Duration(seconds: 30);

  void attach(void Function(Map<String, Object?> command) send) => _send = send;

  void detach() {
    _send = null;
    if (_ready.isCompleted) _ready = Completer<void>();
    _endScan(false);
    // Yeni viewer sıfırdan açılacak; düğmeler eski durumu göstermesin.
    exploded.value = false;
    xrayOn.value = false;
    isolated.value = null;
    selected.value = null;
  }

  void explode(double amount) {
    final send = _send;
    if (send == null) return;
    exploded.value = amount > 0;
    send({'type': 'explode', 'amount': amount});
  }

  void xray(bool enabled) {
    final send = _send;
    if (send == null) return;
    xrayOn.value = enabled;
    send({'type': 'xray', 'enabled': enabled});
  }

  /// Modelin üstüne çizilen düğme ve yazıların kapladığı kenarlar
  /// (mantıksal piksel). Viewer kadrajı bunlara göre ayarlar; parçalar
  /// ayrılınca başlığın ya da düğmelerin altına girmez.
  void insets(EdgeInsets insets) => _send?.call({
    'type': 'insets',
    'top': insets.top,
    'right': insets.right,
    'bottom': insets.bottom,
    'left': insets.left,
  });

  /// Uygulamanın teması; viewer zemini ve X-ışınının rengi buna göre.
  void theme({required bool dark}) =>
      _send?.call({'type': 'theme', 'dark': dark});

  void focus(String part) => _send?.call({'type': 'focus', 'part': part});

  /// Yalnız [part] görünür; null bütün modeli geri getirir.
  void isolate(String? part) => _send?.call({'type': 'isolate', 'part': part});

  /// Teşhis taraması: bant modelin boyunca geçer, parçalar [weights]
  /// (0-1) ile orantılı parlar. Viewer `scanDone` gönderince biter.
  ///
  /// Tarama sonuna kadar sürdüyse `true`; yenisi başladıysa, model
  /// sıfırlandıysa ya da viewer cevap vermediyse `false`. Böylece yarıda
  /// kalan bir taramanın ardından kamera hareketi yapılmaz.
  Future<bool> scan(Map<String, double> weights) {
    _endScan(false);
    final send = _send;
    if (send == null) return Future.value(false);
    final done = Completer<bool>();
    _scan = done;
    send({'type': 'scan', 'id': ++_scanId, 'parts': _weighted(weights)});
    return done.future.timeout(scanTimeout, onTimeout: () => false);
  }

  /// Viewer'dan `scanDone` geldi. Önceki, yarıda kesilen taramanın cevabı
  /// da gelir; yalnız son taramanın numarası sayılır.
  void scanFinished(int id) {
    if (id == _scanId) _endScan(true);
  }

  void _endScan(bool finished) {
    final scan = _scan;
    _scan = null;
    if (scan != null && !scan.isCompleted) scan.complete(finished);
  }

  /// Taramasız, doğrudan olasılığa göre parlatma. Boş harita vurguyu kaldırır.
  void highlight(Map<String, double> weights) {
    _endScan(false);
    _send?.call({'type': 'highlight', 'parts': _weighted(weights)});
  }

  void reset() {
    _endScan(false);
    exploded.value = false;
    xrayOn.value = false;
    isolated.value = null;
    selected.value = null;
    _send?.call({'type': 'reset'});
  }

  void dispose() {
    detach();
    exploded.dispose();
    xrayOn.dispose();
    isolated.dispose();
    selected.dispose();
  }

  static List<Map<String, Object?>> _weighted(Map<String, double> weights) => [
    for (final e in weights.entries) {'id': e.key, 'weight': e.value},
  ];
}

/// Görünen alanından [overflow] kadar uzun kurulan viewer için boşluk
/// komutu: tuval yukarı ve aşağı eşit taştığından taşan pay üst ve alt
/// boşluğa eklenir; viewer görünen boyu bilsin diye pay da gider. Diğer
/// komutlar olduğu gibi döner.
Map<String, Object?> shiftedInsets(
  Map<String, Object?> command,
  double overflow,
) {
  if (command['type'] != 'insets' || overflow <= 0) return command;
  final half = overflow / 2;
  double of(String key) => (command[key] as num?)?.toDouble() ?? 0;
  return {
    ...command,
    'top': of('top') + half,
    'bottom': of('bottom') + half,
    'overflow': overflow,
  };
}
