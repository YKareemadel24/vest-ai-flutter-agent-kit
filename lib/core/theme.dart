import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

abstract final class AppColors {
  static const background = Color(0xFFF7F1EB);
  static const surface = Color(0xFFFFFFFF);
  static const surfaceSoft = Color(0xFFFBF8F4);
  static const primary = Color(0xFFB85627);
  static const primarySoft = Color(0xFFF5E6DA);
  static const stageYellow = Color(0xFFFFF5BD);
  static const inkWarm = Color(0xFF2E221D);
  static const textSecondary = Color(0xFF7D6A60);
  static const inkNeutral = Color(0xFF332924);
  static const borderSoft = Color(0xFFEBE1D8);
  static const favoriteRed = Color(0xFFE5484D);
}

class VestPalette {
  const VestPalette({
    required this.id,
    required this.name,
    required this.description,
    required this.background,
    required this.surface,
    required this.surfaceSoft,
    required this.primary,
    required this.primarySoft,
    required this.stageYellow,
    required this.inkWarm,
    required this.inkNeutral,
    required this.textSecondary,
    required this.borderSoft,
    this.favoriteRed = AppColors.favoriteRed,
  });

  final String id;
  final String name;
  final String description;
  final Color background;
  final Color surface;
  final Color surfaceSoft;
  final Color primary;
  final Color primarySoft;
  final Color stageYellow;
  final Color inkWarm;
  final Color inkNeutral;
  final Color textSecondary;
  final Color borderSoft;
  final Color favoriteRed;
}

const vestPalettes = <VestPalette>[
  VestPalette(
    id: 'terracotta',
    name: 'Terracotta Linen',
    description: 'Warm alabaster cream with burnt terracotta',
    background: Color(0xFFF7F1EB),
    surface: Color(0xFFFFFFFF),
    surfaceSoft: Color(0xFFFBF8F4),
    primary: Color(0xFFB85627),
    primarySoft: Color(0xFFF5E6DA),
    stageYellow: Color(0xFFFFF5BD),
    inkWarm: Color(0xFF2E221D),
    inkNeutral: Color(0xFF332924),
    textSecondary: Color(0xFF7D6A60),
    borderSoft: Color(0xFFEBE1D8),
  ),
  VestPalette(
    id: 'sage',
    name: 'Sage Meadow',
    description: 'Soft oat canvas with botanical sage',
    background: Color(0xFFF4F6F1),
    surface: Color(0xFFFFFFFF),
    surfaceSoft: Color(0xFFF9FAF7),
    primary: Color(0xFF4F6F52),
    primarySoft: Color(0xFFE4ECE3),
    stageYellow: Color(0xFFF9F3C7),
    inkWarm: Color(0xFF212C22),
    inkNeutral: Color(0xFF29332A),
    textSecondary: Color(0xFF637065),
    borderSoft: Color(0xFFE1E7DF),
  ),
  VestPalette(
    id: 'rose',
    name: 'Rose Sand',
    description: 'Blush parchment with dusty rosewood',
    background: Color(0xFFF9F2F2),
    surface: Color(0xFFFFFFFF),
    surfaceSoft: Color(0xFFFCF8F8),
    primary: Color(0xFFA84C5C),
    primarySoft: Color(0xFFF4E2E5),
    stageYellow: Color(0xFFFFF4C9),
    inkWarm: Color(0xFF302024),
    inkNeutral: Color(0xFF352629),
    textSecondary: Color(0xFF7D656A),
    borderSoft: Color(0xFFEDE0E2),
  ),
  VestPalette(
    id: 'espresso',
    name: 'Espresso Cream',
    description: 'Ivory linen with deep roasted espresso',
    background: Color(0xFFF5F1EC),
    surface: Color(0xFFFFFFFF),
    surfaceSoft: Color(0xFFFAF8F5),
    primary: Color(0xFF5C4033),
    primarySoft: Color(0xFFEAE1DA),
    stageYellow: Color(0xFFFFF4C2),
    inkWarm: Color(0xFF231A16),
    inkNeutral: Color(0xFF2A211D),
    textSecondary: Color(0xFF73645B),
    borderSoft: Color(0xFFE5DDD5),
  ),
];

VestPalette vestPaletteFor(String id) =>
    vestPalettes.where((p) => p.id == id).firstOrNull ?? vestPalettes.first;

class VestColors extends ThemeExtension<VestColors> {
  const VestColors({
    required this.paletteId,
    required this.background,
    required this.surface,
    required this.surfaceSoft,
    required this.primary,
    required this.primarySoft,
    required this.stageYellow,
    required this.inkWarm,
    required this.inkNeutral,
    required this.textSecondary,
    required this.borderSoft,
    required this.favoriteRed,
  });

  factory VestColors.fromPalette(VestPalette palette) => VestColors(
    paletteId: palette.id,
    background: palette.background,
    surface: palette.surface,
    surfaceSoft: palette.surfaceSoft,
    primary: palette.primary,
    primarySoft: palette.primarySoft,
    stageYellow: palette.stageYellow,
    inkWarm: palette.inkWarm,
    inkNeutral: palette.inkNeutral,
    textSecondary: palette.textSecondary,
    borderSoft: palette.borderSoft,
    favoriteRed: palette.favoriteRed,
  );

  final String paletteId;
  final Color background;
  final Color surface;
  final Color surfaceSoft;
  final Color primary;
  final Color primarySoft;
  final Color stageYellow;
  final Color inkWarm;
  final Color inkNeutral;
  final Color textSecondary;
  final Color borderSoft;
  final Color favoriteRed;

  @override
  VestColors copyWith({
    String? paletteId,
    Color? background,
    Color? surface,
    Color? surfaceSoft,
    Color? primary,
    Color? primarySoft,
    Color? stageYellow,
    Color? inkWarm,
    Color? inkNeutral,
    Color? textSecondary,
    Color? borderSoft,
    Color? favoriteRed,
  }) => VestColors(
    paletteId: paletteId ?? this.paletteId,
    background: background ?? this.background,
    surface: surface ?? this.surface,
    surfaceSoft: surfaceSoft ?? this.surfaceSoft,
    primary: primary ?? this.primary,
    primarySoft: primarySoft ?? this.primarySoft,
    stageYellow: stageYellow ?? this.stageYellow,
    inkWarm: inkWarm ?? this.inkWarm,
    inkNeutral: inkNeutral ?? this.inkNeutral,
    textSecondary: textSecondary ?? this.textSecondary,
    borderSoft: borderSoft ?? this.borderSoft,
    favoriteRed: favoriteRed ?? this.favoriteRed,
  );

  @override
  VestColors lerp(VestColors? other, double t) {
    if (other is! VestColors) return this;
    return VestColors(
      paletteId: t < 0.5 ? paletteId : other.paletteId,
      background: Color.lerp(background, other.background, t)!,
      surface: Color.lerp(surface, other.surface, t)!,
      surfaceSoft: Color.lerp(surfaceSoft, other.surfaceSoft, t)!,
      primary: Color.lerp(primary, other.primary, t)!,
      primarySoft: Color.lerp(primarySoft, other.primarySoft, t)!,
      stageYellow: Color.lerp(stageYellow, other.stageYellow, t)!,
      inkWarm: Color.lerp(inkWarm, other.inkWarm, t)!,
      inkNeutral: Color.lerp(inkNeutral, other.inkNeutral, t)!,
      textSecondary: Color.lerp(textSecondary, other.textSecondary, t)!,
      borderSoft: Color.lerp(borderSoft, other.borderSoft, t)!,
      favoriteRed: Color.lerp(favoriteRed, other.favoriteRed, t)!,
    );
  }
}

extension VestThemeContext on BuildContext {
  VestColors get vestColors =>
      Theme.of(this).extension<VestColors>() ??
      VestColors.fromPalette(vestPalettes.first);
}

ThemeData wardrobeTheme({String paletteId = 'terracotta'}) {
  final palette = vestPaletteFor(paletteId);
  final colors = VestColors.fromPalette(palette);
  final scheme = ColorScheme.fromSeed(seedColor: palette.primary).copyWith(
    primary: palette.primary,
    onPrimary: Colors.white,
    secondary: palette.inkWarm,
    onSecondary: Colors.white,
    primaryContainer: palette.primarySoft,
    onPrimaryContainer: palette.inkWarm,
    surface: palette.surface,
    onSurface: palette.inkNeutral,
    outlineVariant: palette.borderSoft,
  );
  return ThemeData(
    useMaterial3: true,
    colorScheme: scheme,
    scaffoldBackgroundColor: palette.background,
    extensions: [colors],
    appBarTheme: AppBarTheme(
      centerTitle: true,
      elevation: 0,
      scrolledUnderElevation: 0,
      systemOverlayStyle: SystemUiOverlayStyle.dark,
      backgroundColor: palette.background,
      foregroundColor: palette.inkWarm,
      titleTextStyle: TextStyle(
        fontSize: 20,
        fontWeight: FontWeight.w700,
        color: palette.inkWarm,
      ),
    ),
    cardTheme: CardThemeData(
      color: palette.surface,
      elevation: 0,
      margin: EdgeInsets.zero,
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(20),
        side: BorderSide(color: palette.borderSoft),
      ),
    ),
    chipTheme: ChipThemeData(
      backgroundColor: palette.surface,
      selectedColor: palette.primarySoft,
      side: BorderSide(color: palette.borderSoft),
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(18)),
      labelStyle: TextStyle(
        fontSize: 13,
        fontWeight: FontWeight.w500,
        color: palette.inkNeutral,
      ),
      checkmarkColor: palette.primary,
    ),
    inputDecorationTheme: InputDecorationTheme(
      filled: true,
      fillColor: palette.surface,
      contentPadding: const EdgeInsets.symmetric(horizontal: 16, vertical: 14),
      border: OutlineInputBorder(
        borderRadius: BorderRadius.circular(18),
        borderSide: BorderSide(color: palette.borderSoft),
      ),
      enabledBorder: OutlineInputBorder(
        borderRadius: BorderRadius.circular(18),
        borderSide: BorderSide(color: palette.borderSoft),
      ),
      focusedBorder: OutlineInputBorder(
        borderRadius: BorderRadius.circular(18),
        borderSide: BorderSide(color: palette.primary, width: 1.5),
      ),
    ),
    textTheme: TextTheme(
      headlineSmall: TextStyle(
        fontSize: 22,
        fontWeight: FontWeight.w700,
        color: palette.inkWarm,
      ),
      titleLarge: TextStyle(
        fontSize: 20,
        fontWeight: FontWeight.w700,
        color: palette.inkWarm,
      ),
      titleMedium: TextStyle(
        fontSize: 17,
        fontWeight: FontWeight.w600,
        color: palette.inkWarm,
      ),
      bodyMedium: TextStyle(fontSize: 14, color: palette.inkNeutral),
      bodySmall: TextStyle(fontSize: 12, color: palette.textSecondary),
      labelMedium: TextStyle(
        fontSize: 12,
        fontWeight: FontWeight.w600,
        color: palette.textSecondary,
      ),
    ),
    textButtonTheme: TextButtonThemeData(
      style: TextButton.styleFrom(
        minimumSize: const Size(48, 48),
        foregroundColor: palette.primary,
        textStyle: const TextStyle(fontSize: 14, fontWeight: FontWeight.w600),
      ),
    ),
    filledButtonTheme: FilledButtonThemeData(
      style: FilledButton.styleFrom(
        minimumSize: const Size(48, 52),
        backgroundColor: palette.primary,
        foregroundColor: Colors.white,
        shape: const StadiumBorder(),
        textStyle: const TextStyle(fontSize: 15, fontWeight: FontWeight.w600),
      ),
    ),
    outlinedButtonTheme: OutlinedButtonThemeData(
      style: OutlinedButton.styleFrom(
        minimumSize: const Size(48, 48),
        foregroundColor: palette.inkWarm,
        side: BorderSide(color: palette.borderSoft),
        shape: const StadiumBorder(),
        textStyle: const TextStyle(fontSize: 14, fontWeight: FontWeight.w600),
      ),
    ),
    dividerColor: palette.borderSoft,
  );
}
