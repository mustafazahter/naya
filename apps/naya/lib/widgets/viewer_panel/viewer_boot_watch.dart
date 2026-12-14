import 'dart:async';

import 'package:flutter/foundation.dart';

/// Viewer sayfasının açılışını bekler. Sayfa açılır açılmaz bir ilerleme
/// gönderir; [timeout] içinde hiçbir mesaj gelmezse (viewer dosyaları eksik,
/// WebView açılamadı) [onTimeout] çağrılır.
///
/// Süre dolması bir tahmin: sayfa yalnızca yavaş açılmış olabilir. O yüzden
/// süre dolduktan sonra gelen ilk mesajda [heard] true döner ve çağıran
/// hatayı geri alır.
class ViewerBootWatch {
  ViewerBootWatch({
    required this.onTimeout,
    this.timeout = const Duration(seconds: 15),
  });

  final Duration timeout;
  final VoidCallback onTimeout;

  Timer? _timer;
  var _timedOut = false;

  /// Beklemeyi (yeniden) başlatır; önceki deneme unutulur.
  void start() {
    _timer?.cancel();
    _timedOut = false;
    _timer = Timer(timeout, () {
      _timer = null;
      _timedOut = true;
      onTimeout();
    });
  }

  /// Sayfadan bir mesaj geldi. Süre dolduktan sonra geldiyse true: verilen
  /// hata yanlış alarmdı.
  bool heard() {
    _timer?.cancel();
    _timer = null;
    final late = _timedOut;
    _timedOut = false;
    return late;
  }

  void dispose() {
    _timer?.cancel();
    _timer = null;
  }
}
