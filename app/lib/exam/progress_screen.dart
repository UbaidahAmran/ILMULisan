import 'package:flutter/material.dart';

import '../theme.dart';
import 'progress_store.dart';
import 'report_history.dart';

/// Progress, matched to the design: level bar, metrics grid, band-over-time
/// chart (tap a dot), Encik Hafiz latest-vs-before, exam rooms.
class ProgressScreen extends StatefulWidget {
  const ProgressScreen({super.key});

  @override
  State<ProgressScreen> createState() => _ProgressScreenState();
}

class _ProgressScreenState extends State<ProgressScreen> {
  _Snapshot? _snap;

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load() async {
    final xp = await ProgressStore.xp();
    final (level, levelName, emoji) = ProgressStore.levelFor(xp);
    final hafiz = await ProgressStore.hafizBands();
    final snap = _Snapshot(
      xp: xp,
      level: level,
      levelName: levelName,
      levelEmoji: emoji,
      nextLevelXp: ProgressStore.xpForNextLevel(xp),
      streak: await ProgressStore.streakDays(),
      freezes: await ProgressStore.freezesHeld(),
      tests: await ProgressStore.testsDone(),
      practices: await ProgressStore.partPractices(),
      bestBand: await ProgressStore.bestOverallBand(),
      bandHistory: await ProgressStore.bandHistory(),
      hafizLatest: hafiz.latest,
      hafizBefore: hafiz.before,
    );
    if (mounted) setState(() => _snap = snap);
  }

  @override
  Widget build(BuildContext context) {
    if (_snap == null) {
      return const Scaffold(
        backgroundColor: LisanTheme.background,
        body: Center(child: CircularProgressIndicator(color: LisanTheme.primary)),
      );
    }
    final s = _snap!;
    return Scaffold(
      backgroundColor: LisanTheme.background,
      appBar: AppBar(
        backgroundColor: LisanTheme.background,
        title: Text('Your progress', style: LisanTheme.heading(size: 22)),
      ),
      body: ListView(
        padding: const EdgeInsets.fromLTRB(16, 4, 16, 32),
        children: [
          _levelCard(s),
          const SizedBox(height: 14),
          _metricsGrid(s),
          const SizedBox(height: 14),
          if (s.bandHistory.length >= 2) ...[
            _card(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text('Overall band over time', style: LisanTheme.heading(size: 16)),
                  Text('Puan Rohana\'s band (0–6) for each mock test', style: LisanTheme.label(size: 10)),
                  const SizedBox(height: 8),
                  SizedBox(
                    height: 150,
                    child: BandChart(
                      points: s.bandHistory,
                      onTap: (i) => _showResult(i, s.bandHistory),
                    ),
                  ),
                ],
              ),
            ),
            const SizedBox(height: 14),
          ],
          _hafizCard(s),
          const SizedBox(height: 14),
          _roomsCard(s),
          const SizedBox(height: 20),
          Text(
            'All progress is stored on your phone only.',
            textAlign: TextAlign.center,
            style: LisanTheme.body(size: 11, color: LisanTheme.muted),
          ),
        ],
      ),
    );
  }

  Widget _card({required Widget child}) => Container(
        padding: const EdgeInsets.all(16),
        decoration: LisanTheme.cardBox(),
        child: child,
      );

  Widget _levelCard(_Snapshot s) {
    final prevXp = _prevLevelXp(s);
    final span = (s.nextLevelXp - prevXp).clamp(1, 999999);
    final progress = ((s.xp - prevXp) / span).clamp(0.0, 1.0);
    return Container(
      padding: const EdgeInsets.all(18),
      decoration: BoxDecoration(
        color: LisanTheme.primary,
        borderRadius: BorderRadius.circular(LisanTheme.radiusCard),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Text(s.levelEmoji, style: const TextStyle(fontSize: 26)),
              const SizedBox(width: 8),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text('LEVEL ${s.level}', style: LisanTheme.label(size: 10, color: LisanTheme.accentYellow)),
                    Text(s.levelName, style: LisanTheme.heading(size: 20, color: Colors.white)),
                  ],
                ),
              ),
              Text(
                '${s.xp} / ${s.nextLevelXp} XP',
                style: LisanTheme.bodyBold(size: 13, color: Colors.white),
              ),
            ],
          ),
          const SizedBox(height: 10),
          ClipRRect(
            borderRadius: BorderRadius.circular(5),
            child: LinearProgressIndicator(
              value: progress,
              minHeight: 12,
              backgroundColor: LisanTheme.primaryDark,
              valueColor: const AlwaysStoppedAnimation(LisanTheme.accentYellow),
            ),
          ),
          if (s.level < 5)
            Padding(
              padding: const EdgeInsets.only(top: 8),
              child: Text(
                '${s.nextLevelXp - s.xp} XP to ${ProgressStore.levels[s.level].name}',
                style: LisanTheme.body(size: 11, color: Colors.white),
              ),
            )
          else
            const Padding(
              padding: EdgeInsets.only(top: 8),
              child: Text('Top level reached! 🎉', style: TextStyle(color: Colors.white, fontSize: 11)),
            ),
        ],
      ),
    );
  }

  int _prevLevelXp(_Snapshot s) {
    const xpSteps = [0, 300, 800, 1500, 2500];
    return s.level - 2 >= 0 ? xpSteps[s.level - 2] : 0;
  }

  Widget _metricsGrid(_Snapshot s) {
    Widget metric(String value, String label) => Container(
          padding: const EdgeInsets.symmetric(vertical: 14, horizontal: 10),
          decoration: LisanTheme.cardBox(),
          child: Column(
            children: [
              Text(value, style: LisanTheme.heading(size: 18)),
              Text(label, style: LisanTheme.label(size: 10), textAlign: TextAlign.center),
            ],
          ),
        );
    return Column(
      children: [
        Row(children: [
          Expanded(child: metric('${s.streak} days', 'streak · best ${s.streak}')),
          const SizedBox(width: 10),
          Expanded(child: metric(s.bestBand > 0 ? '${s.bestBand} / 6' : '—', 'best overall band')),
        ]),
        const SizedBox(height: 10),
        Row(children: [
          Expanded(child: metric('${s.tests}', 'mock tests')),
          const SizedBox(width: 10),
          Expanded(child: metric('${s.practices}', 'part practices')),
        ]),
        const SizedBox(height: 10),
        Row(children: [
          Expanded(child: metric('${s.freezes}', 'streak freeze saved')),
        ]),
      ],
    );
  }

  Widget _hafizCard(_Snapshot s) {
    final latest = s.hafizLatest;
    final before = s.hafizBefore;
    Widget row(String key) {
      final l = latest[key];
      final b = before?[key];
      String change = '—';
      Color changeColor = LisanTheme.muted;
      if (b != null && l != null) {
        if (l > b) {
          change = 'up ${l - b}';
          changeColor = LisanTheme.judgeRule;
        } else if (l < b) {
          change = 'down ${b - l}';
          changeColor = LisanTheme.judgeGuardrail;
        } else {
          change = 'same';
        }
      }
      return Padding(
        padding: const EdgeInsets.symmetric(vertical: 4),
        child: Row(
          children: [
            Expanded(child: Text(key, style: LisanTheme.body(size: 13))),
            Text(l == null ? '—' : '$l / 6', style: LisanTheme.bodyBold(size: 13)),
            const SizedBox(width: 12),
            Text(change, style: LisanTheme.bodyBold(size: 12, color: changeColor)),
          ],
        ),
      );
    }

    return _card(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              LisanTheme.avatar('EH', bg: LisanTheme.hafiz.bg, fg: LisanTheme.hafiz.fg, size: 36),
              const SizedBox(width: 10),
              Text('Encik Hafiz\'s bands: latest vs before', style: LisanTheme.heading(size: 15)),
            ],
          ),
          const SizedBox(height: 8),
          row('Grammar'),
          row('Vocabulary'),
          row('Comm. Comp.'),
          if (before == null)
            Padding(
              padding: const EdgeInsets.only(top: 4),
              child: Text('Take another test to see your progress.', style: LisanTheme.label(size: 10)),
            ),
        ],
      ),
    );
  }

  Widget _roomsCard(_Snapshot s) {
    Widget room(String name, int level, (Color, Color)? palette) {
      final unlocked = level <= s.level;
      return Expanded(
        child: Container(
          padding: const EdgeInsets.symmetric(vertical: 14),
          decoration: BoxDecoration(
            color: unlocked ? (palette?.$1 ?? LisanTheme.rohana.bg) : const Color(0xFF3A3A44),
            borderRadius: BorderRadius.circular(16),
            border: Border.all(
              color: unlocked ? LisanTheme.primaryDark : Colors.transparent,
              width: 1.6,
            ),
          ),
          child: Column(
            children: [
              if (!unlocked)
                const Icon(Icons.lock_rounded, color: Colors.white, size: 18)
              else
                Text('', style: LisanTheme.body(size: 12)),
              const SizedBox(height: 4),
              Text(
                unlocked ? name : '$name · Lv $level',
                style: LisanTheme.bodyBold(size: 11, color: unlocked ? LisanTheme.ink : Colors.white),
                textAlign: TextAlign.center,
              ),
            ],
          ),
        ),
      );
    }

    return _card(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text('Exam rooms', style: LisanTheme.heading(size: 16)),
          const SizedBox(height: 10),
          Row(
            children: [
              room('Classroom', 1, null),
              const SizedBox(width: 10),
              room('Sunset', 3, (const Color(0xFFF2A65A), const Color(0xFF7A3B2E))),
              const SizedBox(width: 10),
              room('Night Library', 4, null),
            ],
          ),
        ],
      ),
    );
  }

  Future<void> _showResult(int index, List<(String, int)> history) async {
    final reports = await ReportHistory.load();
    final reportIndex = history.length - 1 - index;
    final r = reportIndex >= 0 && reportIndex < reports.length ? reports[reportIndex] : null;
    if (!mounted) return;
    final reason = (r?['interlocutor'] as Map<String, dynamic>?)?['reason'] ?? '';
    await showDialog(
      context: context,
      builder: (dialogContext) => AlertDialog(
        title: Text('Band ${history[index].$2} · ${history[index].$1}', style: LisanTheme.heading(size: 16)),
        content: Text(reason.toString(), style: LisanTheme.body(size: 13)),
        actions: [
          TextButton(onPressed: () => Navigator.pop(dialogContext), child: const Text('Close')),
        ],
      ),
    );
  }
}

class _Snapshot {
  final int xp;
  final int level;
  final String levelName;
  final String levelEmoji;
  final int nextLevelXp;
  final int streak;
  final int freezes;
  final int tests;
  final int practices;
  final int bestBand;
  final List<(String, int)> bandHistory;
  final Map<String, int?> hafizLatest;
  final Map<String, int?>? hafizBefore;

  _Snapshot({
    required this.xp,
    required this.level,
    required this.levelName,
    required this.levelEmoji,
    required this.nextLevelXp,
    required this.streak,
    required this.freezes,
    required this.tests,
    required this.practices,
    required this.bestBand,
    required this.bandHistory,
    required this.hafizLatest,
    this.hafizBefore,
  });
}

/// Dot-and-line chart with a purple line and a yellow final point.
/// Tap a dot to see that result.
class BandChart extends StatelessWidget {
  final List<(String, int)> points; // (date, band), oldest first
  final void Function(int index) onTap;

  const BandChart({super.key, required this.points, required this.onTap});

  @override
  Widget build(BuildContext context) {
    return LayoutBuilder(
      builder: (context, constraints) => GestureDetector(
        onTapUp: (details) => _handleTap(details.localPosition, constraints.biggest),
        child: CustomPaint(
          size: Size.infinite,
          painter: _BandChartPainter(points),
        ),
      ),
    );
  }

  void _handleTap(Offset position, Size size) {
    var best = -1;
    var bestDist = double.infinity;
    for (var i = 0; i < points.length; i++) {
      final x = points.length == 1 ? size.width / 2 : (i / (points.length - 1)) * size.width;
      final y = _yFor(points[i].$2, size.height);
      final dist = (position - Offset(x, y)).distance;
      if (dist < bestDist) {
        bestDist = dist;
        best = i;
      }
    }
    if (best >= 0 && bestDist < 28) onTap(best);
  }

  double _yFor(int band, double height) => 12 + (1 - band / 6) * (height - 30);
}

class _BandChartPainter extends CustomPainter {
  final List<(String, int)> points;
  _BandChartPainter(this.points);

  @override
  void paint(Canvas canvas, Size size) {
    const top = 12.0, bottom = 120.0;
    final paint = Paint()
      ..color = LisanTheme.primary
      ..strokeWidth = 2.5
      ..style = PaintingStyle.stroke;
    final dotPaint = Paint()..color = LisanTheme.primary;
    final lastDotPaint = Paint()..color = LisanTheme.accentYellow;

    final grid = Paint()
      ..color = const Color(0xFFEFE4D2)
      ..strokeWidth = 0.6;
    for (var b = 0; b <= 6; b += 2) {
      final y = top + (1 - b / 6) * (bottom - top);
      canvas.drawLine(Offset(0, y), Offset(size.width, y), grid);
    }

    if (points.isEmpty) return;

    Offset pos(int i) {
      final x = points.length == 1 ? size.width / 2 : (i / (points.length - 1)) * size.width;
      final y = top + (1 - points[i].$2 / 6) * (bottom - top);
      return Offset(x, y);
    }

    for (var i = 0; i < points.length - 1; i++) {
      canvas.drawLine(pos(i), pos(i + 1), paint);
    }
    for (var i = 0; i < points.length; i++) {
      final isLast = i == points.length - 1;
      canvas.drawCircle(pos(i), isLast ? 7 : 5, isLast ? lastDotPaint : dotPaint);
    }
  }

  @override
  bool shouldRepaint(covariant _BandChartPainter old) => old.points != points;
}
