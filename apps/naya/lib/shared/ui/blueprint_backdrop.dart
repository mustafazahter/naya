import 'package:flutter/material.dart';

import 'theme.dart';

/// Sayfaların arkası (kütüphane, parça, DM): üstte ince bir teknik ızgara ve çelik mavi bir ışık;
/// aşağı doğru söner. Açılış ekranıyla aynı dil.
class BlueprintBackdrop extends StatelessWidget {
  const BlueprintBackdrop({super.key, this.height = 720});

  /// Izgaranın kapladığı üst bölümün yüksekliği.
  final double height;

  @override
  Widget build(BuildContext context) {
    final c = context.colors;
    return IgnorePointer(
      child: Stack(
        children: [
          Positioned(
            left: 0,
            right: 0,
            top: 0,
            height: height,
            child: ShaderMask(
              blendMode: BlendMode.dstIn,
              shaderCallback: (rect) => const RadialGradient(
                center: Alignment(0.55, -0.6),
                radius: 1.1,
                colors: [Color(0xFFFFFFFF), Color(0x00FFFFFF)],
              ).createShader(rect),
              child: CustomPaint(painter: _Grid(c.line)),
            ),
          ),
          Positioned(
            right: -160,
            top: -220,
            width: 760,
            height: 760,
            child: DecoratedBox(
              decoration: BoxDecoration(
                shape: BoxShape.circle,
                gradient: RadialGradient(
                  colors: [
                    c.accent.withValues(alpha: 0.12),
                    c.accent.withValues(alpha: 0),
                  ],
                ),
              ),
            ),
          ),
        ],
      ),
    );
  }
}

class _Grid extends CustomPainter {
  _Grid(this.color);

  final Color color;

  @override
  void paint(Canvas canvas, Size size) {
    final paint = Paint()
      ..color = color.withValues(alpha: color.a * 0.8)
      ..strokeWidth = 1;
    const step = 56.0;
    for (var x = 0.0; x <= size.width; x += step) {
      canvas.drawLine(Offset(x, 0), Offset(x, size.height), paint);
    }
    for (var y = 0.0; y <= size.height; y += step) {
      canvas.drawLine(Offset(0, y), Offset(size.width, y), paint);
    }
  }

  @override
  bool shouldRepaint(_Grid old) => old.color != color;
}
