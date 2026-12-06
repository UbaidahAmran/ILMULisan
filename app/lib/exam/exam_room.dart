import 'dart:math' as math;

import 'package:flutter/material.dart';

import '../theme.dart';
import 'partners.dart';

/// The illustrated exam room: a 4:3 Stack with wall, floor, whiteboard,
/// clock, window, the cast (characters behind their desks) and name tags.
/// Draw order: wall, floor, board/clock/window, characters, desks (which
/// hide the lower bodies), then tags. The active speaker glows with a soft
/// yellow radial; the student's desk lights up on their turn instead.
///
/// Room themes (Progress unlocks): classroom (default), sunset (level 3),
/// night library (level 4).
class ExamRoom extends StatelessWidget {
  final String partnerName;
  final String? speakingWho; // interlocutor | partner | student | null
  final int roomLevel; // 1 classroom, 3 sunset, 4 night library
  final Widget? deskCard; // the small card on the student's desk (P2/P3)
  final bool soundBars; // animated bars beside the active speaker's tag

  const ExamRoom({
    super.key,
    required this.partnerName,
    required this.speakingWho,
    required this.roomLevel,
    this.deskCard,
    this.soundBars = true,
  });

  @override
  Widget build(BuildContext context) {
    final theme = _RoomTheme.forLevel(roomLevel);
    return LayoutBuilder(
      builder: (context, constraints) {
        final w = constraints.maxWidth;
        final h = w * 3 / 4;
        return SizedBox(
          width: w,
          height: h,
          child: ClipRRect(
            borderRadius: BorderRadius.circular(24),
            child: Container(
              decoration: BoxDecoration(
                border: Border.all(color: Colors.white, width: 4),
                borderRadius: BorderRadius.circular(24),
              ),
              child: Stack(
                clipBehavior: Clip.hardEdge,
                children: [
                  // 1. wall + floor
                  _wall(w, h, theme),
                  Positioned(left: 0, top: h * 0.62, width: w, height: h * 0.38, child: _floor(theme)),
                  // 2. board, clock, window
                  _whiteboard(w, h),
                  _clock(w, h),
                  _window(w, h, theme),
                  // 3. characters (behind the desks)
                  _character(
                    w: w,
                    h: h,
                    centerX: 0.50,
                    heightFactor: 0.52,
                    bottomFactor: 0.66,
                    art: LisanTheme.rohanaArt,
                    fallback: 'PR',
                    fallbackPalette: (LisanTheme.rohana.bg, LisanTheme.rohana.fg),
                    active: speakingWho == 'interlocutor',
                  ),
                  _character(
                    w: w,
                    h: h,
                    centerX: 0.82,
                    heightFactor: 0.40,
                    bottomFactor: 0.66,
                    art: LisanTheme.hafizArt,
                    fallback: 'EH',
                    fallbackPalette: (LisanTheme.hafiz.bg, LisanTheme.hafiz.fg),
                    active: false, // Encik Hafiz never speaks
                  ),
                  _character(
                    w: w,
                    h: h,
                    centerX: 0.16,
                    heightFactor: 0.44,
                    bottomFactor: 0.86,
                    art: partnerArt(),
                    fallback: _partnerInitials(),
                    fallbackPalette: _partnerPalette(),
                    active: speakingWho == 'partner',
                  ),
                  // 4. desks IN FRONT of the characters
                  _examinersDesk(w, h),
                  _hafizDesk(w, h),
                  _partnerDesk(w, h),
                  _yourDesk(w, h),
                  // 5. tags last
                  _tag(w, h, left: 0.36, top: 0.615, label: 'Puan Rohana', showBars: speakingWho == 'interlocutor'),
                  _tag(w, h, left: 0.72, top: 0.635, label: 'Encik Hafiz', showBars: false),
                  _tag(w, h, left: 0.05, top: 0.80, label: '$partnerName · AI partner', showBars: speakingWho == 'partner'),
                ],
              ),
            ),
          ),
        );
      },
    );
  }

  String? partnerArt() {
    final c = _classmate;
    return c?.art;
  }

  Classmate? get _classmate {
    for (final c in classmates) {
      if (c.name == partnerName) return c;
    }
    return null;
  }

  String _partnerInitials() {
    final c = _classmate;
    if (c == null) return partnerName.isNotEmpty ? partnerName[0] : '?';
    return c.name.split(' ').map((s) => s[0]).take(2).join();
  }

  (Color, Color) _partnerPalette() {
    final c = _classmate;
    return c == null ? (LisanTheme.aina.bg, LisanTheme.aina.fg) : (c.palette.bg, c.palette.fg);
  }

  // ---------- wall / floor / furniture ----------

  Widget _wall(double w, double h, _RoomTheme theme) => Positioned.fill(
        child: DecoratedBox(
          decoration: BoxDecoration(gradient: theme.wall),
        ),
      );

  Widget _floor(_RoomTheme theme) => DecoratedBox(
        decoration: BoxDecoration(gradient: theme.floor),
      );

  Widget _whiteboard(double w, double h) => Positioned(
        left: w * 0.30,
        top: h * 0.04,
        width: w * 0.40,
        height: h * 0.18,
        child: Container(
          decoration: BoxDecoration(
            color: Colors.white,
            borderRadius: BorderRadius.circular(6),
            border: Border.all(color: const Color(0xFFB9B3CC), width: 6),
          ),
          alignment: Alignment.center,
          child: Text(
            'SPM Speaking Test · Room 3',
            textAlign: TextAlign.center,
            style: LisanTheme.heading(size: w * 0.032, color: const Color(0xFFC9C2DD)),
          ),
        ),
      );

  // whiteboard text uses the shared heading style

  Widget _clock(double w, double h) {
    // Right of the whiteboard so the partner (left side) never covers it.
    final size = w * 0.09;
    return Positioned(
      left: w * 0.73,
      top: h * 0.06,
      width: size,
      height: size,
      child: CustomPaint(
        size: Size.square(size),
        painter: _ClockPainter(),
      ),
    );
  }

  Widget _window(double w, double h, _RoomTheme theme) => Positioned(
        right: w * 0.05,
        top: h * 0.06,
        width: w * 0.15,
        height: h * 0.32,
        child: Container(
          decoration: BoxDecoration(
            gradient: theme.window,
            border: Border.all(color: Colors.white, width: 6),
            borderRadius: BorderRadius.circular(4),
          ),
          child: theme.moon
              ? const Align(
                  alignment: Alignment(0.4, -0.4),
                  child: Icon(Icons.nightlight_round, color: Color(0xFFF6EDC6), size: 26),
                )
              : null,
        ),
      );

  // ---------- characters ----------

  Widget _character({
    required double w,
    required double h,
    required double centerX,
    required double heightFactor,
    required double bottomFactor,
    String? art,
    String fallback = '?',
    (Color, Color)? fallbackPalette,
    bool active = false,
  }) {
    // Feet-anchored: bottom = box height x (1 - bottomFraction); the
    // character's height extends UP from there, desks drawn after hide
    // the lower body.
    final height = h * heightFactor;
    final width = height * 0.66;
    final left = (w * centerX) - width / 2;
    final bottom = h * (1 - bottomFactor);
    return Positioned(
      left: left,
      bottom: bottom,
      width: width,
      height: height,
      child: Stack(
        clipBehavior: Clip.none,
        children: [
          // soft yellow radial glow behind the active speaker
          if (active)
            Positioned.fill(
              child: IgnorePointer(
                child: DecoratedBox(
                  decoration: BoxDecoration(
                    shape: BoxShape.circle,
                    gradient: RadialGradient(
                      colors: [LisanTheme.accentYellow.withValues(alpha: 0.45), LisanTheme.accentYellow.withValues(alpha: 0.0)],
                      stops: const [0.4, 1.0],
                    ),
                  ),
                ),
              ),
            ),
          if (art != null)
            Positioned.fill(
              child: Image.asset(art, fit: BoxFit.contain, alignment: Alignment.bottomCenter),
            )
          else
            Positioned(
              left: width * 0.25,
              top: 0,
              width: width * 0.5,
              height: width * 0.5,
              child: Container(
                decoration: BoxDecoration(
                  color: fallbackPalette?.$1 ?? LisanTheme.rohana.bg,
                  shape: BoxShape.circle,
                ),
                alignment: Alignment.center,
                child: Text(
                  fallback,
                  style: LisanTheme.heading(size: width * 0.18, color: fallbackPalette?.$2 ?? LisanTheme.rohana.fg),
                ),
              ),
            ),
        ],
      ),
    );
  }

  // ---------- desks ----------

  Widget _desk(double w, double h, {required double left, required double top, required double widthF, required double heightF, bool lit = false}) {
    return Positioned(
      left: w * left,
      top: h * top,
      width: w * widthF,
      height: h * heightF,
      child: Container(
        decoration: BoxDecoration(
          color: lit ? LisanTheme.accentYellow : const Color(0xFFC98A4B),
          borderRadius: BorderRadius.circular(12),
          border: Border(bottom: BorderSide(color: const Color(0xFFA86E37), width: h * 0.02)),
        ),
        child: deskCard,
      ),
    );
  }

  Widget _examinersDesk(double w, double h) => _desk(w, h, left: 0.28, top: 0.58, widthF: 0.44, heightF: 0.12);

  Widget _hafizDesk(double w, double h) => _desk(w, h, left: 0.70, top: 0.60, widthF: 0.27, heightF: 0.09);

  Widget _partnerDesk(double w, double h) => _desk(w, h, left: 0.0, top: 0.77, widthF: 0.30, heightF: 0.10);

  Widget _yourDesk(double w, double h) => _desk(w, h, left: 0.26, top: 0.86, widthF: 0.48, heightF: 0.16, lit: speakingWho == 'student' || speakingWho == null && false);

  // ---------- tags ----------

  Widget _tag(double w, double h, {required double left, required double top, required String label, bool showBars = false}) {
    return Positioned(
      left: w * left,
      top: h * top,
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          Container(
            padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
            decoration: BoxDecoration(
              color: Colors.white,
              borderRadius: BorderRadius.circular(10),
              border: Border.all(color: LisanTheme.cardBorder),
            ),
            child: Text(label, style: LisanTheme.label(size: 10)),
          ),
          if (showBars && soundBars) ...[
            const SizedBox(width: 4),
            const SoundBars(),
          ],
        ],
      ),
    );
  }
}

/// Animated sound bars beside the active speaker's tag.
class SoundBars extends StatefulWidget {
  const SoundBars({super.key});

  @override
  State<SoundBars> createState() => _SoundBarsState();
}

class _SoundBarsState extends State<SoundBars> with SingleTickerProviderStateMixin {
  late final AnimationController _controller;

  @override
  void initState() {
    super.initState();
    _controller = AnimationController(vsync: this, duration: const Duration(milliseconds: 700))..repeat(reverse: true);
  }

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return AnimatedBuilder(
      animation: _controller,
      builder: (context, _) {
        return SizedBox(
          width: 16,
          height: 14,
          child: Row(
            mainAxisAlignment: MainAxisAlignment.spaceBetween,
            children: [
              for (var i = 0; i < 3; i++)
                AnimatedContainer(
                  duration: const Duration(milliseconds: 150),
                  width: 3,
                  height: 5 + 9 * math.sin((_controller.value * math.pi) + i).abs(),
                  decoration: BoxDecoration(
                    color: LisanTheme.primary,
                    borderRadius: BorderRadius.circular(2),
                  ),
                ),
            ],
          ),
        );
      },
    );
  }
}

class _ClockPainter extends CustomPainter {
  @override
  void paint(Canvas canvas, Size size) {
    final rim = Paint()..color = const Color(0xFF6C47FF)..style = PaintingStyle.stroke..strokeWidth = size.width * 0.08;
    final face = Paint()..color = Colors.white;
    final hand = Paint()..color = const Color(0xFF1F1535)..strokeWidth = size.width * 0.05..strokeCap = StrokeCap.round;
    final c = Offset(size.width / 2, size.height / 2);
    final r = size.width / 2;
    canvas.drawCircle(c, r, face);
    canvas.drawCircle(c, r * 0.96, rim);
    // hands ~ 10:10 for a friendly clock
    final hourAngle = -math.pi / 2 - 0.35;
    final minuteAngle = -math.pi / 2 + 0.7;
    canvas.drawLine(c, c + Offset(math.cos(hourAngle), math.sin(hourAngle)) * r * 0.45, hand);
    canvas.drawLine(c, c + Offset(math.cos(minuteAngle), math.sin(minuteAngle)) * r * 0.7, hand);
  }

  @override
  bool shouldRepaint(covariant CustomPainter old) => false;
}

class _RoomTheme {
  final Gradient wall;
  final Gradient floor;
  final Gradient window;
  final bool moon;

  const _RoomTheme({required this.wall, required this.floor, required this.window, this.moon = false});

  static _RoomTheme forLevel(int level) {
    if (level >= 4) {
      return _RoomTheme(
        wall: const LinearGradient(colors: [Color(0xFF2E2A55), Color(0xFF2E2A55)]),
        floor: const LinearGradient(colors: [Color(0xFF463C7A), Color(0xFF463C7A)]),
        window: const LinearGradient(colors: [Color(0xFF16123A), Color(0xFF16123A)]),
        moon: true,
      );
    }
    if (level >= 3) {
      return _RoomTheme(
        wall: const LinearGradient(colors: [Color(0xFFFFC9A8), Color(0xFFFFE3C9)]),
        floor: const LinearGradient(colors: [Color(0xFFE9A979), Color(0xFFE9A979)]),
        window: const LinearGradient(colors: [Color(0xFFFF8A65), Color(0xFFFFD166)]),
      );
    }
    // classroom
    return const _RoomTheme(
      wall: LinearGradient(colors: [Color(0xFFFBE3C4), Color(0xFFFBE3C4)]),
      floor: LinearGradient(colors: [Color(0xFFF2C996), Color(0xFFF2C996)]),
      window: LinearGradient(colors: [Color(0xFFBDE7FF), Color(0xFFBDE7FF)]),
    );
  }
}
