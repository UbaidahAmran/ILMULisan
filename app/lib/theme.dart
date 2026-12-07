import 'package:flutter/material.dart';
import 'package:google_fonts/google_fonts.dart';

/// Design tokens for Lisan. Every screen pulls colours, fonts and radii
/// from here so the look stays consistent.
class LisanTheme {
  // ---------- character art ----------
  // Portrait assets (1024x1536): rendered top-aligned so faces stay
  // visible when cropped into circles/squares.
  static const rohanaArt = 'assets/characters/puan_rohana.png';
  static const hafizArt = 'assets/characters/encik_hafiz.png';
  static const ainaArt = 'assets/characters/aina.png';
  static const coachArt = 'assets/characters/coach_lis.png';
  static const dexArt = 'assets/characters/director_dex.png';
  static const logoArt = 'assets/characters/lisan_logo.png';

  // ---------- colours ----------
  static const primary = Color(0xFF8A16F5);
  static const primaryDark = Color(0xFF6A0FC4);
  static const ink = Color(0xFF1F1535);
  static const muted = Color(0xFF5B5470);
  static const background = Color(0xFFFFF8EC);
  static const card = Color(0xFFFFFFFF);
  static const cardBorder = Color(0xFFEFE4D2);
  static const accentYellow = Color(0xFFFFD700);
  static const nightPanel = Color(0xFF2A1650);

  // character palettes (placeholder avatars use these)
  static const rohana = (bg: Color(0xFFE9D5FF), fg: Color(0xFF4B0A8C));
  static const hafiz = (bg: Color(0xFFCCF2EC), fg: Color(0xFF0F5E54));
  static const aina = (bg: Color(0xFFFFD9C7), fg: Color(0xFF9A3412));
  static const coach = (bg: Color(0xFFFFD700), fg: Color(0xFF1F1535));
  static const dex = (bg: Color(0xFF2A1650), fg: Color(0xFFFFD700));

  // judge view sources
  static const judgeRule = Color(0xFF34C27A);
  static const judgeAi = Color(0xFF6EA8FF);
  static const judgeGuardrail = Color(0xFFFF9A52);
  static const judgeScript = Color(0xFFA79DBA);

  // ---------- radii ----------
  static const radiusCard = 22.0;
  static const radiusButton = 18.0;
  static const radiusChip = 40.0;

  // ---------- fonts ----------
  static TextStyle heading({double size = 20, Color color = ink}) =>
      GoogleFonts.baloo2(fontSize: size, color: color, fontWeight: FontWeight.w800, height: 1.15);

  static TextStyle body({double size = 14, Color color = ink}) =>
      GoogleFonts.nunito(fontSize: size, color: color, height: 1.35);

  static TextStyle bodyBold({double size = 14, Color color = ink}) =>
      GoogleFonts.nunito(fontSize: size, color: color, fontWeight: FontWeight.w800, height: 1.3);

  static TextStyle label({double size = 11, Color color = muted}) =>
      GoogleFonts.nunito(fontSize: size, color: color, fontWeight: FontWeight.w700, letterSpacing: 0.4, height: 1.2);

  // ---------- shared building blocks ----------

  static ThemeData themeData() {
    final base = ThemeData(
      useMaterial3: true,
      colorScheme: ColorScheme.fromSeed(
        seedColor: primary,
        primary: primary,
        secondary: accentYellow,
        surface: card,
      ),
      scaffoldBackgroundColor: background,
    );
    return base.copyWith(
      textTheme: base.textTheme.apply(
        bodyColor: ink,
        displayColor: ink,
        fontFamily: GoogleFonts.nunito().fontFamily,
      ),
    );
  }

  /// White card on the cream background: rounded 22, soft border.
  static BoxDecoration cardBox({Color color = card, Color border = cardBorder}) =>
      BoxDecoration(
        color: color,
        borderRadius: BorderRadius.circular(radiusCard),
        border: Border.all(color: border, width: 1.4),
      );

  /// Yellow primary action on purple surfaces; 52-64 px tall.
  static ButtonStyle primaryButton({Color bg = accentYellow, Color fg = ink}) =>
      ElevatedButton.styleFrom(
        backgroundColor: bg,
        foregroundColor: fg,
        minimumSize: const Size.fromHeight(56),
        textStyle: GoogleFonts.nunito(fontSize: 16, fontWeight: FontWeight.w800),
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(radiusButton)),
      );

  /// Purple primary action on cream/white surfaces.
  static ButtonStyle primaryOnLight() => primaryButton(bg: primary, fg: Colors.white);

  /// Character avatar: circular crop of the character art (top-aligned so
  /// the face stays in frame), optional coloured ring for the active
  /// speaker. Falls back to initials chips when no asset is given.
  static Widget avatar(
    String key, {
    String? art,
    Color? bg,
    Color? fg,
    double size = 48,
    Color? border,
  }) {
    if (art != null) {
      return Container(
        width: size,
        height: size,
        decoration: BoxDecoration(
          shape: BoxShape.circle,
          border: border != null ? Border.all(color: border, width: 3) : null,
          image: DecorationImage(
            image: AssetImage(art),
            fit: BoxFit.cover,
            alignment: Alignment.topCenter,
          ),
        ),
      );
    }
    return Container(
      width: size,
      height: size,
      decoration: BoxDecoration(
        color: bg ?? rohana.bg,
        shape: BoxShape.circle,
        border: border != null ? Border.all(color: border, width: 3) : null,
      ),
      alignment: Alignment.center,
      child: Text(
        key,
        style: GoogleFonts.baloo2(
          fontSize: size * 0.34,
          color: fg ?? rohana.fg,
          fontWeight: FontWeight.w800,
        ),
      ),
    );
  }

  /// Per-character art map used by screens that reference avatars by name.
  static const characterArt = {
    'rohana': rohanaArt,
    'hafiz': hafizArt,
    'aina': ainaArt,
    'coach': coachArt,
    'dex': dexArt,
  };

  /// Rounded-square character portrait (agents page / meet-the-team cards).
  static Widget portrait(
    String art, {
    double size = 56,
    double radius = 14,
    Color? border,
  }) =>
      Container(
        width: size,
        height: size,
        decoration: BoxDecoration(
          borderRadius: BorderRadius.circular(radius),
          border: border != null ? Border.all(color: border, width: 2) : null,
          image: DecorationImage(
            image: AssetImage(art),
            fit: BoxFit.cover,
            alignment: Alignment.topCenter,
          ),
        ),
      );

  /// Small role tag pill.
  static Widget tag(String text, {Color bg = primary, Color fg = Colors.white}) => Container(
        padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
        decoration: BoxDecoration(
          color: bg,
          borderRadius: BorderRadius.circular(radiusChip),
        ),
        child: Text(
          text,
          style: GoogleFonts.nunito(
            fontSize: 10,
            fontWeight: FontWeight.w800,
            color: fg,
            letterSpacing: 0.5,
          ),
        ),
      );

  /// Coach Lis's yellow speech bubble (text only, no voice — ever).
  static Widget coachBubble(String message, {String title = 'COACH LIS'}) => Container(
        margin: const EdgeInsets.symmetric(horizontal: 0),
        padding: const EdgeInsets.all(14),
        decoration: BoxDecoration(
          color: coach.bg,
          borderRadius: BorderRadius.circular(radiusCard),
          border: Border.all(color: Colors.black, width: 1.4),
        ),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              children: [
                const Text('💬', style: TextStyle(fontSize: 18)),
                const SizedBox(width: 6),
                Text(
                  title,
                  style: GoogleFonts.nunito(
                    fontSize: 11,
                    fontWeight: FontWeight.w900,
                    color: const Color(0xFF9A3412),
                    letterSpacing: 0.5,
                  ),
                ),
              ],
            ),
            const SizedBox(height: 6),
            Text(message, style: body(size: 13.5)),
          ],
        ),
      );
}

/// A dashed border for the cue-card look (yellow dashed rim).
class DashedBorder extends Border {
  final Color color;
  final double width;

  const DashedBorder({required this.color, this.width = 2})
      : super();

  @override
  EdgeInsetsGeometry get dimensions => EdgeInsets.all(width);

  @override
  Path getInnerPath(Rect rect, {TextDirection? textDirection}) => Path()..addRect(rect.deflate(width));

  @override
  Path getOuterPath(Rect rect, {TextDirection? textDirection}) => Path()..addRect(rect);

  @override
  void paint(Canvas canvas, Rect rect, {TextDirection? textDirection, BoxShape shape = BoxShape.rectangle, BorderRadius? borderRadius}) {
    final paint = Paint()
      ..color = color
      ..strokeWidth = width
      ..style = PaintingStyle.stroke;
    // Dashes around the perimeter.
    const dash = 8.0;
    const gap = 5.0;
    final per = 2 * (rect.width + rect.height);
    final r = rect.deflate(width / 2);
    var walked = 0.0;
    while (walked < per) {
      final t1 = walked / per;
      final t2 = (walked + dash) / per;
      canvas.drawLine(_pointOn(r, t1), _pointOn(r, t2.clamp(0.0, 1.0)), paint);
      walked += dash + gap;
    }
  }

  static Offset _pointOn(Rect r, double t) {
    final w = r.width;
    final h = r.height;
    final per = 2 * (w + h);
    var d = t * per;
    if (d <= w) return Offset(r.left + d, r.top);
    d -= w;
    if (d <= h) return Offset(r.right, r.top + d);
    d -= h;
    if (d <= w) return Offset(r.right - d, r.bottom);
    d -= w;
    return Offset(r.left, r.bottom - d);
  }

  @override
  bool get isUniform => true;

  @override
  DashedBorder scale(double t) => DashedBorder(color: color, width: width * t);
}
