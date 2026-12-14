import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../shared/preferences/onboarding_preference.dart';
import '../../shared/ui/blueprint_backdrop.dart';
import '../../shared/ui/components.dart';
import '../../shared/ui/naya_emblem.dart';
import '../../shared/ui/theme.dart';
import '../../shared/ui/tokens.dart';
import 'onboarding_scenes.dart';

/// Tanıtım nasıl kapandı; yönlendirici buna göre sayfa açar.
enum OnboardingExit { skip, template, import }

/// İlk açılışta bir kez gösterilen tanıtım: NAYA'nın ne yaptığı ve dört
/// adımda nasıl çalıştığı. Her adım bir teknik çizim paftası; adımlar
/// arasında teşhisteki tarama bandı geçer.
///
/// Atlanınca ya da bitince izlendi olarak saklanır. Ayarlardan yeniden
/// açılabilir.
class OnboardingPage extends ConsumerStatefulWidget {
  const OnboardingPage({super.key, required this.onDone});

  final ValueChanged<OnboardingExit> onDone;

  @override
  ConsumerState<OnboardingPage> createState() => _OnboardingPageState();
}

class _Step {
  const _Step({
    required this.label,
    required this.title,
    required this.body,
    required this.figure,
    required this.description,
  });

  final String label;
  final String title;
  final String body;

  /// Paftanın antetinde yazan ad.
  final String figure;

  /// Ekran okuyucu için çizimin anlatımı.
  final String description;
}

const _steps = [
  _Step(
    label: 'S1000D · 3B teşhis · bakım',
    title: 'Bakım kitabı, artık üç boyutlu.',
    body:
        'NAYA, S1000D teknik dokümanlarını ürünün 3B modeliyle birleştirir. '
        'Arızayı kendi cümlenle anlatırsın; yapay zekâ olası parçayı bulur, '
        'modelde gösterir ve doğru bakım prosedürünü açar.',
    figure: 'Tanıtım',
    description:
        'NAYA işareti, dönen bir ölçü kadranının ortasında parçalarından '
        'kuruluyor.',
  ),
  _Step(
    label: 'Belirti',
    title: 'Ne olduğunu yaz.',
    body:
        'Sesi, titremeyi, yanan uyarı ışığını kendi cümlenle anlat. Parça adı '
        'ya da kod bilmen gerekmez; NAYA niyeti ve ilgili sistemi kendisi '
        'çıkarır.',
    figure: 'Belirti',
    description:
        'Sohbet kutusuna "Frene basınca tıkırtı geliyor" yazılıyor. NAYA '
        'bunu arıza teşhisi olarak okuyor ve fren sistemini yüzde 72 '
        'güvenle öne çıkarıyor.',
  ),
  _Step(
    label: 'Tarama',
    title: 'Model tarar, parçayı gösterir.',
    body:
        'Belirti, ürünün sistemlerine ve parçalarına olasılıkla eşlenir. '
        'Tarama bandı modelden geçer; en olası parça ayrılır ve öne çıkar.',
    figure: 'Tarama',
    description:
        'Disk fren çiziminden tarama bandı geçiyor. Fren kaliperi yüzde 72 '
        'olasılıkla ayrılıp vurgulanıyor, disk yüzde 11 ile ikinci aday.',
  ),
  _Step(
    label: 'Prosedür',
    title: 'Kart açılır, prosedür hazır.',
    body:
        'Parçanın arızaları, belirtileri ve onarım adımları tek kartta. Her '
        'adım kaynağındaki S1000D veri modülüne bağlı; koda dokun, '
        'tamamını oku.',
    figure: 'Prosedür',
    description:
        'Fren kaliperi kartında dört onarım adımı sırayla işaretleniyor; '
        'altta kaynak veri modülünün kodu duruyor.',
  ),
  _Step(
    label: 'Başla',
    title: 'Kendi dokümanın ya da hazır şablon.',
    body:
        'S1000D zip\'ini içe aktar; NAYA veri modüllerini tarar, ürün ağacını '
        've şematik modeli kurar. Önce denemek istersen bisiklet, Corolla, '
        'Leopard 2A6 ve F-16 şablonları hazır.',
    figure: 'İçe aktarma',
    description:
        'S1000D zip paketinden veri modülleri çıkıyor. Modül kodu tarama '
        'bandıyla okunup model, sistem, alt sistem, montaj ve bilgi koduna '
        'ayrılıyor; kodlardan ürün ağacı, ağaçtan şematik 3B model kuruluyor.',
  ),
];

class _OnboardingPageState extends ConsumerState<OnboardingPage> {
  var _index = 0;

  /// Kapak dışındaki adım sayısı.
  static final _stepCount = _steps.length - 1;

  bool get _isLast => _index == _steps.length - 1;

  void _go(int index) {
    if (index < 0 || index >= _steps.length || index == _index) return;
    setState(() => _index = index);
  }

  void _next() => _go(_index + 1);
  void _back() => _go(_index - 1);

  /// Bitiş bir kez çalışır; ikinci çağrı ikinci bir geri dönüş yapmasın.
  var _closing = false;

  Future<void> _finish(OnboardingExit exit) async {
    if (_closing) return;
    _closing = true;
    // Saklama bitmeden sayfa kapanırsa da bayrak bellekte izlendi olur.
    final saving = ref.read(onboardingPreferenceProvider.notifier).markSeen();
    widget.onDone(exit);
    await saving;
  }

  KeyEventResult _onKey(FocusNode node, KeyEvent event) {
    if (event is! KeyDownEvent) return KeyEventResult.ignored;
    final key = event.logicalKey;
    if (key == LogicalKeyboardKey.arrowRight) {
      _next();
    } else if (key == LogicalKeyboardKey.arrowLeft) {
      _back();
    } else if (key == LogicalKeyboardKey.escape) {
      _finish(OnboardingExit.skip);
    } else {
      return KeyEventResult.ignored;
    }
    return KeyEventResult.handled;
  }

  void _onSwipe(DragEndDetails details) {
    final velocity = details.primaryVelocity ?? 0;
    if (velocity < -320) _next();
    if (velocity > 320) _back();
  }

  @override
  Widget build(BuildContext context) {
    final c = context.colors;
    final step = _steps[_index];
    final still = MediaQuery.disableAnimationsOf(context);
    final scene = _SceneSwitcher(
      index: _index,
      animate: !still,
      child: OnboardingSheet(
        key: ValueKey(_index),
        figure: _index == 0
            ? 'Şekil 00'
            : 'Şekil ${_index.toString().padLeft(2, '0')}',
        caption: step.figure,
        child: Semantics(
          container: true,
          image: true,
          label: step.description,
          child: ExcludeSemantics(child: OnboardingScene(step: _index)),
        ),
      ),
    );
    final copy = _Copy(index: _index, step: step, animate: !still);
    final controls = _Controls(
      index: _index,
      stepCount: _stepCount,
      isLast: _isLast,
      onNext: _next,
      onBack: _back,
      onFinish: _finish,
    );

    return Scaffold(
      body: Focus(
        autofocus: true,
        onKeyEvent: _onKey,
        child: GestureDetector(
          behavior: HitTestBehavior.translucent,
          onHorizontalDragEnd: _onSwipe,
          child: DecoratedBox(
            decoration: BoxDecoration(
              gradient: LinearGradient(
                begin: Alignment.topCenter,
                end: Alignment.bottomCenter,
                colors: [c.viewportTop, c.background],
              ),
            ),
            child: Stack(
              children: [
                const Positioned.fill(child: BlueprintBackdrop(height: 520)),
                SafeArea(
                  child: LayoutBuilder(
                    builder: (context, constraints) {
                      final wide = constraints.maxWidth >= 900;
                      final short = constraints.maxHeight < 600;
                      return Column(
                        children: [
                          _TopBar(
                            showSkip: !_isLast,
                            onSkip: () => _finish(OnboardingExit.skip),
                            wide: wide,
                          ),
                          Expanded(
                            child: wide
                                ? _WideLayout(
                                    scene: scene,
                                    copy: copy,
                                    controls: controls,
                                  )
                                : _NarrowLayout(
                                    scene: scene,
                                    copy: copy,
                                    controls: controls,
                                    short: short,
                                  ),
                          ),
                        ],
                      );
                    },
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

class _TopBar extends StatelessWidget {
  const _TopBar({
    required this.showSkip,
    required this.onSkip,
    required this.wide,
  });

  final bool showSkip;
  final VoidCallback onSkip;
  final bool wide;

  @override
  Widget build(BuildContext context) {
    final c = context.colors;
    return Padding(
      padding: EdgeInsets.fromLTRB(
        wide ? NayaSpace.xxl : NayaSpace.gutter,
        NayaSpace.md,
        wide ? NayaSpace.xl : NayaSpace.sm,
        NayaSpace.sm,
      ),
      child: SizedBox(
        height: 44,
        child: Row(
          children: [
            Semantics(
              label: 'NAYA',
              child: const ExcludeSemantics(
                child: Row(
                  children: [
                    NayaEmblem(size: 24),
                    SizedBox(width: NayaSpace.sm + 2),
                    NayaWordmark(height: 11),
                  ],
                ),
              ),
            ),
            const Spacer(),
            AnimatedOpacity(
              opacity: showSkip ? 1 : 0,
              duration: NayaMotion.fast,
              child: IgnorePointer(
                ignoring: !showSkip,
                child: TextButton(
                  onPressed: onSkip,
                  style: TextButton.styleFrom(
                    foregroundColor: c.textSecondary,
                    minimumSize: const Size(64, 44),
                    padding: const EdgeInsets.symmetric(
                      horizontal: NayaSpace.md,
                    ),
                  ),
                  child: Semantics(
                    label: 'Tanıtımı atla',
                    excludeSemantics: true,
                    child: TechLabel('Atla', color: c.textSecondary),
                  ),
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class _NarrowLayout extends StatelessWidget {
  const _NarrowLayout({
    required this.scene,
    required this.copy,
    required this.controls,
    required this.short,
  });

  final Widget scene;
  final Widget copy;
  final Widget controls;

  /// Alçak ekranda (yatay telefon) her şey kayar; çizim sabit boyda.
  final bool short;

  @override
  Widget build(BuildContext context) {
    const padding = EdgeInsets.symmetric(horizontal: NayaSpace.gutter);
    if (short) {
      return ListView(
        padding: padding.copyWith(bottom: NayaSpace.xl),
        children: [
          SizedBox(height: 260, child: scene),
          const SizedBox(height: NayaSpace.xl),
          copy,
          const SizedBox(height: NayaSpace.xl),
          controls,
        ],
      );
    }
    return Padding(
      padding: padding.copyWith(bottom: NayaSpace.lg),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Expanded(child: scene),
          const SizedBox(height: NayaSpace.xl),
          copy,
          const SizedBox(height: NayaSpace.xl),
          controls,
        ],
      ),
    );
  }
}

class _WideLayout extends StatelessWidget {
  const _WideLayout({
    required this.scene,
    required this.copy,
    required this.controls,
  });

  final Widget scene;
  final Widget copy;
  final Widget controls;

  @override
  Widget build(BuildContext context) {
    return Center(
      child: ConstrainedBox(
        constraints: const BoxConstraints(maxWidth: 1320, maxHeight: 820),
        child: Padding(
          padding: const EdgeInsets.fromLTRB(
            NayaSpace.xxl,
            NayaSpace.md,
            NayaSpace.xxl,
            NayaSpace.xxl,
          ),
          child: Row(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Expanded(flex: 7, child: scene),
              const SizedBox(width: NayaSpace.xxxl + NayaSpace.lg),
              Expanded(
                flex: 5,
                child: Column(
                  mainAxisAlignment: MainAxisAlignment.center,
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    copy,
                    const SizedBox(height: NayaSpace.xxxl),
                    controls,
                  ],
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

/// Paftalar arası geçiş: yeni çizim tarama bandıyla yukarıdan aşağı
/// açılır, eskisi söner.
class _SceneSwitcher extends StatelessWidget {
  const _SceneSwitcher({
    required this.index,
    required this.animate,
    required this.child,
  });

  final int index;
  final bool animate;
  final Widget child;

  @override
  Widget build(BuildContext context) {
    return AnimatedSwitcher(
      duration: animate ? NayaMotion.slow : Duration.zero,
      reverseDuration: animate ? NayaMotion.base : Duration.zero,
      switchInCurve: Curves.linear,
      transitionBuilder: (child, animation) =>
          _ScanWipe(animation: animation, child: child),
      child: child,
    );
  }
}

class _ScanWipe extends AnimatedWidget {
  const _ScanWipe({required Animation<double> animation, required this.child})
    : super(listenable: animation);

  final Widget child;

  Animation<double> get _animation => listenable as Animation<double>;

  @override
  Widget build(BuildContext context) {
    final animation = _animation;
    final value = animation.value;
    // Çıkan pafta yalnız söner; gelen tarama bandıyla açılır.
    final leaving =
        animation.status == AnimationStatus.reverse ||
        animation.status == AnimationStatus.dismissed;
    final reveal = leaving ? 1.0 : NayaMotion.standard.transform(value);
    final showBand = !leaving && value > 0 && value < 1;
    final c = context.colors;
    // Ağaç her durumda aynı kalır: yapı değişirse sahne yeniden kurulur
    // ve animasyonu başa sarar.
    return LayoutBuilder(
      builder: (context, constraints) {
        final edge = constraints.maxHeight * reveal;
        return Stack(
          children: [
            Positioned.fill(
              child: Opacity(
                opacity: leaving ? value : 1,
                child: ClipRect(clipper: _TopClipper(edge), child: child),
              ),
            ),
            Positioned(
              left: 0,
              right: 0,
              top: edge - 56,
              height: 56,
              child: IgnorePointer(
                child: Opacity(
                  opacity: showBand ? 1 : 0,
                  child: DecoratedBox(
                    decoration: BoxDecoration(
                      gradient: LinearGradient(
                        begin: Alignment.topCenter,
                        end: Alignment.bottomCenter,
                        colors: [
                          c.accent.withValues(alpha: 0),
                          c.accent.withValues(alpha: 0.18),
                        ],
                      ),
                      border: Border(
                        bottom: BorderSide(color: c.accent, width: 1.2),
                      ),
                    ),
                  ),
                ),
              ),
            ),
          ],
        );
      },
    );
  }
}

class _TopClipper extends CustomClipper<Rect> {
  _TopClipper(this.edge);

  final double edge;

  @override
  Rect getClip(Size size) => Rect.fromLTRB(0, 0, size.width, edge);

  @override
  bool shouldReclip(_TopClipper old) => old.edge != edge;
}

/// Adımın yazısı: etiket, başlık ve açıklama. Adım değişince ekran okuyucu
/// yeni başlığı okur.
class _Copy extends StatelessWidget {
  const _Copy({required this.index, required this.step, required this.animate});

  final int index;
  final _Step step;
  final bool animate;

  @override
  Widget build(BuildContext context) {
    final c = context.colors;
    final wide = MediaQuery.sizeOf(context).width >= 900;
    final number = index.toString().padLeft(2, '0');
    return AnimatedSwitcher(
      duration: animate ? NayaMotion.base : Duration.zero,
      switchInCurve: NayaMotion.decelerate,
      switchOutCurve: NayaMotion.accelerate,
      layoutBuilder: (current, previous) => Stack(
        alignment: Alignment.topLeft,
        children: [...previous, ?current],
      ),
      transitionBuilder: (child, animation) => FadeTransition(
        opacity: animation,
        child: SlideTransition(
          position: Tween(
            begin: const Offset(0, 0.06),
            end: Offset.zero,
          ).animate(animation),
          child: child,
        ),
      ),
      child: Semantics(
        key: ValueKey(index),
        liveRegion: true,
        container: true,
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          mainAxisSize: MainAxisSize.min,
          children: [
            Row(
              children: [
                Container(width: 24, height: 1, color: c.accent),
                const SizedBox(width: NayaSpace.md),
                ExcludeSemantics(child: TechLabel(number, color: c.accent)),
                const SizedBox(width: NayaSpace.sm),
                Flexible(child: TechLabel(step.label)),
              ],
            ),
            const SizedBox(height: NayaSpace.md),
            Semantics(
              header: true,
              child: Text(
                step.title,
                style: context.text.display.copyWith(
                  fontSize: wide ? 52 : 32,
                  height: 1.05,
                  letterSpacing: wide ? -1.8 : -0.9,
                  color: c.text,
                ),
              ),
            ),
            SizedBox(height: wide ? NayaSpace.lg : NayaSpace.md),
            Text(
              step.body,
              style: context.text.body.copyWith(
                fontSize: wide ? 17 : 15,
                height: 1.55,
              ),
            ),
          ],
        ),
      ),
    );
  }
}

/// Alt çubuk: sayaç ve ilerleme çizgisi, geri ve ileri; son adımda iki
/// başlangıç düğmesi.
class _Controls extends StatelessWidget {
  const _Controls({
    required this.index,
    required this.stepCount,
    required this.isLast,
    required this.onNext,
    required this.onBack,
    required this.onFinish,
  });

  final int index;
  final int stepCount;
  final bool isLast;
  final VoidCallback onNext;
  final VoidCallback onBack;
  final ValueChanged<OnboardingExit> onFinish;

  @override
  Widget build(BuildContext context) {
    final c = context.colors;
    final progress = Semantics(
      container: true,
      label: index == 0 ? 'Giriş' : 'Adım $index / $stepCount',
      child: ExcludeSemantics(
        child: Row(
          children: [
            Text(
              '${index.toString().padLeft(2, '0')} / '
              '${stepCount.toString().padLeft(2, '0')}',
              style: context.text.mono.copyWith(
                color: c.text,
                fontFeatures: const [FontFeature.tabularFigures()],
              ),
            ),
            const SizedBox(width: NayaSpace.lg),
            Expanded(
              child: Row(
                children: [
                  for (var i = 1; i <= stepCount; i++) ...[
                    if (i > 1) const SizedBox(width: NayaSpace.xs + 2),
                    Expanded(child: _Segment(active: i <= index)),
                  ],
                ],
              ),
            ),
          ],
        ),
      ),
    );

    // Her adımda tek satır: solda geri, sağda eylem. Son adımda içe
    // aktarma ana eylemin yanında yalın bir bağlantı.
    final actions = Row(
      children: [
        AnimatedOpacity(
          opacity: index == 0 ? 0 : 1,
          duration: NayaMotion.fast,
          child: IgnorePointer(
            ignoring: index == 0,
            child: ExcludeSemantics(
              excluding: index == 0,
              child: _BackButton(onPressed: onBack),
            ),
          ),
        ),
        // Boşluğun tamamı bağlantıya: `Spacer` ile paylaşınca dar ekranda
        // yazı kesiliyordu.
        Expanded(
          child: Align(
            alignment: Alignment.centerRight,
            child: isLast
                ? TextButton(
                    onPressed: () => onFinish(OnboardingExit.import),
                    style: TextButton.styleFrom(
                      foregroundColor: c.text,
                      minimumSize: const Size(0, 48),
                      padding: const EdgeInsets.symmetric(
                        horizontal: NayaSpace.md,
                      ),
                      textStyle: context.text.body.copyWith(
                        fontWeight: FontWeight.w600,
                      ),
                      shape: const RoundedRectangleBorder(
                        borderRadius: BorderRadius.all(NayaRadius.md),
                      ),
                    ),
                    child: Semantics(
                      label: 'S1000D zip dosyasını içe aktar',
                      excludeSemantics: true,
                      child: const Text(
                        'Zip içe aktar',
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                      ),
                    ),
                  )
                : null,
          ),
        ),
        if (isLast) const SizedBox(width: NayaSpace.xs),
        _ActionButton(
          label: switch (index) {
            0 => 'Nasıl çalışır',
            _ when isLast => 'Şablonla başla',
            _ => 'İleri',
          },
          onPressed: isLast ? () => onFinish(OnboardingExit.template) : onNext,
        ),
      ],
    );

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        progress,
        const SizedBox(height: NayaSpace.lg),
        actions,
      ],
    );
  }
}

/// Dar, dolu ana eylem: yazısı kadar geniş, ok sağda.
class _ActionButton extends StatelessWidget {
  const _ActionButton({required this.label, required this.onPressed});

  final String label;
  final VoidCallback onPressed;

  @override
  Widget build(BuildContext context) {
    final c = context.colors;
    return FilledButton(
      onPressed: onPressed,
      style: FilledButton.styleFrom(
        backgroundColor: c.accent,
        foregroundColor: c.onAccent,
        minimumSize: const Size(0, 48),
        padding: const EdgeInsets.symmetric(horizontal: NayaSpace.lg + 2),
        textStyle: context.text.body.copyWith(fontWeight: FontWeight.w600),
        shape: const RoundedRectangleBorder(
          borderRadius: BorderRadius.all(NayaRadius.md),
        ),
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          Text(label),
          const SizedBox(width: NayaSpace.sm),
          const Icon(Icons.arrow_forward, size: 18),
        ],
      ),
    );
  }
}

class _BackButton extends StatelessWidget {
  const _BackButton({required this.onPressed});

  final VoidCallback onPressed;

  @override
  Widget build(BuildContext context) {
    return RoundIconButton(
      icon: Icons.arrow_back,
      tooltip: 'Önceki adım',
      onPressed: onPressed,
    );
  }
}

class _Segment extends StatelessWidget {
  const _Segment({required this.active});

  final bool active;

  @override
  Widget build(BuildContext context) {
    final c = context.colors;
    return ClipRRect(
      borderRadius: const BorderRadius.all(NayaRadius.pill),
      child: SizedBox(
        height: 2,
        child: Stack(
          children: [
            Positioned.fill(child: ColoredBox(color: c.line)),
            AnimatedFractionallySizedBox(
              duration: MediaQuery.disableAnimationsOf(context)
                  ? Duration.zero
                  : NayaMotion.slow,
              curve: NayaMotion.standard,
              widthFactor: active ? 1 : 0,
              heightFactor: 1,
              alignment: Alignment.centerLeft,
              child: ColoredBox(color: c.accent),
            ),
          ],
        ),
      ),
    );
  }
}
