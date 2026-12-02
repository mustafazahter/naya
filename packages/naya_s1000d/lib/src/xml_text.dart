import 'package:xml/xml.dart';

/// Kelimenin ortasında durabilen elemanlar: "H2O", "zincir'in", "zinciri".
/// `verbatimText` cümle içindeki kod: `"-s x"` tırnağına yapışık kalmalı.
const _inlineElements = {
  'emphasis',
  'subScript',
  'superScript',
  'verbatimText',
};

/// Bir elemanın metni; boşluklar tek boşluğa indirilir.
///
/// [skip] içindeki alt elemanların metni alınmaz (örneğin bir adımın metnini
/// alırken iç adımlar ayrıca işleniyorsa).
String textOf(XmlNode node, {Set<String> skip = const {}}) =>
    _text([node], skip: skip, root: node);

/// [textOf]'un sıralı düğümler için hali: paragrafın bir parçası gibi.
String textOfNodes(Iterable<XmlNode> nodes, {Set<String> skip = const {}}) =>
    _text(nodes, skip: skip);

String _text(
  Iterable<XmlNode> nodes, {
  Set<String> skip = const {},
  XmlNode? root,
}) {
  final buffer = StringBuffer();
  void walk(XmlNode n) {
    if (n is XmlText || n is XmlCDATA) {
      buffer.write(n.value);
    } else if (n is XmlElement) {
      if (n != root && skip.contains(n.name.local)) return;
      n.children.forEach(walk);
      // Blok elemanlar arasına boşluk koy; "Adım 1" ile "Adım 2" yapışmasın.
      if (!_inlineElements.contains(n.name.local)) buffer.write(' ');
    }
  }

  nodes.forEach(walk);
  return buffer
      .toString()
      .replaceAll(RegExp(r'\s+'), ' ')
      // Satır içi elemandan sonra eklenen boşluk noktalamadan önce kalmasın:
      // "<emphasis>zincir</emphasis>." → "zincir ." değil "zincir."
      .replaceAllMapped(RegExp(r' ([.,;:!?)])'), (m) => m[1]!)
      .trim();
}

/// İlk [name] çocuğu ya da torunu.
XmlElement? firstDescendant(XmlElement e, String name) =>
    e.findAllElements(name).firstOrNull;

/// Doğrudan çocuklar içinde [name] adlı olanlar.
Iterable<XmlElement> elementsNamed(XmlElement e, String name) =>
    e.childElements.where((c) => c.name.local == name);

/// Elemanın metni; eleman yoksa null.
String? optionalText(XmlElement? e) => e == null ? null : textOf(e);

/// Elemanların [name] özniteliği; özniteliği olmayanlar atlanır, aynı değer
/// bir kez yazılır.
List<String> attributeValues(Iterable<XmlElement> elements, String name) {
  final values = <String>{};
  for (final e in elements) {
    final value = e.getAttribute(name);
    if (value != null) values.add(value);
  }
  return values.toList();
}
