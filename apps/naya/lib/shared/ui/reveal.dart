import 'package:flutter/widgets.dart';

import 'tokens.dart';

/// İlk çizildiğinde aşağıdan hafifçe kayarak ve belirerek gelir. [delay]
/// ile sırayla dizilir (başlık, arama, kartlar). Hareket azaltılmışsa
/// doğrudan görünür.
class Reveal extends StatefulWidget {
  const Reveal({
    super.key,
    required this.child,
    this.delay = Duration.zero,
    this.offset = 18,
  });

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
    if (MediaQuery.of(context).disableAnimations) {
      _controller.value = 1;
      return;
    }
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
    return AnimatedBuilder(
      animation: _curve,
      child: widget.child,
      builder: (context, child) => Opacity(
        opacity: _curve.value,
        child: Transform.translate(
          offset: Offset(0, widget.offset * (1 - _curve.value)),
          child: child,
        ),
      ),
    );
  }
}
