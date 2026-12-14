import 'package:flutter/material.dart';

import 'theme.dart';
import 'tokens.dart';

/// Kaydırılan sayfada durum çubuğunun (saat, pil) arkasına zemin rengi bir
/// şerit koyar. Sayfa kenardan kenara çizildiği için içerik kayınca yazılar
/// saatin ve simgelerin altından geçiyordu.
///
/// Şerit yalnız [child]'daki ilk kaydırılabilir alan en üstten ayrılınca
/// belirir; sayfa başındayken arka plan çizimi olduğu gibi görünür.
class StatusBarScrim extends StatefulWidget {
  const StatusBarScrim({super.key, required this.child});

  final Widget child;

  @override
  State<StatusBarScrim> createState() => _StatusBarScrimState();
}

class _StatusBarScrimState extends State<StatusBarScrim> {
  var _scrolled = false;

  bool _onScroll(ScrollNotification notification) =>
      _update(notification.depth, notification.metrics);

  // İçerik kısalınca (arama sonuçları azalınca) konum kaydırma bildirimi
  // gelmeden başa çekilebiliyor; şerit açık kalmasın diye ölçü
  // değişikliklerine de bakılıyor.
  bool _onMetrics(ScrollMetricsNotification notification) =>
      _update(notification.depth, notification.metrics);

  bool _update(int depth, ScrollMetrics metrics) {
    // İç içe kaydırılabilir alanlar (yatay listeler) karıştırmasın.
    if (depth != 0 || metrics.axis != Axis.vertical) return false;
    final scrolled = metrics.pixels > 0;
    if (scrolled != _scrolled) setState(() => _scrolled = scrolled);
    return false;
  }

  @override
  Widget build(BuildContext context) {
    final top = MediaQuery.paddingOf(context).top;
    final background = context.colors.background;
    return Stack(
      children: [
        NotificationListener<ScrollMetricsNotification>(
          onNotification: _onMetrics,
          child: NotificationListener<ScrollNotification>(
            onNotification: _onScroll,
            child: widget.child,
          ),
        ),
        if (top > 0)
          Positioned(
            left: 0,
            right: 0,
            top: 0,
            // Altta kısa bir geçiş: yazılar şeridin kenarında kesilmiş gibi
            // durmasın.
            height: top + NayaSpace.md,
            child: IgnorePointer(
              child: AnimatedOpacity(
                opacity: _scrolled ? 1 : 0,
                duration: NayaMotion.fast,
                child: DecoratedBox(
                  decoration: BoxDecoration(
                    gradient: LinearGradient(
                      begin: Alignment.topCenter,
                      end: Alignment.bottomCenter,
                      stops: [0, top / (top + NayaSpace.md), 1],
                      colors: [
                        background,
                        background,
                        background.withValues(alpha: 0),
                      ],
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
