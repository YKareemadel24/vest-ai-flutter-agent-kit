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
    this.restDays = 7,
    this.timezone = 'auto',
    this.themeId = 'terracotta',
  });

  final String coverage, presentation, timezone, themeId;
  final Set<String> styles, preferredColors, avoidedColors;
  static const restOptions = [3, 7, 14];
  static const themeOptions = ['terracotta', 'sage', 'rose', 'espresso'];
  final int comfortBias;
  final int restDays;

  StylePreferences copyWith({
    String? coverage,
    String? presentation,
    Set<String>? styles,
    Set<String>? preferredColors,
    Set<String>? avoidedColors,
    int? comfortBias,
    int? restDays,
    String? timezone,
    String? themeId,
  }) => StylePreferences(
    coverage: coverage ?? this.coverage,
    presentation: presentation ?? this.presentation,
    styles: styles ?? this.styles,
    preferredColors: preferredColors ?? this.preferredColors,
    avoidedColors: avoidedColors ?? this.avoidedColors,
    comfortBias: comfortBias ?? this.comfortBias,
    restDays: restDays ?? this.restDays,
    timezone: timezone ?? this.timezone,
    themeId: themeId ?? this.themeId,
  );

  factory StylePreferences.fromJson(Map<String, dynamic>? data) {
    if (data == null) return const StylePreferences();
    Set<String> strings(String key) =>
        Set.unmodifiable((data[key] as List? ?? const []).whereType<String>());
    final rawTheme = data['themeId'] as String?;
    return StylePreferences(
      coverage: data['coverage'] as String? ?? 'Standard',
      presentation: data['presentation'] as String? ?? 'Flexible',
      timezone: data['timezone'] as String? ?? 'auto',
      themeId: rawTheme != null && themeOptions.contains(rawTheme)
          ? rawTheme
          : 'terracotta',
      styles: strings('styles'),
      preferredColors: strings('preferredColors'),
      avoidedColors: strings('avoidedColors'),
      restDays:
          data['restDays'] is int && restOptions.contains(data['restDays'])
          ? data['restDays'] as int
          : 7,
      comfortBias: (data['comfortBias'] as int? ?? 0).clamp(-1, 1),
    );
  }

  Map<String, dynamic> toJson() => {
    'coverage': coverage,
    'presentation': presentation,
    'timezone': timezone,
    'themeId': themeId,
    'styles': styles.toList()..sort(),
    'preferredColors': preferredColors.toList()..sort(),
    'avoidedColors': avoidedColors.toList()..sort(),
    'comfortBias': comfortBias,
    'restDays': restDays,
  };
}
