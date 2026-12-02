typedef OutfitWeather = ({double low, double high, int? rain});

class OutfitPiece {
  const OutfitPiece(this.slot, this.itemId);
  final String slot, itemId;
}

class Outfit {
  const Outfit(this.id, this.name, this.pieces);
  final String id, name;
  final List<OutfitPiece> pieces;
}

abstract interface class OutfitRepository {
  List<Outfit> get outfits;
  Outfit? forDate(DateTime date);
  Outfit? byId(String id);
}
