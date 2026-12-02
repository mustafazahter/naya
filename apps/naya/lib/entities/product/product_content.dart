import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:naya_format/naya_format.dart';
import 'package:naya_s1000d/naya_s1000d.dart';

import '../../shared/api/api_client.dart';
import 'product_library.dart';

/// Bir ürünün çalışma alanında kullanılan içeriği: parça haritası, arızalar
/// ve `.naya` içindeki DM ve çizimlerin yolları.
///
/// `.naya`'nın tamamı (model dahil ~8 MB) indirilmez; sunucudan yalnız
/// gereken kayıtlar tek tek alınır.
class ProductContent {
  ProductContent({
    required this.productId,
    required this.parts,
    this.faults,
    this.version,
    this.publication,
    Iterable<String> entryNames = const [],
  }) {
    // Sıralı gezilince aynı DM'in sonraki sayısı (`_002-00`) sonra gelir
    // ve öncekinin yerine geçer.
    final sorted = entryNames.toList()..sort();
    for (final path in sorted) {
      final name = path.split('/').last.toUpperCase();
      if (name.startsWith('DMC-')) {
        _addDm(name, path);
      } else if (name.startsWith('ICN-')) {
        _addIcn(name, path);
      }
    }
  }

  /// `DMC-..._001-00_TR-TR.XML`. Aynı DM birden çok dilde varsa Türkçesi
  /// seçilir; dil aynıysa en yeni sayı kalır.
  void _addDm(String name, String path) {
    final code = name.split('_').first;
    final existing = _dmPaths[code];
    final isTurkish = name.contains('_TR-');
    final existingTurkish =
        existing != null && existing.toUpperCase().contains('_TR-');
    if (existing == null || isTurkish || !existingTurkish) {
      _dmPaths[code] = path;
    }
  }

  /// `ICN-....JPG`. Aynı çizimin birden çok biçimi varsa `Image.network`'ün
  /// açabildiği bir resim (PNG, JPG, WEBP) tercih edilir; SVG gibi diğerleri
  /// yalnız başka seçenek yoksa kalır.
  void _addIcn(String name, String path) {
    final dot = name.lastIndexOf('.');
    final key = dot < 0 ? name : name.substring(0, dot);
    final existing = _icnPaths[key];
    if (existing == null || _isRaster(path) || !_isRaster(existing)) {
      _icnPaths[key] = path;
    }
  }

  static bool _isRaster(String path) {
    final lower = path.toLowerCase();
    return lower.endsWith('.png') ||
        lower.endsWith('.jpg') ||
        lower.endsWith('.jpeg') ||
        lower.endsWith('.webp');
  }

  final String productId;
  final PartsFile parts;
  final FaultsFile? faults;

  /// Ürünün sürümü ([Product.version]); kayıt adresleri bununla kurulur.
  final String? version;

  /// Yayının giriş PM'i (`csdb/PMC-...XML`); manifestte yoksa null.
  final String? publication;

  /// Dosyadaki bütün DM kodları (`DMC-...`), sıralı.
  List<String> get dmCodes => _dmPaths.keys.toList()..sort();

  /// `.naya` içindeki bir kaydın sunucudaki yolu, sürümüyle.
  String entryPath(String path) =>
      productEntryPath(productId, path, version: version);

  final _dmPaths = <String, String>{};
  final _icnPaths = <String, String>{};

  late final Map<String, Part> _byId = {for (final p in parts.parts) p.id: p};

  Part? part(String id) => _byId[id];

  Fault? fault(String id) {
    for (final f in faults?.faults ?? const <Fault>[]) {
      if (f.id == id) return f;
    }
    return null;
  }

  /// `.naya` içindeki DM dosyası; `DMC-` ile ya da onsuz kod alır.
  String? dmPath(String dmc) {
    final code = dmc.toUpperCase().trim();
    return _dmPaths[code.startsWith('DMC-') ? code : 'DMC-$code'];
  }

  /// `.naya` içindeki çizim dosyası (`ICN-...`).
  String? icnPath(String icn) => _icnPaths[icn.toUpperCase()];

  /// Parçayı anlatan tanıtım DM'i (bilgi kodu 040). Önce parçanın kendi alt
  /// sisteminin (`DA1-10`), yoksa sisteminin (`DA1-00`), yoksa ürünün genel
  /// tanıtımı (`D00-00`). SNS'i olmayan parça atasınınkini kullanır.
  String? descriptionFor(String partId) {
    final sns = [
      for (final p in pathTo(partId).reversed)
        if (p.sns != null) p.sns!,
    ].firstOrNull;
    final descriptions = [
      for (final code in _dmPaths.keys)
        if (_infoCode(code)?.startsWith('040') ?? false) code,
    ]..sort();
    // SNS "DA1-10" gibi: sistem ve alt sistem. DMC'de aynı alanlarla
    // karşılaştırılır; düz metin aramak başka sistemin DM'ini de bulurdu.
    final wanted = [
      if (sns?.toUpperCase().split('-') case [final system, final sub, ...])
        (system, sub),
      if (sns?.toUpperCase().split('-') case [final system, ...])
        (system, '00'),
      ('D00', '00'),
    ];
    for (final (system, sub) in wanted) {
      for (final code in descriptions) {
        final parts = code.split('-');
        // Sondan sayılır: ... SİSTEM-ALT-MONTAJ-SÖKME-BİLGİ-YER.
        if (parts[parts.length - 6] == system &&
            parts[parts.length - 5] == sub) {
          return code;
        }
      }
    }
    return null;
  }

  /// `DMC-MODEL-SDC-SYS-SUB-ASSY-DISASSY-INFO-LOC` içinden bilgi kodu.
  static String? _infoCode(String dmc) {
    final parts = dmc.split('-');
    return parts.length >= 9 ? parts[parts.length - 2] : null;
  }

  /// Parçayla ilgili bütün DM'ler: prosedürleri, arızalarının bulma ve
  /// onarım DM'leri ve tanıtımı. Şemalar bunlardan toplanır.
  List<String> modulesAbout(String partId) {
    final part = this.part(partId);
    if (part == null) return const [];
    final codes = <String>{
      ?descriptionFor(partId),
      ...part.procedures.values,
      for (final f in faultsFor(partId)) ...[?f.isolation, ?f.repair],
    };
    return [
      for (final c in codes)
        if (dmPath(c) != null) c,
    ];
  }

  /// Modeldeki bir düğüme dokunulunca kartı açılacak parça.
  ///
  /// Bir düğüme birden çok parça bağlı olabilir: `drive_chain` hem
  /// "Aktarma organları" grubunda hem "Zincir"de. Seçim sırası:
  /// 1. en az düğümü olan parçalar (grup parçaları elenir),
  /// 2. bunlardan diğer adayları en çok kapsayan (`handlebar` → gidon
  ///    ve kumanda, kollar onun çocuğu),
  /// 3. ağaçta daha üstte olan, sonra dosyadaki sıra.
  Part? partForNode(String node) {
    final candidates = partsOnNode(node);
    if (candidates.isEmpty) return null;
    final fewest = candidates
        .map((p) => p.meshNodes.length)
        .reduce((a, b) => a < b ? a : b);
    final narrow = candidates
        .where((p) => p.meshNodes.length == fewest)
        .toList();
    int covered(Part p) =>
        narrow.where((other) => _isAncestor(p.id, other.id)).length;
    narrow.sort((a, b) {
      final byCover = covered(b).compareTo(covered(a));
      if (byCover != 0) return byCover;
      return depth(a.id).compareTo(depth(b.id));
    });
    return narrow.first;
  }

  /// Düğüme bağlı bütün parçalar, dosyadaki sırayla.
  List<Part> partsOnNode(String node) =>
      parts.parts.where((p) => p.meshNodes.contains(node)).toList();

  /// Kartta gösterilecek, aynı düğümdeki diğer parçalar: grup parçaları
  /// (birden çok düğümü olanlar) hariç.
  List<Part> siblingsOnNode(String node, Part shown) => [
    for (final p in partsOnNode(node))
      if (p.id != shown.id && p.meshNodes.length <= shown.meshNodes.length) p,
  ];

  List<Part> childrenOf(String id) =>
      parts.parts.where((p) => p.parent == id).toList();

  /// Kökten parçanın kendisine kadar: Aktarma organları › Zincir.
  List<Part> pathTo(String id) {
    final path = <Part>[];
    for (Part? p = _byId[id]; p != null; p = _byId[p.parent ?? '']) {
      path.insert(0, p);
      if (path.length > parts.parts.length) break;
    }
    return path;
  }

  int depth(String id) => pathTo(id).length - 1;

  /// Parçanın ve alt parçalarının arızaları, en ciddisi önce. Ön frenin
  /// kartında balata ve disk arızaları da görünür.
  List<Fault> faultsFor(String id) {
    final list = [
      for (final f in faults?.faults ?? const <Fault>[])
        if (f.part == id || _isAncestor(id, f.part)) f,
    ];
    list.sort((a, b) => b.severity.compareTo(a.severity));
    return list;
  }

  /// Verilen DM'lerin anlattığı parçalar: prosedürü o DM olan parçalar ve
  /// arıza bulması ya da onarımı o DM olan arızaların parçaları. Parça
  /// kataloğu (IPD) her parçayı anlattığı için, kök sistemler de bütün
  /// sistemi yakacağı için sayılmaz. Dosyadaki sırayla.
  List<Part> partsForModules(Iterable<String> dmcs) {
    final wanted = {for (final d in dmcs) d.split('_').first};
    if (wanted.isEmpty) return const [];
    final ids = <String>{
      for (final p in parts.parts)
        if (p.procedures.values.any(wanted.contains)) p.id,
      for (final f in faults?.faults ?? const <Fault>[])
        if (wanted.contains(f.isolation) || wanted.contains(f.repair)) f.part,
    };
    return [
      for (final p in parts.parts)
        if (ids.contains(p.id) && p.parent != null) p,
    ];
  }

  /// Parçanın düğümlerinin hepsini kapsayan grup parçaları: kapının
  /// kartında kapı kilitleri, cam mekanizmaları ve fitiller. Yalnız aynı
  /// üst montajın altındaki kardeşler sayılır; kök sistemler ve başka
  /// dallardaki büyük gruplar (motor, yakıt) her parçaya arıza yağdırmasın.
  List<Part> groupsCovering(String id) {
    final part = _byId[id];
    final parent = part?.parent;
    if (part == null || parent == null || part.meshNodes.isEmpty) {
      return const [];
    }
    return [
      for (final p in parts.parts)
        if (p.id != id &&
            p.parent == parent &&
            p.meshNodes.length > part.meshNodes.length &&
            part.meshNodes.every(p.meshNodes.contains))
          p,
    ];
  }

  /// Kartta gösterilecek arızalar: parçanın ve alt parçalarının
  /// arızalarına, parçayı kapsayan grup parçalarının kendi arızaları
  /// katılır. Kapıya dokunan kişi kilit ve cam arızalarını da görür. En
  /// ciddisi önce.
  List<Fault> cardFaults(String id) {
    final groups = {for (final g in groupsCovering(id)) g.id};
    final seen = <String>{};
    final list = [
      for (final f in [
        ...faultsFor(id),
        for (final f in faults?.faults ?? const <Fault>[])
          if (groups.contains(f.part)) f,
      ])
        if (seen.add(f.id)) f,
    ];
    list.sort((a, b) => b.severity.compareTo(a.severity));
    return list;
  }

  /// Arızaların belirtileri; sohbette öneri olarak gösteriliyor.
  List<Symptom> get symptoms => faults?.symptoms ?? const [];

  String symptomText(String id) {
    for (final s in symptoms) {
      if (s.id == id) return s.text;
    }
    return id;
  }

  /// Modeldeki düğümün ekranda görünecek adı.
  String nodeLabel(String node) => partForNode(node)?.name ?? node;

  /// [ancestor], [id]'nin üst montajlarından biri mi?
  bool _isAncestor(String ancestor, String id) {
    var current = _byId[id]?.parent;
    var guard = 0;
    while (current != null && guard++ < parts.parts.length) {
      if (current == ancestor) return true;
      current = _byId[current]?.parent;
    }
    return false;
  }
}

/// `.naya` içindeki bir kaydın sunucudaki adresi: çizimler, model.
Uri productEntryUri(
  ApiClient api,
  String productId,
  String path, {
  String? version,
}) => api.uri(productEntryPath(productId, path, version: version));

/// Kayıt adresinin yolu. Dosya adındaki `#`, `?` gibi işaretler adresi
/// bozmasın diye her parça ayrı kodlanır; sunucu bir kez çözer.
///
/// [version] ([Product.version]) verilirse `?v=` olarak eklenir; sunucu o
/// adresi bir yıl `immutable` önbellekletir. Dosya güncellenince sürüm,
/// dolayısıyla adres de değişir; eski önbellek yanlış içerik vermez.
String productEntryPath(String productId, String path, {String? version}) {
  final encoded = path.split('/').map(Uri.encodeComponent).join('/');
  final query = version == null
      ? ''
      : '?v=${Uri.encodeQueryComponent(version)}';
  return '/api/library/$productId/entries/$encoded$query';
}

/// Ürünün parça haritası ve arızaları. `naya.json`'daki bütünlük listesi
/// dosyadaki bütün kayıtların adını verdiği için DM'ler ayrıca listelenmez.
final productContentProvider = FutureProvider.family<ProductContent, String>((
  ref,
  productId,
) async {
  final api = ref.watch(apiClientProvider);
  // Sürüm kütüphaneden; kütüphane yenilense de içerik yeniden istenmesin
  // diye `read`. Ürün kütüphanede yoksa adresler sürümsüz.
  // Kütüphane gelmezse içerik yine açılsın, sürümsüz (kısa önbellek).
  String? version;
  try {
    final library = await ref.read(productLibraryProvider.future);
    version = library.byId(productId)?.version;
  } on Object {
    version = null;
  }
  String entry(String path) =>
      productEntryPath(productId, path, version: version);
  final (manifest, parts, faults) = await (
    api.getJson(entry('naya.json')),
    api.getJson(entry('map/parts.json')),
    _optional(api.getJson(entry('map/faults.json'))),
  ).wait;
  final integrity = manifest['integrity'];
  final files = integrity is Map ? integrity['files'] : null;
  final s1000d = manifest['s1000d'];
  return ProductContent(
    publication: s1000d is Map ? s1000d['entry'] as String? : null,
    productId: productId,
    parts: PartsFile.fromJson(parts),
    faults: faults == null ? null : FaultsFile.fromJson(faults),
    version: version,
    entryNames: files is Map ? files.keys.cast<String>() : const [],
  );
}, retry: (_, _) => null);

/// Okuyucuda açılacak DM.
final dataModuleProvider =
    FutureProvider.family<DmDocument, ({String productId, String dmc})>((
      ref,
      key,
    ) async {
      final content = await ref.watch(
        productContentProvider(key.productId).future,
      );
      final path = content.dmPath(key.dmc);
      if (path == null) {
        throw ApiException(404, 'not_found', '${key.dmc} bu dosyada yok.');
      }
      final xml = await ref
          .watch(apiClientProvider)
          .getText(content.entryPath(path));
      return DmDocument.parse(xml, file: path);
    }, retry: (_, _) => null);

/// Harita dosyası isteğe bağlı; yoksa null.
Future<Map<String, Object?>?> _optional(
  Future<Map<String, Object?>> request,
) async {
  try {
    return await request;
  } on ApiException catch (e) {
    if (e.isNotFound) return null;
    rethrow;
  }
}

/// Ürünün yayını (PM): kitabın içindekiler. PM yoksa ya da okunamazsa null;
/// kitap sayfası o zaman DM'leri düz liste gösterir.
final publicationProvider = FutureProvider.family<PublicationModule?, String>((
  ref,
  productId,
) async {
  final content = await ref.watch(productContentProvider(productId).future);
  final path = content.publication;
  if (path == null) return null;
  try {
    final xml = await ref
        .watch(apiClientProvider)
        .getText(content.entryPath(path));
    return PublicationModule.parse(xml, file: path);
  } on S1000dException {
    return null;
  } on ApiException catch (e) {
    // Manifestteki PM dosyada yoksa kitap DM'leri düz listeler; ağ hatası
    // ise sayfa "Yeniden dene" gösterir.
    if (e.isNotFound) return null;
    rethrow;
  }
}, retry: (_, _) => null);
