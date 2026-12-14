import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:naya_s1000d/naya_s1000d.dart';

import '../../entities/product/product_content.dart';
import '../../shared/ui/blueprint_backdrop.dart';
import '../../shared/ui/components.dart';
import '../../shared/ui/theme.dart';
import '../../shared/ui/tokens.dart';
import '../../shared/utils/turkish_text.dart';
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
              _ModuleList(
                rows: [for (final code in rest) (code: code, title: null)],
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
        _ModuleList(
          rows: [
            for (final ref in entry.dmRefs)
              (code: '${ref.code}', title: ref.title),
          ],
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

typedef _ModuleRef = ({String code, String? title});

/// DM satırları. Aynı adı taşıyan DM'ler (örneğin üç ayrı "Bicycle")
/// tek bir açılır grupta toplanır; grubun içinde her biri bilgi adıyla
/// (`infoName`) ya da sırasıyla okunur. Adı henüz yüklenmeyen DM tek
/// satır olarak durur, ad gelince grubuna katılır.
class _ModuleList extends ConsumerWidget {
  const _ModuleList({
    required this.rows,
    required this.content,
    required this.onOpenModule,
  });

  final List<_ModuleRef> rows;
  final ProductContent content;
  final ValueChanged<String> onOpenModule;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final groups = <String, List<_ModuleRef>>{};
    final order = <Object>[];
    for (final (i, row) in rows.indexed) {
      final name = _moduleName(ref, content, row);
      if (name == null) {
        order.add((index: i, row: row));
        continue;
      }
      final key = turkishLowerCase(name.trim());
      final group = groups[key];
      if (group == null) {
        groups[key] = [row];
        order.add(key);
      } else {
        group.add(row);
      }
    }
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        for (final item in order)
          switch (item) {
            final String key when groups[key]!.length > 1 => _ModuleGroup(
              // Yüklenen DM grubuna katılınca açık grup kapanmasın.
              key: ValueKey('grup:$key'),
              name: _moduleName(ref, content, groups[key]!.first)!,
              rows: groups[key]!,
              content: content,
              onOpenModule: onOpenModule,
            ),
            // Aynı DM listede iki kez geçebilir; anahtar adla tekil.
            final String key => _ModuleRow(
              key: ValueKey('satır:$key'),
              code: groups[key]!.single.code,
              title: groups[key]!.single.title,
              content: content,
              onOpenModule: onOpenModule,
            ),
            (index: final int i, row: final _ModuleRef row) => _ModuleRow(
              key: ValueKey('yükleniyor:$i'),
              code: row.code,
              title: row.title,
              content: content,
              onOpenModule: onOpenModule,
            ),
            _ => const SizedBox.shrink(),
          },
      ],
    );
  }
}

/// Satırda görünecek ad: PM'in verdiği başlık, yoksa DM'in teknik adı.
/// Dosyada olmayan DM'in adı kodudur. Yüklenirken null.
String? _moduleName(WidgetRef ref, ProductContent content, _ModuleRef row) {
  if (row.title case final t? when t.isNotEmpty) return t;
  if (content.dmPath(row.code) == null) return row.code;
  return switch (ref.watch(
    dataModuleProvider((productId: content.productId, dmc: row.code)),
  )) {
    AsyncData(:final value) => value.techName,
    AsyncError() => row.code,
    _ => null,
  };
}

/// Aynı adlı DM'lerin açılır grubu: başlıkta ad ve sayı, açılınca her DM
/// bilgi adıyla ya da sıra numarasıyla.
class _ModuleGroup extends ConsumerStatefulWidget {
  const _ModuleGroup({
    super.key,
    required this.name,
    required this.rows,
    required this.content,
    required this.onOpenModule,
  });

  final String name;
  final List<_ModuleRef> rows;
  final ProductContent content;
  final ValueChanged<String> onOpenModule;

  @override
  ConsumerState<_ModuleGroup> createState() => _ModuleGroupState();
}

class _ModuleGroupState extends ConsumerState<_ModuleGroup> {
  var _open = false;

  /// Grubun içindeki satırın adı: DM'in bilgi adı (Description, Operation),
  /// yoksa sırası.
  String _label(int index, _ModuleRef row) {
    final content = widget.content;
    if (content.dmPath(row.code) != null) {
      final doc = ref
          .watch(
            dataModuleProvider((productId: content.productId, dmc: row.code)),
          )
          .value;
      final info = doc?.infoName;
      if (info != null && info.trim().isNotEmpty) return '${index + 1}. $info';
    }
    return '${index + 1}. ${widget.name}';
  }

  @override
  Widget build(BuildContext context) {
    final c = context.colors;
    return Padding(
      padding: const EdgeInsets.only(bottom: NayaSpace.sm),
      child: Panel(
        padding: EdgeInsets.zero,
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Semantics(
              button: true,
              expanded: _open,
              child: InkWell(
                onTap: () => setState(() => _open = !_open),
                child: Padding(
                  padding: const EdgeInsets.symmetric(
                    horizontal: NayaSpace.lg,
                    vertical: NayaSpace.md,
                  ),
                  child: Row(
                    children: [
                      Icon(
                        Icons.folder_copy_outlined,
                        size: 18,
                        color: c.platinum,
                      ),
                      const SizedBox(width: NayaSpace.md),
                      Expanded(
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Text(
                              widget.name,
                              style: context.text.body.copyWith(color: c.text),
                            ),
                            Text(
                              '${widget.rows.length} veri modülü',
                              style: context.text.mono.copyWith(
                                fontSize: 11,
                                color: c.textMuted,
                              ),
                            ),
                          ],
                        ),
                      ),
                      AnimatedRotation(
                        turns: _open ? 0.5 : 0,
                        duration: NayaMotion.base,
                        curve: NayaMotion.standard,
                        child: Icon(
                          Icons.expand_more,
                          size: 20,
                          color: c.textMuted,
                        ),
                      ),
                    ],
                  ),
                ),
              ),
            ),
            AnimatedSize(
              duration: NayaMotion.base,
              curve: NayaMotion.standard,
              alignment: Alignment.topCenter,
              child: !_open
                  ? const SizedBox(width: double.infinity)
                  : Column(
                      crossAxisAlignment: CrossAxisAlignment.stretch,
                      children: [
                        Divider(height: 1, thickness: 1, color: c.line),
                        for (final (i, row) in widget.rows.indexed)
                          _GroupItem(
                            key: ValueKey('$i:${row.code}'),
                            label: _label(i, row),
                            code: row.code,
                            available: widget.content.dmPath(row.code) != null,
                            onTap: () => widget.onOpenModule(row.code),
                          ),
                      ],
                    ),
            ),
          ],
        ),
      ),
    );
  }
}

/// Grubun içindeki DM: içeriden başlayan, ince ayraçlı satır.
class _GroupItem extends StatelessWidget {
  const _GroupItem({
    super.key,
    required this.label,
    required this.code,
    required this.available,
    required this.onTap,
  });

  final String label;
  final String code;
  final bool available;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final c = context.colors;
    return InkWell(
      onTap: available ? onTap : null,
      child: Padding(
        padding: const EdgeInsets.fromLTRB(
          NayaSpace.lg + 18 + NayaSpace.md,
          NayaSpace.md,
          NayaSpace.lg,
          NayaSpace.md,
        ),
        child: Row(
          children: [
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    label,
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
    );
  }
}

/// Bir DM satırı. PM başlık vermediyse DM'in kendi başlığı okunur.
class _ModuleRow extends ConsumerWidget {
  const _ModuleRow({
    super.key,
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
