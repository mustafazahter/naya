import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../entities/product/product.dart';
import '../../entities/product/product_card.dart';
import '../../entities/product/product_library.dart';
import '../../entities/session/session.dart';
import '../../features/export_naya/file_actions.dart';
import '../../features/prefetch_models/prefetch_models.dart';
import '../../features/search_library/library_search.dart';
import '../../shared/api/api_client.dart';
import '../../shared/ui/components.dart';
import '../../shared/ui/naya_emblem.dart';
import '../../shared/ui/reveal.dart';
import '../../shared/ui/theme.dart';
import '../../shared/ui/tokens.dart';

/// Açılış ekranı: hazır şablonlar ve kullanıcının dosyaları.
///
/// Ürün açılınca nereye gidileceğini sayfa bilmez; [onOpen] ile app
/// katmanına bırakır (bir sayfa diğerini import edemez).
class LibraryPage extends ConsumerWidget {
  const LibraryPage({
    super.key,
    required this.onOpen,
    this.onOpenSettings,
    this.onSignIn,
    this.onImport,
  });

  final ValueChanged<Product> onOpen;
  final VoidCallback? onOpenSettings;

  /// İçe aktarma sihirbazı.
  final VoidCallback? onImport;

  /// Misafirken avatara dokunulunca.
  final VoidCallback? onSignIn;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final library = ref.watch(filteredLibraryProvider);
    // Kütüphane gelince modeller arka planda iner (Android). Önce
    // şablonlar, sonra kullanıcının dosyaları. Her yeniden çizimde
    // çağrılabilir; istenmiş model yeniden kuyruğa girmez.
    if (ref.watch(productLibraryProvider).value case final all?) {
      prefetchLibraryModels(ref.read(apiClientProvider), [
        ...all.templates,
        ...all.userFiles,
      ]);
    }
    final stats = ref.watch(productLibraryProvider).value;
    return Scaffold(
      body: LayoutBuilder(
        builder: (context, box) {
          final wide = box.maxWidth >= 720;
          final columns = box.maxWidth >= 1100 ? 4 : (wide ? 2 : 1);
          final gutter = wide ? NayaSpace.xxxl : NayaSpace.gutter;
          return Stack(
            children: [
              const Positioned.fill(child: _Backdrop()),
              CustomScrollView(
                keyboardDismissBehavior:
                    ScrollViewKeyboardDismissBehavior.onDrag,
                slivers: [
                  SliverPadding(
                    padding: EdgeInsets.symmetric(horizontal: gutter),
                    sliver: SliverList.list(
                      children: [
                        SafeArea(
                          bottom: false,
                          child: _Header(
                            onOpenSettings: onOpenSettings,
                            onSignIn: onSignIn,
                          ),
                        ),
                        SizedBox(height: wide ? 72 : NayaSpace.xxl),
                        _Hero(wide: box.maxWidth >= 1000, library: stats),
                        SizedBox(height: wide ? 64 : NayaSpace.xxl),
                        _Steps(wide: wide),
                        SizedBox(height: wide ? 72 : NayaSpace.xxl),
                      ],
                    ),
                  ),
                  SliverPadding(
                    padding: EdgeInsets.fromLTRB(
                      gutter,
                      0,
                      gutter,
                      NayaSpace.xxxl,
                    ),
                    sliver: SliverMainAxisGroup(
                      slivers: library.when(
                        skipLoadingOnRefresh: false,
                        loading: () => [_LoadingGrid.sliver(columns)],
                        error: (_, _) => [
                          SliverToBoxAdapter(
                            child: EmptyState(
                              icon: Icons.cloud_off_outlined,
                              title: 'Kütüphane yüklenemedi',
                              message: 'Bağlantını kontrol edip yeniden dene.',
                              actionLabel: 'Yeniden dene',
                              onAction: () =>
                                  ref.invalidate(productLibraryProvider),
                            ),
                          ),
                        ],
                        data: (data) => _contentSlivers(
                          context,
                          data,
                          columns,
                          ref.read(apiClientProvider),
                        ),
                      ),
                    ),
                  ),
                ],
              ),
            ],
          );
        },
      ),
    );
  }

  List<Widget> _contentSlivers(
    BuildContext context,
    ProductLibrary library,
    int columns,
    ApiClient api,
  ) {
    if (library.templates.isEmpty && library.userFiles.isEmpty) {
      return const [
        SliverToBoxAdapter(
          child: EmptyState(
            icon: Icons.search_off,
            title: 'Sonuç bulunamadı',
            message: 'Başka bir kelimeyle aramayı dene.',
          ),
        ),
      ];
    }
    return [
      if (library.templates.isNotEmpty) ...[
        SliverToBoxAdapter(
          child: SectionHeader(
            label: '${library.templates.length} ürün',
            title: 'Hazır şablonlar',
          ),
        ),
        const SliverToBoxAdapter(child: SizedBox(height: NayaSpace.lg)),
        SliverGrid.builder(
          itemCount: library.templates.length,
          gridDelegate: _gridDelegate(columns),
          itemBuilder: (context, i) => Reveal(
            id: 'kart-${library.templates[i].id}',
            // Aynı satırdakiler sırayla; aşağıdaki satırlar beklemez.
            delay: Duration(milliseconds: 120 + 90 * (i % columns)),
            offset: 28,
            child: ProductCard(
              product: library.templates[i],
              index: i,
              onOpen: () => onOpen(library.templates[i]),
              onHover: () => prefetchModel(api, library.templates[i]),
            ),
          ),
        ),
        const SliverToBoxAdapter(child: SizedBox(height: NayaSpace.xxxl)),
      ],
      SliverList.list(
        children: [
          const SectionHeader(label: 'Senin', title: 'Dosyalarım'),
          const SizedBox(height: NayaSpace.lg),
          for (final file in library.userFiles)
            Padding(
              padding: const EdgeInsets.only(bottom: NayaSpace.sm),
              child: _FileRow(file, onOpen: () => onOpen(file)),
            ),
          const SizedBox(height: NayaSpace.sm),
          _ImportTile(onTap: onImport),
        ],
      ),
    ];
  }
}

SliverGridDelegate _gridDelegate(int columns) =>
    SliverGridDelegateWithFixedCrossAxisCount(
      crossAxisCount: columns,
      mainAxisSpacing: NayaSpace.lg,
      crossAxisSpacing: NayaSpace.lg,
      mainAxisExtent: 372,
    );

/// Kartların yerini tutan iskelet; yüklenince düzen zıplamasın diye aynı ızgara.
abstract final class _LoadingGrid {
  static Widget sliver(int columns) => SliverGrid.builder(
    itemCount: 4,
    gridDelegate: _gridDelegate(columns),
    itemBuilder: (context, _) => const SkeletonBlock(),
  );
}

void _showMessage(BuildContext context, String message) {
  ScaffoldMessenger.of(context)
    ..hideCurrentSnackBar()
    ..showSnackBar(SnackBar(content: Text(message)));
}

class _Header extends ConsumerWidget {
  const _Header({this.onOpenSettings, this.onSignIn});

  final VoidCallback? onOpenSettings;
  final VoidCallback? onSignIn;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final c = context.colors;
    final account = ref.watch(sessionProvider).value;
    return Padding(
      padding: const EdgeInsets.only(top: NayaSpace.lg),
      child: Row(
        children: [
          const NayaEmblem(size: 26),
          const SizedBox(width: NayaSpace.md),
          const NayaWordmark(height: 11),
          const Spacer(),
          IconButton(
            tooltip: 'Ayarlar',
            onPressed: onOpenSettings,
            icon: Icon(Icons.tune, color: c.textSecondary),
          ),
          const SizedBox(width: NayaSpace.xs),
          // Misafirse giriş, giriş yapılmışsa hesap ayarları açılır.
          Tooltip(
            message: account?.email ?? 'Giriş yap',
            child: InkWell(
              customBorder: const CircleBorder(),
              onTap: account == null ? onSignIn : onOpenSettings,
              child: CircleAvatar(
                radius: 16,
                backgroundColor: account == null ? c.surfaceRaised : c.accent,
                child: account == null
                    ? Icon(Icons.person_outline, size: 18, color: c.text)
                    : Text(
                        account.initial,
                        style: context.text.small.copyWith(
                          color: c.onAccent,
                          fontWeight: FontWeight.w600,
                        ),
                      ),
              ),
            ),
          ),
        ],
      ),
    );
  }
}

/// Sayfanın arkası: üstte ince bir teknik ızgara ve çelik mavi bir ışık;
/// aşağı doğru söner. Açılış ekranıyla aynı dil.
class _Backdrop extends StatelessWidget {
  const _Backdrop();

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
            height: 720,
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

/// Büyük editoryal başlık, açıklama ve arama; geniş ekranda sağda
/// kütüphanenin sayıları.
class _Hero extends StatelessWidget {
  const _Hero({required this.wide, required this.library});

  final bool wide;
  final ProductLibrary? library;

  @override
  Widget build(BuildContext context) {
    final c = context.colors;
    final display = context.text.display;
    final headline = Text.rich(
      TextSpan(
        children: [
          const TextSpan(text: 'Arızayı anlat,\n'),
          TextSpan(
            text: 'parçayı göreyim.',
            style: TextStyle(color: c.textSecondary),
          ),
        ],
      ),
      style: display.copyWith(
        fontSize: wide ? 68 : 38,
        height: 1.02,
        letterSpacing: wide ? -2.4 : -1.2,
        fontWeight: FontWeight.w600,
      ),
    );
    final left = Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        const Reveal(
          id: 'kahraman-ust',
          child: _Eyebrow('Kütüphane · S1000D 5.0'),
        ),
        const SizedBox(height: NayaSpace.xl),
        Reveal(
          id: 'kahraman-baslik',
          delay: const Duration(milliseconds: 80),
          child: headline,
        ),
        const SizedBox(height: NayaSpace.xl),
        Reveal(
          id: 'kahraman-metin',
          delay: const Duration(milliseconds: 160),
          child: ConstrainedBox(
            constraints: const BoxConstraints(maxWidth: 520),
            child: Text(
              'Bir ürün aç, belirtiyi kendi sözlerinle yaz. NAYA parçaları '
              'modelin üzerinde tarar, en olası parçayı bulur ve bakım '
              'kılavuzundaki adımları önüne getirir.',
              style: context.text.body.copyWith(fontSize: 16, height: 1.55),
            ),
          ),
        ),
        const SizedBox(height: NayaSpace.xxl),
        Reveal(
          id: 'kahraman-arama',
          delay: const Duration(milliseconds: 240),
          child: ConstrainedBox(
            constraints: const BoxConstraints(maxWidth: 560),
            child: const LibrarySearchField(),
          ),
        ),
      ],
    );
    if (!wide) return left;
    return Row(
      crossAxisAlignment: CrossAxisAlignment.end,
      children: [
        Expanded(flex: 7, child: left),
        const SizedBox(width: NayaSpace.xxxl),
        Expanded(
          flex: 4,
          child: Reveal(
            id: 'kahraman-sayilar',
            delay: const Duration(milliseconds: 320),
            child: _Figures(library: library),
          ),
        ),
      ],
    );
  }
}

/// Küçük, mono, vurgu çizgili üst başlık.
class _Eyebrow extends StatelessWidget {
  const _Eyebrow(this.text);

  final String text;

  @override
  Widget build(BuildContext context) {
    final c = context.colors;
    return Row(
      mainAxisSize: MainAxisSize.min,
      children: [
        Container(width: 24, height: 1, color: c.accent),
        const SizedBox(width: NayaSpace.md),
        TechLabel(text, color: c.accent),
      ],
    );
  }
}

/// Kütüphanenin sayıları: ürün, DM, arıza; büyük mono rakamlar.
class _Figures extends StatelessWidget {
  const _Figures({required this.library});

  final ProductLibrary? library;

  @override
  Widget build(BuildContext context) {
    final c = context.colors;
    final all = [...?library?.templates, ...?library?.userFiles];
    final figures = [
      ('${all.length}', 'ürün'),
      ('${all.fold<int>(0, (s, p) => s + p.moduleCount)}', 'veri modülü'),
      ('${all.fold<int>(0, (s, p) => s + p.faultCount)}', 'tanımlı arıza'),
    ];
    return DecoratedBox(
      decoration: BoxDecoration(
        color: c.surface.withValues(alpha: 0.6),
        borderRadius: const BorderRadius.all(NayaRadius.lg),
        border: Border.all(color: c.line),
      ),
      child: Column(
        children: [
          for (final (i, (value, label)) in figures.indexed)
            Container(
              padding: const EdgeInsets.symmetric(
                horizontal: NayaSpace.xl,
                vertical: NayaSpace.lg,
              ),
              decoration: BoxDecoration(
                border: i == 0 ? null : Border(top: BorderSide(color: c.line)),
              ),
              child: Row(
                crossAxisAlignment: CrossAxisAlignment.baseline,
                textBaseline: TextBaseline.alphabetic,
                children: [
                  Text(
                    library == null ? '—' : value,
                    style: context.text.mono.copyWith(
                      fontSize: 34,
                      height: 1,
                      color: c.text,
                      fontWeight: FontWeight.w300,
                      letterSpacing: -1,
                    ),
                  ),
                  const Spacer(),
                  TechLabel(label),
                ],
              ),
            ),
        ],
      ),
    );
  }
}

/// Üç adım: aç, anlat, onar.
class _Steps extends StatelessWidget {
  const _Steps({required this.wide});

  final bool wide;

  static const _items = [
    (
      '01',
      'Ürünü aç',
      'Hazır şablonlardan birini seç ya da kendi S1000D paketini içe aktar.',
    ),
    (
      '02',
      'Belirtiyi anlat',
      'Ses, koku, uyarı lambası; ne görüyorsan yaz. Model üzerinde parçalar taranır.',
    ),
    (
      '03',
      'Adım adım onar',
      'En olası parça öne çıkar; arıza bulma ve onarım adımları kılavuzdan gelir.',
    ),
  ];

  @override
  Widget build(BuildContext context) {
    final c = context.colors;
    final cells = [
      for (final (i, (n, title, text)) in _items.indexed)
        Reveal(
          id: 'adim-$i',
          delay: Duration(milliseconds: 360 + 80 * i),
          child: Container(
            padding: const EdgeInsets.only(top: NayaSpace.lg),
            decoration: BoxDecoration(
              border: Border(top: BorderSide(color: c.line)),
            ),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                TechLabel(n, color: c.accent),
                const SizedBox(height: NayaSpace.md),
                Text(title, style: context.text.heading),
                const SizedBox(height: NayaSpace.xs),
                Text(text, style: context.text.small),
              ],
            ),
          ),
        ),
    ];
    if (!wide) {
      // Her adım tam genişlikte, sola hizalı; ortalanınca çizgiler ve
      // başlıklar farklı yerlerden başlıyordu.
      return Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          for (final cell in cells)
            Padding(
              padding: const EdgeInsets.only(bottom: NayaSpace.lg),
              child: cell,
            ),
        ],
      );
    }
    return Row(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        for (final (i, cell) in cells.indexed) ...[
          if (i > 0) const SizedBox(width: NayaSpace.xxl),
          Expanded(child: cell),
        ],
      ],
    );
  }
}

enum _FileAction { open, export, delete }

class _FileRow extends ConsumerWidget {
  const _FileRow(this.file, {required this.onOpen});

  final Product file;
  final VoidCallback onOpen;

  Future<void> _act(
    BuildContext context,
    WidgetRef ref,
    _FileAction action,
  ) async {
    final api = ref.read(apiClientProvider);
    switch (action) {
      case _FileAction.open:
        onOpen();
      case _FileAction.export:
        try {
          final saved = await exportNaya(api, file);
          if (saved && context.mounted) {
            _showMessage(context, '${nayaFileName(file.title)} kaydedildi.');
          }
        } on ApiException catch (e) {
          if (context.mounted) _showMessage(context, e.message);
        }
      case _FileAction.delete:
        final sure = await showDialog<bool>(
          context: context,
          builder: (context) => AlertDialog(
            title: const Text('Dosya silinsin mi?'),
            content: Text(
              '“${file.title}” kütüphanenden kalkar. Geri almak için '
              '.naya olarak indirdiysen yeniden içe aktarabilirsin.',
            ),
            actions: [
              TextButton(
                onPressed: () => Navigator.of(context).pop(false),
                child: const Text('Vazgeç'),
              ),
              TextButton(
                onPressed: () => Navigator.of(context).pop(true),
                child: const Text('Sil'),
              ),
            ],
          ),
        );
        if (sure != true) return;
        try {
          await deleteUserFile(api, file);
          ref.invalidate(productLibraryProvider);
        } on ApiException catch (e) {
          if (context.mounted) _showMessage(context, e.message);
        }
    }
  }

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final c = context.colors;
    return Material(
      color: Colors.transparent,
      child: InkWell(
        onTap: onOpen,
        borderRadius: const BorderRadius.all(NayaRadius.md),
        child: _row(context, ref, c),
      ),
    );
  }

  Widget _row(BuildContext context, WidgetRef ref, NayaColors c) {
    return Panel(
      padding: const EdgeInsets.fromLTRB(
        NayaSpace.lg,
        NayaSpace.md,
        NayaSpace.xs,
        NayaSpace.md,
      ),
      child: Row(
        children: [
          Container(
            width: 40,
            height: 40,
            alignment: Alignment.center,
            decoration: BoxDecoration(
              color: c.surfaceRaised,
              borderRadius: const BorderRadius.all(NayaRadius.sm),
            ),
            // Süs; ekran okuyucu satırın adını okusun, rozeti değil.
            child: ExcludeSemantics(
              child: Text(
                '.naya',
                style: context.text.label.copyWith(fontSize: 9),
              ),
            ),
          ),
          const SizedBox(width: NayaSpace.lg),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  file.title,
                  style: context.text.body.copyWith(color: c.text),
                ),
                Text(file.subtitle, style: context.text.small),
              ],
            ),
          ),
          TechLabel('${file.moduleCount} DM'),
          PopupMenuButton<_FileAction>(
            tooltip: 'Dosya işlemleri',
            icon: Icon(Icons.more_horiz, color: c.textMuted),
            onSelected: (action) => _act(context, ref, action),
            itemBuilder: (context) => const [
              PopupMenuItem(value: _FileAction.open, child: Text('Aç')),
              PopupMenuItem(
                value: _FileAction.export,
                child: Text('.naya olarak indir'),
              ),
              PopupMenuItem(value: _FileAction.delete, child: Text('Sil')),
            ],
          ),
        ],
      ),
    );
  }
}

class _ImportTile extends StatelessWidget {
  const _ImportTile({this.onTap});

  final VoidCallback? onTap;

  @override
  Widget build(BuildContext context) {
    final c = context.colors;
    return InkWell(
      onTap: onTap,
      borderRadius: const BorderRadius.all(NayaRadius.md),
      child: CustomPaint(
        painter: _DashedBorder(c.lineStrong),
        child: Padding(
          padding: const EdgeInsets.all(NayaSpace.lg),
          child: Row(
            children: [
              Icon(Icons.add, color: c.accent),
              const SizedBox(width: NayaSpace.md),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      'S1000D paketi içe aktar',
                      style: context.text.body.copyWith(color: c.text),
                    ),
                    Text(
                      '.zip ya da .naya dosyası seç',
                      style: context.text.small,
                    ),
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

class _DashedBorder extends CustomPainter {
  _DashedBorder(this.color);

  final Color color;

  @override
  void paint(Canvas canvas, Size size) {
    final path = Path()
      ..addRRect(RRect.fromRectAndRadius(Offset.zero & size, NayaRadius.md));
    final paint = Paint()
      ..color = color
      ..style = PaintingStyle.stroke;
    for (final metric in path.computeMetrics()) {
      for (var d = 0.0; d < metric.length; d += 9) {
        canvas.drawPath(metric.extractPath(d, d + 5), paint);
      }
    }
  }

  @override
  bool shouldRepaint(_DashedBorder old) => old.color != color;
}
