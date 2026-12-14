import 'dart:math' as math;

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../../shared/ui/theme.dart';
import '../../shared/ui/tokens.dart';

/// Telefonda viewer ile sohbet arasındaki oranı yönetir. Kullanıcı ortadaki
/// tutamacı sürükleyerek değiştirir; uygulama da akışa göre ister (soru
/// sorulunca viewer büyür, tarama bitince küçülür).
class SplitController extends ChangeNotifier {
  SplitController([this._ratio = SplitController.half]);

  /// Viewer'ın yüksekliğe oranı. 0 tam sohbet, 1 tam viewer.
  static const chatOnly = 0.0;
  static const compact = 0.36;
  static const half = 0.5;
  static const focus = 0.66;
  static const viewerOnly = 1.0;

  /// Sürükleme bırakılınca oturulacak noktalar.
  static const stops = [chatOnly, compact, half, focus, viewerOnly];

  double _ratio;
  double get ratio => _ratio;

  /// Kullanıcı tutamacı en son elle mi oturttu? Elle tam ekrana alınmışsa
  /// akış (tarama) oranı zorla değiştirmez.
  var userPinned = false;

  /// Oranı yumuşakça [ratio]'ya götürür.
  void animateTo(double ratio) {
    _ratio = ratio.clamp(0.0, 1.0);
    notifyListeners();
  }

  /// Akışın istediği oran: kullanıcı tam ekranlardan birindeyse dokunmaz.
  void suggest(double ratio) {
    if (userPinned && (_ratio == chatOnly || _ratio == viewerOnly)) return;
    animateTo(ratio);
  }
}

/// Üstte viewer, altta sohbet; aralarında sürüklenebilir tutamaç.
class WorkspaceSplit extends StatefulWidget {
  const WorkspaceSplit({
    super.key,
    required this.controller,
    required this.top,
    required this.bottom,
  });

  final SplitController controller;
  final Widget top;
  final Widget bottom;

  @override
  State<WorkspaceSplit> createState() => _WorkspaceSplitState();
}

class _WorkspaceSplitState extends State<WorkspaceSplit>
    with SingleTickerProviderStateMixin {
  late final _value = AnimationController.unbounded(
    vsync: this,
    value: widget.controller.ratio,
  );

  /// Sürüklenirken akıştan gelen istekler yok sayılır.
  var _dragging = false;

  @override
  void initState() {
    super.initState();
    widget.controller.addListener(_onRequest);
  }

  @override
  void didUpdateWidget(WorkspaceSplit old) {
    super.didUpdateWidget(old);
    if (old.controller != widget.controller) {
      old.controller.removeListener(_onRequest);
      widget.controller.addListener(_onRequest);
    }
  }

  @override
  void dispose() {
    widget.controller.removeListener(_onRequest);
    _value.dispose();
    super.dispose();
  }

  void _onRequest() {
    if (_dragging) return;
    _glideTo(widget.controller.ratio);
  }

  void _glideTo(double target) {
    if (MediaQuery.disableAnimationsOf(context)) {
      _value.value = target;
      return;
    }
    _value.animateTo(
      target,
      duration: NayaMotion.slow,
      curve: NayaMotion.standard,
    );
  }

  void _onDragUpdate(DragUpdateDetails d, double height) {
    // Alan tutamaçtan ve durum çubuğundan küçükse bölünecek yer yok.
    if (height <= 0) return;
    _value.value = (_value.value + d.delta.dy / height).clamp(0.0, 1.0);
  }

  /// Sistem sürüklemeyi iptal ederse en yakın noktaya oturur; yoksa akış
  /// istekleri sonsuza dek yok sayılırdı.
  void _onDragCancel() {
    _dragging = false;
    final here = _value.value;
    widget.controller.animateTo(_nearest(here));
  }

  static double _nearest(double here) => SplitController.stops.reduce(
    (a, b) => (a - here).abs() <= (b - here).abs() ? a : b,
  );

  /// Ekran okuyucu ve klavye için: bir sonraki ya da önceki nokta.
  void _step(int direction) {
    final here = _value.value;
    final next = direction > 0
        ? SplitController.stops.firstWhere(
            (s) => s > here + 0.02,
            orElse: () => SplitController.viewerOnly,
          )
        : SplitController.stops.lastWhere(
            (s) => s < here - 0.02,
            orElse: () => SplitController.chatOnly,
          );
    widget.controller
      ..userPinned = true
      ..animateTo(next);
  }

  void _onDragEnd(DragEndDetails d, double height) {
    _dragging = false;
    // Hızlı bir fiske bir sonraki noktaya geçirir.
    final velocity = d.primaryVelocity ?? 0;
    final here = _value.value;
    double target;
    if (velocity.abs() > 700) {
      final forward = velocity > 0;
      target = forward
          ? SplitController.stops.firstWhere(
              (s) => s > here + 0.02,
              orElse: () => SplitController.viewerOnly,
            )
          : SplitController.stops.lastWhere(
              (s) => s < here - 0.02,
              orElse: () => SplitController.chatOnly,
            );
    } else {
      target = _nearest(here);
    }
    HapticFeedback.selectionClick();
    widget.controller
      ..userPinned = true
      ..animateTo(target);
  }

  /// Çift dokunuş: viewer ile sohbet arasında hızlı geçiş.
  void _toggle() {
    final here = _value.value;
    widget.controller
      ..userPinned = true
      ..animateTo(
        here >= SplitController.half
            ? SplitController.compact
            : SplitController.focus,
      );
  }

  @override
  Widget build(BuildContext context) {
    return LayoutBuilder(
      builder: (context, box) {
        // Görünen kısım ince; dokunma alanı parmağa yetecek kadar.
        const handle = 32.0;
        // Tutamaç durum çubuğunun ve alttaki gezinme çubuğunun altına
        // girmesin: sohbet ya da model tam ekrana alınınca da güvenli alanın
        // içinde, tutulabilir kalır.
        // Klavye açıkken alt pay sıfır: klavye gezinme çubuğunu örtüyor,
        // gövde de zaten klavye kadar kısalıyor.
        final padding = MediaQuery.paddingOf(context);
        final safeTop = padding.top;
        final safeBottom = padding.bottom;
        final usable = math.max(
          0.0,
          box.maxHeight - handle - safeTop - safeBottom,
        );
        // Viewer en az bu yükseklikte kurulur, gerisi kırpılır: 1 px'e inince
        // kadraj ve en-boy oranı bozuluyor, yeniden açılınca model kayıyordu.
        final minViewer = usable * SplitController.compact;
        return AnimatedBuilder(
          animation: _value,
          builder: (context, _) {
            final ratio = _value.value.clamp(0.0, 1.0);
            final topHeight = safeTop + usable * ratio;
            return Column(
              children: [
                SizedBox(
                  height: topHeight,
                  // Yükseklik sıfıra inse de viewer kurulu kalır (model
                  // yeniden yüklenmez).
                  child: ClipRect(
                    child: OverflowBox(
                      // Üstteki geri düğmesi ve başlık görünür kalsın.
                      alignment: Alignment.topCenter,
                      minHeight: 0,
                      maxHeight: math.max(topHeight, safeTop + minViewer),
                      // Model alt kenara inmiyor (altında tutamaç ve
                      // gezinme çubuğu payı var); alt satırı fazladan
                      // yukarı itilmesin.
                      child: MediaQuery.removePadding(
                        context: context,
                        removeBottom: true,
                        child: _Hidden(hidden: ratio < 0.03, child: widget.top),
                      ),
                    ),
                  ),
                ),
                Semantics(
                  slider: true,
                  label: 'Model ile sohbet arasındaki bölme',
                  value: '%${(ratio * 100).round()} model',
                  increasedValue: 'daha büyük model',
                  decreasedValue: 'daha büyük sohbet',
                  onIncrease: () => _step(1),
                  onDecrease: () => _step(-1),
                  onTap: _toggle,
                  child: GestureDetector(
                    behavior: HitTestBehavior.opaque,
                    onVerticalDragStart: (_) => _dragging = true,
                    onVerticalDragUpdate: (d) => _onDragUpdate(d, usable),
                    onVerticalDragEnd: (d) => _onDragEnd(d, usable),
                    onVerticalDragCancel: _onDragCancel,
                    onDoubleTap: _toggle,
                    // Uçlardayken ipucuna tek dokunuş yeter.
                    onTap: ratio < 0.03 || ratio > 0.97 ? _toggle : null,
                    child: _Handle(height: handle, ratio: ratio),
                  ),
                ),
                Expanded(
                  child: ClipRect(
                    child: _Hidden(
                      hidden: ratio > 0.97,
                      child: OverflowBox(
                        alignment: Alignment.topCenter,
                        minHeight: 0,
                        // Sohbet sıfır yükseklikte kurulmasın (taşma hatası).
                        maxHeight: math.max(
                          box.maxHeight * 0.4,
                          usable * (1 - ratio) + safeBottom,
                        ),
                        child: widget.bottom,
                      ),
                    ),
                  ),
                ),
              ],
            );
          },
        );
      },
    );
  }
}

/// Görünmeyen taraf dokunuş, odak ve ekran okuyucudan çekilir.
class _Hidden extends StatelessWidget {
  const _Hidden({required this.hidden, required this.child});

  final bool hidden;
  final Widget child;

  @override
  Widget build(BuildContext context) => IgnorePointer(
    ignoring: hidden,
    child: ExcludeFocus(
      excluding: hidden,
      child: ExcludeSemantics(excluding: hidden, child: child),
    ),
  );
}

/// Ortadaki tutamaç: ince bir çubuk; uçlardayken neyin gizli olduğunu
/// söyleyen küçük bir etiket.
class _Handle extends StatelessWidget {
  const _Handle({required this.height, required this.ratio});

  final double height;
  final double ratio;

  @override
  Widget build(BuildContext context) {
    final c = context.colors;
    final hint = ratio < 0.03
        ? '3B modeli aç'
        : ratio > 0.97
        ? 'Sohbeti aç'
        : null;
    // Görünen kısım ince bir çizgi ve küçük bir hap; dokunma alanı onun
    // çevresindeki saydam şerit.
    return ExcludeSemantics(
      child: SizedBox(
        height: height,
        child: Stack(
          alignment: Alignment.center,
          children: [
            Positioned(
              left: 0,
              right: 0,
              top: 0,
              child: Container(height: 1, color: c.line),
            ),
            Row(
              mainAxisAlignment: MainAxisAlignment.center,
              children: [
                Container(
                  width: 28,
                  height: 3,
                  decoration: BoxDecoration(
                    color: c.lineStrong,
                    borderRadius: const BorderRadius.all(NayaRadius.pill),
                  ),
                ),
                if (hint != null) ...[
                  const SizedBox(width: NayaSpace.sm),
                  Text(
                    hint,
                    style: context.text.small.copyWith(
                      fontSize: 12,
                      color: c.textSecondary,
                    ),
                  ),
                ],
              ],
            ),
          ],
        ),
      ),
    );
  }
}
