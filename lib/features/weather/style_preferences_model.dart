const wardrobePalette = {
  'Black': '#000000',
  'White': '#FFFFFF',
  'Grey': '#808080',
  'Beige': '#D8C3A5',
  'Brown': '#795548',
  'Red': '#F44336',
  'Pink': '#E91E63',
  'Blue': '#2196F3',
  'Green': '#4CAF50',
  'Purple': '#9C27B0',
  'Yellow': '#FFEB3B',
  'Orange': '#FF9800',
};

class StylePreferences {
  const StylePreferences({
    this.coverage = 'Standard',
    this.presentation = 'Flexible',
    this.styles = const {},
    this.preferredColors = const {},
    this.avoidedColors = const {},
    this.comfortBias = 0,
    this.timezone = 'auto',
  });

  final String coverage, presentation, timezone;
  final Set<String> styles, preferredColors, avoidedColors;
  final int comfortBias;

  factory StylePreferences.fromJson(Map<String, dynamic>? data) {
    if (data == null) return const StylePreferences();
    Set<String> strings(String key) =>
        Set.unmodifiable((data[key] as List? ?? const []).whereType<String>());
    return StylePreferences(
      coverage: data['coverage'] as String? ?? 'Standard',
      presentation: data['presentation'] as String? ?? 'Flexible',
      timezone: data['timezone'] as String? ?? 'auto',
      styles: strings('styles'),
      preferredColors: strings('preferredColors'),
      avoidedColors: strings('avoidedColors'),
      comfortBias: (data['comfortBias'] as int? ?? 0).clamp(-1, 1),
    );
  }

  Map<String, dynamic> toJson() => {
    'coverage': coverage,
    'presentation': presentation,
    'timezone': timezone,
    'styles': styles.toList()..sort(),
    'preferredColors': preferredColors.toList()..sort(),
    'avoidedColors': avoidedColors.toList()..sort(),
    'comfortBias': comfortBias,
  };
}
