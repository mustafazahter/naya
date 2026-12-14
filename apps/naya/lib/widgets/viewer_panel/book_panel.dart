import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:naya_s1000d/naya_s1000d.dart';

import '../../entities/product/product_content.dart';
import '../../shared/ui/blueprint_backdrop.dart';
import '../../shared/ui/components.dart';
import '../../shared/ui/theme.dart';
import '../../shared/ui/tokens.dart';
import 'view_switch_button.dart';

/// Çalışma alanında 3D modelin yerinde duran kitap: yayının (PM)
/// içindekiler ve veri modülleri.
///
/// İçe aktarılan ve arızası olmayan pakette kullanılır. S1000D'de 3D model
/// yok; içe aktarmada sistem ağacından üretilen kutular böyle bir pakette
/// bir şey anlatmaz, okunacak olan içerik. Sohbet yanında aynen çalışır.
class BookPanel extends ConsumerWidget {
  const BookPanel({
    super.key,
    required this.productId,
    required this.title,
    required this.onOpenModule,
    this.onBack,
    this.onShowModel,
  });

  final String productId;
  final String title;
  final ValueChanged<String> onOpenModule;
  final VoidCallback? onBack;

  /// Verilirse üstte 3B modele geçiş düğmesi çıkar.
  final VoidCallback? onShowModel;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final content = ref.watch(productContentProvider(productId));
    final publication = ref.watch(publicationProvider(productId));
    final body = switch ((content, publication)) {
      (AsyncData(value: final c), AsyncData(value: final pm)) => _Contents(
        content: c,
        publication: pm,
        title: title,
        onOpenModule: onOpenModule,
      ),
      (AsyncError(), _) || (_, AsyncError()) => Center(
        child: EmptyState(
          icon: Icons.menu_book_outlined,
          title: 'Kitap açılamadı',
          message: 'Dosyanın içeriği okunamadı.',
          actionLabel: 'Yeniden dene',
          onAction: () {
            ref.invalidate(productContentProvider(productId));
            ref.invalidate(publicationProvider(productId));
          },
        ),
      ),
      _ => const Center(child: CircularProgressIndicator()),
    };
    return ClipRect(
      child: Stack(
        children: [
          const Positioned.fill(child: BlueprintBackdrop(height: 460)),
          SafeArea(
            bottom: false,
            right: false,
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                if (onBack != null || onShowModel != null)
                  Padding(
                    padding: const EdgeInsets.fromLTRB(
                      NayaSpace.md,
                      NayaSpace.md,
                      NayaSpace.md,
                      0,
                    ),
                    child: Row(
                      children: [
                        if (onBack != null)
                          RoundIconButton(
                            icon: Icons.arrow_back,
                            tooltip: 'Geri',
                            onPressed: onBack,
                          ),
                        const Spacer(),
                        if (onShowModel != null)
                          ViewSwitchButton(
                            icon: Icons.view_in_ar_outlined,
                            label: '3B model',
                            tooltip: '3B modele geç',
                            onPressed: onShowModel!,
                          ),
                      ],
                    ),
                  ),
                Expanded(child: body),
              ],
            ),
          ),
        ],
      ),
    );
  }
}

class _Contents extends StatelessWidget {
  const _Contents({
    required this.content,
    required this.publication,
    required this.title,
    required this.onOpenModule,
  });

  final ProductContent content;
  final PublicationModule? publication;
  final String title;
  final ValueChanged<String> onOpenModule;

  @override
  Widget build(BuildContext context) {
    final c = context.colors;
    final narrow = MediaQuery.sizeOf(context).width < 700;
    final pm = publication;
    // PM'de geçmeyen DM'ler de kaybolmasın; sonda ayrı listelenir.
    final listed = {
      for (final r in pm?.allDmRefs ?? const <PmDmRef>[]) '${r.code}',
    };
    final rest = [
      for (final code in content.dmCodes)
        if (!listed.contains(code)) code,
    ];
    return Align(
      alignment: Alignment.topCenter,
      child: ConstrainedBox(
        constraints: const BoxConstraints(maxWidth: 720),
        child: ListView(
          padding: const EdgeInsets.fromLTRB(
            NayaSpace.gutter,
            NayaSpace.xl,
            NayaSpace.gutter,
            NayaSpace.xxxl,
          ),
          children: [
            Row(
              children: [
                Container(width: 24, height: 1, color: c.accent),
                const SizedBox(width: NayaSpace.md),
                TechLabel('Yayın', color: c.accent),
              ],
            ),
            const SizedBox(height: NayaSpace.md),
            Text(
              title,
              style: context.text.display.copyWith(
                fontSize: narrow ? 34 : 48,
                height: 1.04,
                letterSpacing: narrow ? -0.9 : -1.6,
                fontWeight: FontWeight.w600,
              ),
            ),
            if (pm != null && pm.title.isNotEmpty && pm.title != title) ...[
              const SizedBox(height: NayaSpace.xs),
              Text(
                pm.title,
                style: context.text.title.copyWith(color: c.textSecondary),
              ),
            ],
            const SizedBox(height: NayaSpace.md),
            Text(
              ['${content.dmCodes.length} veri modülü', ?pm?.code].join(' · '),
              style: context.text.mono.copyWith(
                fontSize: 11,
                color: c.textMuted,
              ),
            ),
            const SizedBox(height: NayaSpace.lg),
            Text(
              'Bu pakette 3D model ve arıza bulma modülü yok; içerik kitap '
              'olarak gösteriliyor. Soru sormak için sohbeti kullan.',
              style: context.text.body.copyWith(color: c.textSecondary),
            ),
            const SizedBox(height: NayaSpace.xxl),
            if (pm != null)
              for (final entry in pm.entries)
                _Entry(
                  entry,
                  depth: 0,
                  content: content,
                  onOpenModule: onOpenModule,
                ),
            if (rest.isNotEmpty) ...[
              if (pm != null) ...[
                const SizedBox(height: NayaSpace.lg),
                const _EntryTitle('Yayında geçmeyenler', depth: 0),
              ],
              for (final code in rest)
                _ModuleRow(
                  code: code,
                  content: content,
                  onOpenModule: onOpenModule,
                ),
            ],
          ],
        ),
      ),
    );
  }
}

/// PM bölümü: başlığı, DM'leri ve alt bölümleri.
class _Entry extends StatelessWidget {
  const _Entry(
    this.entry, {
    required this.depth,
    required this.content,
    required this.onOpenModule,
  });

  final PmEntry entry;
  final int depth;
  final ProductContent content;
  final ValueChanged<String> onOpenModule;

  @override
  Widget build(BuildContext context) => Padding(
    // Alt bölümler içeriden başlar; derinlik ekranı daraltmasın diye sınırlı.
    padding: EdgeInsets.only(left: depth == 0 ? 0 : NayaSpace.lg),
    child: Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        if (entry.title.isNotEmpty) _EntryTitle(entry.title, depth: depth),
        for (final ref in entry.dmRefs)
          _ModuleRow(
            code: '${ref.code}',
            title: ref.title,
            content: content,
            onOpenModule: onOpenModule,
          ),
        for (final child in entry.children)
          _Entry(
            child,
            depth: depth + 1,
            content: content,
            onOpenModule: onOpenModule,
          ),
      ],
    ),
  );
}

class _EntryTitle extends StatelessWidget {
  const _EntryTitle(this.title, {required this.depth});

  final String title;
  final int depth;

  @override
  Widget build(BuildContext context) {
    final c = context.colors;
    return Padding(
      padding: EdgeInsets.only(
        top: depth == 0 ? NayaSpace.lg : NayaSpace.sm,
        bottom: NayaSpace.sm,
      ),
      child: Text(
        title,
        style: depth == 0
            ? context.text.heading.copyWith(color: c.text)
            : context.text.body.copyWith(
                color: c.text,
                fontWeight: FontWeight.w600,
              ),
      ),
    );
  }
}

/// Bir DM satırı. PM başlık vermediyse DM'in kendi başlığı okunur.
class _ModuleRow extends ConsumerWidget {
  const _ModuleRow({
    required this.code,
    required this.content,
    required this.onOpenModule,
    this.title,
  });

  final String code;
  final String? title;
  final ProductContent content;
  final ValueChanged<String> onOpenModule;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final c = context.colors;
    final available = content.dmPath(code) != null;
    final name = switch (title) {
      final t? when t.isNotEmpty => t,
      _ when !available => code,
      _ => switch (ref.watch(
        dataModuleProvider((productId: content.productId, dmc: code)),
      )) {
        AsyncData(:final value) => value.techName,
        AsyncError() => code,
        _ => '…',
      },
    };
    return Padding(
      padding: const EdgeInsets.only(bottom: NayaSpace.sm),
      child: Panel(
        padding: EdgeInsets.zero,
        child: InkWell(
          onTap: available ? () => onOpenModule(code) : null,
          child: Padding(
            padding: const EdgeInsets.symmetric(
              horizontal: NayaSpace.lg,
              vertical: NayaSpace.md,
            ),
            child: Row(
              children: [
                Icon(Icons.description_outlined, size: 18, color: c.platinum),
                const SizedBox(width: NayaSpace.md),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        name,
                        style: context.text.body.copyWith(
                          color: available ? c.text : c.textMuted,
                        ),
                      ),
                      Text(
                        available ? code : '$code · bu dosyada yok',
                        overflow: TextOverflow.ellipsis,
                        style: context.text.mono.copyWith(
                          fontSize: 11,
                          color: c.textMuted,
                        ),
                      ),
                    ],
                  ),
                ),
                if (available)
                  Icon(Icons.chevron_right, size: 18, color: c.textMuted),
              ],
            ),
          ),
        ),
      ),
    );
  }
}
