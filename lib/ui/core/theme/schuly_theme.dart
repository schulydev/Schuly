
import 'package:material_ui/material_ui.dart';
import 'package:forui/forui.dart';

/// The accents a student can pick, [schuly] first (the website's white buttons and blue), and [custom], any colour from the colour wheel. The accent marks what is active (the running lesson, the active tab, the
/// selected day, primary buttons, switches, the chosen radio, the average tick, the now line and "Done" in sheets).
/// Status colours (good, warn, bad) and calendar colours never follow it.
///
/// [primary] fills buttons and selected states, [primaryForeground] is the text on it, and [ink] is the accent as
/// text or line on the page background. Dark values come from the approved mockup, light values from Forui's light
/// accent themes.
enum AppAccent {
  schuly(
    dark: (primary: Color(0xFFF1F2F4), primaryForeground: Color(0xFF07080A), ink: Color(0xFF4EA8FF)),
    light: (primary: Color(0xFF111216), primaryForeground: Color(0xFFFAFAFA), ink: Color(0xFF0A6FD0)),
    darkSwatch: Color(0xFF4EA8FF),
    lightSwatch: Color(0xFF0888F8),
  ),
  zinc(
    dark: (primary: Color(0xFFE5E5E5), primaryForeground: Color(0xFF171717), ink: Color(0xFFFAFAFA)),
    light: (primary: Color(0xFF18181B), primaryForeground: Color(0xFFFAFAFA), ink: Color(0xFF18181B)),
    darkSwatch: Color(0xFFE4E4E7),
    lightSwatch: Color(0xFF18181B),
  ),
  blue(
    dark: (primary: Color(0xFF3B82F6), primaryForeground: Color(0xFF0F172A), ink: Color(0xFF60A5FA)),
    light: (primary: Color(0xFF2563EB), primaryForeground: Color(0xFFF8FAFC), ink: Color(0xFF2563EB)),
    darkSwatch: Color(0xFF2563EB),
    lightSwatch: Color(0xFF2563EB),
  ),
  violet(
    dark: (primary: Color(0xFF7C3AED), primaryForeground: Color(0xFFF8FAFC), ink: Color(0xFFA78BFA)),
    light: (primary: Color(0xFF7C3AED), primaryForeground: Color(0xFFF8FAFC), ink: Color(0xFF7C3AED)),
    darkSwatch: Color(0xFF7C3AED),
    lightSwatch: Color(0xFF7C3AED),
  ),
  green(
    dark: (primary: Color(0xFF22C55E), primaryForeground: Color(0xFF052E16), ink: Color(0xFF4ADE80)),
    light: (primary: Color(0xFF16A34A), primaryForeground: Color(0xFFF0FDF4), ink: Color(0xFF16A34A)),
    darkSwatch: Color(0xFF16A34A),
    lightSwatch: Color(0xFF16A34A),
  ),
  orange(
    dark: (primary: Color(0xFFEA580C), primaryForeground: Color(0xFFFAFAF9), ink: Color(0xFFFB923C)),
    light: (primary: Color(0xFFEA580C), primaryForeground: Color(0xFFFAFAF9), ink: Color(0xFFEA580C)),
    darkSwatch: Color(0xFFEA580C),
    lightSwatch: Color(0xFFEA580C),
  ),
  rose(
    dark: (primary: Color(0xFFE11D48), primaryForeground: Color(0xFFFFF1F2), ink: Color(0xFFFB7185)),
    light: (primary: Color(0xFFE11D48), primaryForeground: Color(0xFFFFF1F2), ink: Color(0xFFE11D48)),
    darkSwatch: Color(0xFFE11D48),
    lightSwatch: Color(0xFFE11D48),
  ),

  /// The colour picked on the wheel, [customColor]; its shades for each brightness come from [customAccentColors].
  custom(
    dark: (primary: Color(0xFF0EA5E9), primaryForeground: Color(0xFF0A0A0A), ink: Color(0xFF38BDF8)),
    light: (primary: Color(0xFF0284C7), primaryForeground: Color(0xFFFAFAFA), ink: Color(0xFF0284C7)),
    darkSwatch: Color(0xFF0EA5E9),
    lightSwatch: Color(0xFF0EA5E9),
  );

  /// The fixed accents, without [custom].
  static List<AppAccent> get presets => values.where((a) => a != custom).toList();

  /// The colour [custom] stands for, set by the theme service.
  static Color customColor = const Color(0xFF0EA5E9);

  const AppAccent({required this.dark, required this.light, required this.darkSwatch, required this.lightSwatch});

  final AccentColors dark;
  final AccentColors light;
  final Color darkSwatch;
  final Color lightSwatch;

  AccentColors colors(Brightness brightness) => this == custom ? customAccentColors(customColor, brightness) : (brightness == Brightness.dark ? dark : light);

  Color swatch(Brightness brightness) => this == custom ? customColor : (brightness == Brightness.dark ? darkSwatch : lightSwatch);

  /// The check mark on the selected swatch: dark on the light zinc swatch, white on the others.
  Color swatchCheck(Brightness brightness) => this == custom ? readableOn(customColor) : (this == AppAccent.zinc && brightness == Brightness.dark ? const Color(0xFF18181B) : const Color(0xFFFFFFFF));

  static AppAccent fromName(String? name) => AppAccent.values.firstWhere((a) => a.name == name, orElse: () => AppAccent.schuly);
}

typedef AccentColors = ({Color primary, Color primaryForeground, Color ink});

/// WCAG contrast between two colours, 1 to 21.
double contrastRatio(Color a, Color b) {
  final la = a.computeLuminance(), lb = b.computeLuminance();
  return (la > lb ? la + 0.05 : lb + 0.05) / (la > lb ? lb + 0.05 : la + 0.05);
}

/// Near-white or near-black, whichever reads better on [c].
Color readableOn(Color c) => contrastRatio(c, const Color(0xFFFAFAFA)) >= contrastRatio(c, const Color(0xFF0A0A0A)) ? const Color(0xFFFAFAFA) : const Color(0xFF0A0A0A);

Color _until(Color c, Color towards, Color background, double ratio) {
  var x = c;
  for (var i = 0; i < 20 && contrastRatio(x, background) < ratio; i++) {
    x = Color.lerp(x, towards, 0.12)!;
  }
  return x;
}

/// A picked colour as an accent: lightened on dark and darkened on light until it stands out from the page (3:1 as a
/// fill, 4.5:1 as text), with near-white or near-black text on it.
AccentColors customAccentColors(Color picked, Brightness brightness) {
  final c = picked.withValues(alpha: 1);
  final dark = brightness == Brightness.dark;
  final page = dark ? const Color(0xFF0A0A0A) : const Color(0xFFFFFFFF);
  final towards = dark ? const Color(0xFFFFFFFF) : const Color(0xFF000000);
  final primary = _until(c, towards, page, 3);
  return (primary: primary, primaryForeground: readableOn(primary), ink: _until(c, towards, page, 4.5));
}

/// Radii from the website: 12 for what sits inside a card, 20 for cards, and fully round controls.
abstract final class SchulyRadii {
  static const double sm = 6;
  static const double md = 8;
  static const double base = 12;
  static const double field = 14;
  static const double list = 20;
  static const double card = 20;
  static const double sheet = 28;
}

/// The design tokens Forui's [FColors] has no slot for: surfaces, the accent ink, status and calendar colours.
@immutable
class SchulyTokens extends ThemeExtension<SchulyTokens> {
  const SchulyTokens({
    required this.card,
    required this.input,
    required this.ink,
    required this.good,
    required this.goodBackground,
    required this.ok,
    required this.warn,
    required this.warnBackground,
    required this.bad,
    required this.badBackground,
    required this.calendarTest,
    required this.calendarEvent,
    required this.calendarHoliday,
    required this.calendarLesson,
    required this.idCardTop,
    required this.idCardBottom,
  });

  /// Raised surfaces: lists, cards and sheets.
  final Color card;

  /// Field borders, a step stronger than [FColors.border].
  final Color input;

  /// The accent as text, lines and dots.
  final Color ink;
  final Color good;
  final Color goodBackground;

  /// A passing grade that is neither good nor a warning.
  final Color ok;
  final Color warn;
  final Color warnBackground;
  final Color bad;
  final Color badBackground;
  final Color calendarTest;
  final Color calendarEvent;
  final Color calendarHoliday;
  final Color calendarLesson;
  final Color idCardTop;
  final Color idCardBottom;

  /// The accent, faint, behind the "Now" tag and the running lesson's halo.
  Color get soft => ink.withValues(alpha: 0.16);

  static SchulyTokens build(Brightness brightness, AppAccent accent) {
    final ink = accent.colors(brightness).ink;
    return brightness == Brightness.dark
        ? SchulyTokens(
            card: const Color(0xFF111216),
            input: const Color(0x26FFFFFF),
            ink: ink,
            good: const Color(0xFF4ADE80),
            goodBackground: const Color(0xFF12291C),
            ok: const Color(0xFFD3D6DC),
            warn: const Color(0xFFFBBF24),
            warnBackground: const Color(0xFF30260D),
            bad: const Color(0xFFF87171),
            badBackground: const Color(0xFF351A1C),
            calendarTest: const Color(0xFFF87171),
            calendarEvent: const Color(0xFFBC98F9),
            calendarHoliday: const Color(0xFFFBBF24),
            calendarLesson: const Color(0xFF64C897),
            idCardTop: const Color(0xFF1D2027),
            idCardBottom: const Color(0xFF0E0F13),
          )
        : SchulyTokens(
            card: const Color(0xFFFFFFFF),
            input: const Color(0xFFD4D4D4),
            ink: ink,
            good: const Color(0xFF00884B),
            goodBackground: const Color(0xFFD5F9E0),
            ok: const Color(0xFF484848),
            warn: const Color(0xFFB77610),
            warnBackground: const Color(0xFFFFF0C5),
            bad: const Color(0xFFDE2024),
            badBackground: const Color(0xFFFFE5E1),
            calendarTest: const Color(0xFFDE2024),
            calendarEvent: const Color(0xFF8254C4),
            calendarHoliday: const Color(0xFFB77610),
            calendarLesson: const Color(0xFF118659),
            idCardTop: const Color(0xFFF7F7F7),
            idCardBottom: const Color(0xFFEAEAEA),
          );
  }

  @override
  SchulyTokens copyWith({Color? ink}) => SchulyTokens(
        card: card,
        input: input,
        ink: ink ?? this.ink,
        good: good,
        goodBackground: goodBackground,
        ok: ok,
        warn: warn,
        warnBackground: warnBackground,
        bad: bad,
        badBackground: badBackground,
        calendarTest: calendarTest,
        calendarEvent: calendarEvent,
        calendarHoliday: calendarHoliday,
        calendarLesson: calendarLesson,
        idCardTop: idCardTop,
        idCardBottom: idCardBottom,
      );

  @override
  SchulyTokens lerp(SchulyTokens? other, double t) {
    if (other == null) return this;
    Color l(Color a, Color b) => Color.lerp(a, b, t)!;
    return SchulyTokens(
      card: l(card, other.card),
      input: l(input, other.input),
      ink: l(ink, other.ink),
      good: l(good, other.good),
      goodBackground: l(goodBackground, other.goodBackground),
      ok: l(ok, other.ok),
      warn: l(warn, other.warn),
      warnBackground: l(warnBackground, other.warnBackground),
      bad: l(bad, other.bad),
      badBackground: l(badBackground, other.badBackground),
      calendarTest: l(calendarTest, other.calendarTest),
      calendarEvent: l(calendarEvent, other.calendarEvent),
      calendarHoliday: l(calendarHoliday, other.calendarHoliday),
      calendarLesson: l(calendarLesson, other.calendarLesson),
      idCardTop: l(idCardTop, other.idCardTop),
      idCardBottom: l(idCardBottom, other.idCardBottom),
    );
  }
}

extension SchulyThemeContext on BuildContext {
  /// The Schuly tokens of the current theme. Falls back to the zinc tokens for a theme built without them (tests).
  SchulyTokens get tokens {
    final theme = this.theme;
    for (final e in theme.extensions) {
      if (e is SchulyTokens) return e;
    }
    return SchulyTokens.build(theme.colors.brightness, AppAccent.zinc).copyWith(ink: theme.colors.primary);
  }
}

const String kFontFamily = 'Geist';

/// Numbers line up in columns everywhere (grades, times, dates).
const List<FontFeature> kTabularFigures = [FontFeature.tabularFigures()];

FColors _colors(Brightness brightness, AppAccent accent) {
  final a = accent.colors(brightness);
  return brightness == Brightness.dark
      ? FColors(
          brightness: Brightness.dark,
          systemOverlayStyle: FColors.neutralDark.systemOverlayStyle,
          barrier: const Color(0x8C000000),
          background: const Color(0xFF07080A),
          foreground: const Color(0xFFF1F2F4),
          primary: a.primary,
          primaryForeground: a.primaryForeground,
          secondary: const Color(0xFF1C1E24),
          secondaryForeground: const Color(0xFFFAFAFA),
          muted: const Color(0xFF1C1E24),
          mutedForeground: const Color(0xFF9CA1AB),
          destructive: const Color(0xFFFF6467),
          destructiveForeground: const Color(0xFF1C1C1C),
          error: const Color(0xFFFF6467),
          errorForeground: const Color(0xFF1C1C1C),
          card: const Color(0xFF111216),
          border: const Color(0x14FFFFFF),
        )
      : FColors(
          brightness: Brightness.light,
          systemOverlayStyle: FColors.neutralLight.systemOverlayStyle,
          barrier: const Color(0x4D000000),
          background: const Color(0xFFF7F8FA),
          foreground: const Color(0xFF0A0A0A),
          primary: a.primary,
          primaryForeground: a.primaryForeground,
          secondary: const Color(0xFFECEEF1),
          secondaryForeground: const Color(0xFF171717),
          muted: const Color(0xFFECEEF1),
          mutedForeground: const Color(0xFF626873),
          destructive: const Color(0xFFE7000B),
          destructiveForeground: const Color(0xFFFAFAFA),
          error: const Color(0xFFE7000B),
          errorForeground: const Color(0xFFFAFAFA),
          card: const Color(0xFFFFFFFF),
          border: const Color(0xFFE4E6EA),
        );
}

FTypography _typography(FColors colors) {
  TextStyle s(double size, double height) => TextStyle(color: colors.foreground, fontFamily: kFontFamily, fontSize: size, height: height, leadingDistribution: TextLeadingDistribution.even, fontFeatures: kTabularFigures);
  // sm is the body text (14 px, as on the web); xs and xs2 carry secondary lines, xl2 the headlines.
  final face = FTypeface(
    fontFamily: kFontFamily,
    xs3: s(10, 1.2),
    xs2: s(12, 1.3),
    xs: s(13, 1.4),
    sm: s(14, 1.45),
    md: s(15, 1.4),
    lg: s(18, 1.3),
    xl: s(22, 1.2),
    xl2: s(30, 1.1),
    xl3: s(34, 1.1),
    xl4: s(36, 1.2),
    xl5: s(48, 1),
    xl6: s(56, 1),
    xl7: s(72, 1),
    xl8: s(96, 1),
  );
  return FTypography(display: face, body: face);
}

/// The Forui theme for a brightness and accent, with the website's tokens applied to every Forui widget.
FThemeData buildSchulyTheme(Brightness brightness, AppAccent accent) {
  final colors = _colors(brightness, accent);
  final typography = _typography(colors);
  final tokens = SchulyTokens.build(brightness, accent);
  const radius = FBorderRadius(sm: BorderRadius.all(Radius.circular(SchulyRadii.md)), md: BorderRadius.all(Radius.circular(SchulyRadii.field)), lg: BorderRadius.all(Radius.circular(SchulyRadii.card)));
  final base = FStyle.inherit(colors: colors, typography: typography, touch: true);
  final style = FStyle(
    formFieldStyle: base.formFieldStyle,
    focusedOutlineStyle: FFocusedOutlineStyle(color: tokens.ink, borderRadius: radius.md),
    iconStyle: IconThemeData(color: colors.foreground, size: 20),
    sizes: base.sizes,
    tappableStyle: base.tappableStyle,
    borderRadius: radius,
    shadow: const [],
  );
  final offThumb = brightness == Brightness.dark ? const Color(0xFFFAFAFA) : const Color(0xFFFFFFFF);
  final offTrack = brightness == Brightness.dark ? const Color(0xFF353941) : const Color(0xFFD4D7DC);
  final fields = _fields(colors, typography, tokens);
  return FThemeData(
    debugLabel: 'Schuly ${brightness.name} ${accent.name}',
    colors: colors,
    touch: true,
    typography: typography,
    style: style,
    extensions: [tokens],
  ).copyWith(
    tileStyles: .delta([.all(_tile(colors, typography, tokens, outlined: true))]),
    tileGroupStyle: .delta(
      decoration: .value(BoxDecoration(border: Border.all(color: colors.border), borderRadius: BorderRadius.circular(SchulyRadii.list))),
      tileStyles: .delta([.all(_tile(colors, typography, tokens, outlined: false))]),
      labelTextStyle: .delta([.all(.delta(fontSize: 15, fontWeight: FontWeight.w600))]),
    ),
    buttonStyles: .delta([
      .all(.delta([.all(_button(const StadiumBorder())), .exact({.lg}, const .delta(contentStyle: .delta(constraints: BoxConstraints(minHeight: 52), padding: .value(EdgeInsets.symmetric(horizontal: 18)))))])),
      .exact({.outline}, .delta([.all(.delta(decoration: .delta([.all(.shapeDelta(shape: StadiumBorder(side: BorderSide(color: tokens.input))))])))])),
    ]),
    scaffoldStyle: const .delta(childPadding: .value(EdgeInsets.symmetric(horizontal: 18))),
    switchStyle: .delta(
      focusColor: tokens.ink,
      trackColor: FVariants(offTrack, variants: {
        [.selected]: colors.primary,
        [.disabled]: colors.muted,
        [.disabled.and(.selected)]: colors.disable(colors.primary),
      }),
      thumbColor: FVariants(offThumb, variants: {
        [.selected]: colors.primaryForeground,
        [.disabled]: offThumb.withValues(alpha: 0.45),
      }),
    ),
    textFieldStyles: fields,
    selectStyle: .delta(fieldStyles: fields),
    dateFieldStyle: .delta(fieldStyles: fields),
    timeFieldStyle: .delta(fieldStyles: fields),
  );
}

/// A row: 16 px sides, medium title, muted line below, muted details and chevrons on the right. An outlined tile carries
/// its own border and radius, a tile in a group leaves both to the group.
FTileStyleDelta _tile(FColors colors, FTypography typography, SchulyTokens tokens, {required bool outlined}) {
  final shape = outlined ? RoundedRectangleBorder(side: BorderSide(color: colors.border), borderRadius: BorderRadius.circular(SchulyRadii.list)) : const RoundedRectangleBorder();
  Decoration deco(Color color) => ShapeDecoration(color: color, shape: shape);
  const padding = EdgeInsetsDirectional.fromSTEB(16, 13, 16, 13);
  return .delta(
    backgroundColor: FVariants.all(outlined ? const Color(0x00000000) : tokens.card),
    contentDecoration: FVariants(deco(tokens.card), variants: {[.pressed]: deco(colors.muted)}),
    contentStyle: .delta(
      suffixedPadding: const .value(padding),
      unsuffixedPadding: const .value(padding),
      prefixIconStyle: .delta([.all(.delta(color: colors.foreground, size: 18))]),
      titleTextStyle: .delta([.all(const .delta(fontWeight: FontWeight.w500))]),
      subtitleTextStyle: .delta([.all(.delta(fontSize: 13, height: 1.4, color: colors.mutedForeground))]),
      detailsTextStyle: .delta([.all(.delta(fontSize: 13, color: colors.mutedForeground))]),
      suffixIconStyle: .delta([.all(.delta(size: 16, color: colors.mutedForeground))]),
      // The line height carries the spacing between a row's lines.
      titleTextHeightBehavior: const TextHeightBehavior(),
      subtitleTextHeightBehavior: const TextHeightBehavior(),
      prefixIconSpacing: 12,
      titleSpacing: 1,
      middleSpacing: 12,
      suffixIconSpacing: 4,
    ),
    rawContentStyle: .delta(padding: const .value(padding), prefixIconSpacing: 12, childTextHeightBehavior: const TextHeightBehavior()),
    tappableStyle: const .delta(motion: FTappableMotion.none, pressedEnterDuration: Duration.zero, pressedExitDuration: Duration(milliseconds: 140)),
    shape: () => shape,
  );
}

/// Round buttons that give a little when pressed.
FButtonStyleDelta _button(OutlinedBorder shape) => .delta(
      decoration: .delta([.all(.shapeDelta(shape: shape))]),
      contentStyle: .delta(
        constraints: const BoxConstraints(minHeight: 38),
        padding: const .value(EdgeInsets.symmetric(horizontal: 15)),
        spacing: 6,
        textStyle: .delta([.all(const .delta(fontSize: 15, height: 1.1, fontWeight: FontWeight.w500))]),
        iconStyle: .delta([.all(const .delta(size: 18))]),
      ),
    );

/// Fields stay neutral, on the page colour with the stronger input border: the accent only marks what is active.
FVariantsDelta<FTextFieldSizeVariantConstraint, FTextFieldSizeVariant, FTextFieldStyle, FTextFieldStyleDelta> _fields(FColors colors, FTypography typography, SchulyTokens tokens) {
  OutlineInputBorder border(Color color) => OutlineInputBorder(borderSide: BorderSide(color: color), borderRadius: BorderRadius.circular(SchulyRadii.field));
  return .delta([
    .all(.delta(
      color: FVariants.all(colors.background),
      constraints: const BoxConstraints(minHeight: 50),
      contentPadding: const .value(EdgeInsets.symmetric(horizontal: 14, vertical: 14)),
      contentTextStyle: .delta([.all(const .delta(fontSize: 15))]),
      labelTextStyle: .delta([.all(const .delta(fontSize: 14, height: 1.4, fontWeight: FontWeight.w500))]),
      cursorColor: tokens.ink,
      border: FVariants(border(tokens.input), variants: {
        [.focused]: border(colors.mutedForeground),
        [.disabled]: border(colors.disable(tokens.input)),
        [.error]: border(colors.error),
      }),
    )),
  ]);
}
