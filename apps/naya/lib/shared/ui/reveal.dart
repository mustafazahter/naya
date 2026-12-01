import 'package:flutter/widgets.dart';

import 'tokens.dart';

/// İlk çizildiğinde aşağıdan hafifçe kayarak ve belirerek gelir. [delay]
/// ile sırayla dizilir (başlık, arama, kartlar). Hareket azaltılmışsa
/// doğrudan görünür.
///
/// [id] verilirse uygulama açık kaldıkça bir kez oynar: kaydırınca liste
/// öğeyi atıp yeniden kursa da, sayfaya geri dönülse de tekrar belirmez.
class Reveal extends StatefulWidget {
  const Reveal({
    super.key,
    required this.child,
    this.delay = Duration.zero,
    this.offset = 18,
    this.id,
  });

  final Object? id;

  /// Bu oturumda oynamış olanlar.
  static final _played = <Object>{};

  final Widget child;
  final Duration delay;

  /// Başlangıçta kaç piksel aşağıda.
  final double offset;

  @override
  State<Reveal> createState() => _RevealState();
}

class _RevealState extends State<Reveal> with SingleTickerProviderStateMixin {
  static const _travel = Duration(milliseconds: 820);

  // Gecikme animasyonun içinde (Interval): zamanlayıcı yok, sayfa kapanınca
  // bekleyen iş kalmaz.
  late final _controller = AnimationController(
    vsync: this,
    duration: widget.delay + _travel,
  );
  late final _curve = CurvedAnimation(
    parent: _controller,
    curve: Interval(
      widget.delay.inMilliseconds / (widget.delay + _travel).inMilliseconds,
      1,
      curve: NayaMotion.decelerate,
    ),
  );

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    if (_controller.isAnimating || _controller.isCompleted) return;
    final id = widget.id;
    if (MediaQuery.disableAnimationsOf(context) ||
        (id != null && Reveal._played.contains(id))) {
      _controller.value = 1;
      return;
    }
    if (id != null) Reveal._played.add(id);
    _controller.forward();
  }

  @override
  void dispose() {
    _curve.dispose();
    _controller.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    // FadeTransition katman kurmadan saydamlığı değiştirir; yalnız kayma
    // her karede yeniden hesaplanır.
    return FadeTransition(
      opacity: _curve,
      child: AnimatedBuilder(
        animation: _curve,
        child: widget.child,
        builder: (context, child) => Transform.translate(
          offset: Offset(0, widget.offset * (1 - _curve.value)),
          child: child,
        ),
      ),
    );
  }
}
