import 'dart:math' as math;

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../features/sign_in/sign_in.dart';
import '../../shared/ui/components.dart';
import '../../shared/ui/naya_emblem.dart';
import '../../shared/ui/page_shell.dart';
import '../../shared/ui/reveal.dart';
import '../../shared/ui/theme.dart';
import '../../shared/ui/tokens.dart';

/// Giriş ve kayıt. Misafir kütüphaneyi gezer; yapay zekâ, geçmiş ve kendi
/// dosyaları için hesap gerekir. Başarılı olunca [onDone].
class SignInPage extends ConsumerStatefulWidget {
  const SignInPage({super.key, required this.onDone});

  final VoidCallback onDone;

  @override
  ConsumerState<SignInPage> createState() => _SignInPageState();
}

class _SignInPageState extends ConsumerState<SignInPage> {
  final _email = TextEditingController();
  final _password = TextEditingController();
  var _register = false;
  var _busy = false;
  var _showPassword = false;
  String? _error;

  @override
  void dispose() {
    _email.dispose();
    _password.dispose();
    super.dispose();
  }

  Future<void> _submit() async {
    if (_busy) return;
    final email = _email.text.trim();
    if (email.isEmpty || _password.text.isEmpty) {
      setState(() => _error = 'E-posta ve şifreyi yaz.');
      return;
    }
    setState(() {
      _busy = true;
      _error = null;
    });
    try {
      await signIn(
        ref,
        email: email,
        password: _password.text,
        register: _register,
      );
      if (!mounted) return;
      TextInput.finishAutofillContext();
      widget.onDone();
    } on Object catch (e) {
      if (!mounted) return;
      setState(() {
        _busy = false;
        _error = signInErrorText(e);
      });
    }
  }

  void _switchMode(bool register) {
    if (_busy || register == _register) return;
    setState(() {
      _register = register;
      _error = null;
    });
  }

  @override
  Widget build(BuildContext context) {
    final c = context.colors;
    final form = _form(context, c);
    return Scaffold(
      body: LayoutBuilder(
        builder: (context, box) {
          final wide = box.maxWidth >= 960;
          if (wide) {
            return Row(
              children: [
                const Expanded(flex: 11, child: _Scene()),
                Expanded(
                  flex: 9,
                  child: _FormSide(
                    fill: true,
                    onBack: () => Navigator.of(context).maybePop(),
                    child: form,
                  ),
                ),
              ],
            );
          }
          return CustomScrollView(
            slivers: [
              const SliverToBoxAdapter(
                child: SizedBox(height: 280, child: _Scene(compact: true)),
              ),
              SliverToBoxAdapter(
                child: _FormSide(
                  onBack: () => Navigator.of(context).maybePop(),
                  child: form,
                ),
              ),
            ],
          );
        },
      ),
    );
  }

  Widget _form(BuildContext context, NayaColors c) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Reveal(
          child: _ModeSwitch(
            register: _register,
            onChanged: _busy ? null : _switchMode,
          ),
        ),
        const SizedBox(height: NayaSpace.xxl),
        Reveal(
          delay: const Duration(milliseconds: 80),
          child: AnimatedSwitcher(
            duration: NayaMotion.base,
            switchInCurve: NayaMotion.decelerate,
            transitionBuilder: (child, a) => FadeTransition(
              opacity: a,
              child: SlideTransition(
                position: Tween(
                  begin: const Offset(0, 0.15),
                  end: Offset.zero,
                ).animate(a),
                child: child,
              ),
            ),
            child: Column(
              key: ValueKey(_register),
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  _register ? 'Hesabını oluştur' : 'Tekrar hoş geldin',
                  style: context.text.display.copyWith(
                    fontSize: 40,
                    height: 1.05,
                    letterSpacing: -1.4,
                    fontWeight: FontWeight.w600,
                  ),
                ),
                const SizedBox(height: NayaSpace.md),
                Text(
                  _register
                      ? 'Teşhis, sohbet geçmişi ve kendi S1000D paketlerin '
                            'için bir hesap yeter.'
                      : 'Yapay zekâ teşhisi, sohbet geçmişi ve kendi '
                            'dosyaların için giriş yap. Şablonları giriş '
                            'yapmadan da gezebilirsin.',
                  style: context.text.body,
                ),
              ],
            ),
          ),
        ),
        const SizedBox(height: NayaSpace.xxl),
        Reveal(
          delay: const Duration(milliseconds: 160),
          child: AutofillGroup(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                NayaTextField(
                  controller: _email,
                  label: 'E-posta',
                  hint: 'ad@ornek.com',
                  keyboardType: TextInputType.emailAddress,
                  autofillHints: const [AutofillHints.email],
                  textInputAction: TextInputAction.next,
                  enabled: !_busy,
                ),
                const SizedBox(height: NayaSpace.lg),
                NayaTextField(
                  controller: _password,
                  label: 'Şifre',
                  hint: _register ? 'En az 8 karakter' : null,
                  obscure: !_showPassword,
                  autofillHints: [
                    _register
                        ? AutofillHints.newPassword
                        : AutofillHints.password,
                  ],
                  textInputAction: TextInputAction.done,
                  onSubmitted: (_) => _submit(),
                  enabled: !_busy,
                  suffix: IconButton(
                    tooltip: _showPassword ? 'Şifreyi gizle' : 'Şifreyi göster',
                    onPressed: () =>
                        setState(() => _showPassword = !_showPassword),
                    icon: Icon(
                      _showPassword
                          ? Icons.visibility_off_outlined
                          : Icons.visibility_outlined,
                      size: 20,
                      color: c.textMuted,
                    ),
                  ),
                ),
              ],
            ),
          ),
        ),
        AnimatedSize(
          duration: NayaMotion.base,
          curve: NayaMotion.decelerate,
          child: _error == null
              ? const SizedBox(width: double.infinity)
              : Padding(
                  padding: const EdgeInsets.only(top: NayaSpace.md),
                  child: Container(
                    padding: const EdgeInsets.all(NayaSpace.md),
                    decoration: BoxDecoration(
                      color: c.danger.withValues(alpha: 0.08),
                      borderRadius: const BorderRadius.all(NayaRadius.md),
                      border: Border.all(
                        color: c.danger.withValues(alpha: 0.35),
                      ),
                    ),
                    child: Row(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Icon(Icons.error_outline, size: 18, color: c.danger),
                        const SizedBox(width: NayaSpace.sm),
                        Expanded(
                          child: Text(
                            _error!,
                            style: context.text.small.copyWith(color: c.text),
                          ),
                        ),
                      ],
                    ),
                  ),
                ),
        ),
        const SizedBox(height: NayaSpace.xl),
        Reveal(
          delay: const Duration(milliseconds: 240),
          child: SizedBox(
            height: 52,
            child: PrimaryButton(
              label: _busy
                  ? 'Bekle…'
                  : _register
                  ? 'Hesap aç'
                  : 'Giriş yap',
              icon: _register ? Icons.person_add_alt : Icons.arrow_forward,
              onPressed: _busy ? null : _submit,
            ),
          ),
        ),
        const SizedBox(height: NayaSpace.lg),
        Center(
          child: TextButton(
            onPressed: _busy ? null : () => _switchMode(!_register),
            child: Text(
              _register
                  ? 'Hesabın var mı? Giriş yap'
                  : 'Hesabın yok mu? Hesap aç',
              style: context.text.small.copyWith(color: c.accent),
            ),
          ),
        ),
      ],
    );
  }
}

/// Formun durduğu taraf: üstte geri ve logo, ortada dar bir sütun.
class _FormSide extends StatelessWidget {
  const _FormSide({
    required this.child,
    required this.onBack,
    this.fill = false,
  });

  final Widget child;
  final VoidCallback onBack;

  /// Geniş ekranda yüksekliği doldurur, form dikeyde ortalanır.
  final bool fill;

  @override
  Widget build(BuildContext context) {
    final c = context.colors;
    return ColoredBox(
      color: c.background,
      child: SafeArea(
        child: Padding(
          padding: const EdgeInsets.symmetric(
            horizontal: NayaSpace.gutter,
            vertical: NayaSpace.xl,
          ),
          child: Column(
            children: [
              Row(
                children: [
                  RoundIconButton(
                    icon: Icons.arrow_back,
                    tooltip: 'Geri',
                    onPressed: onBack,
                  ),
                  const Spacer(),
                  const NayaEmblem(size: 22),
                  const SizedBox(width: NayaSpace.sm),
                  const NayaWordmark(height: 10),
                ],
              ),
              const SizedBox(height: NayaSpace.xxl),
              if (fill)
                Expanded(
                  child: Center(
                    child: SingleChildScrollView(
                      child: ConstrainedBox(
                        constraints: const BoxConstraints(maxWidth: 420),
                        child: child,
                      ),
                    ),
                  ),
                )
              else
                Center(
                  child: ConstrainedBox(
                    constraints: const BoxConstraints(maxWidth: 420),
                    child: child,
                  ),
                ),
            ],
          ),
        ),
      ),
    );
  }
}

/// Giriş ile kayıt arasında kayan göstergeli sekme.
class _ModeSwitch extends StatelessWidget {
  const _ModeSwitch({required this.register, required this.onChanged});

  final bool register;
  final ValueChanged<bool>? onChanged;

  @override
  Widget build(BuildContext context) {
    final c = context.colors;
    Widget tab(String label, bool value) => Expanded(
      child: Semantics(
        button: true,
        selected: register == value,
        child: InkWell(
          borderRadius: const BorderRadius.all(NayaRadius.pill),
          onTap: onChanged == null ? null : () => onChanged!(value),
          child: Center(
            child: AnimatedDefaultTextStyle(
              duration: NayaMotion.base,
              style: context.text.small.copyWith(
                fontWeight: FontWeight.w600,
                color: register == value ? c.onAccent : c.textSecondary,
              ),
              child: Text(label),
            ),
          ),
        ),
      ),
    );
    return Container(
      height: 44,
      padding: const EdgeInsets.all(4),
      decoration: BoxDecoration(
        color: c.surface,
        borderRadius: const BorderRadius.all(NayaRadius.pill),
        border: Border.all(color: c.line),
      ),
      child: Stack(
        children: [
          AnimatedAlign(
            duration: NayaMotion.slow,
            curve: NayaMotion.decelerate,
            alignment: register ? Alignment.centerRight : Alignment.centerLeft,
            child: FractionallySizedBox(
              widthFactor: 0.5,
              heightFactor: 1,
              child: DecoratedBox(
                decoration: BoxDecoration(
                  color: c.accent,
                  borderRadius: const BorderRadius.all(NayaRadius.pill),
                ),
              ),
            ),
          ),
          Row(children: [tab('Giriş yap', false), tab('Hesap aç', true)]),
        ],
      ),
    );
  }
}

/// Sol taraftaki canlı sahne: dönen ölçü kadranları, parçaları nefes alır
/// gibi aralanan Λ, içinden geçen tarama çizgisi ve sırayla beliren teşhis
/// etiketleri (belirti → sistem → parça). Uygulamanın ne yaptığını tek
/// bakışta anlatır.
class _Scene extends StatefulWidget {
  const _Scene({this.compact = false});

  final bool compact;

  @override
  State<_Scene> createState() => _SceneState();
}

class _SceneState extends State<_Scene> with SingleTickerProviderStateMixin {
  late final _time = AnimationController(
    vsync: this,
    duration: const Duration(seconds: 12),
  );

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    if (MediaQuery.of(context).disableAnimations) {
      _time.value = 0.3;
    } else if (!_time.isAnimating) {
      _time.repeat();
    }
  }

  @override
  void dispose() {
    _time.dispose();
    super.dispose();
  }

  static const _tags = [
    ('Belirti', 'Pedal çevirirken tık tık ses'),
    ('Sistem', 'Aktarma organları · %86'),
    ('Parça', 'Zincir · DMC-…-DA1-10-00'),
  ];

  @override
  Widget build(BuildContext context) {
    final c = context.colors;
    return ClipRect(
      child: DecoratedBox(
        decoration: BoxDecoration(
          gradient: RadialGradient(
            center: const Alignment(0, -0.1),
            radius: 1.1,
            colors: [c.viewportTop, c.viewportBottom],
          ),
        ),
        child: AnimatedBuilder(
          animation: _time,
          builder: (context, _) {
            final t = _time.value;
            return Stack(
              fit: StackFit.expand,
              children: [
                CustomPaint(
                  painter: _ScenePainter(
                    t: t,
                    line: c.line,
                    muted: c.textMuted,
                    accent: c.accent,
                  ),
                ),
                Center(
                  child: NayaEmblem(
                    size: widget.compact ? 96 : 168,
                    gap: 0.5 + 0.5 * math.sin(t * math.pi * 4),
                  ),
                ),
                if (!widget.compact)
                  for (final (i, (label, value)) in _tags.indexed)
                    _Tag(t: t, index: i, label: label, value: value),
                Positioned(
                  left: NayaSpace.xl,
                  bottom: NayaSpace.xl,
                  child: TechLabel(
                    'S1000D · 3B teşhis · bakım',
                    color: c.textMuted,
                  ),
                ),
              ],
            );
          },
        ),
      ),
    );
  }
}

/// Sırayla beliren HUD etiketi; çizgiyle merkeze bağlı.
class _Tag extends StatelessWidget {
  const _Tag({
    required this.t,
    required this.index,
    required this.label,
    required this.value,
  });

  final double t;
  final int index;
  final String label;
  final String value;

  static const _anchors = [
    Alignment(-0.62, -0.55),
    Alignment(0.6, -0.18),
    Alignment(-0.5, 0.52),
  ];

  @override
  Widget build(BuildContext context) {
    final c = context.colors;
    // Her etiket döngünün kendi diliminde belirir, kalır, sonra söner.
    final local = ((t * 3) - index * 0.55) % 3;
    final opacity = local < 0.25
        ? local / 0.25
        : local < 1.9
        ? 1.0
        : local < 2.2
        ? 1 - (local - 1.9) / 0.3
        : 0.0;
    return Align(
      alignment: _anchors[index],
      child: Opacity(
        opacity: opacity.clamp(0, 1),
        child: Transform.translate(
          offset: Offset(0, 8 * (1 - opacity.clamp(0, 1))),
          child: Container(
            padding: const EdgeInsets.symmetric(
              horizontal: NayaSpace.md,
              vertical: NayaSpace.sm,
            ),
            decoration: BoxDecoration(
              color: c.surface.withValues(alpha: 0.82),
              borderRadius: const BorderRadius.all(NayaRadius.md),
              border: Border.all(color: index == 2 ? c.accent : c.line),
            ),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                TechLabel(label, color: index == 2 ? c.accent : c.textMuted),
                const SizedBox(height: 2),
                Text(value, style: context.text.small.copyWith(color: c.text)),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

class _ScenePainter extends CustomPainter {
  _ScenePainter({
    required this.t,
    required this.line,
    required this.muted,
    required this.accent,
  });

  final double t;
  final Color line;
  final Color muted;
  final Color accent;

  @override
  void paint(Canvas canvas, Size size) {
    final center = size.center(Offset.zero);
    final base = math.min(size.width, size.height);
    // İnce ızgara.
    final grid = Paint()..color = line.withValues(alpha: line.a * 0.6);
    const step = 48.0;
    for (var x = center.dx % step; x < size.width; x += step) {
      canvas.drawLine(Offset(x, 0), Offset(x, size.height), grid);
    }
    for (var y = center.dy % step; y < size.height; y += step) {
      canvas.drawLine(Offset(0, y), Offset(size.width, y), grid);
    }
    // Ters yönlere dönen iki kadran.
    for (final (radius, turns, ticks) in [
      (base * 0.30, t, 96),
      (base * 0.40, -t * 0.6, 60),
    ]) {
      canvas.save();
      canvas.translate(center.dx, center.dy);
      canvas.rotate(turns * math.pi * 2);
      final tick = Paint()
        ..color = muted.withValues(alpha: 0.45)
        ..strokeWidth = 1;
      for (var i = 0; i < ticks; i++) {
        final a = i / ticks * math.pi * 2;
        final long = i % (ticks ~/ 12) == 0;
        final r0 = radius - (long ? 10 : 5);
        canvas.drawLine(
          Offset(math.sin(a) * r0, -math.cos(a) * r0),
          Offset(math.sin(a) * radius, -math.cos(a) * radius),
          tick..strokeWidth = long ? 1.6 : 1,
        );
      }
      canvas.drawArc(
        Rect.fromCircle(center: Offset.zero, radius: radius + 8),
        0,
        math.pi * 0.35,
        false,
        Paint()
          ..color = accent
          ..style = PaintingStyle.stroke
          ..strokeWidth = 1.4
          ..strokeCap = StrokeCap.round,
      );
      canvas.restore();
    }
    // Yukarıdan aşağı geçen tarama çizgisi.
    final scanY = size.height * ((t * 3) % 1);
    final band = Rect.fromLTWH(0, scanY - 60, size.width, 60);
    canvas.drawRect(
      band,
      Paint()
        ..shader = LinearGradient(
          begin: Alignment.topCenter,
          end: Alignment.bottomCenter,
          colors: [accent.withValues(alpha: 0), accent.withValues(alpha: 0.12)],
        ).createShader(band),
    );
    canvas.drawLine(
      Offset(0, scanY),
      Offset(size.width, scanY),
      Paint()
        ..color = accent.withValues(alpha: 0.55)
        ..strokeWidth = 1,
    );
  }

  @override
  bool shouldRepaint(_ScenePainter old) =>
      old.t != t || old.line != line || old.accent != accent;
}
