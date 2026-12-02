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
  final _confirm = TextEditingController();
  final _sheet = DraggableScrollableController();
  var _register = false;

  /// Geniş ↔ dar düzen değişince form yeniden kurulmasın (odak kalsın).
  final _formKey = GlobalKey();
  var _busy = false;
  var _showPassword = false;
  String? _error;

  @override
  void dispose() {
    _email.dispose();
    _password.dispose();
    _confirm.dispose();
    _sheet.dispose();
    super.dispose();
  }

  Future<void> _submit() async {
    if (_busy) return;
    final email = _email.text.trim();
    if (email.isEmpty || _password.text.isEmpty) {
      setState(() => _error = 'E-posta ve şifreyi yaz.');
      return;
    }
    if (_register) {
      // Sunucu da denetliyor; burada yazım hatası istek gitmeden yakalanır.
      if (_password.text.length < 8) {
        setState(() => _error = 'Şifre en az 8 karakter olmalı.');
        return;
      }
      if (_confirm.text != _password.text) {
        setState(() => _error = 'Şifreler aynı değil.');
        return;
      }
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
      _confirm.clear();
    });
  }

  @override
  Widget build(BuildContext context) {
    final c = context.colors;
    final form = KeyedSubtree(key: _formKey, child: _form(context, c));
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
                    onBack: () => Navigator.of(context).maybePop(),
                    child: form,
                  ),
                ),
              ],
            );
          }
          // Telefonda sahne arkada, form üstünde sürüklenebilir bir alt
          // sayfa: tutamaçtan yukarı çekince form büyür, aşağı itince sahne
          // görünür. Geri düğmesi ve logo sahnenin üstünde; sahne görünen
          // alana sığar, alt sayfa yalnız formu taşır.
          // Form ilk açılışta düğmesiyle birlikte görünsün; sahne üstte
          // bir bant.
          const sheet = 0.74;
          // En üste çekilince de geri düğmesi ve logo açıkta kalsın.
          final top = MediaQuery.paddingOf(context).top + NayaSpace.md + 56;
          final most = math.max(sheet, 1 - top / box.maxHeight);
          return Stack(
            children: [
              // Sahne alt sayfanın açıkta bıraktığı yeri doldurur; sayfa
              // sürüklenince onunla büyüyüp küçülür, arada boşluk kalmaz.
              ListenableBuilder(
                listenable: _sheet,
                builder: (context, _) {
                  final extent = _sheet.isAttached ? _sheet.size : sheet;
                  return Positioned(
                    left: 0,
                    right: 0,
                    top: 0,
                    height: box.maxHeight * (1 - extent) + 28,
                    child: const _Scene(compact: true),
                  );
                },
              ),
              Positioned(
                left: 0,
                right: 0,
                top: 0,
                child: SafeArea(
                  child: Padding(
                    padding: const EdgeInsets.fromLTRB(
                      NayaSpace.gutter,
                      NayaSpace.md,
                      NayaSpace.gutter,
                      0,
                    ),
                    child: _TopBar(
                      onBack: () => Navigator.of(context).maybePop(),
                    ),
                  ),
                ),
              ),
              DraggableScrollableSheet(
                controller: _sheet,
                initialChildSize: sheet,
                minChildSize: 0.5,
                maxChildSize: most,
                snap: true,
                snapSizes: const [sheet],
                builder: (context, controller) => DecoratedBox(
                  decoration: BoxDecoration(
                    color: c.background,
                    borderRadius: const BorderRadius.vertical(
                      top: Radius.circular(28),
                    ),
                    boxShadow: [
                      BoxShadow(
                        color: Colors.black.withValues(alpha: 0.18),
                        blurRadius: 24,
                        offset: const Offset(0, -6),
                      ),
                    ],
                  ),
                  child: ListView(
                    controller: controller,
                    padding: EdgeInsets.fromLTRB(
                      28,
                      0,
                      28,
                      NayaSpace.xxl + MediaQuery.paddingOf(context).bottom,
                    ),
                    keyboardDismissBehavior:
                        ScrollViewKeyboardDismissBehavior.onDrag,
                    children: [
                      const _Grabber(),
                      const SizedBox(height: NayaSpace.xl),
                      Center(
                        child: ConstrainedBox(
                          constraints: const BoxConstraints(maxWidth: 460),
                          child: form,
                        ),
                      ),
                    ],
                  ),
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
                    fontSize: MediaQuery.sizeOf(context).width < 600 ? 34 : 40,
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
                  textInputAction: _register
                      ? TextInputAction.next
                      : TextInputAction.done,
                  onSubmitted: _register ? null : (_) => _submit(),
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
                // Kayıtta şifre bir kez daha: yazım hatasıyla açılan hesaba
                // sonra girilemez.
                AnimatedSize(
                  duration: NayaMotion.base,
                  curve: NayaMotion.decelerate,
                  alignment: Alignment.topCenter,
                  child: !_register
                      ? const SizedBox(width: double.infinity)
                      : Padding(
                          padding: const EdgeInsets.only(top: NayaSpace.lg),
                          child: NayaTextField(
                            controller: _confirm,
                            label: 'Şifre tekrar',
                            hint: 'Şifreyi bir kez daha yaz',
                            obscure: !_showPassword,
                            autofillHints: const [AutofillHints.newPassword],
                            textInputAction: TextInputAction.done,
                            onSubmitted: (_) => _submit(),
                            enabled: !_busy,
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
  const _FormSide({required this.child, required this.onBack});

  final Widget child;
  final VoidCallback onBack;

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
              _TopBar(onBack: onBack),
              const SizedBox(height: NayaSpace.xxl),
              Expanded(
                child: Center(
                  child: SingleChildScrollView(
                    child: ConstrainedBox(
                      constraints: const BoxConstraints(maxWidth: 420),
                      child: child,
                    ),
                  ),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

/// Geri düğmesi ve logo.
class _TopBar extends StatelessWidget {
  const _TopBar({required this.onBack});

  final VoidCallback onBack;

  @override
  Widget build(BuildContext context) {
    return Row(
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
    );
  }
}

/// Alt sayfanın üstündeki küçük tutamaç çizgisi.
class _Grabber extends StatelessWidget {
  const _Grabber();

  @override
  Widget build(BuildContext context) {
    return Semantics(
      label: 'Formu büyütmek için yukarı sürükle',
      child: Padding(
        padding: const EdgeInsets.only(top: NayaSpace.md),
        child: Center(
          child: Container(
            width: 40,
            height: 5,
            decoration: BoxDecoration(
              color: context.colors.lineStrong,
              borderRadius: const BorderRadius.all(NayaRadius.pill),
            ),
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
        inMutuallyExclusiveGroup: true,
        enabled: onChanged != null,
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
    if (MediaQuery.disableAnimationsOf(context)) {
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
    // Kendi katmanında: dönen sahne formu her karede yeniden çizdirmesin.
    return RepaintBoundary(
      child: ClipRect(
        child: DecoratedBox(
          decoration: BoxDecoration(
            gradient: RadialGradient(
              center: const Alignment(0, -0.1),
              radius: 1.1,
              colors: [c.viewportTop, c.viewportBottom],
            ),
          ),
          child: Stack(
            fit: StackFit.expand,
            children: [
              // Izgara sabit; bir kez çizilir.
              RepaintBoundary(
                child: CustomPaint(painter: _GridPainter(c.line)),
              ),
              // Kadranlar ve tarama çizgisi yalnız boyanır, ağaç kurulmaz.
              CustomPaint(
                painter: _ScenePainter(
                  time: _time,
                  muted: c.textMuted,
                  accent: c.accent,
                ),
              ),
              AnimatedBuilder(
                animation: _time,
                builder: (context, _) {
                  final t = _time.value;
                  return Stack(
                    fit: StackFit.expand,
                    children: [
                      // Telefonda sahne alt sayfayla büyüyüp küçülür; Λ
                      // bandın yüksekliğine göre ölçeklenir.
                      LayoutBuilder(
                        builder: (context, box) => Center(
                          child: NayaEmblem(
                            size: widget.compact
                                ? (box.maxHeight * 0.3).clamp(48.0, 120.0)
                                : 168,
                            gap: 0.5 + 0.5 * math.sin(t * math.pi * 4),
                          ),
                        ),
                      ),
                      if (!widget.compact)
                        for (final (i, (label, value)) in _tags.indexed)
                          _Tag(t: t, index: i, label: label, value: value),
                    ],
                  );
                },
              ),
              // Telefonda bant dar; etiket Λ'ya biniyordu.
              if (!widget.compact)
                Positioned(
                  left: NayaSpace.xl,
                  bottom: NayaSpace.xl,
                  child: TechLabel(
                    'S1000D · 3B teşhis · bakım',
                    color: c.textMuted,
                  ),
                ),
            ],
          ),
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

/// Sahnenin sabit ızgarası.
class _GridPainter extends CustomPainter {
  _GridPainter(this.line);

  final Color line;

  @override
  void paint(Canvas canvas, Size size) {
    final center = size.center(Offset.zero);
    final grid = Paint()..color = line.withValues(alpha: line.a * 0.6);
    const step = 48.0;
    for (var x = center.dx % step; x < size.width; x += step) {
      canvas.drawLine(Offset(x, 0), Offset(x, size.height), grid);
    }
    for (var y = center.dy % step; y < size.height; y += step) {
      canvas.drawLine(Offset(0, y), Offset(size.width, y), grid);
    }
  }

  @override
  bool shouldRepaint(_GridPainter old) => old.line != line;
}

/// Dönen kadranlar ve tarama çizgisi; zamana bağlı, her karede yalnız
/// boyanır.
class _ScenePainter extends CustomPainter {
  _ScenePainter({required this.time, required this.muted, required this.accent})
    : super(repaint: time);

  final Animation<double> time;
  final Color muted;
  final Color accent;

  @override
  void paint(Canvas canvas, Size size) {
    final t = time.value;
    final center = size.center(Offset.zero);
    final base = math.min(size.width, size.height);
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
      old.time != time || old.muted != muted || old.accent != accent;
}
