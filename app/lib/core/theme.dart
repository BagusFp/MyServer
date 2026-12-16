import 'package:flutter/material.dart';

/// Satu preset tema: warna aksen, latar terang/gelap, dan gradasi brand.
class AppThemePreset {
  final String id;
  final Color seed;
  final Color accentDeep;
  final Color lightBackground;
  final Color lightSurface;
  final Color lightSurfaceAlt;
  final Color darkBackground;
  final Color darkSurface;
  final Color darkSurfaceAlt;
  final Color lightLine;
  final Color darkLine;
  final List<Color> gradient;

  const AppThemePreset({
    required this.id,
    required this.seed,
    required this.accentDeep,
    required this.lightBackground,
    required this.lightSurface,
    required this.lightSurfaceAlt,
    required this.darkBackground,
    required this.darkSurface,
    required this.darkSurfaceAlt,
    required this.lightLine,
    required this.darkLine,
    required this.gradient,
  });

  LinearGradient get brandGradient => LinearGradient(
        colors: gradient,
        begin: Alignment.topLeft,
        end: Alignment.bottomRight,
      );
}

/// Palet hangat khas ServerSaku: cream, tangerine, pine, ink.
/// Warna tambahan dipakai untuk status dan aksen yang lebih modern.
abstract final class Palette {
  static const cream = Color(0xFFF7ECDA);
  static const creamSoft = Color(0xFFFDF7EC);
  static const creamDeep = Color(0xFFE8DCC6);
  static const ink = Color(0xFF26221F);
  static const inkSoft = Color(0xFF6B6158);
  static const tangerine = Color(0xFFF08A3C);
  static const tangerineDeep = Color(0xFFC96A1E);
  static const pine = Color(0xFF2F6153);
  static const rose = Color(0xFFC75D5D);
  static const inkDeep = Color(0xFF171513);
  static const surfaceDark = Color(0xFF24211E);
  static const surfaceDarkAlt = Color(0xFF2F2A26);
  static const neoYellow = Color(0xFFFFD84D);
  static const neoBlue = Color(0xFF55C7F4);
  static const neoGreen = Color(0xFFB9E986);
  static const neoPink = Color(0xFFFF97B8);
  static const neoBorder = Color(0xFF1A1817);
  static const mint = Color(0xFF67C7A3);
  static const lavender = Color(0xFF9A8CF2);
  static const sky = Color(0xFF5BA8E8);
  static const peach = Color(0xFFFFB38A);
  static const lineLight = Color(0xFFE4D7C2);
  static const lineDark = Color(0xFF3D3732);

  /// Preset yang sedang aktif. Diubah dari pengaturan lalu dibaca oleh ThemeData.
  static AppThemePreset themePreset = AppThemes.cyberTeal;

  static LinearGradient get brandGradient => themePreset.brandGradient;

  static LinearGradient warmGradient(Brightness brightness) => LinearGradient(
        colors: brightness == Brightness.dark
            ? const [Color(0xFF3B2D24), Color(0xFF241F1B)]
            : const [Color(0xFFFFE4C7), Color(0xFFFDF7EC)],
        begin: Alignment.topLeft,
        end: Alignment.bottomRight,
      );

  static const LinearGradient pineGradient = LinearGradient(
    colors: [Color(0xFF3E7C6C), Color(0xFF214A40)],
    begin: Alignment.topLeft,
    end: Alignment.bottomRight,
  );
}

/// Daftar tema bawaan. Semua bisa dipakai di mode terang maupun gelap.
abstract final class AppThemes {
  static const saku = AppThemePreset(
    id: 'saku',
    seed: Palette.tangerine,
    accentDeep: Palette.tangerineDeep,
    lightBackground: Palette.cream,
    lightSurface: Palette.creamSoft,
    lightSurfaceAlt: Colors.white,
    darkBackground: Palette.inkDeep,
    darkSurface: Palette.surfaceDark,
    darkSurfaceAlt: Palette.surfaceDarkAlt,
    lightLine: Palette.lineLight,
    darkLine: Palette.lineDark,
    gradient: [Color(0xFFF7A34C), Palette.tangerineDeep, Color(0xFF9E4A13)],
  );

  static const ocean = AppThemePreset(
    id: 'ocean',
    seed: Color(0xFF2C7DA0),
    accentDeep: Color(0xFF1B5A78),
    lightBackground: Color(0xFFEAF4F9),
    lightSurface: Color(0xFFF5FBFE),
    lightSurfaceAlt: Colors.white,
    darkBackground: Color(0xFF0D1B22),
    darkSurface: Color(0xFF12252F),
    darkSurfaceAlt: Color(0xFF1A3240),
    lightLine: Color(0xFFCFE3EC),
    darkLine: Color(0xFF2A4A5A),
    gradient: [Color(0xFF54B8D8), Color(0xFF2C7DA0), Color(0xFF1B5A78)],
  );

  static const forest = AppThemePreset(
    id: 'forest',
    seed: Color(0xFF3E7C59),
    accentDeep: Color(0xFF245239),
    lightBackground: Color(0xFFEDF5EE),
    lightSurface: Color(0xFFF6FBF6),
    lightSurfaceAlt: Colors.white,
    darkBackground: Color(0xFF0E1A13),
    darkSurface: Color(0xFF14251B),
    darkSurfaceAlt: Color(0xFF1D3327),
    lightLine: Color(0xFFD2E4D6),
    darkLine: Color(0xFF2C4636),
    gradient: [Color(0xFF6FBF8B), Color(0xFF3E7C59), Color(0xFF245239)],
  );

  static const sunset = AppThemePreset(
    id: 'sunset',
    seed: Color(0xFFD95F59),
    accentDeep: Color(0xFFA63A44),
    lightBackground: Color(0xFFFFF0E9),
    lightSurface: Color(0xFFFFF8F4),
    lightSurfaceAlt: Colors.white,
    darkBackground: Color(0xFF1E1210),
    darkSurface: Color(0xFF2A1A17),
    darkSurfaceAlt: Color(0xFF3A2420),
    lightLine: Color(0xFFF1D3C6),
    darkLine: Color(0xFF4A302A),
    gradient: [Color(0xFFF59E7C), Color(0xFFD95F59), Color(0xFFA63A44)],
  );

  static const lavender = AppThemePreset(
    id: 'lavender',
    seed: Color(0xFF7B61C9),
    accentDeep: Color(0xFF5B45A0),
    lightBackground: Color(0xFFF2EFFB),
    lightSurface: Color(0xFFFAF8FF),
    lightSurfaceAlt: Colors.white,
    darkBackground: Color(0xFF14111F),
    darkSurface: Color(0xFF1E1A2D),
    darkSurfaceAlt: Color(0xFF2A2440),
    lightLine: Color(0xFFDDD6F2),
    darkLine: Color(0xFF3A3358),
    gradient: [Color(0xFFA78BFA), Color(0xFF7B61C9), Color(0xFF5B45A0)],
  );

  static const midnight = AppThemePreset(
    id: 'midnight',
    seed: Color(0xFF4C6FBF),
    accentDeep: Color(0xFF2D4A8A),
    lightBackground: Color(0xFFEEF2FA),
    lightSurface: Color(0xFFF7F9FE),
    lightSurfaceAlt: Colors.white,
    darkBackground: Color(0xFF0B0F18),
    darkSurface: Color(0xFF121826),
    darkSurfaceAlt: Color(0xFF1B2436),
    lightLine: Color(0xFFD3DBEC),
    darkLine: Color(0xFF2C3850),
    gradient: [Color(0xFF6C8FE0), Color(0xFF4C6FBF), Color(0xFF2D4A8A)],
  );

  static const kali = AppThemePreset(
    id: 'kali',
    seed: Color(0xFF3FA9D9),
    accentDeep: Color(0xFF1E6F94),
    lightBackground: Color(0xFFEAF1F5),
    lightSurface: Color(0xFFF5F9FC),
    lightSurfaceAlt: Colors.white,
    darkBackground: Color(0xFF070B0E),
    darkSurface: Color(0xFF0F151A),
    darkSurfaceAlt: Color(0xFF182129),
    lightLine: Color(0xFFCBD9E2),
    darkLine: Color(0xFF263440),
    gradient: [Color(0xFF59C7F0), Color(0xFF2A87B3), Color(0xFF12506E)],
  );

  static const aapanel = AppThemePreset(
    id: 'aapanel',
    seed: Color(0xFF2AA84A),
    accentDeep: Color(0xFF1B7A33),
    lightBackground: Color(0xFFEDF7EF),
    lightSurface: Color(0xFFF6FCF7),
    lightSurfaceAlt: Colors.white,
    darkBackground: Color(0xFF07130B),
    darkSurface: Color(0xFF0E2114),
    darkSurfaceAlt: Color(0xFF16301D),
    lightLine: Color(0xFFCDE6D3),
    darkLine: Color(0xFF24422C),
    gradient: [Color(0xFF57C96F), Color(0xFF2AA84A), Color(0xFF186B2C)],
  );

  static const naruto = AppThemePreset(
    id: 'naruto',
    seed: Color(0xFFF08A24),
    accentDeep: Color(0xFFB85C0E),
    lightBackground: Color(0xFFFFF3E4),
    lightSurface: Color(0xFFFFF9F1),
    lightSurfaceAlt: Colors.white,
    darkBackground: Color(0xFF0B1220),
    darkSurface: Color(0xFF111B2E),
    darkSurfaceAlt: Color(0xFF1A2740),
    lightLine: Color(0xFFF2D8B8),
    darkLine: Color(0xFF2C3D5C),
    gradient: [Color(0xFFFFC24D), Color(0xFFF08A24), Color(0xFFB85C0E)],
  );

  static const onePiece = AppThemePreset(
    id: 'onepiece',
    seed: Color(0xFFD64545),
    accentDeep: Color(0xFF9E2F3A),
    lightBackground: Color(0xFFFFF3E6),
    lightSurface: Color(0xFFFFFAF3),
    lightSurfaceAlt: Colors.white,
    darkBackground: Color(0xFF081824),
    darkSurface: Color(0xFF0E2433),
    darkSurfaceAlt: Color(0xFF153144),
    lightLine: Color(0xFFF0D9BF),
    darkLine: Color(0xFF24465C),
    gradient: [Color(0xFFF4C542), Color(0xFFD64545), Color(0xFF8E2A33)],
  );

  static const blackClover = AppThemePreset(
    id: 'blackclover',
    seed: Color(0xFF2E9E63),
    accentDeep: Color(0xFF1C6E44),
    lightBackground: Color(0xFFEEF6F1),
    lightSurface: Color(0xFFF7FCF9),
    lightSurfaceAlt: Colors.white,
    darkBackground: Color(0xFF050A07),
    darkSurface: Color(0xFF0C1710),
    darkSurfaceAlt: Color(0xFF142419),
    lightLine: Color(0xFFCFE4D7),
    darkLine: Color(0xFF223A2A),
    gradient: [Color(0xFFD9B44A), Color(0xFF2E9E63), Color(0xFF144C2F)],
  );

  static const waifu = AppThemePreset(
    id: 'waifu',
    seed: Color(0xFFE86FA6),
    accentDeep: Color(0xFFB34A82),
    lightBackground: Color(0xFFFFF0F6),
    lightSurface: Color(0xFFFFF8FB),
    lightSurfaceAlt: Colors.white,
    darkBackground: Color(0xFF1B1016),
    darkSurface: Color(0xFF271821),
    darkSurfaceAlt: Color(0xFF37222E),
    lightLine: Color(0xFFF3D3E2),
    darkLine: Color(0xFF4A3040),
    gradient: [Color(0xFFFFB3D1), Color(0xFFE86FA6), Color(0xFFB34A82)],
  );

  static const cyberTeal = AppThemePreset(
    id: 'cyber_teal',
    seed: Color(0xFF0B847B),
    accentDeep: Color(0xFF0F6B66),
    lightBackground: Color(0xFFEEF7F7),
    lightSurface: Color(0xFFF6FCFC),
    lightSurfaceAlt: Colors.white,
    darkBackground: Color(0xFF0B1117),
    darkSurface: Color(0xFF111A24),
    darkSurfaceAlt: Color(0xFF182330),
    lightLine: Color(0xFFCBE5E3),
    darkLine: Color(0xFF263647),
    gradient: [Color(0xFF0EA5B7), Color(0xFF0D857B), Color(0xFF0F3544)],
  );

  static const all = [
    cyberTeal,
    saku,
    ocean,
    forest,
    sunset,
    lavender,
    midnight,
    kali,
    aapanel,
    naruto,
    onePiece,
    blackClover,
    waifu,
  ];

  static AppThemePreset byId(String? id) => all.firstWhere(
        (theme) => theme.id == id,
        orElse: () => cyberTeal,
      );

  static String normalize(String? id) => byId(id).id;
}

abstract final class AppFonts {
  static const all = [
    'saku',
    'modern',
    'tech',
    'soft',
    'editorial',
    'rounded',
  ];

  // Gunakan font sistem agar bebas download/parsing font runtime yang berat.
  static TextStyle display(String? id) => switch (id) {
        'tech' => const TextStyle(letterSpacing: -0.3),
        'editorial' => const TextStyle(fontFamily: 'serif'),
        _ => const TextStyle(),
      };

  static TextStyle body(String? id) => switch (id) {
        'editorial' => const TextStyle(fontFamily: 'serif'),
        _ => const TextStyle(),
      };

  static String normalize(String? id) =>
      all.contains(id) ? id! : 'saku';
}

extension AppThemeX on BuildContext {
  ThemeData get theme => Theme.of(this);

  bool get isDark => Theme.of(this).brightness == Brightness.dark;

  Color get background => theme.scaffoldBackgroundColor;
  Color get surface => theme.colorScheme.surface;
  Color get surfaceAlt => theme.colorScheme.surfaceContainerHighest;
  Color get border => theme.dividerTheme.color ??
      (isDark ? Palette.lineDark : Palette.lineLight);
  Color get text => theme.colorScheme.onSurface;
  Color get textSoft => isDark ? const Color(0xFFB8ADA0) : Palette.inkSoft;
  Color get accent => theme.colorScheme.primary;
  Color get accentSoft =>
      isDark ? const Color(0xFF4A3324) : const Color(0xFFFFE9D5);
  Color get elevated =>
      isDark ? (theme.cardTheme.color ?? Palette.surfaceDarkAlt) : (theme.cardTheme.color ?? const Color(0xFFFFFBF4));
  List<BoxShadow> get softShadow => isDark
      ? const []
      : [
          BoxShadow(
            color: const Color(0xFF8A6A45).withValues(alpha: 0.08),
            blurRadius: 8,
            offset: const Offset(0, 3),
          ),
        ];
}

ThemeData buildTheme(
  Brightness brightness, {
  Color? seedColor,
  AppThemePreset? preset,
  String fontId = 'saku',
}) {
  final dark = brightness == Brightness.dark;
  final design = preset ?? Palette.themePreset;
  final display = AppFonts.display(fontId);
  final body = AppFonts.body(fontId);
  final seed = seedColor ?? design.seed;
  final baseScheme = ColorScheme.fromSeed(
    seedColor: seed,
    brightness: brightness,
  );
  final primary = seed;
  final scheme = baseScheme.copyWith(
    primary: primary,
    onPrimary: baseScheme.onPrimary,
    secondary: baseScheme.secondary,
    surface: dark ? design.darkSurface : design.lightSurface,
    surfaceContainerHighest:
        dark ? design.darkSurfaceAlt : design.lightSurfaceAlt,
    onSurface: dark ? Palette.cream : Palette.ink,
    error: Palette.rose,
  );
  final line = dark ? design.darkLine : design.lightLine;
  final background = dark ? design.darkBackground : design.lightBackground;

  return ThemeData(
    useMaterial3: true,
    brightness: brightness,
    scaffoldBackgroundColor: background,
    colorScheme: scheme,
    splashFactory: InkSparkle.splashFactory,
    pageTransitionsTheme: const PageTransitionsTheme(
      builders: {
        TargetPlatform.android: FadeUpwardsPageTransitionsBuilder(),
        TargetPlatform.fuchsia: FadeUpwardsPageTransitionsBuilder(),
        TargetPlatform.iOS: FadeUpwardsPageTransitionsBuilder(),
        TargetPlatform.macOS: FadeUpwardsPageTransitionsBuilder(),
        TargetPlatform.linux: FadeUpwardsPageTransitionsBuilder(),
        TargetPlatform.windows: FadeUpwardsPageTransitionsBuilder(),
      },
    ),
    visualDensity: VisualDensity.standard,
    textTheme: TextTheme(
      displayLarge: display.copyWith(
          fontSize: 44, fontWeight: FontWeight.w800, height: 1.03),
      displayMedium: display.copyWith(
          fontSize: 34, fontWeight: FontWeight.w800, height: 1.08),
      displaySmall: display.copyWith(
          fontSize: 27, fontWeight: FontWeight.w800, height: 1.12),
      headlineMedium: display.copyWith(
          fontSize: 22, fontWeight: FontWeight.w800),
      titleLarge: display.copyWith(fontSize: 20, fontWeight: FontWeight.w700),
      titleMedium: display.copyWith(fontSize: 16.5, fontWeight: FontWeight.w700),
      bodyLarge: body.copyWith(
          fontSize: 14.5, fontWeight: FontWeight.w600, height: 1.4),
      bodyMedium: body.copyWith(fontSize: 13.5, height: 1.45),
      bodySmall: body.copyWith(
        fontSize: 11.5,
        height: 1.4,
        color: dark ? const Color(0xFFB8ADA0) : Palette.inkSoft,
      ),
      labelLarge: body.copyWith(fontSize: 13.5, fontWeight: FontWeight.w700),
    ),
    appBarTheme: AppBarTheme(
      backgroundColor: background,
      surfaceTintColor: Colors.transparent,
      scrolledUnderElevation: 0,
      centerTitle: false,
      elevation: 0,
      titleTextStyle: display.copyWith(
        fontSize: 21,
        fontWeight: FontWeight.w800,
        color: dark ? Palette.cream : Palette.ink,
      ),
      iconTheme: IconThemeData(
        color: dark ? Palette.cream : Palette.ink,
        size: 22,
      ),
    ),
    cardTheme: CardThemeData(
      elevation: 0,
      color: dark ? design.darkSurfaceAlt : design.lightSurfaceAlt,
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(20),
        side: BorderSide(color: line, width: 1),
      ),
    ),
    filledButtonTheme: FilledButtonThemeData(
      style: FilledButton.styleFrom(
        backgroundColor: primary,
        foregroundColor: seedColor == null ? Colors.white : baseScheme.onPrimary,
        elevation: 0,
        padding: const EdgeInsets.symmetric(horizontal: 20, vertical: 14),
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(16)),
        textStyle: body.copyWith(fontWeight: FontWeight.w800, fontSize: 14),
      ),
    ),
    elevatedButtonTheme: ElevatedButtonThemeData(
      style: ElevatedButton.styleFrom(
        backgroundColor: primary,
        foregroundColor: seedColor == null ? Colors.white : baseScheme.onPrimary,
        elevation: 0,
        padding: const EdgeInsets.symmetric(horizontal: 20, vertical: 14),
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(16)),
        textStyle: body.copyWith(fontWeight: FontWeight.w800, fontSize: 14),
      ),
    ),
    outlinedButtonTheme: OutlinedButtonThemeData(
      style: OutlinedButton.styleFrom(
        foregroundColor: dark ? Palette.cream : Palette.ink,
        side: BorderSide(color: line, width: 1.4),
        padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 12),
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(15)),
        textStyle: body.copyWith(fontWeight: FontWeight.w700, fontSize: 13),
      ),
    ),
    textButtonTheme: TextButtonThemeData(
      style: TextButton.styleFrom(
        foregroundColor:
            dark ? Color.lerp(primary, Colors.white, 0.30)! : design.accentDeep,
        textStyle: body.copyWith(fontWeight: FontWeight.w700),
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
      ),
    ),
    inputDecorationTheme: InputDecorationTheme(
      filled: true,
      fillColor: dark ? design.darkSurfaceAlt : design.lightSurfaceAlt,
      contentPadding: const EdgeInsets.symmetric(horizontal: 16, vertical: 14),
      border: OutlineInputBorder(
        borderRadius: BorderRadius.circular(16),
        borderSide: BorderSide(color: line, width: 1),
      ),
      enabledBorder: OutlineInputBorder(
        borderRadius: BorderRadius.circular(16),
        borderSide: BorderSide(color: line, width: 1),
      ),
      focusedBorder: OutlineInputBorder(
        borderRadius: BorderRadius.circular(16),
        borderSide: BorderSide(color: primary, width: 1.8),
      ),
      hintStyle: body.copyWith(
        color: dark ? const Color(0xFF8E8378) : const Color(0xFF9B8F82),
        fontSize: 13,
      ),
      labelStyle: TextStyle(color: dark ? const Color(0xFFB8ADA0) : Palette.inkSoft),
    ),
    bottomNavigationBarTheme: BottomNavigationBarThemeData(
      backgroundColor: dark ? design.darkBackground : design.lightSurface,
      selectedItemColor: Palette.ink,
      unselectedItemColor: dark ? const Color(0xFF8E8378) : Palette.inkSoft,
      type: BottomNavigationBarType.fixed,
      selectedLabelStyle:
          body.copyWith(fontWeight: FontWeight.w800, fontSize: 10.5),
      unselectedLabelStyle:
          body.copyWith(fontWeight: FontWeight.w600, fontSize: 10.5),
    ),
    snackBarTheme: SnackBarThemeData(
      behavior: SnackBarBehavior.floating,
      backgroundColor: dark ? const Color(0xFF3A342F) : Palette.ink,
      contentTextStyle: body.copyWith(color: Palette.cream, fontSize: 13),
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(16)),
      insetPadding: const EdgeInsets.fromLTRB(16, 0, 16, 16),
    ),
    dialogTheme: DialogThemeData(
      backgroundColor: dark ? design.darkSurface : design.lightSurface,
      surfaceTintColor: Colors.transparent,
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(26)),
      titleTextStyle: display.copyWith(
        fontSize: 21,
        fontWeight: FontWeight.w800,
        color: dark ? Palette.cream : Palette.ink,
      ),
      contentTextStyle: body.copyWith(
        fontSize: 13.5,
        height: 1.5,
        color: dark ? const Color(0xFFC9BEB1) : Palette.inkSoft,
      ),
    ),
    bottomSheetTheme: BottomSheetThemeData(
      backgroundColor: dark ? design.darkSurface : design.lightSurface,
      surfaceTintColor: Colors.transparent,
      modalBackgroundColor: dark ? design.darkSurface : design.lightSurface,
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(28)),
      ),
      showDragHandle: true,
    ),
    chipTheme: ChipThemeData(
      backgroundColor: dark ? design.darkSurfaceAlt : design.lightSurfaceAlt,
      selectedColor: primary.withValues(alpha: dark ? 0.30 : 0.16),
      side: BorderSide(color: line),
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
      labelStyle: body.copyWith(
        fontSize: 12,
        fontWeight: FontWeight.w700,
        color: dark ? Palette.cream : Palette.ink,
      ),
      secondaryLabelStyle: body.copyWith(
        fontSize: 12,
        fontWeight: FontWeight.w700,
        color: dark ? Palette.cream : Palette.ink,
      ),
      padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 4),
    ),
    dividerTheme: DividerThemeData(color: line, thickness: 1, space: 1),
    progressIndicatorTheme: ProgressIndicatorThemeData(
      color: primary,
      linearTrackColor:
          dark ? Colors.white.withValues(alpha: 0.08) : Palette.creamDeep,
      linearMinHeight: 7,
    ),
    switchTheme: SwitchThemeData(
      thumbColor: WidgetStateProperty.resolveWith((states) =>
          states.contains(WidgetState.selected) ? Colors.white : null),
      trackColor: WidgetStateProperty.resolveWith((states) =>
          states.contains(WidgetState.selected) ? primary : null),
    ),
  );
}
