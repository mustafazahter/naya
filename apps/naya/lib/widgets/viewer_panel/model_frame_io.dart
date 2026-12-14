import 'dart:async';
import 'dart:convert';
import 'dart:io';
import 'dart:math' as math;

import 'package:flutter/foundation.dart';
import 'package:flutter/gestures.dart';
import 'package:flutter/widgets.dart';
import 'package:webview_flutter/webview_flutter.dart';

import '../../shared/config/env.dart';
import '../../shared/platform/viewer_asset_server.dart';
import 'model_frame_controller.dart';

/// WebView yalnız mobilde var; masaüstünde ve testlerde yer tutucu çizilir.
bool get isModelFrameSupported => Platform.isAndroid || Platform.isIOS;

/// three.js viewer'ı bir WebView içinde gösterir (Android).
///
/// Viewer uygulamanın içindeki `assets/viewer`'dan, cihazın kendi içinde
/// açılan küçük bir sunucu üzerinden yüklenir. Komutlar sayfaya
/// `window.postMessage` ile gider; viewer'ın olayları `NayaBridge` adlı
/// JavaScript kanalından gelir. Mesajların biçimi web'deki iframe ile aynı.
class ModelFrame extends StatefulWidget {
  const ModelFrame({
    super.key,
    required this.query,
    required this.controller,
    required this.onPartTap,
    this.onReady,
    this.onScanDone,
    this.onProgress,
    this.onLoadFailed,
    this.interactive = true,
    this.reloadToken = 0,
  });

  /// Viewer adresine eklenecek sorgu: `embed&model=...&focus=...`.
  final String query;
  final ModelFrameController controller;
  final ValueChanged<String?> onPartTap;

  /// Model yüklenip viewer komut almaya hazır olduğunda.
  final VoidCallback? onReady;

  /// Tarama animasyonu bittiğinde.
  final ValueChanged<int>? onScanDone;

  /// Model inerken 0-1 arası ilerleme.
  final ValueChanged<double>? onProgress;

  /// Model yüklenemediğinde.
  final VoidCallback? onLoadFailed;

  /// Değişince sayfa baştan yüklenir ("Tekrar dene").
  final int reloadToken;

  /// false iken dokunuşlar viewer'a gitmez; üstte bir pencere ya da alt
  /// sayfa açıkken onların tıklamalarını yutmasın diye.
  final bool interactive;

  @override
  State<ModelFrame> createState() => _ModelFrameState();
}

class _ModelFrameState extends State<ModelFrame> {
  late final WebViewController _web;

  /// Uygulamanın gönderdiği son boşluk komutu (görünen alana göre).
  Map<String, Object?>? _insets;

  /// WebView'in görünen alandan ne kadar uzun kurulduğu.
  double _overflow = 0;
  Timer? _resendInsets;

  @override
  void initState() {
    super.initState();
    _web = WebViewController()
      ..setJavaScriptMode(JavaScriptMode.unrestricted)
      ..setBackgroundColor(const Color(0x00000000))
      ..addJavaScriptChannel('NayaBridge', onMessageReceived: _onMessage)
      ..setNavigationDelegate(
        NavigationDelegate(
          onWebResourceError: (error) {
            // Alt kaynaklar (yazı tipi, model) kendi hatasını viewer'dan
            // bildirir; burada yalnız sayfanın kendisi.
            if (error.isForMainFrame ?? false) widget.onLoadFailed?.call();
          },
          onHttpError: (error) {
            final path = error.request?.uri.path ?? '';
            if (path == '/' || path.endsWith('/index.html')) {
              widget.onLoadFailed?.call();
            }
          },
        ),
      );
    widget.controller.attach(_send);
    _load();
  }

  @override
  void didUpdateWidget(ModelFrame old) {
    super.didUpdateWidget(old);
    if (old.query != widget.query || old.reloadToken != widget.reloadToken) {
      _load();
    }
    if (old.controller != widget.controller) {
      old.controller.detach();
      widget.controller.attach(_send);
    }
  }

  @override
  void dispose() {
    _resendInsets?.cancel();
    widget.controller.detach();
    super.dispose();
  }

  Future<void> _load() async {
    final base = viewerUrl.isEmpty
        ? (await ViewerAssetServer.shared()).baseUrl
        : '$viewerUrl/';
    if (!mounted) return;
    await _web.loadRequest(Uri.parse('$base?${widget.query}'));
  }

  void _send(Map<String, Object?> command) {
    if (command['type'] == 'insets') _insets = command;
    final shifted = shiftedInsets(command, _overflow);
    _web.runJavaScript('window.postMessage(${jsonEncode(shifted)}, "*");');
  }

  /// Bölme sürüklenirken taşma her karede değişir; boşluklar yalnız sonraki
  /// kadrajda kullanıldığından hareket durunca bir kez gönderilir.
  void _overflowChanged(double overflow) {
    if (overflow == _overflow) return;
    _overflow = overflow;
    _resendInsets?.cancel();
    _resendInsets = Timer(const Duration(milliseconds: 150), () {
      final insets = _insets;
      if (mounted && insets != null) _send(insets);
    });
  }

  void _onMessage(JavaScriptMessage message) {
    final Object? data;
    try {
      data = jsonDecode(message.message);
    } on FormatException {
      return;
    }
    if (data is! Map) return;
    switch (data['type']) {
      case 'partTap':
        widget.onPartTap(data['part'] as String?);
      case 'escape':
        widget.controller.escapePressed();
      case 'ready':
        widget.onReady?.call();
      case 'progress':
        final value = data['value'];
        if (value is num) widget.onProgress?.call(value.toDouble());
      case 'loadFailed':
        widget.onLoadFailed?.call();
      case 'scanDone':
        final id = data['id'];
        if (id is num) widget.onScanDone?.call(id.toInt());
      case 'state':
        widget.controller.applyState(data.cast<String, Object?>());
    }
  }

  @override
  Widget build(BuildContext context) {
    final view = IgnorePointer(
      ignoring: !widget.interactive,
      child: WebViewWidget(
        controller: _web,
        // Sürükleme ve iki parmakla yakınlaştırma doğrudan modele gitsin;
        // üstteki kaydırılabilir alanlar hareketi kapmasın.
        gestureRecognizers: {
          const Factory<OneSequenceGestureRecognizer>(
            EagerGestureRecognizer.new,
          ),
        },
      ),
    );
    // WebView ekran boyunda kurulur, görünen kısmı ortadan kırpılır. Telefonda
    // viewer ile sohbet arasındaki bölme sürüklenince WebView'in boyu her
    // karede değişiyordu; Android platform görünümünü her boy değişiminde
    // yeniden kurduğundan model gidip geliyordu. Viewer zaten yükseklik
    // değişiminde modeli büyütmeyip kırptığından görüntü aynı kalır.
    return LayoutBuilder(
      builder: (context, box) {
        if (!box.hasBoundedHeight || box.maxHeight <= 0) {
          _overflowChanged(0);
          return view;
        }
        final full = math.max(box.maxHeight, MediaQuery.sizeOf(context).height);
        _overflowChanged(full - box.maxHeight);
        return ClipRect(
          child: OverflowBox(
            alignment: Alignment.center,
            minHeight: full,
            maxHeight: full,
            child: view,
          ),
        );
      },
    );
  }
}
