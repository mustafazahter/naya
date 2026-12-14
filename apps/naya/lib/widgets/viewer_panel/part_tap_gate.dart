/// Modelde parçaya dokunuşun ne yapacağı.
enum PartTapAction {
  /// İlk dokunuş: parça seçilir, ayrıntı için tekrar dokunulması istenir.
  select,

  /// Aynı parçaya ikinci dokunuş: ayrıntılar açılır.
  open,

  /// Boşluğa dokunuş: seçim kalkar.
  clear,
}

/// İki dokunuş kuralı: model incelenirken her dokunuşta kart açılmasın,
/// ayrıntı aynı parçaya ikinci kez dokununca açılsın.
class PartTapGate {
  String? _armed;

  /// İlk kez dokunulup ayrıntısı henüz açılmamış parça.
  String? get armed => _armed;

  PartTapAction tap(String? part) {
    if (part == null) {
      _armed = null;
      return PartTapAction.clear;
    }
    if (part == _armed) {
      _armed = null;
      return PartTapAction.open;
    }
    _armed = part;
    return PartTapAction.select;
  }

  /// Seçim viewer'da başka yoldan değişti (sıfırlama, tarama, odak).
  void selectionChanged(String? selected) {
    if (selected != _armed) _armed = null;
  }

  void reset() => _armed = null;
}
