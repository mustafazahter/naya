import 'package:flutter/material.dart';

import '../../shared/ui/components.dart';
import '../../shared/ui/theme.dart';
import '../../shared/ui/tokens.dart';
import '../../shared/utils/turkish_text.dart';
import 'product.dart';
import 'product_glyph.dart';

/// Kütüphanedeki ürün kartı: üstte ışıklı bir sahnede ürün, altta adı,
/// kısa tanımı ve sayıları.
///
/// Bütün kartlar aynı düzende: alt başlık iki satırlık yer kaplar, kısa
/// olsa da. Böylece ızgarada başlıklar, çizgiler ve sayılar hizalı durur.
/// Üstüne gelince kart hafifçe yükselir, ürün öne çıkar, altta bir vurgu
/// çizgisi soldan sağa dolar; kenarlık renk değiştirip zıplamaz.
class ProductCard extends StatefulWidget {
  const ProductCard({
    super.key,
    required this.product,
    required this.index,
    required this.onOpen,
    this.onHover,
    this.onExport,
  });

  final Product product;
  final int index;
  final VoidCallback onOpen;

  /// Fare kartın üstüne gelince (web); modeli önceden indirmek için.
  final VoidCallback? onHover;

  /// Verilirse sağ üstte ⋯ menüsü çıkar, içinde `.naya` olarak indirme.
  final VoidCallback? onExport;

  @override
  State<ProductCard> createState() => _ProductCardState();
}

class _ProductCardState extends State<ProductCard> {
  var _hovered = false;
  var _focused = false;

  bool get _active => _hovered || _focused;

  @override
  Widget build(BuildContext context) {
    final c = context.colors;
    final p = widget.product;
    final number = (widget.index + 1).toString().padLeft(2, '0');
    final reduce = MediaQuery.disableAnimationsOf(context);
    final duration = reduce ? Duration.zero : NayaMotion.slow;

    // Çok büyük yazıda sahne ezilmesin: kart yazıyı en çok 1,4 kat büyütür.
    return MediaQuery.withClampedTextScaling(
      maxScaleFactor: 1.4,
      child: _card(context, c, p, number, duration),
    );
  }

  Widget _card(
    BuildContext context,
    NayaColors c,
    Product p,
    String number,
    Duration duration,
  ) {
    // Menü kartın anlamsal düğümünün dışında durur; ekran okuyucu onu ayrı
    // bir düğme olarak bulur. Fare menünün üstündeyken de kart yüksek kalır,
    // çünkü üstüne gelme algısı ikisini birden sarar.
    return FocusableActionDetector(
      mouseCursor: SystemMouseCursors.click,
      onShowFocusHighlight: (v) => setState(() => _focused = v),
      onShowHoverHighlight: (v) {
        if (v) widget.onHover?.call();
        setState(() => _hovered = v);
      },
      actions: {
        ActivateIntent: CallbackAction<ActivateIntent>(
          onInvoke: (_) => widget.onOpen(),
        ),
      },
      child: AnimatedSlide(
        duration: duration,
        curve: NayaMotion.decelerate,
        offset: Offset(0, _active ? -0.012 : 0),
        child: Stack(
          fit: StackFit.expand,
          children: [
            Semantics(
              button: true,
              excludeSemantics: true,
              label:
                  '${p.title}, ${p.subtitle}. ${p.partCount} parça, '
                  '${p.faultCount} arıza, ${p.moduleCount} veri modülü. '
                  'Açmak için dokun.',
              onTap: widget.onOpen,
              child: GestureDetector(
                onTap: widget.onOpen,
                child: AnimatedContainer(
                  duration: duration,
                  curve: NayaMotion.decelerate,
                  decoration: BoxDecoration(
                    color: c.surface,
                    borderRadius: const BorderRadius.all(NayaRadius.lg),
                    border: Border.all(
                      color: _focused ? c.accent : c.line,
                      width: _focused ? 1.5 : 1,
                    ),
                    boxShadow: [
                      BoxShadow(
                        color: Colors.black.withValues(
                          alpha: _active ? 0.22 : 0.06,
                        ),
                        blurRadius: _active ? 36 : 12,
                        spreadRadius: -6,
                        offset: Offset(0, _active ? 22 : 8),
                      ),
                    ],
                  ),
                  clipBehavior: Clip.antiAlias,
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: [
                      Expanded(
                        child: _Stage(
                          product: p,
                          number: number,
                          active: _active,
                          duration: duration,
                          roomForMenu: widget.onExport != null,
                        ),
                      ),
                      _Info(product: p, active: _active, duration: duration),
                    ],
                  ),
                ),
              ),
            ),
            if (widget.onExport != null)
              Positioned(
                top: NayaSpace.md,
                right: NayaSpace.md,
                child: _Menu(onExport: widget.onExport!),
              ),
          ],
        ),
      ),
    );
  }
}

enum _CardAction { export }

/// Kartın sağ üstündeki ⋯ düğmesi; şimdilik yalnız indirme.
class _Menu extends StatelessWidget {
  const _Menu({required this.onExport});

  final VoidCallback onExport;

  @override
  Widget build(BuildContext context) {
    final c = context.colors;
    return PopupMenuButton<_CardAction>(
      tooltip: 'Dosya işlemleri',
      position: PopupMenuPosition.under,
      padding: EdgeInsets.zero,
      onSelected: (action) => switch (action) {
        _CardAction.export => onExport(),
      },
      itemBuilder: (context) => [
        PopupMenuItem(
          value: _CardAction.export,
          child: Row(
            children: [
              Icon(Icons.download_outlined, size: 18, color: c.textSecondary),
              const SizedBox(width: NayaSpace.md),
              const Flexible(child: Text('.naya olarak indir')),
            ],
          ),
        ),
      ],
      child: Container(
        width: 32,
        height: 32,
        decoration: BoxDecoration(
          shape: BoxShape.circle,
          color: c.surface.withValues(alpha: 0.7),
          border: Border.all(color: c.line),
        ),
        child: Icon(Icons.more_horiz, size: 18, color: c.textSecondary),
      ),
    );
  }
}

/// Kartın alt yarısı: ad, iki satırlık yer kaplayan tanım, sayılar.
class _Info extends StatelessWidget {
  const _Info({
    required this.product,
    required this.active,
    required this.duration,
  });

  final Product product;
  final bool active;
  final Duration duration;

  @override
  Widget build(BuildContext context) {
    final c = context.colors;
    final small = context.text.small;
    // İki satırın yüksekliği: yazı büyütülse de bütün kartlarda aynı.
    final twoLines =
        MediaQuery.textScalerOf(context)
            .scale((small.fontSize ?? 13) * (small.height ?? 1.4)) *
        2;
    return Padding(
      padding: const EdgeInsets.fromLTRB(
        NayaSpace.xl,
        NayaSpace.lg,
        NayaSpace.lg,
        NayaSpace.lg,
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Expanded(
                child: Text(
                  product.title,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: context.text.heading,
                ),
              ),
              _Arrow(active: active, duration: duration),
            ],
          ),
          const SizedBox(height: NayaSpace.xs),
          SizedBox(
            height: twoLines,
            child: Text(
              product.subtitle,
              maxLines: 2,
              overflow: TextOverflow.ellipsis,
              style: small,
            ),
          ),
          const SizedBox(height: NayaSpace.md),
          // Vurgu çizgisi: üstüne gelince soldan sağa dolar.
          Stack(
            children: [
              Container(height: 1, color: c.line),
              AnimatedFractionallySizedBox(
                duration: duration,
                curve: NayaMotion.decelerate,
                widthFactor: active ? 1 : 0,
                child: Container(height: 1, color: c.accent),
              ),
            ],
          ),
          const SizedBox(height: NayaSpace.md),
          Row(
            children: [
              _Stat(value: product.partCount, label: 'parça'),
              _Stat(value: product.faultCount, label: 'arıza'),
              _Stat(value: product.moduleCount, label: 'DM'),
            ],
          ),
        ],
      ),
    );
  }
}

class _Stat extends StatelessWidget {
  const _Stat({required this.value, required this.label});

  final int value;
  final String label;

  @override
  Widget build(BuildContext context) {
    final c = context.colors;
    return Expanded(
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.baseline,
        textBaseline: TextBaseline.alphabetic,
        children: [
          Text(
            '$value',
            style: context.text.mono.copyWith(
              color: c.text,
              fontSize: 15,
              fontWeight: FontWeight.w500,
            ),
          ),
          const SizedBox(width: 6),
          Flexible(
            child: Text(
              turkishUpperCase(label),
              maxLines: 1,
              softWrap: false,
              overflow: TextOverflow.fade,
              style: context.text.label.copyWith(color: c.textMuted),
            ),
          ),
        ],
      ),
    );
  }
}

/// Sağdaki ok: üstüne gelince vurgu renginde dolu bir daireye döner.
class _Arrow extends StatelessWidget {
  const _Arrow({required this.active, required this.duration});

  final bool active;
  final Duration duration;

  @override
  Widget build(BuildContext context) {
    final c = context.colors;
    return AnimatedContainer(
      duration: duration,
      curve: NayaMotion.decelerate,
      width: 34,
      height: 34,
      decoration: BoxDecoration(
        shape: BoxShape.circle,
        color: active ? c.accent : Colors.transparent,
        border: Border.all(color: active ? c.accent : c.line),
      ),
      child: AnimatedRotation(
        duration: duration,
        curve: NayaMotion.decelerate,
        turns: active ? 0 : -0.125,
        child: Icon(
          Icons.arrow_forward,
          size: 16,
          color: active ? c.onAccent : c.textSecondary,
        ),
      ),
    );
  }
}

/// Ürünün durduğu sahne: teknik ızgara, arkadan ışık, altta gölge.
class _Stage extends StatelessWidget {
  const _Stage({
    required this.product,
    required this.number,
    required this.active,
    required this.duration,
    this.roomForMenu = false,
  });

  final Product product;
  final String number;
  final bool active;
  final Duration duration;

  /// Sağ üstte ⋯ düğmesi varsa rozet onun soluna kayar.
  final bool roomForMenu;

  @override
  Widget build(BuildContext context) {
    final c = context.colors;
    return DecoratedBox(
      decoration: BoxDecoration(
        gradient: LinearGradient(
          begin: Alignment.topCenter,
          end: Alignment.bottomCenter,
          colors: [c.viewportTop, c.viewportBottom],
        ),
        border: Border(bottom: BorderSide(color: c.line)),
      ),
      child: Stack(
        fit: StackFit.expand,
        children: [
          // Hover animasyonunda nokta ızgarası yeniden çizilmesin.
          RepaintBoundary(child: CustomPaint(painter: _DotGrid(c.line))),
          // Arkadan gelen ışık; üstüne gelince güçlenir.
          AnimatedOpacity(
            duration: duration,
            curve: NayaMotion.standard,
            opacity: active ? 1 : 0.45,
            child: DecoratedBox(
              decoration: BoxDecoration(
                gradient: RadialGradient(
                  center: const Alignment(0, 0.05),
                  radius: 0.75,
                  colors: [
                    c.accent.withValues(alpha: 0.2),
                    c.accent.withValues(alpha: 0),
                  ],
                ),
              ),
            ),
          ),
          Positioned(
            left: NayaSpace.lg,
            top: NayaSpace.lg,
            child: TechLabel(number),
          ),
          Positioned(
            right: roomForMenu
                ? NayaSpace.md + 32 + NayaSpace.sm
                : NayaSpace.lg,
            top: NayaSpace.lg,
            child: _Badge(product.isTemplate ? 'Şablon' : 'Dosya'),
          ),
          Padding(
            padding: product.thumbnail == null
                ? const EdgeInsets.fromLTRB(40, 44, 40, 24)
                : const EdgeInsets.fromLTRB(20, 40, 20, 14),
            child: AnimatedScale(
              duration: duration,
              curve: NayaMotion.decelerate,
              scale: active ? 1.06 : 1,
              child: AnimatedSlide(
                duration: duration,
                curve: NayaMotion.decelerate,
                offset: Offset(0, active ? -0.03 : 0),
                child: product.thumbnail == null
                    ? ProductGlyph(
                        category: product.category,
                        color: active ? c.accent : c.platinum,
                      )
                    : Image.asset(
                        product.thumbnail!,
                        fit: BoxFit.contain,
                        filterQuality: FilterQuality.medium,
                      ),
              ),
            ),
          ),
        ],
      ),
    );
  }
}

class _Badge extends StatelessWidget {
  const _Badge(this.text);

  final String text;

  @override
  Widget build(BuildContext context) {
    final c = context.colors;
    return DecoratedBox(
      decoration: BoxDecoration(
        color: c.surface.withValues(alpha: 0.7),
        borderRadius: const BorderRadius.all(NayaRadius.pill),
        border: Border.all(color: c.line),
      ),
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
        child: TechLabel(text),
      ),
    );
  }
}

/// Teknik kâğıt hissi veren nokta ızgarası.
class _DotGrid extends CustomPainter {
  _DotGrid(this.color);

  final Color color;

  @override
  void paint(Canvas canvas, Size size) {
    final paint = Paint()..color = color;
    const step = 16.0;
    for (var x = step; x < size.width; x += step) {
      for (var y = step; y < size.height; y += step) {
        canvas.drawCircle(Offset(x, y), 0.8, paint);
      }
    }
  }

  @override
  bool shouldRepaint(_DotGrid old) => old.color != color;
}
