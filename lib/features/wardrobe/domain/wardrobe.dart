class PurchasePrice {
  const PurchasePrice._(this.cents, this.currency);

  final int cents;
  final String currency;

  static final _amountPattern = RegExp(r'^[0-9]{1,7}(?:[.,][0-9]{1,2})?$');
  static final _currencyPattern = RegExp(r'^[A-Z]{3}$');

  static PurchasePrice? fromCents(int? cents, String? currency) {
    if (cents == null ||
        cents < 0 ||
        cents > 999999999 ||
        currency == null ||
        !_currencyPattern.hasMatch(currency)) {
      return null;
    }
    return PurchasePrice._(cents, currency);
  }

  static PurchasePrice? parse(String amount, String currency) {
    if (!_amountPattern.hasMatch(amount.trim())) return null;
    final parts = amount.trim().split(RegExp(r'[.,]'));
    final fractional = parts.length == 2
        ? int.parse(parts[1].padRight(2, '0'))
        : 0;
    return fromCents(
      int.parse(parts.first) * 100 + fractional,
      currency.trim().toUpperCase(),
    );
  }

  static String _format(int cents) =>
      '${cents ~/ 100}.${(cents % 100).toString().padLeft(2, '0')}';

  String get amount => _format(cents);

  String? perWear(int wears) =>
      wears > 0 ? '$currency ${_format((cents + wears ~/ 2) ~/ wears)}' : null;
}

class ClothingItem {
  const ClothingItem(
    this.id,
    this.name,
    this.description,
    this.category,
    this.primaryColorHex,
    this.tags,
    this.wearCount, {
    this.hasPhoto = false,
    this.assetPath,
    this.purchasePrice,
  });

  final String id, name, description, category, primaryColorHex;
  final List<String> tags;
  final int wearCount;
  final bool hasPhoto;
  final String? assetPath;
  final PurchasePrice? purchasePrice;
  String get imagePath => assetPath ?? 'assets/demo/$id.png';

  ClothingItem copyWith({
    String? name,
    String? description,
    String? category,
    String? primaryColorHex,
    List<String>? tags,
    int? wearCount,
  }) => ClothingItem(
    id,
    name ?? this.name,
    description ?? this.description,
    category ?? this.category,
    primaryColorHex ?? this.primaryColorHex,
    List.unmodifiable(tags ?? this.tags),
    wearCount ?? this.wearCount,
    hasPhoto: hasPhoto,
    assetPath: assetPath,
    purchasePrice: purchasePrice,
  );
}

const categoryBySlot = {
  'Top': 'Tops',
  'Bottom': 'Bottoms',
  'Dress': 'Dresses',
  'Footwear': 'Footwear',
  'Outerwear': 'Outerwear',
  'Headwear': 'Headwear',
  'Accessory': 'Accessories',
};
final clothingColorPattern = RegExp(r'^#[0-9A-Fa-f]{6}$');

abstract interface class WardrobeRepository {
  List<ClothingItem> get items;
}
