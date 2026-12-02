import '../../shared/utils/turkish_text.dart';

/// Ürün kategorisi; kartlardaki çizimi ve varsayılan kamerayı belirler.
enum ProductCategory {
  car,
  bicycle,
  tank,
  aircraft;

  /// Manifestteki `product.category`. Tanınmayan kategori (içe aktarılan
  /// dosyalar) şimdilik araba çizimiyle gösterilir; genel bir çizim 5C'de.
  static ProductCategory fromName(String? name) => values.firstWhere(
    (c) => c.name == name,
    orElse: () => ProductCategory.car,
  );
}

/// Kütüphanede görünen bir ürün (şablon ya da kullanıcı dosyası).
class Product {
  const Product({
    required this.id,
    required this.title,
    required this.subtitle,
    required this.category,
    required this.partCount,
    required this.faultCount,
    required this.moduleCount,
    this.key,
    this.isTemplate = true,
    this.isImported = false,
    this.modelPath,
    this.credits = const [],
    this.version,
  });

  /// `/api/library` cevabındaki bir öğe.
  factory Product.fromJson(Map<String, Object?> json) {
    final model = json['model'];
    final hasModel = json['hasModel'] == true;
    return Product(
      id: json['id']! as String,
      key: json['key'] as String?,
      title: json['title']! as String,
      subtitle: json['subtitle'] as String? ?? '',
      category: ProductCategory.fromName(json['category'] as String?),
      partCount: (json['partCount'] as num?)?.toInt() ?? 0,
      faultCount: (json['faultCount'] as num?)?.toInt() ?? 0,
      moduleCount: (json['moduleCount'] as num?)?.toInt() ?? 0,
      isTemplate: json['isTemplate'] == true,
      isImported: json['kind'] == 'imported',
      modelPath: hasModel && model is Map ? model['main'] as String? : null,
      version: json['version'] as String?,
      credits: [
        for (final credit in json['credits'] as List<Object?>? ?? const [])
          if (credit is Map<String, Object?>) Credit.fromJson(credit),
      ],
    );
  }

  /// Kütüphanedeki kimlik; adreste görünür (`/urun/<id>`).
  final String id;

  /// Manifestteki kimlik (`bisiklet-dag`); şablonun sunucudaki kimliği
  /// değişse de aynı kalır.
  final String? key;
  final String title;
  final String subtitle;
  final ProductCategory category;
  final int partCount;
  final int faultCount;

  /// S1000D veri modülü (DM) sayısı.
  final int moduleCount;
  final bool isTemplate;

  /// Dışarıdan zip olarak içe aktarılmış S1000D paketi. Modeli sistem
  /// ağacından üretilmiş şematik kutular; gerçek geometri yok.
  final bool isImported;

  /// Çalışma alanında 3D model yerine kitap mı gösterilir? İçe aktarılan
  /// pakette arıza da yoksa şematik kutular bir şey anlatmaz; içerik okunur.
  /// Sohbet yine yanında.
  bool get showsBook => isImported && faultCount == 0;

  /// `.naya` içindeki 3D model (`model/product.glb`); modeli yoksa null.
  final String? modelPath;

  /// Model ve görseller için atıflar (CC BY).
  final List<Credit> credits;

  /// Dosyanın sürümü (özetinin başı). Kayıt adreslerine `?v=` olarak
  /// eklenir; sunucu o adresleri uzun süre önbellekte tutturur. Eski sunucu
  /// göndermezse null, adres sürümsüz kalır.
  final String? version;

  /// Gerçek modelin render'ı. Yoksa kartta teknik çizim gösterilir.
  String? get thumbnail => _thumbnails[key];

  static const _thumbnails = {
    'bisiklet-dag': 'assets/templates/bisiklet.webp',
    'toyota-corolla-e100': 'assets/templates/corolla.webp',
    'leopard-2a6': 'assets/templates/leopard2.webp',
    'f-16d-block-60': 'assets/templates/f16.webp',
  };

  /// Başlıkta ya da açıklamada [query] geçiyor mu; büyük/küçük harf önemsiz.
  bool matches(String query) {
    final needle = turkishLowerCase(query.trim());
    return turkishLowerCase('$title $subtitle').contains(needle);
  }
}

class Credit {
  const Credit({required this.author, required this.license, this.source});

  factory Credit.fromJson(Map<String, Object?> json) => Credit(
    author: json['author'] as String? ?? '',
    license: json['license'] as String? ?? '',
    source: json['source'] as String?,
  );

  final String author;
  final String license;
  final String? source;
}
