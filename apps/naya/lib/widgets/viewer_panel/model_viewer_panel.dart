import 'package:flutter/material.dart';
import 'package:flutter/semantics.dart';
import 'package:pointer_interceptor/pointer_interceptor.dart';

import '../../shared/ui/components.dart';
import '../../shared/ui/theme.dart';
import '../../shared/ui/tokens.dart';
import 'model_frame.dart';
import 'model_frame_controller.dart';
import 'model_loader.dart';
import 'part_tap_gate.dart';
import 'view_switch_button.dart';
import 'viewer_boot_watch.dart';
import 'viewer_top_bar.dart';

/// Gerçek 3D model: elle döndürülür, yakınlaşılır, parçalarına ayrılır.
/// Model three.js viewer'da çiziliyor; kontroller ve etiketler burada.
class ModelViewerPanel extends StatefulWidget {
  const ModelViewerPanel({
    super.key,
    required this.productTitle,
    required this.viewerQuery,
    required this.onPartTap,
    this.onEmptyTap,
    this.focusPart,
    this.onBack,
    this.controller,
    this.partLabel,
    this.onOpenDetails,
    this.onShowGuide,
    this.hasDetails,
    this.subtitle = '3D · sürükle ve döndür',
  });

  final String productTitle;

  /// Viewer'a giden sorgu, örneğin `embed&model=./models/bicycle.glb`.
  final String viewerQuery;
  final ValueChanged<String> onPartTap;

  /// Modelde boşluğa dokunuldu: seçim kalktı, açık kart kapanabilir.
  final VoidCallback? onEmptyTap;

  /// Teşhiste bulunan parça (düğüm adı). Model yüklenince kamera ona
  /// yaklaşır, diğer parçalar saydamlaşır.
  final String? focusPart;
  final VoidCallback? onBack;

  /// Dışarıdan komut göndermek için (teşhis taraması gibi). Verilmezse
  /// panel kendi denetleyicisini kullanır.
  final ModelFrameController? controller;

  /// Seçili düğümün ekranda görünecek adı (`drive_chain` → "Zincir").
  final String Function(String node)? partLabel;

  /// Seçili parçanın bütün ayrıntılarını açar (düğüm adıyla). Verilirse
  /// parça seçiliyken altta "Ayrıntılar" düğmesi çıkar.
  final ValueChanged<String>? onOpenDetails;

  /// Verilirse üst çubukta kılavuz görünümüne geçiş düğmesi çıkar
  /// (içe aktarılan S1000D paketi).
  final VoidCallback? onShowGuide;

  /// Düğümün açılacak bir kartı var mı. Yoksa dokunuş yalnız seçer;
  /// "tekrar dokun" ipucu çıkmaz. Verilmezse her düğümün kartı var sayılır.
  final bool Function(String node)? hasDetails;

  /// Üst çubukta başlığın altındaki satır.
  final String subtitle;

  @override
  State<ModelViewerPanel> createState() => _ModelViewerPanelState();
}

class _ModelViewerPanelState extends State<ModelViewerPanel> {
  late final _controller = widget.controller ?? ModelFrameController();
  String? _selected;

  /// Yükleme ekranının durumu. Ekran kapanış animasyonu bitince kalkar.
  double _progress = 0;
  var _ready = false;
  var _failed = false;
  var _loading = true;

  /// Viewer sayfası açılınca hemen bir ilerleme gönderir. Bu sürede hiçbir
  /// şey gelmezse (viewer dosyaları eksik, WebView açılamadı) yükleme
  /// başarısız sayılır; yoksa sayaç %89'da sonsuza dek bekliyordu.
  late final _boot = ViewerBootWatch(
    onTimeout: () {
      if (!mounted || _ready || _failed) return;
      setState(() => _failed = true);
    },
  );

  /// "Tekrar dene" sayısı; değişince sayfa ve yükleme ekranı baştan kurulur.
  var _attempt = 0;

  void _watchBoot() => _boot.start();

  /// Sayfa yalnızca yavaş açıldıysa süre dolunca verilen hata geri alınır;
  /// yoksa model yüklenirken ekranda "yüklenemedi" yazıyordu.
  void _heardFromPage() {
    if (_boot.heard()) _failed = false;
  }

  void _retry() {
    setState(() {
      _attempt++;
      _progress = 0;
      _ready = false;
      _failed = false;
      _loading = true;
    });
    _watchBoot();
  }

  /// İlk dokunuş seçer, aynı parçaya ikincisi ayrıntıyı açar.
  final _taps = PartTapGate();

  void _onPartTap(String? id) {
    // İzole görünümde boşluğa dokunmak seçimi kaldırmasın; yoksa "bütün
    // modeli göster" düğmesi de kaybolur.
    if (id == null && _controller.isolated.value != null) return;
    if (id != null && widget.hasDetails?.call(id) == false) {
      _taps.reset();
      setState(() => _selected = id);
      return;
    }
    final action = _taps.tap(id);
    setState(() => _selected = id);
    switch (action) {
      case PartTapAction.clear:
        widget.onEmptyTap?.call();
      case PartTapAction.open:
        widget.onPartTap(id!);
      case PartTapAction.select:
        SemanticsService.sendAnnouncement(
          View.of(context),
          '${widget.partLabel?.call(id!) ?? id} seçildi. '
          'Ayrıntı için tekrar dokun.',
          Directionality.of(context),
        );
    }
  }

  /// Seçili parçayı tek başına gösterir ya da bütün modele döner.
  void _toggleIsolate() {
    if (_controller.isolated.value != null) {
      _controller.isolated.value = null;
      _controller.isolate(null);
      return;
    }
    final part = _selected;
    if (part == null) return;
    _controller.isolated.value = part;
    _controller.isolate(part);
  }

  /// Viewer seçimi kendisi de değiştirir (sıfırlama, tarama, odak); alt
  /// satır ve düğmeler onun gerçek durumunu göstersin.
  void _syncSelection() {
    final selected = _controller.selected.value;
    if (selected != _selected && mounted) {
      _taps.selectionChanged(selected);
      setState(() => _selected = selected);
    }
  }

  @override
  void initState() {
    super.initState();
    _selected = widget.focusPart;
    _controller.selected.addListener(_syncSelection);
    _watchBoot();
  }

  final _topBarKey = GlobalKey();
  final _buttonsKey = GlobalKey();
  final _bottomRowKey = GlobalKey();
  EdgeInsets? _sentInsets;
  bool? _sentDark;

  /// Üst çubuk, sağdaki düğmeler ve alt satırın modelin hangi kenarlarını
  /// kapladığını viewer'a bildirir. Değişmediyse yeniden göndermez.
  void _reportInsets() {
    if (!mounted || !_ready) return;
    // Tema da burada gider: değişince viewer X-ışınının rengini uyarlar.
    final dark = Theme.of(context).brightness == Brightness.dark;
    if (dark != _sentDark) {
      _sentDark = dark;
      _controller.theme(dark: dark);
    }
    final panel = context.findRenderObject() as RenderBox?;
    if (panel == null || !panel.hasSize) return;
    Rect? rectOf(GlobalKey key) {
      final box = key.currentContext?.findRenderObject() as RenderBox?;
      if (box == null || !box.hasSize) return null;
      return box.localToGlobal(Offset.zero, ancestor: panel) & box.size;
    }

    final top = rectOf(_topBarKey);
    final buttons = rectOf(_buttonsKey);
    final bottom = rectOf(_bottomRowKey);
    final insets = EdgeInsets.only(
      top: top?.bottom ?? 0,
      right: buttons == null ? 0 : panel.size.width - buttons.left,
      bottom: bottom == null ? 0 : panel.size.height - bottom.top,
    );
    if (insets == _sentInsets) return;
    _sentInsets = insets;
    _controller.insets(insets);
  }

  @override
  void dispose() {
    _boot.dispose();
    _controller.selected.removeListener(_syncSelection);
    // Dışarıdan verilen denetleyiciyi sahibi kapatır.
    if (widget.controller == null) _controller.dispose();
    super.dispose();
  }

  /// Odaklanılacak parça adreste gider; viewer model her yüklendiğinde
  /// kendisi yaklaşır, mesajın zamanlamasına bağlı kalmaz.
  String get _query {
    final focus = widget.focusPart;
    return focus == null
        ? widget.viewerQuery
        : '${widget.viewerQuery}&focus=${Uri.encodeQueryComponent(focus)}';
  }

  void _reset() {
    _taps.reset();
    setState(() => _selected = null);
    _controller.reset();
  }

  @override
  Widget build(BuildContext context) {
    // Düğmeler ve yazılar yerleşince ölçülür; ekran döner ya da parça
    // seçilip yeni düğme çıkarsa yeniden.
    WidgetsBinding.instance.addPostFrameCallback((_) => _reportInsets());
    return Stack(
      children: [
        Positioned.fill(
          // WebView'in içini ekran okuyucu göremez; ne olduğunu ve seçili
          // parçayı burada söyleriz. Parçalar sohbetten ve kartlardan da
          // açılabildiği için modele dokunmak zorunlu değil.
          child: Semantics(
            image: true,
            label:
                '${widget.productTitle}, 3D model'
                '${_selected == null ? '' : '. Seçili: ${widget.partLabel?.call(_selected!) ?? _selected}'}',
            child: ModelFrame(
              query: _query,
              controller: _controller,
              onPartTap: _onPartTap,
              onScanDone: _controller.scanFinished,
              reloadToken: _attempt,
              onProgress: (value) {
                _heardFromPage();
                setState(() => _progress = value);
              },
              onReady: () {
                _heardFromPage();
                setState(() => _ready = true);
                // Sayfa her yüklenişte (yeni odak, yeni model) viewer'ın
                // boşlukları sıfırlanıyor: yeniden gönderilsin. Bekleyen
                // komutlardan (ayırma, tarama) önce gitsin ki ilk kadraj
                // boşlukları hesaba katsın.
                _sentInsets = null;
                _sentDark = null;
                _reportInsets();
                _controller.markReady();
              },
              onLoadFailed: () {
                _heardFromPage();
                setState(() => _failed = true);
              },
              // Üstte parça kartı ya da başka bir pencere açıksa model dokunuşu
              // almasın.
              interactive: ModalRoute.isCurrentOf(context) ?? true,
            ),
          ),
        ),
        if (_loading)
          Positioned.fill(
            child: PointerInterceptor(
              child: ModelLoader(
                key: ValueKey(_attempt),
                onRetry: _retry,
                title: widget.productTitle,
                progress: _progress,
                ready: _ready,
                failed: _failed,
                onFinished: () => setState(() => _loading = false),
              ),
            ),
          ),
        // Üstteki başlık ve alt satır, model ne renk olursa olsun okunsun:
        // zeminin renginden saydama inen ince bir perde.
        Positioned(
          left: 0,
          right: 0,
          top: 0,
          height: 132,
          child: IgnorePointer(
            child: DecoratedBox(
              decoration: BoxDecoration(
                gradient: LinearGradient(
                  begin: Alignment.topCenter,
                  end: Alignment.bottomCenter,
                  colors: [
                    context.colors.viewportTop.withValues(alpha: 0.92),
                    context.colors.viewportTop.withValues(alpha: 0),
                  ],
                ),
              ),
            ),
          ),
        ),
        Positioned(
          left: NayaSpace.md,
          right: NayaSpace.md,
          top: NayaSpace.md,
          child: SafeArea(
            bottom: false,
            // Web'de model bir iframe; üstündeki düğmeler PointerInterceptor
            // olmadan tıklanamıyor, tıklama iframe'e gidiyor.
            child: PointerInterceptor(
              child: ViewerTopBar(
                key: _topBarKey,
                title: widget.productTitle,
                subtitle: widget.subtitle,
                onBack: widget.onBack,
                trailing: widget.onShowGuide == null
                    ? null
                    : ViewSwitchButton(
                        icon: Icons.menu_book_outlined,
                        label: 'Kılavuz',
                        tooltip: 'Kılavuz görünümüne geç',
                        onPressed: widget.onShowGuide!,
                      ),
              ),
            ),
          ),
        ),
        // Düğmeler ve alt satır model hazır olunca belirir; yükleme
        // ekranının sayacının üstüne binmesin.
        Positioned(
          right: NayaSpace.md,
          top: 0,
          bottom: 0,
          child: _ShowWhen(
            visible: _ready,
            child: Center(
              child: PointerInterceptor(
                child: Column(
                  key: _buttonsKey,
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    // Teşhis animasyonu da modeli ayırabildiği için durum
                    // denetleyicide.
                    ValueListenableBuilder(
                      valueListenable: _controller.exploded,
                      builder: (context, exploded, _) => RoundIconButton(
                        icon: Icons.open_in_full,
                        tooltip: 'Parçalarına ayır',
                        selected: exploded,
                        onPressed: () => _controller.explode(exploded ? 0 : 1),
                      ),
                    ),
                    const SizedBox(height: NayaSpace.sm),
                    ValueListenableBuilder(
                      valueListenable: _controller.xrayOn,
                      builder: (context, on, _) => RoundIconButton(
                        icon: Icons.blur_on,
                        tooltip: on ? 'X-ışınını kapat' : 'X-ışını',
                        selected: on,
                        onPressed: () => _controller.xray(!on),
                      ),
                    ),
                    const SizedBox(height: NayaSpace.sm),
                    RoundIconButton(
                      icon: Icons.center_focus_strong,
                      tooltip: 'Görünümü sıfırla',
                      onPressed: _reset,
                    ),
                    // Yalnız bir parça seçiliyken ya da izole görünümdeyken
                    // anlamlı.
                    ValueListenableBuilder(
                      valueListenable: _controller.isolated,
                      builder: (context, isolated, _) {
                        if (_selected == null && isolated == null) {
                          return const SizedBox.shrink();
                        }
                        return Padding(
                          padding: const EdgeInsets.only(top: NayaSpace.sm),
                          child: RoundIconButton(
                            icon: Icons.filter_center_focus,
                            tooltip: isolated != null
                                ? 'Bütün modeli göster'
                                : 'Yalnız bunu göster',
                            selected: isolated != null,
                            onPressed: _toggleIsolate,
                          ),
                        );
                      },
                    ),
                  ],
                ),
              ),
            ),
          ),
        ),
        // Seçili parça sol altta okunur bir hapın içinde; ayrıntılara
        // giden bağlantı da onun parçası. Model ne renk olursa olsun
        // (vurgu, X-ışını) yazı zeminsiz kalmaz.
        Positioned(
          left: NayaSpace.md,
          right: NayaSpace.md,
          bottom: NayaSpace.md,
          child: SafeArea(
            top: false,
            child: _ShowWhen(
              visible: _ready,
              child: Align(
                alignment: Alignment.bottomLeft,
                child: PointerInterceptor(
                  child: _PartChip(
                    key: _bottomRowKey,
                    label: _selected == null
                        ? null
                        : widget.partLabel?.call(_selected!) ?? _selected!,
                    armed: _selected != null && _selected == _taps.armed,
                    onOpenDetails:
                        _selected == null || widget.onOpenDetails == null
                        ? null
                        : () => widget.onOpenDetails!(_selected!),
                  ),
                ),
              ),
            ),
          ),
        ),
      ],
    );
  }
}

/// Hazır olana kadar gizli ve dokunulmaz; sonra yumuşakça belirir.
class _ShowWhen extends StatelessWidget {
  const _ShowWhen({required this.visible, required this.child});

  final bool visible;
  final Widget child;

  @override
  Widget build(BuildContext context) {
    return IgnorePointer(
      ignoring: !visible,
      child: AnimatedOpacity(
        opacity: visible ? 1 : 0,
        duration: NayaMotion.slow,
        curve: NayaMotion.standard,
        child: child,
      ),
    );
  }
}

/// Sol alttaki etiket: teknik çizimdeki bir parça etiketi gibi ince
/// çerçeveli, köşeleri az yuvarlak. Seçim yokken kısa bir ipucu; seçiliyken
/// parçanın adı, ilk dokunuşta altında "tekrar dokun" ipucu ve (verildiyse)
/// ayrıntılara giden ok.
class _PartChip extends StatelessWidget {
  const _PartChip({
    super.key,
    required this.label,
    this.armed = false,
    this.onOpenDetails,
  });

  final String? label;

  /// Parça ilk kez dokunularak seçildi; ayrıntı ikinci dokunuşta açılır.
  final bool armed;
  final VoidCallback? onOpenDetails;

  @override
  Widget build(BuildContext context) {
    final c = context.colors;
    final selected = label != null;
    final caption = !selected
        ? null
        : armed
        ? 'Ayrıntı için tekrar dokun'
        : 'Seçili parça';
    return AnimatedSize(
      duration: NayaMotion.base,
      curve: NayaMotion.standard,
      alignment: Alignment.bottomLeft,
      child: ConstrainedBox(
        constraints: const BoxConstraints(maxWidth: 360),
        child: AnimatedContainer(
          duration: NayaMotion.base,
          curve: NayaMotion.standard,
          decoration: BoxDecoration(
            color: c.surface.withValues(alpha: 0.94),
            borderRadius: const BorderRadius.all(NayaRadius.sm),
            border: Border.all(
              color: armed ? c.accent.withValues(alpha: 0.7) : c.line,
              width: 1,
            ),
          ),
          child: IntrinsicHeight(
            child: Row(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                Padding(
                  padding: const EdgeInsets.fromLTRB(
                    NayaSpace.md,
                    NayaSpace.sm,
                    NayaSpace.md,
                    NayaSpace.sm,
                  ),
                  child: Row(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      _Reticle(active: selected),
                      const SizedBox(width: NayaSpace.sm + 2),
                      Flexible(
                        child: AnimatedSwitcher(
                          duration: NayaMotion.base,
                          switchInCurve: NayaMotion.decelerate,
                          switchOutCurve: NayaMotion.accelerate,
                          transitionBuilder: (child, animation) =>
                              FadeTransition(
                                opacity: animation,
                                child: SlideTransition(
                                  position: Tween(
                                    begin: const Offset(0, 0.25),
                                    end: Offset.zero,
                                  ).animate(animation),
                                  child: child,
                                ),
                              ),
                          layoutBuilder: (current, previous) => Stack(
                            alignment: Alignment.centerLeft,
                            children: [...previous, ?current],
                          ),
                          child: Column(
                            key: ValueKey('${label ?? ''}|$armed'),
                            mainAxisSize: MainAxisSize.min,
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              if (caption != null)
                                Text(
                                  caption,
                                  maxLines: 1,
                                  overflow: TextOverflow.ellipsis,
                                  style: context.text.small.copyWith(
                                    fontSize: 11.5,
                                    height: 1.2,
                                    color: armed ? c.accent : c.textMuted,
                                  ),
                                ),
                              Text(
                                label ?? 'Bir parçaya dokun',
                                maxLines: 1,
                                overflow: TextOverflow.ellipsis,
                                style: context.text.small.copyWith(
                                  height: 1.3,
                                  fontWeight: selected
                                      ? FontWeight.w600
                                      : FontWeight.w400,
                                  color: selected ? c.text : c.textSecondary,
                                ),
                              ),
                            ],
                          ),
                        ),
                      ),
                    ],
                  ),
                ),
                if (onOpenDetails != null) ...[
                  VerticalDivider(width: 1, thickness: 1, color: c.line),
                  _DetailsButton(onPressed: onOpenDetails!),
                ],
              ],
            ),
          ),
        ),
      ),
    );
  }
}

/// Nişangâh: ince bir halka ve dört kısa çizgi. Seçim varken vurgu renginde.
class _Reticle extends StatelessWidget {
  const _Reticle({required this.active});

  final bool active;

  @override
  Widget build(BuildContext context) {
    final c = context.colors;
    return TweenAnimationBuilder<Color?>(
      tween: ColorTween(end: active ? c.accent : c.textMuted),
      duration: NayaMotion.base,
      builder: (context, color, _) => CustomPaint(
        size: const Size.square(14),
        painter: _ReticlePainter(color ?? c.textMuted, filled: active),
      ),
    );
  }
}

class _ReticlePainter extends CustomPainter {
  _ReticlePainter(this.color, {required this.filled});

  final Color color;
  final bool filled;

  @override
  void paint(Canvas canvas, Size size) {
    final center = size.center(Offset.zero);
    final r = size.width / 2;
    final line = Paint()
      ..color = color
      ..strokeWidth = 1.1
      ..style = PaintingStyle.stroke;
    canvas.drawCircle(center, r * 0.55, line);
    for (final d in const [
      Offset(1, 0),
      Offset(-1, 0),
      Offset(0, 1),
      Offset(0, -1),
    ]) {
      canvas.drawLine(center + d * (r * 0.72), center + d * r, line);
    }
    if (filled) {
      canvas.drawCircle(center, r * 0.22, Paint()..color = color);
    }
  }

  @override
  bool shouldRepaint(_ReticlePainter old) =>
      old.color != color || old.filled != filled;
}

/// Seçili parçanın ayrıntı sayfasını açan ok; etiketin sağ bölmesi.
class _DetailsButton extends StatelessWidget {
  const _DetailsButton({required this.onPressed});

  final VoidCallback onPressed;

  @override
  Widget build(BuildContext context) {
    final c = context.colors;
    return Tooltip(
      message: 'Ayrıntılar',
      child: Semantics(
        button: true,
        label: 'Parçanın ayrıntıları',
        excludeSemantics: true,
        child: InkWell(
          onTap: onPressed,
          borderRadius: const BorderRadius.horizontal(right: NayaRadius.sm),
          child: Padding(
            padding: const EdgeInsets.symmetric(horizontal: NayaSpace.md),
            child: Center(
              child: Icon(Icons.arrow_forward, size: 18, color: c.accent),
            ),
          ),
        ),
      ),
    );
  }
}
