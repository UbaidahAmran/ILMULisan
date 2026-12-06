import 'package:flutter/material.dart';

import 'progress_store.dart';
import 'report_history.dart';

/// Progress: streak, XP/level with badges, test counts, best overall band,
/// band-over-time chart (tap a dot for that result), Encik Hafiz's latest
/// vs before. All from on-phone storage.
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
      hafizLatest: (await ProgressStore.hafizBands()).latest,
      hafizBefore: (await ProgressStore.hafizBands()).before,
    );
    if (mounted) setState(() => _snap = snap);
  }

  @override
  Widget build(BuildContext context) {
    if (_snap == null) {
      return const Scaffold(body: Center(child: CircularProgressIndicator()));
    }
    final s = _snap!;
    final progress = s.nextLevelXp > s.xp || s.level < 5
        ? (s.xp - _prevLevelXp(s)) / (s.nextLevelXp - _prevLevelXp(s)).clamp(1, 999999)
        : 1.0;

    return Scaffold(
      appBar: AppBar(title: const Text('Your progress')),
      body: ListView(
        padding: const EdgeInsets.all(16),
        children: [
          _levelCard(s, progress),
          const SizedBox(height: 12),
          _streakCard(s),
          const SizedBox(height: 12),
          _statsCard(s),
          const SizedBox(height: 12),
          if (s.bandHistory.length >= 2) ...[
            const Text('Overall band over time', style: TextStyle(fontWeight: FontWeight.bold)),
            const SizedBox(height: 8),
            _bandChart(s),
            const SizedBox(height: 12),
          ],
          _hafizCard(s),
          const SizedBox(height: 24),
          const Text(
            'All progress is stored on your phone only.',
            textAlign: TextAlign.center,
            style: TextStyle(fontSize: 11, color: Colors.grey),
          ),
        ],
      ),
    );
  }

  int _prevLevelXp(_Snapshot s) {
    const xpSteps = [0, 300, 800, 1500, 2500];
    return s.level - 2 >= 0 ? xpSteps[s.level - 2] : 0;
  }

  Widget _levelCard(_Snapshot s, double progress) {
    return Card(
      color: Theme.of(context).colorScheme.primaryContainer,
      child: Padding(
        padding: const EdgeInsets.all(16),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              children: [
                Text(s.levelEmoji, style: const TextStyle(fontSize: 28)),
                const SizedBox(width: 8),
                Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(s.levelName, style: Theme.of(context).textTheme.titleMedium?.copyWith(fontWeight: FontWeight.bold)),
                    Text('Level ${s.level} · ${s.xp} XP', style: const TextStyle(fontSize: 12)),
                  ],
                ),
              ],
            ),
            const SizedBox(height: 8),
            if (s.level < 5)
              LinearProgressIndicator(value: progress.clamp(0.0, 1.0), minHeight: 8)
            else
              const Text('Top level reached! 🎉', style: TextStyle(fontSize: 12)),
            const SizedBox(height: 8),
            Wrap(
              spacing: 6,
              children: [
                for (var i = 0; i < ProgressStore.levels.length; i++)
                  Tooltip(
                    message: 'Level ${i + 1}: ${ProgressStore.levels[i].name}',
                    child: CircleAvatar(
                      radius: 14,
                      backgroundColor: i < s.level
                          ? Theme.of(context).colorScheme.primary
                          : Colors.grey.shade300,
                      child: Text(
                        ProgressStore.levels[i].emoji,
                        style: const TextStyle(fontSize: 12),
                      ),
                    ),
                  ),
              ],
            ),
            const SizedBox(height: 8),
            Text('Exam rooms: ${ProgressStore.rooms.map((r) => r.level <= s.level ? r.name : '${r.name} 🔒 (Lv ${r.level})').join(' · ')}',
                style: const TextStyle(fontSize: 11, color: Colors.grey)),
          ],
        ),
      ),
    );
  }

  Widget _streakCard(_Snapshot s) {
    return Card(
      child: Padding(
        padding: const EdgeInsets.all(16),
        child: Row(
          children: [
            const Text('🔥', style: TextStyle(fontSize: 28)),
            const SizedBox(width: 12),
            Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text('${s.streak}-day streak', style: Theme.of(context).textTheme.titleMedium),
                Text('${s.freezes} streak freeze${s.freezes == 1 ? '' : 's'} held', style: const TextStyle(fontSize: 12, color: Colors.grey)),
              ],
            ),
          ],
        ),
      ),
    );
  }

  Widget _statsCard(_Snapshot s) {
    return Card(
      child: Padding(
        padding: const EdgeInsets.all(16),
        child: Row(
          mainAxisAlignment: MainAxisAlignment.spaceAround,
          children: [
            _stat('Tests', '${s.tests}'),
            _stat('Part practices', '${s.practices}'),
            _stat('Best overall', s.bestBand > 0 ? 'band ${s.bestBand}' : '—'),
          ],
        ),
      ),
    );
  }

  Widget _stat(String label, String value) => Column(
        children: [
          Text(value, style: Theme.of(context).textTheme.titleLarge),
          Text(label, style: const TextStyle(fontSize: 11, color: Colors.grey)),
        ],
      );

  Widget _bandChart(_Snapshot s) {
    final history = s.bandHistory;
    return SizedBox(
      height: 160,
      child: BandChart(
        points: history,
        onTap: (i) => _showResult(context, i, history),
      ),
    );
  }

  Future<void> _showResult(BuildContext context, int index, List<(String, int)> history) async {
    final reports = await ReportHistory.load();
    // history is oldest-first; reports are newest-first.
    final reportIndex = history.length - 1 - index;
    final r = reportIndex >= 0 && reportIndex < reports.length ? reports[reportIndex] : null;
    if (!mounted) return;
    final overall = (r?['interlocutor'] as Map<String, dynamic>?)?['reason'] ?? '';
    await showDialog(
      context: this.context,
      builder: (dialogContext) => AlertDialog(
        title: Text('Band ${history[index].$2} · ${history[index].$1}'),
        content: Text(overall.toString()),
        actions: [TextButton(onPressed: () => Navigator.pop(dialogContext), child: const Text('Close'))],
      ),
    );
  }

  Widget _hafizCard(_Snapshot s) {
    final latest = s.hafizLatest;
    final before = s.hafizBefore;
    return Card(
      child: Padding(
        padding: const EdgeInsets.all(16),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text('🧑🏽‍📝 Encik Hafiz\'s bands: latest vs before', style: Theme.of(context).textTheme.titleMedium),
            const SizedBox(height: 8),
            for (final key in const ['Grammar', 'Vocabulary', 'Comm. Competence'])
              Padding(
                padding: const EdgeInsets.symmetric(vertical: 2),
                child: Row(
                  children: [
                    Expanded(child: Text(key, style: const TextStyle(fontSize: 13))),
                    Text(
                      before == null || before[key] == null
                          ? '—'
                          : 'band ${before[key]}',
                      style: TextStyle(fontSize: 13, color: Colors.grey.shade500),
                    ),
                    const Text(' → ', style: TextStyle(fontSize: 13, color: Colors.grey)),
                    Text(
                      latest[key] == null ? '—' : 'band ${latest[key]}',
                      style: TextStyle(
                        fontSize: 13,
                        fontWeight: FontWeight.bold,
                        color: _deltaColor(before?[key], latest[key]),
                      ),
                    ),
                  ],
                ),
              ),
            if (before == null)
              const Padding(
                padding: EdgeInsets.only(top: 4),
                child: Text('Take another test to see your progress.', style: TextStyle(fontSize: 11, color: Colors.grey)),
              ),
          ],
        ),
      ),
    );
  }

  Color? _deltaColor(int? before, int? latest) {
    if (before == null || latest == null) return null;
    if (latest > before) return Colors.green;
    if (latest < before) return Colors.red;
    return Colors.grey;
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

/// Simple dot-and-line chart, drawn with CustomPainter — no chart library.
/// Tap a dot to see that result.
class BandChart extends StatelessWidget {
  final List<(String, int)> points; // (date, band), oldest first
  final void Function(int index) onTap;

  const BandChart({super.key, required this.points, required this.onTap});

  @override
  Widget build(BuildContext context) {
    return LayoutBuilder(
      builder: (context, constraints) => GestureDetector(
        onTapUp: (details) =>
            _handleTap(details.localPosition, constraints.biggest),
        child: CustomPaint(
          size: Size.infinite,
          painter: _BandChartPainter(points),
        ),
      ),
    );
  }

  void _handleTap(Offset position, Size size) {
    // Find the nearest dot within ~24px.
    var best = -1;
    var bestDist = double.infinity;
    for (var i = 0; i < points.length; i++) {
      final dx = (i / (points.length - 1)) * size.width;
      const bandTop = 0.5, bandBottom = 150.0; // chart insets
      final y = _yFor(points[i].$2, bandTop, bandBottom);
      final dist = (position - Offset(dx, y)).distance;
      if (dist < bestDist) {
        bestDist = dist;
        best = i;
      }
    }
    if (best >= 0 && bestDist < 24) onTap(best);
  }

  double _yFor(int band, double top, double bottom) {
    const maxBand = 6;
    return top + (1 - band / maxBand) * (bottom - top);
  }
}

class _BandChartPainter extends CustomPainter {
  final List<(String, int)> points;
  _BandChartPainter(this.points);

  @override
  void paint(Canvas canvas, Size size) {
    const top = 12.0, bottom = 132.0;
    final paint = Paint()
      ..color = Colors.teal
      ..strokeWidth = 2
      ..style = PaintingStyle.stroke;
    final dotPaint = Paint()..color = Colors.teal;

    // band grid lines 0..6
    final grid = Paint()
      ..color = Colors.grey.shade300
      ..strokeWidth = 0.5;
    for (var b = 0; b <= 6; b++) {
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
      canvas.drawCircle(pos(i), 5, dotPaint);
    }
  }

  @override
  bool shouldRepaint(covariant _BandChartPainter old) => old.points != points;
}
