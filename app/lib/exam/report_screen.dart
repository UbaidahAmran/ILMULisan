import 'package:flutter/material.dart';

import '../services/api.dart';
import '../theme.dart';
import 'coach_pick.dart';
import 'exam_controller.dart';
import 'progress_store.dart';
import 'quest_engine.dart';
import 'report_history.dart';

/// The practice report, matched to the design: overall band circle on
/// purple, Encik Hafiz's marks with progress bars and quotes, "your words
/// → a better version", the fluency grid, and Coach Lis's yellow bubble.
class ReportScreen extends StatefulWidget {
  final ExamController controller;
  const ReportScreen({super.key, required this.controller});

  @override
  State<ReportScreen> createState() => _ReportScreenState();
}

enum _LoadState { loading, ready, error }

class _ReportScreenState extends State<ReportScreen> {
  _LoadState _state = _LoadState.loading;
  Map<String, dynamic>? _assessor;
  Map<String, dynamic>? _interlocutor;
  CoachPlan? _coachPlan;
  Map<CoachQuest, bool> _questResults = {};
  int _xpEarned = 0;
  String? _error;

  @override
  void initState() {
    super.initState();
    final c = widget.controller;
    // Mark ONCE per test: the run (and its result) lives on the
    // controller. Reopening after the result exists restores instantly;
    // reopening WHILE marking is in flight awaits the same future —
    // never a second run, never a stuck loading screen.
    if (c.reportResult != null) {
      _restoreFromCache(c);
      return;
    }
    c.reportFuture ??= _mark();
    c.reportFuture!.then((_) => _restoreFromCache(c)).catchError((e) {
      _error = e.toString();
      if (mounted) setState(() => _state = _LoadState.error);
    });
  }

  void _restoreFromCache(ExamController c) {
    final result = c.reportResult;
    if (result == null) {
      // Marking is still running; stay on loading until the future fires.
      return;
    }
    _interlocutor = (result['interlocutor'] as Map<String, dynamic>?);
    _assessor = (result['assessor'] as Map<String, dynamic>?);
    _coachPlan = c.coachPlan;
    _questResults = c.questResults ?? {};
    _xpEarned = c.xpEarned ?? 0;
    if (mounted) setState(() => _state = _LoadState.ready);
  }

  Future<void> _mark() async {
    final c = widget.controller;
    final history = c.transcript
        .map((l) => {'speaker': l.speaker, 'part': l.part, 'text': l.text})
        .toList();
    try {
      final results = await Future.wait([
        Api.markInterlocutor(history: history),
        Api.markAssessor(history: history),
      ]);
      _interlocutor = results[0];
      _assessor = results[1];
      final report = _buildReport();
      await ReportHistory.save(report);

      // Quests checked in code, XP awarded, then Coach Lis plans the next test.
      _questResults = await QuestEngine.checkAndAward(c);
      _xpEarned = 50 + _questResults.values.where((d) => d).length * 20;

      try {
        _coachPlan = await Api.coachPlan(
          reports: await _recentReportSummaries(),
          themes: _themesPractised(),
          daysLeft: await ExamDate.daysLeft() ?? 14, // unset: sane default
          nickname: await ProgressStore.nickname(),
        );
        await QuestEngine.setActiveQuests(_coachPlan!.quests);
        await CoachPick.save(CoachPick(
          theme: _coachPlan!.nextTheme,
          personality: _coachPlan!.nextPersonality,
          focusPart: _coachPlan!.nextFocusPart,
        ));
      } catch (_) {
        // coach unavailable: quests were still checked
      }

      // Cache on the controller for reuse.
      c.reportResult = report;
      c.questResults = _questResults;
      c.xpEarned = _xpEarned;
      c.coachPlan = _coachPlan;
      if (mounted) setState(() => _state = _LoadState.ready);
    } catch (e) {
      // Let the shared future's catchError handle screen updates.
      rethrow;
    }
  }

  Map<String, dynamic> _buildReport() => {
        'at': DateTime.now().toIso8601String(),
        'interlocutor': _interlocutor,
        'assessor': _assessor,
        // Whole-test fluency aggregate (weighted WPM, pauses per minute of
        // speech, totals), not the last answer's snapshot.
        'fluency': widget.controller.fluencyAggregate,
      };

  Future<List<Map<String, dynamic>>> _recentReportSummaries() async {
    final reports = await ReportHistory.load();
    return reports.take(5).map((r) {
      final inter = (r['interlocutor'] as Map<String, dynamic>?) ?? {};
      final criteria = ((r['assessor'] as Map<String, dynamic>?)?['criteria'] as Map<String, dynamic>?) ?? {};
      final fluency = (r['fluency'] as Map<String, dynamic>?) ?? {};
      int? band(String key) => (criteria[key] as Map<String, dynamic>?)?['band'] as int?;
      return {
        'date': (r['at'] as String? ?? '').substring(0, 10),
        'overall': inter['band'],
        'grammar': band('grammar'),
        'vocabulary': band('vocabulary'),
        'communicative': band('communicativeCompetence'),
        'wpm': fluency['wordsPerMinute'] ?? fluency['wpm'],
        'longPauses': fluency['longPauses'],
        'fillers': fluency['fillers'],
      };
    }).toList();
  }

  List<String> _themesPractised() {
    final theme = widget.controller.test['part1']?['theme'];
    return [if (theme is String) theme];
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: LisanTheme.background,
      appBar: AppBar(
        backgroundColor: LisanTheme.background,
        title: Text('Your result', style: LisanTheme.heading(size: 22)),
        actions: [
          if (_xpEarned > 0)
            Container(
              margin: const EdgeInsets.only(right: 16),
              padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
              decoration: BoxDecoration(
                color: LisanTheme.judgeRule,
                borderRadius: BorderRadius.circular(LisanTheme.radiusChip),
              ),
              child: Text(
                '+$_xpEarned XP earned',
                style: LisanTheme.bodyBold(size: 12, color: Colors.white),
              ),
            ),
        ],
      ),
      body: switch (_state) {
        _LoadState.loading => Center(
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                LisanTheme.avatar('EH', art: LisanTheme.hafizArt, size: 64),
                const SizedBox(height: 16),
                Text('Encik Hafiz is checking your answers…', style: LisanTheme.heading(size: 18)),
                const SizedBox(height: 4),
                Text(
                  'Puan Rohana and Encik Hafiz each mark 3 times and take the median — this can take a minute.',
                  style: LisanTheme.body(size: 12, color: LisanTheme.muted),
                  textAlign: TextAlign.center,
                ),
                const SizedBox(height: 16),
                const CircularProgressIndicator(color: LisanTheme.primary),
              ],
            ),
          ),
        _LoadState.error => Center(
            child: Padding(
              padding: const EdgeInsets.all(24),
              child: Column(
                mainAxisSize: MainAxisSize.min,
                children: [
                  Text(
                    _error != null && _error!.contains('no_answers')
                        ? "You didn't answer any questions, so there's nothing to mark yet."
                        : 'Marking is unavailable right now.',
                    textAlign: TextAlign.center,
                    style: LisanTheme.heading(size: 18),
                  ),
                  const SizedBox(height: 8),
                  // The backend's reason in small grey under the friendly
                  // text (omitted for no_answers — the friendly line says it).
                  if (_error != null && !_error!.contains('no_answers'))
                    Text(
                      _error!,
                      textAlign: TextAlign.center,
                      style: LisanTheme.body(size: 11, color: LisanTheme.muted),
                    ),
                  const SizedBox(height: 16),
                  ElevatedButton(
                    style: LisanTheme.primaryOnLight(),
                    onPressed: () {
                      setState(() => _state = _LoadState.loading);
                      final c = widget.controller;
                      c.reportFuture = _mark();
                      c.reportFuture!.then((_) => _restoreFromCache(c)).catchError((e) {
                        _error = e.toString();
                        if (mounted) setState(() => _state = _LoadState.error);
                      });
                    },
                    child: const Text('Try again'),
                  ),
                ],
              ),
            ),
          ),
        _LoadState.ready => _report(),
      },
    );
  }

  Widget _report() {
    final overall = _interlocutor!;
    final assessor = _assessor!;
    final criteria = (assessor['criteria'] as Map<String, dynamic>);

    return ListView(
      padding: const EdgeInsets.fromLTRB(16, 8, 16, 32),
      children: [
        _overallCard(overall),
        const SizedBox(height: 14),
        _hafizCard(criteria),
        const SizedBox(height: 14),
        _betterVersions((assessor['betterVersions'] as List).cast<Map<String, dynamic>>()),
        const SizedBox(height: 14),
        _fluencyCard(),
        const SizedBox(height: 14),
        _transcriptSection(),
        if (_coachPlan != null) ...[
          const SizedBox(height: 14),
          LisanTheme.coachBubble(_coachPlan!.message, title: 'COACH LIS · NEXT STEP'),
        ],
        const SizedBox(height: 24),
        Text(
          'AI practice estimate, not an official SPM grade.',
          textAlign: TextAlign.center,
          style: LisanTheme.body(size: 12, color: LisanTheme.muted),
        ),
      ],
    );
  }

  bool _transcriptExpanded = false;

  Widget _transcriptSection() {
    final lines = widget.controller.transcript;
    return Container(
      decoration: LisanTheme.cardBox(),
      child: Column(
        children: [
          InkWell(
            onTap: () => setState(() => _transcriptExpanded = !_transcriptExpanded),
            borderRadius: const BorderRadius.vertical(top: Radius.circular(22)),
            child: Padding(
              padding: const EdgeInsets.fromLTRB(16, 12, 12, 12),
              child: Row(
                children: [
                  Expanded(child: Text('Full transcript', style: LisanTheme.heading(size: 16))),
                  Icon(
                    _transcriptExpanded ? Icons.expand_less : Icons.expand_more,
                    color: LisanTheme.muted,
                  ),
                ],
              ),
            ),
          ),
          if (_transcriptExpanded)
            Padding(
              padding: const EdgeInsets.fromLTRB(16, 0, 16, 14),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  for (final line in lines)
                    Padding(
                      padding: const EdgeInsets.symmetric(vertical: 2),
                      child: Builder(builder: (context) {
                        final who = switch (line.speaker) {
                          'interlocutor' => 'Puan Rohana',
                          'partner' => widget.controller.partnerName,
                          _ => 'You',
                        };
                        final color = switch (line.speaker) {
                          'interlocutor' => LisanTheme.ink,
                          'partner' => LisanTheme.aina.fg,
                          _ => LisanTheme.primary,
                        };
                        return Text.rich(
                          TextSpan(
                            children: [
                              TextSpan(text: '$who: ', style: LisanTheme.bodyBold(size: 12, color: color)),
                              TextSpan(text: line.text, style: LisanTheme.body(size: 12)),
                            ],
                          ),
                        );
                      }),
                    ),
                ],
              ),
            ),
        ],
      ),
    );
  }

  Widget _overallCard(Map<String, dynamic> overall) {
    final band = overall['band'];
    final lowConf = overall['confidence'] == 'low';
    return Container(
      padding: const EdgeInsets.all(18),
      decoration: BoxDecoration(
        color: LisanTheme.primary,
        borderRadius: BorderRadius.circular(LisanTheme.radiusCard),
      ),
      child: Row(
        children: [
          Container(
            width: 86,
            height: 86,
            decoration: BoxDecoration(
              color: LisanTheme.accentYellow,
              shape: BoxShape.circle,
            ),
            alignment: Alignment.center,
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                Text('$band', style: LisanTheme.heading(size: 30)),
                Text('out of 6', style: LisanTheme.label(size: 9)),
              ],
            ),
          ),
          const SizedBox(width: 16),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text('OVERALL BAND · PUAN ROHANA', style: LisanTheme.label(size: 10, color: Colors.white)),
                const SizedBox(height: 6),
                Text(overall['reason'] as String? ?? '', style: LisanTheme.body(size: 13, color: Colors.white)),
                if (lowConf) ...[
                  const SizedBox(height: 6),
                  Text(
                    'Low confidence — the marking runs disagreed.',
                    style: LisanTheme.body(size: 11, color: LisanTheme.accentYellow),
                  ),
                ],
              ],
            ),
          ),
        ],
      ),
    );
  }

  Widget _hafizCard(Map<String, dynamic> criteria) {
    Widget criterion(String key, String title) {
      final c = criteria[key] as Map<String, dynamic>;
      final band = (c['band'] as num?)?.toInt() ?? 0;
      final evidence = (c['evidence'] as List? ?? []);
      final lowConf = c['confidence'] == 'low';
      return Padding(
        padding: const EdgeInsets.only(top: 12),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              children: [
                Expanded(child: Text(title, style: LisanTheme.bodyBold(size: 14))),
                Text('$band / 6', style: LisanTheme.bodyBold(size: 14)),
              ],
            ),
            const SizedBox(height: 6),
            ClipRRect(
              borderRadius: BorderRadius.circular(4),
              child: LinearProgressIndicator(
                value: band / 6,
                minHeight: 8,
                backgroundColor: const Color(0xFFEFE4D2),
                valueColor: const AlwaysStoppedAnimation(LisanTheme.primary),
              ),
            ),
            const SizedBox(height: 6),
            if ((c['comment'] as String?)?.isNotEmpty == true)
              Text(c['comment'] as String, style: LisanTheme.body(size: 12, color: LisanTheme.muted)),
            for (final q in evidence)
              Padding(
                padding: const EdgeInsets.only(top: 4),
                child: Text('You said: “$q”', style: LisanTheme.body(size: 12, color: LisanTheme.muted)),
              ),
            if (lowConf)
              Text('Low confidence', style: LisanTheme.body(size: 11, color: LisanTheme.judgeGuardrail)),
          ],
        ),
      );
    }

    return Container(
      padding: const EdgeInsets.all(16),
      decoration: LisanTheme.cardBox(),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              LisanTheme.avatar('EH', art: LisanTheme.hafizArt, size: 40),
              const SizedBox(width: 10),
              Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text('Encik Hafiz\'s marks', style: LisanTheme.heading(size: 16)),
                  Text('Every quote checked against what you said', style: LisanTheme.label(size: 10)),
                ],
              ),
            ],
          ),
          criterion('grammar', 'Grammar'),
          criterion('vocabulary', 'Vocabulary'),
          criterion('communicativeCompetence', 'Communicative Competence'),
        ],
      ),
    );
  }

  Widget _betterVersions(List<Map<String, dynamic>> items) {
    if (items.isEmpty) return const SizedBox.shrink();
    return Container(
      padding: const EdgeInsets.all(16),
      decoration: LisanTheme.cardBox(),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text('Your words → a better version', style: LisanTheme.heading(size: 16)),
          const SizedBox(height: 10),
          for (final b in items) ...[
            Container(
              width: double.infinity,
              padding: const EdgeInsets.all(12),
              decoration: BoxDecoration(
                color: const Color(0xFFFFE8E0),
                borderRadius: BorderRadius.circular(12),
              ),
              child: Text(b['original'] as String, style: LisanTheme.body(size: 13)),
            ),
            const Icon(Icons.arrow_downward_rounded, color: LisanTheme.primary, size: 20),
            Container(
              width: double.infinity,
              padding: const EdgeInsets.all(12),
              decoration: BoxDecoration(
                color: LisanTheme.rohana.bg,
                borderRadius: BorderRadius.circular(12),
              ),
              child: Text(b['better'] as String, style: LisanTheme.body(size: 13)),
            ),
            const SizedBox(height: 10),
          ],
        ],
      ),
    );
  }

  Widget _fluencyCard() {
    // Whole-test aggregate, not the last answer's snapshot.
    final f = widget.controller.fluencyAggregate;
    Widget metric(String text) => Container(
          padding: const EdgeInsets.all(12),
          decoration: BoxDecoration(
            color: const Color(0xFFF6F1E7),
            borderRadius: BorderRadius.circular(12),
          ),
          child: Text(text, style: LisanTheme.body(size: 12.5)),
        );
    return Container(
      padding: const EdgeInsets.all(16),
      decoration: LisanTheme.cardBox(),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text('Fluency & clarity', style: LisanTheme.heading(size: 16)),
          const SizedBox(height: 4),
          Text('Measured from your speech timing in code — not judged by AI.',
              style: LisanTheme.label(size: 10)),
          const SizedBox(height: 10),
          if (f == null)
            Text('Fluency not available for this test', style: LisanTheme.body(size: 13, color: LisanTheme.muted))
          else ...[
            if (f['wordsPerMinute'] == null)
              Text('Pace not measured — under 10 s of speech in this test.',
                  style: LisanTheme.body(size: 13, color: LisanTheme.muted))
            else
              Row(children: [
                Expanded(child: metric('${f['wordsPerMinute']} words/min')),
                const SizedBox(width: 8),
                Expanded(
                    child: metric('${f['longPausesPerMinute']} long pauses / min of speech')),
              ]),
            const SizedBox(height: 8),
            Row(children: [
              Expanded(child: metric('${f['fillers']} fillers')),
              const SizedBox(width: 8),
              Expanded(child: metric('${f['unclear']} unclear parts')),
            ]),
            if (f['fillerSource'] == 'groq')
              Padding(
                padding: const EdgeInsets.only(top: 6),
                child: Text(
                  'Fillers counted from the backup transcript (the main one dropped them).',
                  style: LisanTheme.label(size: 10),
                ),
              ),
          ],
        ],
      ),
    );
  }
}
