import 'package:material_ui/material_ui.dart';

/// Colours for one look (light or dark). Taken from the approved prototype
/// (docs/CHOICES.md, PH-01). Only the accent changes per company.
@immutable
class AppColors extends ThemeExtension<AppColors> {
  const AppColors({
    required this.company,
    required this.accent,
    required this.onAccent,
    required this.accentInk,
    required this.accentWords,
    required this.background,
    required this.card,
    required this.ink,
    required this.subtle,
    required this.line,
    required this.fill,
    required this.warn,
    required this.ok,
    required this.glass,
  });

  /// The company's own colour, exactly as saved. The four below are worked out
  /// from it so words stay readable on any colour (NH-552).
  final Color company;

  /// Fills: Home card, main button, your chat bubble, chosen pill, tick box,
  /// avatar, mark. Stepped until 1.5 to 1 against background and card.
  final Color accent;

  /// Words and icons on [accent]: white or dark ink, else black (4.5 to 1).
  final Color onAccent;

  /// Icons, rings, lines, dashes, the typing cursor: 3 to 1 against
  /// background, card and fill.
  final Color accentInk;

  /// The colour as words (the chosen iPhone tab): 4.5 to 1 against
  /// background, card and fill.
  final Color accentWords;
  final Color background;
  final Color card;
  final Color ink;
  final Color subtle;
  final Color line;
  final Color fill;
  final Color warn;
  final Color ok;
  final Color glass;

  /// The company colour used until a company sets its own.
  static const defaultAccent = Color(0xFF5B4BD6);

  static AppColors light([Color accent = defaultAccent]) => _make(
    accent,
    dark: false,
    background: const Color(0xFFF2F2F7),
    card: const Color(0xFFFFFFFF),
    ink: const Color(0xFF16132B),
    subtle: const Color(0xFF6E6C7E),
    line: const Color(0xFFE4E3EA),
    fill: const Color(0xFFE9E8EF),
    warn: const Color(0xFFC4320A),
    ok: const Color(0xFF0F7B3F),
    glass: const Color(0xC7FFFFFF),
  );

  static AppColors dark([Color accent = defaultAccent]) => _make(
    accent,
    dark: true,
    background: const Color(0xFF000000),
    card: const Color(0xFF1C1C1E),
    ink: const Color(0xFFF5F5F7),
    subtle: const Color(0xFF9B99A8),
    line: const Color(0xFF2C2C2E),
    fill: const Color(0xFF2C2C2E),
    warn: const Color(0xFFFF8A65),
    ok: const Color(0xFF4CD07D),
    glass: const Color(0xC7222226),
  );

  static AppColors _make(
    Color company, {
    required bool dark,
    required Color background,
    required Color card,
    required Color ink,
    required Color subtle,
    required Color line,
    required Color fill,
    required Color warn,
    required Color ok,
    required Color glass,
  }) {
    final fillAccent = _step(company, dark, [background, card], 1.5);
    return AppColors(
      company: company,
      accent: fillAccent,
      onAccent: _readableOn(fillAccent),
      accentInk: _step(company, dark, [background, card, fill], 3),
      accentWords: _step(company, dark, [background, card, fill], 4.5),
      background: background,
      card: card,
      ink: ink,
      subtle: subtle,
      line: line,
      fill: fill,
      warn: warn,
      ok: ok,
      glass: glass,
    );
  }

  /// Mixes 5% towards black (light) or white (dark) until [c] reaches [min]
  /// to 1 against every surface. A colour that already passes is not changed.
  static Color _step(Color c, bool dark, List<Color> surfaces, double min) {
    final towards = dark ? const Color(0xFFFFFFFF) : const Color(0xFF000000);
    var out = c;
    for (var i = 0; i < 200; i++) {
      if (surfaces.every((s) => contrast(out, s) >= min)) break;
      out = Color.lerp(out, towards, 0.05)!;
    }
    return out;
  }

  /// White or dark ink, whichever reads better on [c]; black when neither
  /// reaches 4.5 to 1 (one of the three always does).
  static Color _readableOn(Color c) {
    const white = Color(0xFFFFFFFF);
    const ink = Color(0xFF16132B);
    final best = contrast(c, white) >= contrast(c, ink) ? white : ink;
    return contrast(c, best) >= 4.5 ? best : const Color(0xFF000000);
  }

  /// The button inside the Home card: white with dark words, or dark with
  /// white words when white would vanish on a pale [accent].
  ({Color fill, Color words}) get homeButton =>
      contrast(accent, const Color(0xFFFFFFFF)) >= 1.5
      ? (fill: const Color(0xFFFFFFFF), words: const Color(0xFF16132B))
      : (fill: const Color(0xFF16132B), words: const Color(0xFFFFFFFF));

  /// The chip on the Home card: black at 20% when the words are white, white
  /// at 20% when they are dark.
  Color get chipFill => Color.alphaBlend(
    (onAccent == const Color(0xFFFFFFFF)
            ? const Color(0xFF000000)
            : const Color(0xFFFFFFFF))
        .withValues(alpha: 0.2),
    accent,
  );

  /// WCAG contrast ratio of two colours.
  static double contrast(Color a, Color b) {
    final la = a.computeLuminance();
    final lb = b.computeLuminance();
    final hi = la > lb ? la : lb;
    final lo = la > lb ? lb : la;
    return (hi + 0.05) / (lo + 0.05);
  }

  @override
  AppColors copyWith({Color? accent}) => accent == null
      ? this
      : (background.computeLuminance() < 0.5
            ? AppColors.dark(accent)
            : AppColors.light(accent));

  @override
  AppColors lerp(ThemeExtension<AppColors>? other, double t) {
    if (other is! AppColors) return this;
    Color l(Color a, Color b) => Color.lerp(a, b, t)!;
    return AppColors(
      company: l(company, other.company),
      accent: l(accent, other.accent),
      onAccent: l(onAccent, other.onAccent),
      accentInk: l(accentInk, other.accentInk),
      accentWords: l(accentWords, other.accentWords),
      background: l(background, other.background),
      card: l(card, other.card),
      ink: l(ink, other.ink),
      subtle: l(subtle, other.subtle),
      line: l(line, other.line),
      fill: l(fill, other.fill),
      warn: l(warn, other.warn),
      ok: l(ok, other.ok),
      glass: l(glass, other.glass),
    );
  }
}

extension AppThemeContext on BuildContext {
  AppColors get colors => Theme.of(this).extension<AppColors>()!;

  /// True on iPhone and iPad looks; false on the Android look.
  bool get isCupertinoLook {
    final p = Theme.of(this).platform;
    return p == TargetPlatform.iOS || p == TargetPlatform.macOS;
  }
}

/// Type sizes from the prototype. Text uses the phone's own font
/// (San Francisco on iPhone, Roboto on Android) because no font family is set.
/// Sizes follow the phone's text-size setting; screens must not clamp it.
class AppText {
  static TextStyle title(BuildContext c) => TextStyle(
    fontSize: c.isCupertinoLook ? 34 : 30,
    height: 1.1,
    letterSpacing: c.isCupertinoLook ? -0.75 : 0,
    fontWeight: c.isCupertinoLook ? FontWeight.w700 : FontWeight.w500,
    color: c.colors.ink,
  );

  static TextStyle heading(BuildContext c) => TextStyle(
    fontSize: 20,
    letterSpacing: -0.2,
    fontWeight: c.isCupertinoLook ? FontWeight.w700 : FontWeight.w500,
    color: c.colors.ink,
  );

  static TextStyle body(BuildContext c) => TextStyle(
    fontSize: 17,
    height: 1.35,
    letterSpacing: 0,
    color: c.colors.ink,
  );

  static TextStyle label(BuildContext c) => TextStyle(
    fontSize: 17,
    letterSpacing: 0,
    fontWeight: c.isCupertinoLook ? FontWeight.w600 : FontWeight.w500,
    color: c.colors.ink,
  );

  /// Names in rows and choices: as bold on Android as on iPhone.
  static TextStyle strong(BuildContext c) =>
      label(c).copyWith(fontWeight: FontWeight.w600);

  static TextStyle small(BuildContext c) => TextStyle(
    fontSize: 13,
    height: 1.3,
    letterSpacing: 0,
    color: c.colors.subtle,
  );
}

/// Builds the app theme for one brightness. [platform] is only passed by tests
/// to see the other phone's look.
ThemeData buildAppTheme({
  required Brightness brightness,
  Color accent = AppColors.defaultAccent,
  TargetPlatform? platform,
}) {
  final colors = brightness == Brightness.dark
      ? AppColors.dark(accent)
      : AppColors.light(accent);
  return ThemeData(
    brightness: brightness,
    platform: platform,
    useMaterial3: true,
    colorScheme: ColorScheme.fromSeed(
      seedColor: accent,
      brightness: brightness,
    ).copyWith(primary: colors.accent, onPrimary: colors.onAccent),
    scaffoldBackgroundColor: colors.background,
    splashFactory: InkSparkle.splashFactory,
    extensions: [colors],
  );
}
