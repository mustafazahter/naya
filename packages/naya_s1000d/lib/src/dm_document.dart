import 'package:xml/xml.dart';

import 'data_module.dart';
import 'dm_code.dart';
import 'errors.dart';
import 'ipd.dart';
import 'xml_text.dart';

/// Bir DM'in ekranda okunacak hali: ön koşullar, adımlar, uyarılar,
/// çizimler ve başka DM'lere başvurular.
///
/// [DataModule.chunks] arama için metni düzleştirir; bu sınıf yapıyı korur.
/// Uygulamadaki DM okuyucu bunu çizer.
///
/// ```dart
/// final doc = DmDocument.parse(xml);
/// for (final block in doc.blocks) { ... }
/// ```
class DmDocument {
  DmDocument._({
    required this.module,
    required this.requirements,
    required this.blocks,
    required this.closing,
  });

  /// Bozuk XML ya da DM olmayan belgede [S1000dException] fırlatır.
  factory DmDocument.parse(String xml, {String? file}) {
    final module = DataModule.parse(xml, file: file);
    final content = XmlDocument.parse(xml).rootElement.getElement('content');
    final body = DataModule.bodyOf(content);
    // Issue 4.1+: uyarı ve dikkatler içeriğin başında ayrı bir listede
    // durur; okuyucu onları en üstte gösterir.
    final warnings = content?.getElement('warningsAndCautions');
    final leading = warnings == null ? <DmBlock>[] : _Blocks().read(warnings);
    if (body == null) {
      return DmDocument._(
        module: module,
        requirements: null,
        blocks: leading,
        closing: const [],
      );
    }
    final doc = switch (body.name.local) {
      'procedure' => _procedure(module, body),
      'faultIsolation' => _faultIsolation(module, body),
      'illustratedPartsCatalog' => DmDocument._(
        module: module,
        requirements: null,
        blocks: [DmCatalog(module.ipdItems)],
        closing: const [],
      ),
      _ => DmDocument._(
        module: module,
        requirements: null,
        blocks: _Blocks().read(body),
        closing: const [],
      ),
    };
    if (leading.isEmpty) return doc;
    return DmDocument._(
      module: module,
      requirements: doc.requirements,
      blocks: [...leading, ...doc.blocks],
      closing: doc.closing,
    );
  }

  /// Kod, başlık, dil gibi bilgiler.
  final DataModule module;

  DmCode get code => module.code;
  String get techName => module.techName;
  String? get infoName => module.infoName;

  /// `procedure`, `faultIsolation`, `description`, `illustratedPartsCatalog`.
  String get contentType => module.contentType;

  /// Başlamadan önce gerekenler; tanım DM'lerinde yok.
  final DmRequirements? requirements;
  final List<DmBlock> blocks;

  /// İş bitince yapılacaklar, çoğunlukla "sonraki işlem" başvurusu.
  final List<DmBlock> closing;

  static DmDocument _procedure(DataModule module, XmlElement body) {
    final main = body.getElement('mainProcedure');
    final close = body.getElement('closeRqmts');
    return DmDocument._(
      module: module,
      requirements: _requirements(body.getElement('preliminaryRqmts')),
      blocks: [..._commonInfo(body), if (main != null) ..._Blocks().read(main)],
      closing: close == null ? const [] : _conditions(close),
    );
  }

  /// Prosedürün başındaki genel bilgi (`commonInfo`), başlıklı bir bölüm
  /// olarak.
  static List<DmBlock> _commonInfo(XmlElement body) {
    final common = body.getElement('commonInfo');
    if (common == null) return const [];
    final blocks = _Blocks().read(common);
    if (blocks.isEmpty) return const [];
    final title = optionalText(common.getElement('title')) ?? 'Genel bilgi';
    return [DmSection(title, blocks)];
  }

  static DmDocument _faultIsolation(DataModule module, XmlElement body) {
    final blocks = <DmBlock>[..._commonInfo(body)];
    DmRequirements? requirements;
    final closing = <DmBlock>[];
    for (final procedure in body.findAllElements('faultIsolationProcedure')) {
      final descr = procedure.getElement('faultDescr');
      if (descr != null) {
        final text = textOf(descr);
        if (text.isNotEmpty) {
          blocks.add(DmSection('Arıza', [DmParagraph(DmText(text))]));
        }
      }
      final isolation = procedure.getElement('isolationProcedure');
      if (isolation == null) continue;
      requirements ??= _requirements(isolation.getElement('preliminaryRqmts'));
      final main = isolation.getElement('isolationMainProcedure');
      if (main != null) blocks.add(DmIsolation(_isolation(main)));
      final close = isolation.getElement('closeRqmts');
      if (close != null) closing.addAll(_conditions(close));
    }
    return DmDocument._(
      module: module,
      requirements: requirements,
      blocks: blocks,
      closing: closing,
    );
  }

  /// Arıza bulma adımları sırayla numaralanır; sonuçlar numarasız.
  static List<DmBlock> _isolation(XmlElement main) {
    final elements = [
      for (final e in main.childElements)
        if (e.name.local == 'isolationStep' ||
            e.name.local == 'isolationProcedureEnd')
          e,
    ];
    // Kimliği olmayan adıma sırasıyla kimlik verilir. Cevabı olmayan adımın
    // tek seçeneği "devam": yapılınca bir sonrakine geçilir.
    final ids = [
      for (final (i, e) in elements.indexed)
        e.getAttribute('id') ?? 'blok-${i + 1}',
    ];
    final blocks = <DmBlock>[];
    var n = 0;
    for (final (i, e) in elements.indexed) {
      final actions = elementsNamed(e, 'action');
      if (e.name.local == 'isolationProcedureEnd') {
        blocks.add(
          DmIsolationEnd(
            id: ids[i],
            text: actions.isEmpty ? _text(e) : _joined(actions),
          ),
        );
        continue;
      }
      n++;
      var choices = _choices(e.getElement('isolationStepAnswer'));
      if (choices.isEmpty && i + 1 < elements.length) {
        choices = [DmChoice(DmAnswerKind.next, '', ids[i + 1])];
      }
      blocks.add(
        DmIsolationStep(
          id: ids[i],
          number: '$n',
          action: _joined(actions),
          question: _text(e.getElement('isolationStepQuestion')),
          choices: choices,
          notes: _Blocks().read(e).whereType<DmAdmonition>().toList(),
        ),
      );
    }
    return blocks;
  }

  /// Birden çok `action`: metinler alt alta, başvurular birlikte.
  static DmText _joined(Iterable<XmlElement> elements) {
    final texts = [for (final e in elements) _text(e)];
    return DmText(
      texts.map((t) => t.text).where((t) => t.isNotEmpty).join('\n'),
      refs: [for (final t in texts) ...t.refs],
    );
  }

  /// Evet/hayır ya da çoktan seçmeli cevap (`listOfChoices`).
  static List<DmChoice> _choices(XmlElement? answer) {
    if (answer == null) return const [];
    final yesNo = answer.getElement('yesNoAnswer');
    if (yesNo != null) {
      return [
        for (final (name, kind) in [
          ('yesAnswer', DmAnswerKind.yes),
          ('noAnswer', DmAnswerKind.no),
        ])
          if (yesNo.getElement(name) case final e?)
            DmChoice(kind, '', e.getAttribute('nextActionRefId')),
      ];
    }
    return [
      for (final choice in answer.findAllElements('choice'))
        DmChoice(
          DmAnswerKind.choice,
          textOf(choice),
          choice.getAttribute('nextActionRefId'),
        ),
    ];
  }

  static DmRequirements? _requirements(XmlElement? pre) {
    if (pre == null) return null;
    final requirements = DmRequirements(
      conditions: [
        for (final block in _conditions(
          pre.getElement('reqCondGroup') ?? XmlElement(XmlName('empty')),
        ))
          if (block is DmParagraph) block.text,
      ],
      equipment: _items(pre, 'supportEquipDescr'),
      supplies: _items(pre, 'supplyDescr'),
      spares: _items(pre, 'spareDescr'),
      safety: [
        for (final safety in pre.findAllElements('safetyRqmts'))
          ..._Blocks().read(safety).whereType<DmAdmonition>(),
      ],
    );
    return requirements.isEmpty ? null : requirements;
  }

  static List<DmItem> _items(XmlElement pre, String name) => [
    for (final e in pre.findAllElements(name))
      DmItem(
        name: optionalText(e.getElement('name')) ?? textOf(e),
        partNumber: optionalText(firstDescendant(e, 'partNumber')),
        manufacturerCode: optionalText(firstDescendant(e, 'manufacturerCode')),
        quantity: optionalText(e.getElement('reqQuantity')),
        unit: e.getElement('reqQuantity')?.getAttribute('unitOfMeasure'),
      ),
  ];

  /// `reqCondGroup` içindeki koşullar; `reqCondDm` başvurusuyla birlikte.
  static List<DmBlock> _conditions(XmlElement group) => [
    for (final e in group.descendantElements)
      if (e.name.local == 'reqCondNoRef' ||
          e.name.local == 'reqCondDm' ||
          e.name.local == 'reqCondExternalPub')
        DmParagraph(_text(e)),
  ];

  static DmText _text(XmlElement? e) {
    if (e == null) return const DmText('');
    return DmText(
      textOf(e, skip: const {'dmRef'}),
      refs: [for (final ref in e.findAllElements('dmCode')) _code(ref)]
          .whereType<DmCode>()
          .toList(),
    );
  }

  static DmCode? _code(XmlElement e) {
    try {
      return DmCode.fromElement(e);
    } on S1000dException {
      return null;
    }
  }
}

/// Başlamadan önce gerekenler.
class DmRequirements {
  const DmRequirements({
    this.conditions = const [],
    this.equipment = const [],
    this.supplies = const [],
    this.spares = const [],
    this.safety = const [],
  });

  final List<DmText> conditions;

  /// Aletler ve test cihazları.
  final List<DmItem> equipment;

  /// Sarf malzemesi: yağ, temizleyici.
  final List<DmItem> supplies;

  /// Yedek parçalar.
  final List<DmItem> spares;
  final List<DmAdmonition> safety;

  bool get isEmpty =>
      conditions.isEmpty &&
      equipment.isEmpty &&
      supplies.isEmpty &&
      spares.isEmpty &&
      safety.isEmpty;
}

class DmItem {
  const DmItem({
    required this.name,
    this.partNumber,
    this.manufacturerCode,
    this.quantity,
    this.unit,
  });

  final String name;
  final String? partNumber;

  /// Üretici (CAGE) kodu; parça numarasıyla birlikte parçayı tanımlar.
  final String? manufacturerCode;
  final String? quantity;
  final String? unit;
}

/// Metin ve içinde geçen DM başvuruları.
class DmText {
  const DmText(this.text, {this.refs = const []});

  final String text;
  final List<DmCode> refs;

  @override
  String toString() => text;
}

/// Okuyucunun çizdiği parçalar.
sealed class DmBlock {
  const DmBlock();
}

class DmParagraph extends DmBlock {
  const DmParagraph(this.text);

  final DmText text;
}

enum DmAdmonitionKind {
  /// Kişiye zarar verebilir.
  warning,

  /// Ürüne zarar verebilir.
  caution,
  note,
}

class DmAdmonition extends DmBlock {
  const DmAdmonition(this.kind, this.paragraphs);

  final DmAdmonitionKind kind;
  final List<String> paragraphs;
}

class DmFigure extends DmBlock {
  const DmFigure(this.title, this.icns);

  final String title;

  /// Çizimlerin ICN'leri (`ICN-...`); dosya adının uzantısız hali.
  final List<String> icns;
}

class DmList extends DmBlock {
  const DmList(this.items, {required this.ordered});

  final List<DmText> items;
  final bool ordered;
}

/// Terim ve açıklaması (`definitionList`): komut seçenekleri, kısaltmalar.
class DmDefinitionList extends DmBlock {
  const DmDefinitionList(this.items);

  final List<DmDefinition> items;
}

class DmDefinition {
  const DmDefinition(this.term, this.blocks);

  final DmText term;

  /// Açıklama; içinde liste ya da kod da olabilir.
  final List<DmBlock> blocks;
}

/// Olduğu gibi gösterilecek metin (`verbatimText`): komut, kod, dosya
/// içeriği. Satır sonları ve girintiler korunur.
class DmVerbatim extends DmBlock {
  const DmVerbatim(this.text);

  final String text;
}

/// Tablo. Hücreler düz metin; birleşik hücreler ayrı ayrı yazılır.
class DmTable extends DmBlock {
  const DmTable({required this.title, required this.head, required this.rows});

  final String title;

  /// Başlık satırları (`thead`); yoksa boş.
  final List<List<String>> head;
  final List<List<String>> rows;
}

/// Tanım DM'lerindeki başlıklı bölüm (`levelledPara`).
class DmSection extends DmBlock {
  const DmSection(this.title, this.blocks);

  final String title;
  final List<DmBlock> blocks;
}

/// Prosedür adımı. İç adımlar [blocks] içinde, numaraları `2.1` gibi.
class DmStep extends DmBlock {
  const DmStep({required this.number, required this.blocks, this.title});

  final String number;
  final String? title;
  final List<DmBlock> blocks;
}

/// Bir arıza bulma işlemi (`faultIsolationProcedure`). Bir DM'de birden
/// çok olabilir; her biri kendi ilk adımından başlayan ayrı bir akıştır.
class DmIsolation extends DmBlock {
  const DmIsolation(this.blocks);

  /// [DmIsolationStep] ve [DmIsolationEnd]'ler, dosyadaki sırayla.
  final List<DmBlock> blocks;
}

/// Arıza bulmada bir soru: yap, bak, cevaba göre ilerle.
class DmIsolationStep extends DmBlock {
  const DmIsolationStep({
    required this.id,
    required this.number,
    required this.action,
    required this.question,
    this.choices = const [],
    this.notes = const [],
  });

  final String id;
  final String number;
  final DmText action;
  final DmText question;
  final List<DmChoice> choices;

  /// Adımın içindeki uyarı, dikkat ve notlar.
  final List<DmAdmonition> notes;
}

enum DmAnswerKind {
  yes,
  no,
  choice,

  /// Sorusu olmayan adım: yapılınca sıradakine geçilir.
  next,
}

/// Bir cevap ve götürdüğü yer: sonraki [DmIsolationStep]'in ya da
/// [DmIsolationEnd]'in `id`'si.
class DmChoice {
  const DmChoice(this.kind, this.label, this.target);

  final DmAnswerKind kind;

  /// Çoktan seçmelide cevabın metni; evet/hayırda boş, etiketi okuyucu
  /// kendi dilinde yazar.
  final String label;
  final String? target;
}

/// Arıza bulmanın vardığı sonuç: ne yapılmalı, hangi DM'le.
class DmIsolationEnd extends DmBlock {
  const DmIsolationEnd({required this.id, required this.text});

  final String id;
  final DmText text;
}

/// Parça kataloğu satırları.
class DmCatalog extends DmBlock {
  const DmCatalog(this.items);

  final List<IpdItem> items;
}

/// Bir elemanın çocuklarını sırayla bloklara çevirir. Tanımadığı ama metni
/// olan elemanlar paragraf olur; okuyucuda hiçbir metin kaybolmaz.
class _Blocks {
  List<DmBlock> read(
    XmlElement parent, {
    String numberPrefix = '',
    _StepCounter? steps,
  }) => readElements(
    parent.childElements,
    numberPrefix: numberPrefix,
    steps: steps,
  );

  /// [steps] verilirse adım numarası onunla sürer: tanınmayan bir
  /// sarmalayıcının içindeki adımlar kardeşlerinin numarasını devam ettirir.
  List<DmBlock> readElements(
    Iterable<XmlElement> elements, {
    String numberPrefix = '',
    _StepCounter? steps,
  }) {
    final blocks = <DmBlock>[];
    final counter = steps ?? _StepCounter();
    for (final e in elements) {
      switch (e.name.local) {
        case 'title' || 'refs' || 'reqCondGroup':
          break;
        case 'para':
          blocks.addAll(_para(e));
        case 'warning':
          blocks.add(_admonition(DmAdmonitionKind.warning, e));
        case 'caution':
          blocks.add(_admonition(DmAdmonitionKind.caution, e));
        case 'note':
          blocks.add(_admonition(DmAdmonitionKind.note, e));
        case 'figure':
          blocks.add(
            DmFigure(
              optionalText(e.getElement('title')) ?? '',
              attributeValues(e.findAllElements('graphic'), 'infoEntityIdent'),
            ),
          );
        case 'randomList' || 'sequentialList':
          blocks.add(_list(e));
        case 'definitionList':
          blocks.add(_definitions(e));
        case 'verbatimText':
          blocks.add(DmVerbatim(_verbatim(e)));
        case 'table':
          blocks.add(_table(e));
        case 'levelledPara' || 'brLevelledPara':
          blocks.add(
            DmSection(optionalText(e.getElement('title')) ?? '', read(e)),
          );
        case 'brPara':
          blocks.addAll(_businessRule(e));
        // İş kuralının kaynağı ve kategori açıklaması her maddede tekrar
        // ediyor; okuyucuda gürültü. Denetim kaydı da okuyucuya değil.
        case 'brRelatedTo' || 'brAudit':
          break;
        case 'proceduralStep':
          final number = '$numberPrefix${++counter.value}';
          final title = optionalText(e.getElement('title'));
          blocks.add(
            DmStep(
              number: number,
              title: title == null || title.isEmpty ? null : title,
              blocks: read(e, numberPrefix: '$number.'),
            ),
          );
        default:
          blocks.addAll(
            _unknown(e, numberPrefix: numberPrefix, steps: counter),
          );
      }
    }
    return blocks;
  }

  /// Tanınmayan eleman. İçinde başlık ya da paragraf gibi yapı varsa
  /// (ve kendi düz metni yoksa) o yapı korunur; yoksa bütün metni tek
  /// paragraf olur. Eskiden her şey düzleşiyor, bölümler tek bir metin
  /// yığınına dönüşüyordu.
  List<DmBlock> _unknown(
    XmlElement e, {
    String numberPrefix = '',
    _StepCounter? steps,
  }) {
    // Koşul grubu (reqCondGroup) okuyucuda atlanıyor; içinde olduğu
    // eleman eskisi gibi düz metin olarak okunur, koşullar kaybolmaz.
    final structured =
        e.childElements.any((k) => _structural.contains(k.name.local)) &&
        !e.childElements.any((k) => k.name.local == 'reqCondGroup') &&
        !e.children.any((n) => n is XmlText && n.value.trim().isNotEmpty);
    if (!structured) {
      final text = DmDocument._text(e);
      return text.text.isEmpty ? const [] : [DmParagraph(text)];
    }
    final title = optionalText(e.getElement('title'));
    final inner = read(e, numberPrefix: numberPrefix, steps: steps);
    if (title == null || title.isEmpty) return inner;
    return [DmSection(title, inner)];
  }

  static const _structural = {
    'title',
    'para',
    'levelledPara',
    'randomList',
    'sequentialList',
    'definitionList',
    'table',
    'figure',
    'note',
    'warning',
    'caution',
    'proceduralStep',
    'brLevelledPara',
    'brPara',
  };

  /// İş kuralı maddesi (`brPara`): karar noktası ve verilen karar, karar
  /// noktasının başlığıyla bir bölüm. İçinde açıklama paragrafları,
  /// "Seçenekler" ve "Karar" listeleri.
  List<DmBlock> _businessRule(XmlElement para) {
    final point = para.getElement('brDecisionPointContent');
    final decision = para.getElement('brDecision');
    final blocks = <DmBlock>[];
    final terms = <DmDefinition>[];
    if (point != null) {
      if (point.getElement('brDecisionPointText') case final t?) {
        blocks.addAll(_textual(t));
      }
      final options = _values(
        point.getElement('brDecisionPointValueGroup'),
        'brDecisionPointValue',
        'brDecisionValueAllowed',
      );
      if (options.isNotEmpty) {
        terms.add(DmDefinition(const DmText('Seçenekler'), [options.single]));
      }
      if (point.getElement('brDecisionPointExplanation') case final x?) {
        blocks.addAll(_textual(x));
      }
    }
    if (decision != null) {
      final made = <DmBlock>[
        // Kararın notu ve başka bir karara başvurusu.
        ...readElements(
          decision.childElements.where(
            (e) => const {'note', 'brDecisionRef'}.contains(e.name.local),
          ),
        ),
        if (decision.getElement('brDecisionText') case final t?) ..._textual(t),
        ..._values(
          decision.getElement('brDecisionValueGroup'),
          'brDecisionValue',
          'brDecisionValueRegistered',
        ),
        if (decision.getElement('brDecisionExplanation') case final x?)
          ..._textual(x),
      ];
      final pending = optionalText(decision.getElement('brDecisionPending'));
      if (made.isEmpty && pending != null && pending.isNotEmpty) {
        made.add(DmParagraph(DmText(pending)));
      }
      if (made.isNotEmpty) terms.add(DmDefinition(const DmText('Karar'), made));
    }
    if (terms.isNotEmpty) blocks.add(DmDefinitionList(terms));
    // Başka içerik (not, ek paragraf) kaybolmasın.
    blocks.addAll(
      readElements(
        para.childElements.where(
          (e) => !const {
            'brDecisionPointContent',
            'brDecision',
          }.contains(e.name.local),
        ),
      ),
    );
    if (blocks.isEmpty) return const [];
    final title =
        optionalText(point?.getElement('title')) ??
        optionalText(decision?.getElement('title')) ??
        para.getAttribute('brDecisionPointUniqueIdent') ??
        '';
    return [DmSection(title, blocks)];
  }

  /// Metin alanı (açıklama, karar metni). Paragraf, liste gibi blokları
  /// varsa ve kendi düz metni yoksa bloklar okunur. Yalnız satır içi
  /// parçalar (vurgu, alt simge, başvuru) ya da düz metin varsa paragraf
  /// gibi okunur: satır içi parçalar tek paragrafta kalır, listeler ve
  /// tablolar ayrı blok olur.
  List<DmBlock> _textual(XmlElement e) {
    final own = e.children.any(
      (n) => n is XmlText && n.value.trim().isNotEmpty,
    );
    final blocky = e.childElements.any(
      (k) => k.name.local != 'title' && _structural.contains(k.name.local),
    );
    if (blocky && !own) return read(e);
    return _para(e);
  }

  /// Karar noktasının seçenekleri ya da verilen karar: her değerin
  /// paragrafı, paragrafı yoksa değer adı ([attribute]).
  List<DmBlock> _values(XmlElement? group, String name, String attribute) {
    if (group == null) return const [];
    final items = [
      for (final v in elementsNamed(group, name))
        switch (textOf(v)) {
          final text when text.isNotEmpty => DmDocument._text(v),
          _ => DmText(v.getAttribute(attribute) ?? ''),
        },
    ].where((t) => t.text.isNotEmpty).toList();
    return items.isEmpty ? const [] : [DmList(items, ordered: false)];
  }

  /// Paragrafın içindeki listeler, tablolar ve kod blokları ayrı blok olur;
  /// aralarındaki metin yerinde paragraf olarak kalır. Cümle içindeki kısa
  /// `verbatimText` metinle birlikte okunur.
  List<DmBlock> _para(XmlElement para) {
    final blocks = <DmBlock>[];
    final inline = <XmlNode>[];
    void flush() {
      final text = _inlineText(inline);
      if (text.text.isNotEmpty) blocks.add(DmParagraph(text));
      inline.clear();
    }

    // Kodun yanında başka metin yoksa (`<emphasis>` dahil) kod blok olur.
    final alone = textOfNodes(
      para.children.where(
        (n) => n is! XmlElement || n.name.local != 'verbatimText',
      ),
    ).isEmpty;
    for (final n in para.children) {
      if (n is XmlElement && _isBlock(n, alone: alone)) {
        flush();
        blocks.add(switch (n.name.local) {
          'definitionList' => _definitions(n),
          'table' => _table(n),
          'verbatimText' => DmVerbatim(_verbatim(n)),
          _ => _list(n),
        });
      } else {
        inline.add(n);
      }
    }
    flush();
    return blocks;
  }

  /// Paragraf içinde ayrı blok olarak çizilen eleman mı?
  static bool _isBlock(XmlElement e, {required bool alone}) =>
      switch (e.name.local) {
        'randomList' || 'sequentialList' || 'definitionList' || 'table' => true,
        // Tek başına duran ya da çok satırlı kod blok olur.
        'verbatimText' => alone || e.innerText.contains('\n'),
        _ => false,
      };

  /// Paragrafın satır içi parçalarının metni ve DM başvuruları.
  static DmText _inlineText(List<XmlNode> nodes) {
    final text = textOfNodes(nodes, skip: const {'dmRef'});
    return DmText(
      text,
      refs: [
        for (final n in nodes.whereType<XmlElement>())
          for (final ref in [
            if (n.name.local == 'dmCode') n,
            ...n.findAllElements('dmCode'),
          ])
            DmDocument._code(ref),
      ].whereType<DmCode>().toList(),
    );
  }

  DmList _list(XmlElement list) => DmList([
    for (final item in elementsNamed(list, 'listItem')) DmDocument._text(item),
  ], ordered: list.name.local == 'sequentialList');

  DmDefinitionList _definitions(XmlElement list) => DmDefinitionList([
    for (final item in elementsNamed(list, 'definitionListItem'))
      DmDefinition(
        DmDocument._text(item.getElement('listItemTerm')),
        switch (item.getElement('listItemDefinition')) {
          final d? => read(d),
          null => const [],
        },
      ),
  ]);

  /// Kodun satırları; dosyadaki ortak girinti ve baştaki/sondaki boş
  /// satırlar atılır.
  static String _verbatim(XmlElement e) {
    final lines = e.innerText.replaceAll('\r\n', '\n').split('\n');
    while (lines.isNotEmpty && lines.first.trim().isEmpty) {
      lines.removeAt(0);
    }
    while (lines.isNotEmpty && lines.last.trim().isEmpty) {
      lines.removeLast();
    }
    final indent = lines
        .where((l) => l.trim().isNotEmpty)
        .map((l) => l.length - l.trimLeft().length)
        .fold<int?>(null, (a, b) => a == null || b < a ? b : a);
    return [
      for (final l in lines)
        indent == null || l.length < indent
            ? l.trimLeft()
            : l.substring(indent),
    ].join('\n').trimRight();
  }

  /// CALS tablosu: `tgroup` içindeki `thead` ve `tbody` satırları. Satırı
  /// okunamayan tablonun metni paragraf olur; okuyucuda metin kaybolmaz.
  static DmBlock _table(XmlElement table) {
    List<List<String>> rows(String part) => [
      for (final group in elementsNamed(table, 'tgroup'))
        for (final section in elementsNamed(group, part))
          for (final row in elementsNamed(section, 'row'))
            [for (final entry in elementsNamed(row, 'entry')) textOf(entry)],
    ];
    final head = rows('thead');
    final body = rows('tbody');
    if (head.isEmpty && body.isEmpty) {
      return DmParagraph(DmDocument._text(table));
    }
    return DmTable(
      title: optionalText(table.getElement('title')) ?? '',
      head: head,
      rows: body,
    );
  }

  DmAdmonition _admonition(DmAdmonitionKind kind, XmlElement e) {
    final paras = [
      for (final p in e.childElements)
        if (p.name.local == 'warningAndCautionPara' ||
            p.name.local == 'notePara')
          textOf(p),
    ].where((t) => t.isNotEmpty).toList();
    return DmAdmonition(kind, paras.isEmpty ? [textOf(e)] : paras);
  }
}

/// Adım numarası sayacı; tanınmayan sarmalayıcıyla paylaşılır.
class _StepCounter {
  int value = 0;
}
