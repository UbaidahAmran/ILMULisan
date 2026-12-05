import 'dart:convert';

import 'package:flutter/material.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../services/api.dart';
import 'exam_controller.dart';

/// The practice report: Puan Rohana's overall band, Encik Hafiz's three
/// criterion bands with evidence, "your words → better version", fluency
/// card, low-confidence notes, and the disclaimer footer.
/// Saved to local storage (phone only) for history.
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
  String? _error;

  @override
  void initState() {
    super.initState();
    _mark();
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
      await ReportHistory.save(_buildReport());
      if (mounted) setState(() => _state = _LoadState.ready);
    } catch (e) {
      _error = e.toString();
      if (mounted) setState(() => _state = _LoadState.error);
    }
  }

  Map<String, dynamic> _buildReport() => {
        'at': DateTime.now().toIso8601String(),
        'interlocutor': _interlocutor,
        'assessor': _assessor,
        'fluency': widget.controller.lastFluency == null
            ? null
            : {
                'wpm': widget.controller.lastFluency!.wordsPerMinute,
                'wpmLabel': widget.controller.lastFluency!.wordsPerMinuteLabel,
                'speechSeconds': widget.controller.lastFluency!.speechSeconds,
                'longPauses': widget.controller.lastFluency!.longPausesCount,
                'fillers': widget.controller.lastFluency!.fillers,
                'unclear': widget.controller.lastFluency!.unclearSegmentsCount,
              },
      };

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(title: const Text('Your practice report')),
      body: switch (_state) {
        _LoadState.loading => const Center(child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              CircularProgressIndicator(),
              SizedBox(height: 16),
              Text('Puan Rohana and Encik Hafiz are marking…'),
            ],
          )),
        _LoadState.error => Center(
            child: Padding(
              padding: const EdgeInsets.all(24),
              child: Column(
                mainAxisSize: MainAxisSize.min,
                children: [
                  const Text('Marking is unavailable right now.'),
                  const SizedBox(height: 8),
                  Text(_error ?? '', style: const TextStyle(fontSize: 12, color: Colors.grey)),
                  const SizedBox(height: 16),
                  FilledButton(onPressed: _mark, child: const Text('Try again')),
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
      padding: const EdgeInsets.all(16),
      children: [
        _overallCard(overall),
        const SizedBox(height: 12),
        for (final key in const ['grammar', 'vocabulary', 'communicativeCompetence'])
          _criterionCard(key, criteria[key] as Map<String, dynamic>),
        const SizedBox(height: 12),
        _betterVersions((assessor['betterVersions'] as List).cast<Map<String, dynamic>>()),
        const SizedBox(height: 12),
        _fluencyCard(),
        if ((assessor['reMarkNote'] as String?) != null) ...[
          const SizedBox(height: 12),
          _noteCard(assessor['reMarkNote'] as String),
        ],
        const SizedBox(height: 24),
        const Text(
          'AI practice estimate, not an official SPM grade.',
          textAlign: TextAlign.center,
          style: TextStyle(fontSize: 12, color: Colors.grey),
        ),
        const SizedBox(height: 8),
        Text(
          'Marked 3× per marker, median taken · evidence quotes verified against your own words',
          textAlign: TextAlign.center,
          style: TextStyle(fontSize: 10, color: Colors.grey.shade400),
        ),
      ],
    );
  }

  Widget _overallCard(Map<String, dynamic> overall) {
    final band = overall['band'];
    final lowConf = overall['confidence'] == 'low';
    return Card(
      color: Theme.of(context).colorScheme.primaryContainer,
      child: Padding(
        padding: const EdgeInsets.all(16),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              children: [
                const Text('👩🏻‍🏫 ', style: TextStyle(fontSize: 20)),
                Expanded(
                  child: Text(
                    'Puan Rohana · Overall Spoken Performance',
                    style: Theme.of(context).textTheme.titleMedium,
                  ),
                ),
                _bandBadge(band),
              ],
            ),
            const SizedBox(height: 8),
            Text(overall['reason'] as String? ?? ''),
            if (lowConf) ...[
              const SizedBox(height: 8),
              Text(
                'Marked with low confidence — the marking runs disagreed. Treat this band as a rough guide.',
                style: TextStyle(fontSize: 12, color: Colors.orange.shade900),
              ),
            ],
          ],
        ),
      ),
    );
  }

  Widget _criterionCard(String key, Map<String, dynamic> c) {
    final lowConf = c['confidence'] == 'low';
    return Card(
      child: Padding(
        padding: const EdgeInsets.all(16),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              children: [
                const Text('🧑🏽‍📝 ', style: TextStyle(fontSize: 20)),
                Expanded(child: Text('${c['title']} (Encik Hafiz)', style: Theme.of(context).textTheme.titleMedium)),
                _bandBadge(c['band']),
              ],
            ),
            if ((c['comment'] as String?)?.isNotEmpty == true) ...[
              const SizedBox(height: 8),
              Text(c['comment'] as String),
            ],
            for (final q in (c['evidence'] as List? ?? []))
              Padding(
                padding: const EdgeInsets.only(left: 12, top: 6),
                child: Text('“$q”', style: const TextStyle(fontSize: 12, fontStyle: FontStyle.italic, color: Colors.grey)),
              ),
            if (lowConf) ...[
              const SizedBox(height: 8),
              Text(
                'Low confidence — the marking runs disagreed.',
                style: TextStyle(fontSize: 12, color: Colors.orange.shade900),
              ),
            ],
          ],
        ),
      ),
    );
  }

  Widget _betterVersions(List<Map<String, dynamic>> items) {
    if (items.isEmpty) return const SizedBox.shrink();
    return Card(
      child: Padding(
        padding: const EdgeInsets.all(16),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text('Your words → better version', style: Theme.of(context).textTheme.titleMedium),
            const SizedBox(height: 8),
            for (final b in items) ...[
              Text('❌ ${b['original']}', style: const TextStyle(fontSize: 13)),
              Text('✅ ${b['better']}', style: const TextStyle(fontSize: 13, color: Colors.teal)),
              const SizedBox(height: 8),
            ],
          ],
        ),
      ),
    );
  }

  Widget _fluencyCard() {
    final c = widget.controller;
    final f = c.lastFluency;
    return Card(
      child: Padding(
        padding: const EdgeInsets.all(16),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text('Fluency & clarity', style: Theme.of(context).textTheme.titleMedium),
            const SizedBox(height: 8),
            Text(f == null
                ? 'Fluency not available for this test'
                : '${c.wpmDisplay}\n'
                    '${f.longPausesCount} long pauses — ${f.longPausesLabel}\n'
                    '${f.fillers} fillers — ${f.fillersLabel}\n'
                    '${f.unclearSegmentsCount} unclear parts'),
            const SizedBox(height: 4),
            const Text(
              'Measured from your speech timing in code — not judged by AI.',
              style: TextStyle(fontSize: 10, color: Colors.grey),
            ),
          ],
        ),
      ),
    );
  }

  Widget _noteCard(String note) => Card(
        color: Colors.orange.shade50,
        child: Padding(
          padding: const EdgeInsets.all(12),
          child: Text(note, style: const TextStyle(fontSize: 12)),
        ),
      );

  Widget _bandBadge(dynamic band) => Container(
        padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 4),
        decoration: BoxDecoration(
          color: Theme.of(context).colorScheme.primary,
          borderRadius: BorderRadius.circular(20),
        ),
        child: Text(
          'band $band',
          style: const TextStyle(color: Colors.white, fontWeight: FontWeight.bold),
        ),
      );
}

/// Report history, on the phone only — the server stores nothing about
/// students. Keeps the last 20 reports.
class ReportHistory {
  static const _key = 'lisan.reports';

  static Future<void> save(Map<String, dynamic> report) async {
    try {
      final prefs = await SharedPreferences.getInstance();
      final raw = prefs.getString(_key);
      final list = raw == null ? <Map<String, dynamic>>[] : (jsonDecode(raw) as List).cast<Map<String, dynamic>>().toList();
      list.insert(0, report);
      if (list.length > 20) list.removeRange(20, list.length);
      await prefs.setString(_key, jsonEncode(list));
    } catch (_) {
      // History is best-effort; never block the report on it.
    }
  }

  static Future<List<Map<String, dynamic>>> load() async {
    try {
      final prefs = await SharedPreferences.getInstance();
      final raw = prefs.getString(_key);
      if (raw == null) return [];
      return (jsonDecode(raw) as List).cast<Map<String, dynamic>>();
    } catch (_) {
      return [];
    }
  }
}
