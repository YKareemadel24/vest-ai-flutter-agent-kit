typedef OutfitWeather = ({double low, double high, int? rain});

class OutfitPiece {
  const OutfitPiece(this.slot, this.itemId);
  final String slot, itemId;
}

class Outfit {
  const Outfit(
    this.id,
    this.name,
    this.pieces, {
    this.isFavorite = false,
    this.style = 'casual',
    this.source = 'manual',
  });

  final String id, name;
  final List<OutfitPiece> pieces;
  final bool isFavorite;
  final String style;
  final String source;

  Outfit copyWith({
    String? name,
    List<OutfitPiece>? pieces,
    bool? isFavorite,
    String? style,
    String? source,
  }) => Outfit(
    id,
    name ?? this.name,
    pieces ?? this.pieces,
    isFavorite: isFavorite ?? this.isFavorite,
    style: style ?? this.style,
    source: source ?? this.source,
  );
}

abstract interface class OutfitRepository {
  List<Outfit> get outfits;
  Outfit? forDate(DateTime date);
  Outfit? byId(String id);
}
