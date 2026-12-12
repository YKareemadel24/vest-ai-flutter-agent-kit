import '../features/outfits/domain/outfit.dart';
import '../features/wardrobe/domain/wardrobe.dart';
export '../features/outfits/domain/outfit.dart';
export '../features/wardrobe/domain/wardrobe.dart';

final demoToday = DateTime(2026, 10, 28);

const demoPhotoItem = ClothingItem(
  'pink-tee',
  'Rose T-shirt',
  'Soft cotton with a relaxed, dropped shoulder.',
  'Tops',
  '#CB8E9F',
  ['pink', 'casual', 'summer'],
  2,
  garmentType: 'T-Shirt',
  seasons: ['Summer', 'Spring'],
  style: 'Casual',
  pattern: 'Solid',
  warmthLevel: 1,
);

class DemoWardrobe implements WardrobeRepository {
  const DemoWardrobe();
  @override
  List<ClothingItem> get items => const [
    ClothingItem(
      'trousers',
      'Tailored trousers',
      'Straight-leg wool blend with front pleats.',
      'Bottoms',
      '#444347',
      ['charcoal', 'formal'],
      4,
      garmentType: 'Trousers',
      seasons: ['Autumn', 'Winter', 'Spring'],
      style: 'Formal',
      pattern: 'Solid',
      warmthLevel: 3,
    ),
    ClothingItem(
      'chinos',
      'Ivory chinos',
      'Cotton twill with a clean, tapered leg.',
      'Bottoms',
      '#D8CBB4',
      ['cream', 'casual'],
      3,
      garmentType: 'Trousers',
      seasons: ['Spring', 'Summer', 'Autumn'],
      style: 'Casual',
      pattern: 'Solid',
      warmthLevel: 2,
    ),
    ClothingItem(
      'hoodie',
      'Charcoal hoodie',
      'Fleece pullover with a roomy front pocket.',
      'Tops',
      '#474649',
      ['grey', 'casual', 'winter'],
      5,
      garmentType: 'Hoodie',
      seasons: ['Autumn', 'Winter'],
      style: 'Casual',
      pattern: 'Solid',
      warmthLevel: 4,
    ),
    ClothingItem(
      'blazer',
      'Camel blazer',
      'A tailored layer in warm brushed twill.',
      'Outerwear',
      '#AD885F',
      ['brown', 'formal'],
      1,
      garmentType: 'Blazer',
      seasons: ['Autumn', 'Spring'],
      style: 'Formal',
      pattern: 'Solid',
      warmthLevel: 3,
    ),
    ClothingItem(
      'linen-shirt',
      'Linen shirt',
      'Ivory button-down with an easy drape.',
      'Tops',
      '#E8E3D7',
      ['white', 'summer', 'linen'],
      3,
      garmentType: 'Shirt',
      seasons: ['Summer', 'Spring'],
      style: 'Casual',
      pattern: 'Solid',
      warmthLevel: 1,
    ),
    demoPhotoItem,
    ClothingItem(
      'sneakers',
      'Canvas sneakers',
      'Black low-tops with contrasting white laces.',
      'Footwear',
      '#343438',
      ['black', 'casual'],
      7,
      garmentType: 'Shoes',
      seasons: ['Spring', 'Summer', 'Autumn'],
      style: 'Casual',
      pattern: 'Solid',
      warmthLevel: 2,
    ),
    ClothingItem(
      'boots',
      'Suede boots',
      'Ankle boots in soft tan suede.',
      'Footwear',
      '#AA764A',
      ['brown', 'autumn'],
      2,
      garmentType: 'Shoes',
      seasons: ['Autumn', 'Winter'],
      style: 'Casual',
      pattern: 'Solid',
      warmthLevel: 3,
    ),
    ClothingItem(
      'sage-tee',
      'Sage T-shirt',
      'A classic crewneck in washed green cotton.',
      'Tops',
      '#919980',
      ['green', 'casual', 'summer'],
      2,
      garmentType: 'T-Shirt',
      seasons: ['Summer', 'Spring'],
      style: 'Casual',
      pattern: 'Solid',
      warmthLevel: 1,
    ),
    ClothingItem(
      'jeans',
      'Indigo jeans',
      'Straight-cut denim in a deep indigo wash.',
      'Bottoms',
      '#273443',
      ['blue', 'casual'],
      6,
      garmentType: 'Jeans',
      seasons: ['Spring', 'Autumn', 'Winter'],
      style: 'Casual',
      pattern: 'Solid',
      warmthLevel: 3,
    ),
    ClothingItem(
      'sweater',
      'Ribbed sweater',
      'Cream knit with a soft, ribbed collar.',
      'Tops',
      '#DAD1BC',
      ['ivory', 'winter'],
      1,
      garmentType: 'Sweater',
      seasons: ['Autumn', 'Winter'],
      style: 'Casual',
      pattern: 'Solid',
      warmthLevel: 4,
    ),
    ClothingItem(
      'scarf',
      'Burgundy scarf',
      'A fringed cotton scarf in deep wine red.',
      'Accessories',
      '#65343C',
      ['red', 'winter'],
      0,
      garmentType: 'Hijab / Scarf',
      seasons: ['Autumn', 'Winter'],
      style: 'Casual',
      pattern: 'Solid',
      warmthLevel: 3,
    ),
  ];
}

class DemoOutfits implements OutfitRepository {
  const DemoOutfits();
  @override
  List<Outfit> get outfits => const [
    Outfit(
      'linen-days',
      'Linen days',
      [
        OutfitPiece('Top', 'linen-shirt'),
        OutfitPiece('Bottom', 'chinos'),
        OutfitPiece('Footwear', 'sneakers'),
      ],
      isFavorite: true,
      style: 'casual',
    ),
    Outfit(
      'rose-denim',
      'Rose and denim',
      [
        OutfitPiece('Top', 'pink-tee'),
        OutfitPiece('Bottom', 'jeans'),
        OutfitPiece('Footwear', 'boots'),
      ],
      isFavorite: true,
      style: 'casual',
    ),
    Outfit('city-layers', 'City layers', [
      OutfitPiece('Top', 'hoodie'),
      OutfitPiece('Bottom', 'trousers'),
      OutfitPiece('Footwear', 'sneakers'),
    ], style: 'casual'),
  ];

  @override
  Outfit? byId(String id) =>
      outfits.where((outfit) => outfit.id == id).firstOrNull;

  @override
  Outfit? forDate(DateTime date) {
    if (date.year != 2026) return null;
    final index = switch ((date.month, date.day)) {
      (10, 28) || (11, 1) || (11, 5) || (11, 12) => 0,
      (10, 29) || (11, 2) || (11, 8) || (11, 10) => 1,
      (11, 3) || (11, 4) || (11, 9) || (11, 13) => 2,
      _ => null,
    };
    return index == null ? null : outfits[index];
  }
}

int? sampleTemperature(DateTime date) {
  if (date.year != 2026 || date.month != 10) return null;
  return switch (date.day) {
    28 => 23,
    29 => 21,
    _ => null,
  };
}
