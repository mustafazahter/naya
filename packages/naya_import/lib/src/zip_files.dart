import 'dart:typed_data';

import 'package:archive/archive.dart';

import 'import_exception.dart';

/// Zip içindeki S1000D dosyaları ve atlananlar.
class ZipFiles {
  const ZipFiles(this.files, this.skipped);

  /// Dosya adı (klasörsüz) → içerik.
  final Map<String, Uint8List> files;

  /// S1000D dosyası olmadığı ya da aynı adla ikinci kez geçtiği için
  /// alınmayanlar, zip içindeki yollarıyla (iç zip'tekiler `dış.zip/iç/yol`).
  final List<String> skipped;
}

/// Zip'i açar ve S1000D dosyalarını (`DMC-`, `PMC-`, `DML-`, `ICN-`)
/// klasörlerinden bağımsız olarak toplar. İçindeki zip'ler bir seviye
/// açılır: S1000D'nin resmi dağıtımı (`S1000D Issue 7.zip`) örnek verileri
/// iç zip'lerde, yanında da standardın PDF'iyle veriyor.
///
/// Dışarıdan gelen dosya olduğu için sınırlıdır: en çok [maxFiles] kayıt
/// (iç zip'lerdekiler dahil), alınacak dosyalar ve açılacak iç zip'ler
/// açılmış halde toplam [maxBytes], her biri en çok [maxEntryBytes].
/// S1000D olmayan dosyalar (PDF gibi) hiç açılmadan atlanır, sınıra
/// sayılmaz. Deflate 1000'e 1'e yakın sıkıştırabildiği için boyutlara açmadan
/// önce başlıktan bakılır; toplam sınır, oluşacak `.naya`'nın sınırının
/// (50 MB) iki katı, içerik bellekte birkaç kez tutuluyor.
ZipFiles readZip(
  List<int> bytes, {
  int maxFiles = 5000,
  int maxBytes = 100 * 1024 * 1024,
  int maxEntryBytes = 50 * 1024 * 1024,
}) {
  final outer = _decode(bytes, null);
  final reader = _Reader(maxFiles, maxBytes, maxEntryBytes);
  reader.count(outer);

  final nested = <ArchiveFile>[];
  for (final entry in _sorted(outer)) {
    if (_isZip(entry.name) && !_hidden(entry)) {
      reader.reserve(entry, entry.name);
      nested.add(entry);
    } else {
      reader.take(entry, entry.name);
    }
  }
  // İç zip'ler sırayla açılır ve işi bitince bellekten bırakılır; hepsi
  // aynı anda açık tutulunca sunucunun belleği zorlanıyordu.
  for (final zip in nested) {
    final path = zip.name;
    final inner = _decode(reader.content(zip, path), path);
    reader.count(inner);
    for (final entry in _sorted(inner)) {
      // Daha derindeki zip'ler açılmaz, atlananlara yazılır.
      reader.take(entry, '$path/${entry.name}');
    }
    zip.clear();
  }
  return ZipFiles(reader.files, reader.skipped);
}

class _Reader {
  _Reader(this.maxFiles, this.maxBytes, this.maxEntryBytes);

  final int maxFiles;
  final int maxBytes;
  final int maxEntryBytes;
  final files = <String, Uint8List>{};
  final skipped = <String>[];
  var _entries = 0;
  var _total = 0;

  void count(Archive archive) {
    _entries += archive.where((f) => f.isFile).length;
    if (_entries > maxFiles) {
      throw ImportException(
        'too_many_files',
        'Zip içinde $maxFiles dosyadan fazlası var.',
      );
    }
  }

  /// S1000D dosyasıysa alır, değilse açmadan atlar.
  void take(ArchiveFile entry, String path) {
    final name = _baseName(entry);
    if (_hidden(entry) || !isS1000dFileName(name) || files.containsKey(name)) {
      skipped.add(path);
      return;
    }
    reserve(entry, path);
    files[name] = content(entry, path);
  }

  /// Açmadan önce başlıktaki boyutu sınırlara sayar.
  void reserve(ArchiveFile entry, String path) {
    if (entry.size > maxEntryBytes) {
      throw ImportException(
        'too_large',
        '$path açılınca ${maxEntryBytes ~/ (1024 * 1024)} MB’ı geçiyor.',
      );
    }
    _total += entry.size;
    if (_total > maxBytes) {
      throw ImportException(
        'too_large',
        'Zip açılınca ${maxBytes ~/ (1024 * 1024)} MB’ı geçiyor.',
      );
    }
  }

  /// Bozuk sıkıştırma ya da CRC hatası burada çıkar.
  Uint8List content(ArchiveFile entry, String path) {
    try {
      return entry.content;
    } on Object {
      throw ImportException(
        'invalid_zip',
        'Zip içindeki $path açılamadı; dosya bozuk.',
      );
    }
  }
}

/// [path] iç zip'in yolu; dış zip için null.
Archive _decode(List<int> bytes, String? path) {
  final invalid = ImportException(
    'invalid_zip',
    path == null
        ? 'Zip dosyası açılamadı; bozuk ya da zip değil.'
        : 'Zip içindeki $path açılamadı; bozuk ya da zip değil.',
  );
  // archive paketi zip olmayan baytları hata vermeden boş arşiv sayıyor;
  // imzaya ("PK") kendimiz bakıyoruz.
  if (bytes.length < 4 || bytes[0] != 0x50 || bytes[1] != 0x4B) throw invalid;
  try {
    return ZipDecoder().decodeBytes(bytes);
  } on Object {
    throw invalid;
  }
}

List<ArchiveFile> _sorted(Archive archive) =>
    archive.where((f) => f.isFile).toList()
      ..sort((a, b) => a.name.compareTo(b.name));

/// macOS'un eklediği gizli kopyalar (`__MACOSX/._DMC-...`).
bool _hidden(ArchiveFile entry) =>
    entry.name.startsWith('__MACOSX/') || _baseName(entry).startsWith('._');

/// Klasörsüz dosya adı; Windows'ta yapılmış zip'lerde ayraç `\` olabilir.
String _baseName(ArchiveFile entry) =>
    entry.name.replaceAll(r'\', '/').split('/').last;

bool _isZip(String name) => name.toLowerCase().endsWith('.zip');

/// DM, PM, DML ya da çizim (ICN) dosyası mı?
bool isS1000dFileName(String name) {
  final upper = name.toUpperCase();
  if (upper.startsWith('ICN-')) return upper.contains('.');
  return (upper.startsWith('DMC-') ||
          upper.startsWith('PMC-') ||
          upper.startsWith('DML-')) &&
      upper.endsWith('.XML');
}
