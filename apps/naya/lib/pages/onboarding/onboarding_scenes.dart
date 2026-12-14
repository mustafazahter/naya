import 'dart:math' as math;

import 'package:flutter/material.dart';

import '../../shared/ui/theme.dart';
import '../../shared/ui/tokens.dart';
import '../../shared/utils/turkish_text.dart';

/// Tanıtımın çizimleri. Her adım bir teknik çizim paftası: ürünün kendi
/// hareketleri (tarama bandı, ayrılan parça, yerine oturan Λ) küçük bir
/// sahnede tekrar eder.
///
/// Sahneler 400×300'lük sanal bir paftaya çizilir ve alana sığacak kadar
/// ölçeklenir. Hareket azaltılmışsa döngü durur, sahnenin her şeyi gösteren
/// son karesi kalır.
class OnboardingScene extends StatefulWidget {
  const OnboardingScene({super.key, required this.step});

  /// 0 kapak, 1-4 adımlar.
  final int step;

  static const count = 5;

  @override
  State<OnboardingScene> createState() => _OnboardingSceneState();
}

class _OnboardingSceneState extends State<OnboardingScene>
    with TickerProviderStateMixin {
  // Döngü süreleri ve hareket azaltılınca gösterilen kare.
  static const _periods = [8000, 7000, 7000, 8000, 8000];
  static const _stills = [0.3, 0.88, 0.75, 0.88, 0.9];

  late final _intro = AnimationController(
    vsync: this,
    duration: const Duration(milliseconds: 1300),
  );
  late final _loop = AnimationController(
    vsync: this,
    duration: Duration(milliseconds: _periods[widget.step]),
  );

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    if (MediaQuery.disableAnimationsOf(context)) {
      _intro
        ..stop()
        ..value = 1;
      _loop
        ..stop()
        ..value = _stills[widget.step];
    } else if (!_loop.isAnimating) {
      _intro.forward();
      _loop.repeat();
    }
  }

  @override
  void dispose() {
    _intro.dispose();
    _loop.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final style = _SceneStyle(context.colors, context.text);
    final painter = switch (widget.step) {
      0 => _CoverPainter(_intro, _loop, style),
      1 => _SymptomPainter(_intro, _loop, style),
      2 => _ScanPainter(_intro, _loop, style),
      3 => _ProcedurePainter(_intro, _loop, style),
      _ => _ImportPainter(_intro, _loop, style),
    };
    return RepaintBoundary(
      child: CustomPaint(painter: painter, size: Size.infinite),
    );
  }
}

/// Teknik çizim paftasının çerçevesi: ince ızgara, köşe işaretleri, sol
/// üstte şekil numarası ve sağ altta küçük bir antet.
///
/// Pafta her iki temada da açık renkli bir kâğıt: koyu temada çizim
/// masasındaki kâğıt gibi öne çıkar. Çizimler açık temanın renkleriyle
/// çizilir.
class OnboardingSheet extends StatelessWidget {
  const OnboardingSheet({
    super.key,
    required this.figure,
    required this.caption,
    required this.child,
  });

  /// `ŞEKİL 02`.
  final String figure;
  final String caption;
  final Widget child;

  /// Kâğıdın teması; ilk kullanımda bir kez kurulur.
  static final _paper = buildTheme(Brightness.light);

  @override
  Widget build(BuildContext context) {
    final dark = Theme.of(context).brightness == Brightness.dark;
    return DecoratedBox(
      decoration: BoxDecoration(
        borderRadius: const BorderRadius.all(NayaRadius.lg),
        boxShadow: [
          BoxShadow(
            color: Color(dark ? 0x80000000 : 0x1A14181E),
            blurRadius: dark ? 56 : 32,
            offset: Offset(0, dark ? 24 : 12),
          ),
        ],
      ),
      child: Theme(
        data: _paper,
        child: Builder(builder: _buildPaper),
      ),
    );
  }

  Widget _buildPaper(BuildContext context) {
    final c = context.colors;
    return DecoratedBox(
      decoration: BoxDecoration(
        borderRadius: const BorderRadius.all(NayaRadius.lg),
        border: Border.all(color: c.lineStrong),
        gradient: LinearGradient(
          begin: Alignment.topCenter,
          end: Alignment.bottomCenter,
          colors: [c.surface, c.background],
        ),
      ),
      child: ClipRRect(
        borderRadius: const BorderRadius.all(NayaRadius.lg),
        child: Stack(
          children: [
            Positioned.fill(child: CustomPaint(painter: _SheetPainter(c))),
            Positioned.fill(
              child: Padding(
                padding: const EdgeInsets.fromLTRB(
                  NayaSpace.sm,
                  NayaSpace.xxl + NayaSpace.sm,
                  NayaSpace.sm,
                  NayaSpace.xxl + NayaSpace.sm,
                ),
                child: child,
              ),
            ),
            Positioned(
              left: NayaSpace.xl,
              top: NayaSpace.lg + 2,
              child: Text(
                turkishUpperCase(figure),
                style: context.text.label.copyWith(fontSize: 10),
              ),
            ),
            Positioned(
              right: NayaSpace.lg,
              bottom: NayaSpace.lg,
              child: _TitleBlock(caption: caption),
            ),
          ],
        ),
      ),
    );
  }
}

/// Paftanın sağ alt köşesindeki antet.
class _TitleBlock extends StatelessWidget {
  const _TitleBlock({required this.caption});

  final String caption;

  @override
  Widget build(BuildContext context) {
    final c = context.colors;
    final style = context.text.label.copyWith(fontSize: 9, letterSpacing: 1.4);
    return DecoratedBox(
      decoration: BoxDecoration(border: Border.all(color: c.lineStrong)),
      child: IntrinsicHeight(
        child: Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            Padding(
              padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 5),
              child: Text('NAYA', style: style.copyWith(color: c.text)),
            ),
            VerticalDivider(width: 1, thickness: 1, color: c.lineStrong),
            Padding(
              padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 5),
              child: Text(turkishUpperCase(caption), style: style),
            ),
          ],
        ),
      ),
    );
  }
}

class _SheetPainter extends CustomPainter {
  _SheetPainter(this.c);

  final NayaColors c;

  @override
  void paint(Canvas canvas, Size size) {
    // Kareli defter gibi durmasın: ince çizgiler çok soluk, her dördüncü
    // biraz belirgin.
    final minor = Paint()
      ..color = c.line.withValues(alpha: c.line.a * 0.28)
      ..strokeWidth = 0.6;
    final major = Paint()
      ..color = c.line.withValues(alpha: c.line.a * 0.7)
      ..strokeWidth = 0.8;
    const step = 24.0;
    var i = 0;
    for (var x = step; x < size.width; x += step, i++) {
      canvas.drawLine(
        Offset(x, 0),
        Offset(x, size.height),
        i % 4 == 3 ? major : minor,
      );
    }
    i = 0;
    for (var y = step; y < size.height; y += step, i++) {
      canvas.drawLine(
        Offset(0, y),
        Offset(size.width, y),
        i % 4 == 3 ? major : minor,
      );
    }
    // Köşe işaretleri: çizim paftasının kenarı.
    final corner = Paint()
      ..color = c.textMuted
      ..strokeWidth = 1;
    const inset = 10.0;
    const arm = 12.0;
    for (final (dx, dy) in [(1, 1), (-1, 1), (1, -1), (-1, -1)]) {
      final x = dx > 0 ? inset : size.width - inset;
      final y = dy > 0 ? inset : size.height - inset;
      canvas.drawLine(Offset(x, y), Offset(x + arm * dx, y), corner);
      canvas.drawLine(Offset(x, y), Offset(x, y + arm * dy), corner);
    }
  }

  @override
  bool shouldRepaint(_SheetPainter old) => old.c != c;
}

// ---------------------------------------------------------------------------
// Ortak çizim araçları

class _SceneStyle {
  const _SceneStyle(this.c, this.text);

  final NayaColors c;
  final NayaText text;
}

/// [a]..[b] aralığında 0'dan 1'e giden, eğrili ilerleme.
double _seg(double t, double a, double b, [Curve curve = NayaMotion.standard]) {
  if (t <= a) return 0;
  if (t >= b) return 1;
  return curve.transform((t - a) / (b - a));
}

abstract class _ScenePainter extends CustomPainter {
  _ScenePainter(this.intro, this.loop, this.s)
    : super(repaint: Listenable.merge([intro, loop]));

  final Animation<double> intro;
  final Animation<double> loop;
  final _SceneStyle s;

  NayaColors get c => s.c;

  static const _box = Size(400, 300);

  /// Büyük ekranda çizgiler ve yazılar kabalaşmasın.
  static const _maxScale = 1.7;

  @override
  void paint(Canvas canvas, Size size) {
    final scale = math.min(
      _maxScale,
      math.min(size.width / _box.width, size.height / _box.height),
    );
    canvas.save();
    canvas.translate(
      (size.width - _box.width * scale) / 2,
      (size.height - _box.height * scale) / 2,
    );
    canvas.scale(scale);
    draw(canvas, intro.value, loop.value);
    canvas.restore();
  }

  void draw(Canvas canvas, double intro, double t);

  @override
  bool shouldRepaint(_ScenePainter old) =>
      old.c != c || old.intro != intro || old.loop != loop;

  Paint stroke(Color color, [double width = 1]) => Paint()
    ..style = PaintingStyle.stroke
    ..strokeWidth = width
    ..color = color;

  Paint fill(Color color) => Paint()..color = color;

  Color fade(Color color, double opacity) =>
      color.withValues(alpha: color.a * opacity.clamp(0, 1));

  /// Teknik etiket: büyük harf, monospace.
  Size label(
    Canvas canvas,
    String value,
    Offset at, {
    Color? color,
    double opacity = 1,
    double size = 10,
    Alignment align = Alignment.topLeft,
  }) => write(
    canvas,
    turkishUpperCase(value),
    at,
    s.text.label.copyWith(
      fontSize: size,
      letterSpacing: 1.3,
      color: fade(color ?? c.textMuted, opacity),
    ),
    align: align,
  );

  Size write(
    Canvas canvas,
    String value,
    Offset at,
    TextStyle style, {
    Alignment align = Alignment.topLeft,
  }) {
    final painter = TextPainter(
      text: TextSpan(text: value, style: style),
      textDirection: TextDirection.ltr,
      maxLines: 1,
    )..layout();
    final dx = (align.x + 1) / 2 * painter.width;
    final dy = (align.y + 1) / 2 * painter.height;
    painter.paint(canvas, at - Offset(dx, dy));
    final measured = painter.size;
    painter.dispose();
    return measured;
  }

  /// Teşhisteki tarama bandı: yukarıdan aşağı inen, alt kenarı parlak ışık.
  void scanBand(Canvas canvas, Rect area, double y, double opacity) {
    if (opacity <= 0) return;
    canvas.save();
    canvas.clipRect(area);
    final band = Rect.fromLTRB(area.left, y - 44, area.right, y);
    canvas.drawRect(
      band,
      Paint()
        ..shader = LinearGradient(
          begin: Alignment.topCenter,
          end: Alignment.bottomCenter,
          colors: [
            fade(c.accent, 0),
            fade(c.accent, 0.22 * opacity),
            fade(c.accent, 0.4 * opacity),
          ],
          stops: const [0, 0.8, 1],
        ).createShader(band),
    );
    canvas.drawLine(
      Offset(area.left, y),
      Offset(area.right, y),
      stroke(fade(c.accent, opacity), 1.2),
    );
    canvas.restore();
  }

  /// Bir yolun ilk [progress] kadarını çizer.
  void drawPartial(Canvas canvas, Path path, double progress, Paint paint) {
    if (progress <= 0) return;
    if (progress >= 1) {
      canvas.drawPath(path, paint);
      return;
    }
    for (final metric in path.computeMetrics()) {
      canvas.drawPath(metric.extractPath(0, metric.length * progress), paint);
    }
  }

  /// Seçili parçanın çevresindeki yumuşak ışık.
  void glow(Canvas canvas, Path path, double opacity) {
    if (opacity <= 0) return;
    canvas.drawPath(
      path,
      stroke(fade(c.accent, 0.45 * opacity), 6)
        ..maskFilter = const MaskFilter.blur(BlurStyle.normal, 6),
    );
  }
}

// ---------------------------------------------------------------------------
// 00 · Kapak: Λ ölçü kadranının ortasında parçalarından kurulur.

const _tipLeft = [Offset(100, 15), Offset(82.3, 51), Offset(100, 51)];
const _tipRight = [Offset(100, 15), Offset(100, 51), Offset(117.7, 51)];
const _bodyLeft = [
  Offset(82.3, 64),
  Offset(30, 170),
  Offset(66, 158),
  Offset(100, 102),
  Offset(100, 64),
];
const _bodyRight = [
  Offset(100, 64),
  Offset(100, 102),
  Offset(134, 158),
  Offset(170, 170),
  Offset(117.7, 64),
];

class _CoverPainter extends _ScenePainter {
  _CoverPainter(super.intro, super.loop, super.s);

  static const _center = Offset(200, 150);

  @override
  void draw(Canvas canvas, double intro, double t) {
    final appear = _seg(intro, 0, 0.7, NayaMotion.decelerate);

    // Hale.
    canvas.drawCircle(
      _center,
      130,
      Paint()
        ..shader = RadialGradient(
          colors: [fade(c.accent, 0.06 * appear), fade(c.accent, 0)],
        ).createShader(Rect.fromCircle(center: _center, radius: 130)),
    );

    // Ölçü kadranı. 96 çentik, her altıncısı uzun; bir döngüde tam bir
    // uzun çentik aralığı döner, döngü başa sarınca kayma görünmez.
    canvas.save();
    canvas.translate(_center.dx, _center.dy);
    canvas.rotate(t * 2 * math.pi / 16);
    final thin = stroke(fade(c.textMuted, 0.35 * appear), 0.8);
    final thick = stroke(fade(c.textMuted, 0.75 * appear), 1.3);
    for (var i = 0; i < 96; i++) {
      final a = i * 2 * math.pi / 96;
      final long = i % 6 == 0;
      final dir = Offset(math.cos(a), math.sin(a));
      canvas.drawLine(dir * 104, dir * (long ? 112 : 108), long ? thick : thin);
    }
    canvas.restore();
    canvas.drawCircle(
      _center,
      122,
      stroke(fade(c.textMuted, 0.2 * appear), 0.5),
    );
    // Dış çemberde dolaşan vurgu yayı.
    final arcStart = -math.pi / 2 + t * 2 * math.pi;
    canvas.drawArc(
      Rect.fromCircle(center: _center, radius: 122),
      arcStart,
      0.55,
      false,
      stroke(fade(c.accent, appear), 1.2)..strokeCap = StrokeCap.round,
    );

    // Açı etiketleri.
    for (final (value, offset, align) in [
      ('000', const Offset(0, -134), Alignment.bottomCenter),
      ('090', const Offset(134, 0), Alignment.centerLeft),
      ('180', const Offset(0, 134), Alignment.topCenter),
      ('270', const Offset(-134, 0), Alignment.centerRight),
    ]) {
      label(
        canvas,
        value,
        _center + offset,
        opacity: 0.7 * appear,
        size: 9,
        align: align,
      );
    }

    // İşaret: dört parça dağınık gelir ve yerine oturur.
    canvas.save();
    canvas.translate(_center.dx - 100 * 0.66, _center.dy - 94 * 0.66);
    canvas.scale(0.66);
    final settled = _seg(intro, 0.75, 1);
    final breath = settled * (0.5 - 0.5 * math.cos(t * 2 * math.pi * 2));
    final lift = Offset(0, -7 * breath);
    void part(
      List<Offset> points,
      Color color,
      double delay,
      Offset from,
      double turn,
      Offset shift,
    ) {
      final p = _seg(intro, delay, delay + 0.6, NayaMotion.decelerate);
      final rest = 1 - p;
      final bounds = Path()..addPolygon(points, true);
      final mid = bounds.getBounds().center;
      canvas.save();
      canvas.translate(from.dx * rest + shift.dx, from.dy * rest + shift.dy);
      canvas.translate(mid.dx, mid.dy);
      canvas.rotate(turn * rest);
      canvas.translate(-mid.dx, -mid.dy);
      canvas.drawPath(bounds, fill(fade(color, p)));
      canvas.restore();
    }

    part(
      _bodyLeft,
      c.emblemLight,
      0.05,
      const Offset(-52, 34),
      -0.1,
      Offset.zero,
    );
    part(_bodyRight, c.emblemDark, 0.1, const Offset(52, 34), 0.1, Offset.zero);
    part(_tipLeft, c.emblemLight, 0.2, const Offset(-40, -46), -0.24, lift);
    part(_tipRight, c.emblemDark, 0.26, const Offset(40, -46), 0.24, lift);

    // Tarama bandı işaretin içinden geçer.
    final clip = Path()
      ..addPolygon([for (final p in _tipLeft) p + lift], true)
      ..addPolygon([for (final p in _tipRight) p + lift], true)
      ..addPolygon(_bodyLeft, true)
      ..addPolygon(_bodyRight, true);
    final pass = _seg(t, 0.5, 0.82, Curves.easeInOut);
    if (settled > 0 && pass > 0 && pass < 1) {
      canvas.save();
      canvas.clipPath(clip);
      scanBand(
        canvas,
        const Rect.fromLTRB(0, 0, 200, 200),
        10 + pass * 190,
        settled * math.sin(pass * math.pi),
      );
      canvas.restore();
    }
    canvas.restore();
  }
}

// ---------------------------------------------------------------------------
// 01 · Belirti: sohbet kutusuna belirti yazılır, NAYA niyeti ve sistemi
// çıkarır.

class _SymptomPainter extends _ScenePainter {
  _SymptomPainter(super.intro, super.loop, super.s);

  static const _phrase = 'Frene basınca tıkırtı geliyor';
  static const _composer = Rect.fromLTWH(30, 214, 340, 52);

  @override
  void draw(Canvas canvas, double intro, double t) {
    final out = 1 - _seg(t, 0.94, 1);
    final typed = _seg(t, 0.06, 0.44, Curves.linear);
    final sent = t >= 0.52;
    final chars = sent ? 0 : (typed * _phrase.length).floor();
    final typing = !sent && t > 0.04;

    // Sohbet kutusu.
    final box = RRect.fromRectAndRadius(_composer, const Radius.circular(14));
    canvas.drawRRect(box, fill(c.surface));
    final focus = typing ? 1.0 : 0.0;
    canvas.drawRRect(
      box,
      stroke(Color.lerp(c.lineStrong, c.accent, focus * 0.9)!, 1),
    );
    final textStyle = s.text.body.copyWith(fontSize: 14, color: c.text);
    final y = _composer.center.dy;
    if (chars == 0) {
      write(
        canvas,
        'Belirtiyi yaz…',
        Offset(_composer.left + 16, y),
        textStyle.copyWith(color: c.textMuted),
        align: Alignment.centerLeft,
      );
    }
    final typedSize = write(
      canvas,
      _phrase.substring(0, chars),
      Offset(_composer.left + 16, y),
      textStyle,
      align: Alignment.centerLeft,
    );
    // İmleç.
    final blink = ((t * 7000) ~/ 530).isEven;
    if (typing && blink) {
      final x = _composer.left + 17 + (chars == 0 ? 0 : typedSize.width);
      canvas.drawLine(
        Offset(x, y - 9),
        Offset(x, y + 9),
        stroke(c.accent, 1.4),
      );
    }

    // Gönder düğmesi.
    final press = math.sin(_seg(t, 0.46, 0.54, Curves.linear) * math.pi);
    final ready = chars > 0 ? 1.0 : 0.35;
    final button = Offset(_composer.right - 26, y);
    canvas.drawCircle(button, 16 - press * 2.5, fill(fade(c.accent, ready)));
    final arrow = Path()
      ..moveTo(button.dx, button.dy + 6)
      ..lineTo(button.dx, button.dy - 6)
      ..moveTo(button.dx - 5, button.dy - 1)
      ..lineTo(button.dx, button.dy - 6)
      ..lineTo(button.dx + 5, button.dy - 1);
    canvas.drawPath(
      arrow,
      stroke(c.onAccent, 1.6)
        ..strokeCap = StrokeCap.round
        ..strokeJoin = StrokeJoin.round,
    );

    // Mesaj balonu yukarı çıkar.
    final rise = _seg(t, 0.52, 0.64, NayaMotion.decelerate);
    if (sent) {
      final bubbleStyle = s.text.body.copyWith(fontSize: 13, color: c.text);
      final measure = TextPainter(
        text: TextSpan(text: _phrase, style: bubbleStyle),
        textDirection: TextDirection.ltr,
      )..layout();
      final width = measure.width + 28;
      measure.dispose();
      final top = _composer.top - (_composer.top - 22) * rise;
      final rect = Rect.fromLTWH(370 - width, top, width, 36);
      final bubble = RRect.fromRectAndCorners(
        rect,
        topLeft: const Radius.circular(14),
        topRight: const Radius.circular(14),
        bottomLeft: const Radius.circular(14),
        bottomRight: const Radius.circular(4),
      );
      canvas.drawRRect(bubble, fill(fade(c.surfaceRaised, rise * out)));
      canvas.drawRRect(bubble, stroke(fade(c.lineStrong, rise * out)));
      write(
        canvas,
        _phrase,
        Offset(rect.left + 14, rect.center.dy),
        bubbleStyle.copyWith(color: fade(c.text, rise * out)),
        align: Alignment.centerLeft,
      );
    }

    // NAYA'nın çıkardıkları.
    const rows = [
      ('Niyet', 'Arıza teşhisi', 0.0),
      ('Sistem', 'Fren · DA2', 0.0),
      ('Güven', '%72', 0.72),
    ];
    for (final (i, (key, value, bar)) in rows.indexed) {
      final a = _seg(
        t,
        0.66 + i * 0.06,
        0.76 + i * 0.06,
        NayaMotion.decelerate,
      );
      if (a <= 0) continue;
      final rowY = 84.0 + i * 34 + (1 - a) * 8;
      final o = a * out;
      canvas.drawCircle(Offset(36, rowY), 2.5, fill(fade(c.accent, o)));
      label(
        canvas,
        key,
        Offset(48, rowY),
        opacity: o,
        align: Alignment.centerLeft,
      );
      label(
        canvas,
        value,
        Offset(130, rowY),
        color: c.text,
        opacity: o,
        size: 11,
        align: Alignment.centerLeft,
      );
      if (bar > 0) {
        final track = Rect.fromLTWH(176, rowY - 1.5, 120, 3);
        canvas.drawRRect(
          RRect.fromRectAndRadius(track, const Radius.circular(2)),
          fill(fade(c.line, o)),
        );
        final grow = _seg(t, 0.8, 0.9, NayaMotion.decelerate);
        canvas.drawRRect(
          RRect.fromRectAndRadius(
            Rect.fromLTWH(track.left, track.top, track.width * bar * grow, 3),
            const Radius.circular(2),
          ),
          fill(fade(c.accent, o)),
        );
      }
    }
    // Balondan çıkarımlara inen ince bağlantı.
    final link = _seg(t, 0.62, 0.7);
    if (link > 0) {
      final path = Path()
        ..moveTo(36, 58)
        ..lineTo(36, 70);
      drawPartial(canvas, path, link, stroke(fade(c.lineStrong, out)));
      label(
        canvas,
        'Çözümleme',
        const Offset(30, 40),
        opacity: link * out,
        size: 9,
      );
    }
  }
}

// ---------------------------------------------------------------------------
// 02 · Tarama: disk fren çiziminden bant geçer, kaliper ayrılıp öne çıkar.

class _ScanPainter extends _ScenePainter {
  _ScanPainter(super.intro, super.loop, super.s);

  /// İkincil çizgiler: kâğıtta okunacak kadar koyu, ana hatlardan soluk.
  Color get _ink => fade(c.textMuted, 0.6);

  static const _hub = Offset(150, 150);
  static const _rotor = 96.0;

  /// Kaliperin diskteki yeri (sağ üst).
  static const _angle = -0.7;

  @override
  void draw(Canvas canvas, double intro, double t) {
    final scan = _seg(t, 0.04, 0.42, Curves.easeInOut);
    final bandY = 36 + scan * 246;
    final scanning = t > 0.04 && t < 0.42;
    final split =
        _seg(t, 0.44, 0.6, NayaMotion.decelerate) *
        (1 - _seg(t, 0.9, 0.99, NayaMotion.accelerate));
    final dim = 1 - 0.55 * split;

    // Bant geçerken çizgiler aydınlanır.
    Color lit(double y, Color base) {
      if (!scanning) return base;
      final d = (bandY - y) / 26;
      return Color.lerp(base, c.accent, math.exp(-d * d) * 0.9)!;
    }

    // Çatal bacağı.
    final fork = Path()
      ..addRRect(
        RRect.fromRectAndRadius(
          Rect.fromCenter(center: Offset.zero, width: 22, height: 170),
          const Radius.circular(11),
        ),
      );
    canvas.save();
    canvas.translate(_hub.dx - 30, _hub.dy - 80);
    canvas.rotate(-0.34);
    // Çatal bağlam için: soluk, çizimin önüne geçmesin.
    canvas.drawPath(fork, fill(fade(c.surface, 0.5 * dim)));
    canvas.drawPath(fork, stroke(fade(lit(70, _ink), 0.6 * dim)));
    canvas.restore();

    // Disk: dış ve iç halka, delikler, taşıyıcı kollar, göbek.
    final rotorPaint = stroke(fade(lit(_hub.dy, c.textMuted), dim), 1.1);
    canvas.drawCircle(_hub, _rotor, fill(fade(c.surface, 0.6 * dim)));
    canvas.drawCircle(_hub, _rotor, rotorPaint);
    canvas.drawCircle(_hub, _rotor - 26, stroke(fade(_ink, dim)));
    for (var i = 0; i < 18; i++) {
      final a = i * 2 * math.pi / 18;
      final p = _hub + Offset(math.cos(a), math.sin(a)) * (_rotor - 13);
      canvas.drawCircle(p, 3.2, stroke(fade(lit(p.dy, _ink), dim)));
    }
    for (var i = 0; i < 5; i++) {
      final a = i * 2 * math.pi / 5 + 0.3;
      final dir = Offset(math.cos(a), math.sin(a));
      final side = Offset(-dir.dy, dir.dx) * 6;
      final arm = Path()
        ..moveTo(
          _hub.dx + dir.dx * 26 + side.dx,
          _hub.dy + dir.dy * 26 + side.dy,
        )
        ..lineTo(
          _hub.dx + dir.dx * 70 + side.dx * 1.6,
          _hub.dy + dir.dy * 70 + side.dy * 1.6,
        )
        ..moveTo(
          _hub.dx + dir.dx * 26 - side.dx,
          _hub.dy + dir.dy * 26 - side.dy,
        )
        ..lineTo(
          _hub.dx + dir.dx * 70 - side.dx * 1.6,
          _hub.dy + dir.dy * 70 - side.dy * 1.6,
        );
      canvas.drawPath(arm, stroke(fade(lit(_hub.dy, _ink), dim)));
    }
    canvas.drawCircle(_hub, 26, fill(fade(c.surfaceRaised, dim)));
    canvas.drawCircle(_hub, 26, rotorPaint);
    canvas.drawCircle(_hub, 10, stroke(fade(_ink, dim)));
    for (var i = 0; i < 6; i++) {
      final a = i * 2 * math.pi / 6;
      canvas.drawCircle(
        _hub + Offset(math.cos(a), math.sin(a)) * 18,
        1.8,
        fill(fade(c.textMuted, dim)),
      );
    }
    // Merkez işareti.
    final center = stroke(fade(_ink, 0.8 * dim), 0.6);
    canvas.drawLine(
      _hub - const Offset(110, 0),
      _hub + const Offset(110, 0),
      center,
    );
    canvas.drawLine(
      _hub - const Offset(0, 110),
      _hub + const Offset(0, 110),
      center,
    );

    // Ölçü çizgisi.
    final dimY = _hub.dy + _rotor + 20;
    final measure = stroke(fade(c.textMuted, 0.7 * dim), 0.7);
    canvas.drawLine(
      Offset(_hub.dx - _rotor, _hub.dy + 4),
      Offset(_hub.dx - _rotor, dimY + 4),
      measure,
    );
    canvas.drawLine(
      Offset(_hub.dx + _rotor, _hub.dy + 4),
      Offset(_hub.dx + _rotor, dimY + 4),
      measure,
    );
    canvas.drawLine(
      Offset(_hub.dx - _rotor, dimY),
      Offset(_hub.dx + _rotor, dimY),
      measure,
    );
    for (final x in [_hub.dx - _rotor, _hub.dx + _rotor]) {
      canvas.drawLine(
        Offset(x - 3, dimY + 3),
        Offset(x + 3, dimY - 3),
        measure,
      );
    }
    label(
      canvas,
      'Ø192',
      Offset(_hub.dx, dimY - 3),
      opacity: 0.8 * dim,
      size: 9,
      align: Alignment.bottomCenter,
    );

    // Kaliper: diskin kenarını saran blok. Ayrılırken dışarı ve yukarı kayar.
    final dir = Offset(math.cos(_angle), math.sin(_angle));
    final home = _hub + dir * (_rotor - 6);
    final at = home + (dir * 42 + const Offset(8, -6)) * split;
    final body = Path()
      ..addRRect(
        RRect.fromRectAndRadius(
          Rect.fromCenter(center: Offset.zero, width: 34, height: 78),
          const Radius.circular(9),
        ),
      );
    final pads = Path()
      ..moveTo(-6, -28)
      ..lineTo(-6, 28)
      ..moveTo(6, -28)
      ..lineTo(6, 28);
    canvas.save();
    canvas.translate(at.dx, at.dy);
    canvas.rotate(_angle);
    glow(canvas, body, split);
    canvas.drawPath(
      body,
      fill(Color.lerp(c.surfaceRaised, fade(c.accent, 0.18), split)!),
    );
    canvas.drawPath(
      body,
      stroke(Color.lerp(lit(at.dy, c.textMuted), c.accent, split)!, 1.2),
    );
    canvas.drawPath(pads, stroke(Color.lerp(_ink, c.accent, split)!));
    for (final y in [-30.0, 30.0]) {
      canvas.drawCircle(
        Offset(-11, y),
        2.6,
        stroke(Color.lerp(_ink, c.accent, split)!),
      );
    }
    canvas.restore();

    // Tarama bandı.
    scanBand(
      canvas,
      const Rect.fromLTRB(24, 20, 376, 290),
      bandY,
      scanning ? math.sin(scan * math.pi).clamp(0, 1) * 1.0 : 0,
    );

    // Adaylar ve olasılıklar.
    final tag =
        _seg(t, 0.54, 0.68, NayaMotion.decelerate) * (1 - _seg(t, 0.88, 0.95));
    if (tag > 0) {
      final anchor = at + dir * 16;
      const elbow = Offset(296, 52);
      final leader = Path()
        ..moveTo(anchor.dx, anchor.dy)
        ..lineTo(elbow.dx, elbow.dy)
        ..lineTo(384, elbow.dy);
      drawPartial(canvas, leader, tag, stroke(c.accent, 0.9));
      canvas.drawCircle(anchor, 2.5, fill(fade(c.accent, tag)));
      label(
        canvas,
        'Fren kaliperi',
        const Offset(384, 46),
        color: c.text,
        opacity: tag,
        size: 11,
        align: Alignment.bottomRight,
      );
      label(
        canvas,
        'SNS DA2-30-10',
        const Offset(384, 60),
        opacity: tag,
        size: 9,
        align: Alignment.topRight,
      );
      final track = const Rect.fromLTWH(296, 80, 88, 3);
      canvas.drawRect(track, fill(fade(c.line, tag)));
      canvas.drawRect(
        Rect.fromLTWH(track.left, track.top, track.width * 0.72 * tag, 3),
        fill(c.accent),
      );
      label(
        canvas,
        '%72',
        const Offset(384, 90),
        color: c.accent,
        opacity: tag,
        size: 11,
        align: Alignment.topRight,
      );

      // İkinci, zayıf aday.
      const rim = Offset(150 + 96 * 0.94, 150 + 96 * 0.34);
      final second = Path()
        ..moveTo(rim.dx, rim.dy)
        ..lineTo(300, 214)
        ..lineTo(384, 214);
      drawPartial(canvas, second, tag, stroke(fade(c.textMuted, 0.8)));
      label(
        canvas,
        'Disk',
        const Offset(300, 208),
        opacity: tag * 0.9,
        size: 9,
        align: Alignment.bottomLeft,
      );
      label(
        canvas,
        '%11',
        const Offset(384, 208),
        opacity: tag * 0.9,
        size: 9,
        align: Alignment.bottomRight,
      );
    }
  }
}

// ---------------------------------------------------------------------------
// 03 · Prosedür: parça kartı gelir, onarım adımları sırayla işaretlenir,
// altta kaynağı olan veri modülünün kodu.

class _ProcedurePainter extends _ScenePainter {
  _ProcedurePainter(super.intro, super.loop, super.s);

  static const _steps = [
    'Tekerleği sök',
    'Balata kalınlığını ölç',
    'Kaliperi hizala ve sık',
    'Fren testini yap',
  ];

  @override
  void draw(Canvas canvas, double intro, double t) {
    final out = 1 - _seg(t, 0.94, 1);
    final enter = _seg(t, 0.02, 0.18, NayaMotion.decelerate);
    final o = enter * out;

    // Önceki adımdan kalan kaliper, sol tarafta.
    final ghost = Path()
      ..addRRect(
        RRect.fromRectAndRadius(
          Rect.fromCenter(center: Offset.zero, width: 22, height: 52),
          const Radius.circular(6),
        ),
      );
    canvas.save();
    canvas.translate(62, 150);
    canvas.rotate(-0.7);
    glow(canvas, ghost, 0.6 * out);
    canvas.drawPath(ghost, fill(fade(c.accent, 0.16 * out)));
    canvas.drawPath(ghost, stroke(fade(c.accent, out), 1.1));
    canvas.restore();
    final link = Path()
      ..moveTo(80, 150)
      ..lineTo(124, 150);
    drawPartial(canvas, link, enter, stroke(fade(c.accent, 0.8 * out), 0.9));

    // Kart.
    final card = Rect.fromLTWH(128 + (1 - enter) * 36, 22, 252, 256);
    final rrect = RRect.fromRectAndRadius(card, const Radius.circular(14));
    canvas.drawRRect(rrect, fill(fade(c.surface, o)));
    canvas.drawRRect(rrect, stroke(fade(c.line, o)));
    final x = card.left + 18;
    label(
      canvas,
      'Parça · SNS DA2-30-10',
      Offset(x, card.top + 18),
      opacity: o,
      size: 9,
    );
    write(
      canvas,
      'Fren kaliperi',
      Offset(x, card.top + 34),
      s.text.heading.copyWith(fontSize: 17, color: fade(c.text, o)),
    );
    // Önem derecesi.
    for (var i = 1; i <= 5; i++) {
      final h = 5.0 + i * 2;
      canvas.drawRRect(
        RRect.fromRectAndRadius(
          Rect.fromLTWH(card.right - 46 + i * 5, card.top + 50 - h, 3, h),
          const Radius.circular(1),
        ),
        fill(fade(i <= 3 ? c.platinum : c.line, o)),
      );
    }
    canvas.drawLine(
      Offset(x, card.top + 70),
      Offset(card.right - 18, card.top + 70),
      stroke(fade(c.line, o)),
    );
    label(
      canvas,
      'Prosedür · 4 adım',
      Offset(x, card.top + 82),
      opacity: o,
      size: 9,
    );

    for (final (i, step) in _steps.indexed) {
      final rowY = card.top + 112 + i * 27.0;
      final check = _seg(t, 0.26 + i * 0.12, 0.32 + i * 0.12);
      final box = RRect.fromRectAndRadius(
        Rect.fromCenter(center: Offset(x + 7, rowY), width: 14, height: 14),
        const Radius.circular(4),
      );
      canvas.drawRRect(box, fill(fade(c.accent, check * o)));
      canvas.drawRRect(
        box,
        stroke(fade(Color.lerp(c.lineStrong, c.accent, check)!, o)),
      );
      if (check > 0) {
        final tick = Path()
          ..moveTo(x + 3.5, rowY + 0.5)
          ..lineTo(x + 6, rowY + 3)
          ..lineTo(x + 10.5, rowY - 2.5);
        drawPartial(
          canvas,
          tick,
          check,
          stroke(fade(c.onAccent, o), 1.6)
            ..strokeCap = StrokeCap.round
            ..strokeJoin = StrokeJoin.round,
        );
      }
      label(
        canvas,
        '0${i + 1}',
        Offset(x + 24, rowY),
        color: check > 0.5 ? c.accent : c.textMuted,
        opacity: o,
        size: 9,
        align: Alignment.centerLeft,
      );
      write(
        canvas,
        step,
        Offset(x + 46, rowY),
        s.text.body.copyWith(
          fontSize: 13,
          color: fade(Color.lerp(c.textSecondary, c.text, check)!, o),
        ),
        align: Alignment.centerLeft,
      );
    }

    // Kaynak veri modülü.
    final chip = Rect.fromLTWH(x, card.bottom - 40, card.width - 36, 24);
    canvas.drawRRect(
      RRect.fromRectAndRadius(chip, const Radius.circular(6)),
      stroke(fade(c.lineStrong, o)),
    );
    write(
      canvas,
      'DMC-NAYA-A-DA2-30-10-00A-520A-A',
      Offset(chip.left + 10, chip.center.dy),
      s.text.mono.copyWith(fontSize: 9.5, color: fade(c.textSecondary, o)),
      align: Alignment.centerLeft,
    );
    final underline = _seg(t, 0.76, 0.86);
    canvas.drawLine(
      Offset(chip.left + 10, chip.bottom - 5),
      Offset(chip.left + 10 + (chip.width - 20) * underline, chip.bottom - 5),
      stroke(fade(c.accent, o), 1.2),
    );
  }
}

// ---------------------------------------------------------------------------
// 04 · İçe aktarma: zip'ten veri modülleri çıkar; kodları tarama bandıyla
// okunup parçalarına ayrılır, SNS ağacı kurulur, ağaçtan şematik 3B model
// yükselir.

class _ImportPainter extends _ScenePainter {
  _ImportPainter(super.intro, super.loop, super.s);

  static const _code = 'DMC-NAYA-A-DA2-30-10-00A-520A-A';

  /// Kodun okunan parçaları: başlangıç, bitiş (hariç), ad, etiket sırası.
  static const _segments = [
    (4, 8, 'Model', 0),
    (11, 14, 'Sistem', 1),
    (15, 17, 'Alt', 0),
    (18, 20, 'Montaj', 1),
    (25, 29, 'Bilgi', 0),
  ];

  /// SNS ağacı: derinlik, kod, ad, teşhis yolunda mı.
  static const _tree = [
    (0, 'NAYA-A', 'Ürün', false),
    (1, 'DA0', 'Gövde', false),
    (1, 'DA2', 'Fren', true),
    (2, '30', 'Disk fren', true),
    (3, '10', 'Kaliper', true),
    (1, 'DA4', 'Aktarma', false),
  ];

  Color get _ink => fade(c.textMuted, 0.7);

  @override
  void draw(Canvas canvas, double intro, double t) {
    final out = 1 - _seg(t, 0.94, 1);
    _archive(canvas, t);
    final box = _codeLine(canvas, t, out);
    _feed(canvas, box, t, out);
    _treeOf(canvas, t, out);
    _schematic(canvas, t, out);

    final counts = _seg(t, 0.8, 0.9, NayaMotion.decelerate) * out;
    label(
      canvas,
      '86 DM  ·  12 ICN  ·  28 SNS',
      const Offset(24, 286),
      color: c.accent,
      opacity: counts,
      size: 9,
      align: Alignment.bottomLeft,
    );
  }

  /// Zip: veri modülü sayfalarından bir deste; açılınca sayfalar yelpaze
  /// gibi ayrılır.
  void _archive(Canvas canvas, double t) {
    final fan = _seg(t, 0.02, 0.14, NayaMotion.decelerate);
    const base = Rect.fromLTWH(28, 150, 52, 66);
    for (var i = 2; i >= 0; i--) {
      final shift = Offset(i * 6.0, -i * 6.0) * (0.35 + 0.65 * fan);
      _page(canvas, base.shift(shift), top: i == 2);
    }
    write(
      canvas,
      'S1000D.zip',
      Offset(base.left, base.bottom + 12),
      s.text.mono.copyWith(fontSize: 10, color: c.text),
    );
    label(canvas, '63 MB', Offset(base.left, base.bottom + 28), size: 8);
  }

  void _page(Canvas canvas, Rect r, {required bool top}) {
    const fold = 10.0;
    final page = Path()
      ..moveTo(r.left, r.top)
      ..lineTo(r.right - fold, r.top)
      ..lineTo(r.right, r.top + fold)
      ..lineTo(r.right, r.bottom)
      ..lineTo(r.left, r.bottom)
      ..close();
    canvas.drawPath(page, fill(c.surface));
    canvas.drawPath(page, stroke(_ink, 0.9));
    canvas.drawPath(
      Path()
        ..moveTo(r.right - fold, r.top)
        ..lineTo(r.right - fold, r.top + fold)
        ..lineTo(r.right, r.top + fold),
      stroke(_ink, 0.9),
    );
    if (!top) return;
    label(
      canvas,
      'DM',
      Offset(r.left + 7, r.top + 8),
      color: c.accent,
      size: 8,
    );
    for (var i = 0; i < 4; i++) {
      final y = r.top + 26 + i * 8.0;
      canvas.drawLine(
        Offset(r.left + 7, y),
        Offset(r.right - (i == 3 ? 20 : 8), y),
        stroke(fade(c.textMuted, 0.5), 1),
      );
    }
  }

  /// Veri modülü kodu: tarama bandı soldan sağa geçer, geçtiği parçalar
  /// çözülür ve altlarına ne oldukları yazılır.
  Rect _codeLine(Canvas canvas, double t, double out) {
    final style = s.text.mono.copyWith(fontSize: 12, letterSpacing: 0.4);
    final measure = TextPainter(
      text: TextSpan(text: _code, style: style),
      textDirection: TextDirection.ltr,
    )..layout();
    final width = measure.width;
    final height = measure.height;
    measure.dispose();
    final charW = width / _code.length;
    final left = 116.0;
    const top = 36.0;
    final box = Rect.fromLTWH(left - 10, top - 8, width + 20, height + 16);

    label(
      canvas,
      'Veri modülü kodu',
      Offset(box.left, box.top - 8),
      size: 8,
      opacity: out,
      align: Alignment.bottomLeft,
    );
    canvas.drawRect(box, fill(fade(c.surface, out)));
    canvas.drawRect(box, stroke(fade(_ink, out), 0.9));

    // Okunan kısım koyu, okunmayan soluk.
    final read = _seg(t, 0.14, 0.36, Curves.easeInOut);
    final scanX = box.left + box.width * read;
    final cut = ((scanX - left) / charW).clamp(0, _code.length).floor();
    final done = _code.substring(0, cut);
    final rest = _code.substring(cut);
    final doneSize = write(
      canvas,
      done,
      Offset(left, top),
      style.copyWith(color: fade(c.text, out)),
    );
    write(
      canvas,
      rest,
      Offset(left + (done.isEmpty ? 0 : doneSize.width), top),
      style.copyWith(color: fade(c.textMuted, 0.45 * out)),
    );

    // Dikey tarama bandı.
    if (read > 0 && read < 1) {
      canvas.save();
      canvas.clipRect(box);
      final band = Rect.fromLTRB(scanX - 36, box.top, scanX, box.bottom);
      canvas.drawRect(
        band,
        Paint()
          ..shader = LinearGradient(
            colors: [fade(c.accent, 0), fade(c.accent, 0.3)],
          ).createShader(band),
      );
      canvas.drawLine(
        Offset(scanX, box.top),
        Offset(scanX, box.bottom),
        stroke(c.accent, 1.2),
      );
      canvas.restore();
    }

    // Çözülen parçalar: köşeli ayraç, iniş çizgisi ve adı.
    for (final (from, to, name, row) in _segments) {
      final x0 = left + from * charW;
      final x1 = left + to * charW;
      final shown = _seg(scanX, x1, x1 + 30, NayaMotion.decelerate) * out;
      if (shown <= 0) continue;
      final y = box.bottom + 4;
      final bracket = Path()
        ..moveTo(x0 + 0.5, y)
        ..lineTo(x0 + 0.5, y + 4)
        ..lineTo(x1 - 0.5, y + 4)
        ..lineTo(x1 - 0.5, y);
      canvas.drawPath(bracket, stroke(fade(c.accent, shown), 1));
      final mid = (x0 + x1) / 2;
      final drop = row == 0 ? 10.0 : 24.0;
      canvas.drawLine(
        Offset(mid, y + 4),
        Offset(mid, y + 4 + drop * shown),
        stroke(fade(c.accent, 0.6 * shown), 0.8),
      );
      label(
        canvas,
        name,
        Offset(mid, y + 8 + drop),
        color: c.text,
        opacity: shown,
        size: 8,
        align: Alignment.topCenter,
      );
    }
    return box;
  }

  /// Zip'ten koda giden besleme çizgisi.
  void _feed(Canvas canvas, Rect box, double t, double out) {
    final p = _seg(t, 0.08, 0.16);
    final path = Path()
      ..moveTo(66, 132)
      ..lineTo(66, box.center.dy)
      ..lineTo(box.left - 4, box.center.dy);
    drawPartial(canvas, path, p, stroke(fade(_ink, out), 0.9));
    if (p >= 1) {
      final tip = Offset(box.left - 4, box.center.dy);
      canvas.drawPath(
        Path()
          ..moveTo(tip.dx - 5, tip.dy - 3)
          ..lineTo(tip.dx, tip.dy)
          ..lineTo(tip.dx - 5, tip.dy + 3),
        stroke(fade(_ink, out), 0.9),
      );
    }
  }

  /// Kodlardan kurulan SNS ağacı; teşhis yolu (fren → disk → kaliper)
  /// vurgulu.
  void _treeOf(Canvas canvas, double t, double out) {
    const x0 = 126.0;
    const y0 = 138.0;
    const rowH = 23.0;
    const indent = 14.0;
    final trunk = stroke(fade(_ink, out), 0.8);
    final path = stroke(fade(c.accent, out), 1);

    double appear(int i) =>
        _seg(t, 0.36 + i * 0.04, 0.46 + i * 0.04, NayaMotion.decelerate) * out;

    // Gövdeler: her seviyenin dikey çizgisi, satırlar geldikçe uzar.
    void vertical(double x, int fromRow, int toRow, Paint paint) {
      final grow = appear(toRow);
      if (grow <= 0) return;
      final a = y0 + fromRow * rowH + 7;
      final b = y0 + toRow * rowH;
      canvas.drawLine(Offset(x, a), Offset(x, a + (b - a) * grow), paint);
    }

    vertical(x0 + 4, 0, 5, trunk);
    vertical(x0 + 4, 0, 2, path);
    vertical(x0 + indent + 4, 2, 3, path);
    vertical(x0 + indent * 2 + 4, 3, 4, path);

    for (final (i, (depth, code, name, onPath)) in _tree.indexed) {
      final a = appear(i);
      if (a <= 0) continue;
      final x = x0 + depth * indent;
      final y = y0 + i * rowH;
      if (depth > 0) {
        canvas.drawLine(
          Offset(x - indent + 4, y),
          Offset(x - 2, y),
          onPath ? path : trunk,
        );
      }
      final codeSize = label(
        canvas,
        code,
        Offset(x + 2, y),
        color: onPath ? c.accent : c.textMuted,
        opacity: a,
        size: 9,
        align: Alignment.centerLeft,
      );
      write(
        canvas,
        name,
        Offset(x + 8 + codeSize.width, y),
        s.text.body.copyWith(
          fontSize: 11.5,
          fontWeight: onPath || depth == 0 ? FontWeight.w600 : FontWeight.w400,
          color: fade(onPath || depth == 0 ? c.text : c.textSecondary, a),
        ),
        align: Alignment.centerLeft,
      );
    }
  }

  /// SNS'ten yükselen şematik 3B: izometrik kutular, fren vurgulu.
  void _schematic(Canvas canvas, double t, double out) {
    const origin = Offset(318, 214);
    const k = 1.15;
    Offset iso(double x, double y, double z) => Offset(
      origin.dx + (x - y) * 0.866 * k,
      origin.dy + (x + y) * 0.5 * k - z * k,
    );

    // Arkadan öne: gövde, aktarma, fren.
    final boxes = [
      (0.0, 0.0, 0.0, 46.0, 34.0, 16.0, false, 0.52),
      (4.0, 4.0, 16.0, 20.0, 16.0, 16.0, false, 0.6),
      (28.0, 16.0, 16.0, 14.0, 14.0, 11.0, true, 0.68),
    ];
    for (final (x, y, z, w, d, h, accent, start) in boxes) {
      final grow = _seg(t, start, start + 0.12, NayaMotion.decelerate) * out;
      if (grow <= 0) continue;
      final top = z + h * grow;
      Path face(List<Offset> points) => Path()..addPolygon(points, true);
      final topFace = face([
        iso(x, y, top),
        iso(x + w, y, top),
        iso(x + w, y + d, top),
        iso(x, y + d, top),
      ]);
      final right = face([
        iso(x + w, y, z),
        iso(x + w, y + d, z),
        iso(x + w, y + d, top),
        iso(x + w, y, top),
      ]);
      final left = face([
        iso(x, y + d, z),
        iso(x + w, y + d, z),
        iso(x + w, y + d, top),
        iso(x, y + d, top),
      ]);
      final edge = stroke(fade(accent ? c.accent : _ink, grow), 0.9)
        ..strokeJoin = StrokeJoin.round;
      if (accent) {
        glow(canvas, topFace, grow);
      }
      canvas.drawPath(
        topFace,
        fill(accent ? fade(c.accent, 0.28 * grow) : fade(c.surface, grow)),
      );
      canvas.drawPath(
        right,
        fill(
          accent ? fade(c.accent, 0.18 * grow) : fade(c.surfaceRaised, grow),
        ),
      );
      canvas.drawPath(
        left,
        fill(accent ? fade(c.accent, 0.1 * grow) : fade(c.background, grow)),
      );
      for (final f in [topFace, right, left]) {
        canvas.drawPath(f, edge);
      }
    }

    // Vurgulu kutunun etiketi.
    final tag = _seg(t, 0.78, 0.88, NayaMotion.decelerate) * out;
    if (tag > 0) {
      final anchor = iso(35, 23, 27);
      final leader = Path()
        ..moveTo(anchor.dx, anchor.dy)
        ..lineTo(anchor.dx + 14, anchor.dy - 26)
        ..lineTo(392, anchor.dy - 26);
      drawPartial(canvas, leader, tag, stroke(c.accent, 0.8));
      label(
        canvas,
        'DA2-30-10',
        Offset(392, anchor.dy - 30),
        color: c.accent,
        opacity: tag,
        size: 8,
        align: Alignment.bottomRight,
      );
    }
    label(
      canvas,
      'Şematik 3B',
      Offset(origin.dx - 8, 272),
      opacity: _seg(t, 0.6, 0.7) * out,
      size: 8,
      align: Alignment.topCenter,
    );
  }
}
