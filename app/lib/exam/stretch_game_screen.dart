import 'dart:async';

import 'package:flutter/material.dart';

import '../services/api.dart';
import '../theme.dart';
import '../services/voice.dart';
import 'progress_store.dart';

/// "Stretch It!": a flat short answer is shown; the student has 30 seconds
/// to say (or type) a stronger version. Scored 0-30 XP with one tip.
class StretchGameScreen extends StatefulWidget {
  const StretchGameScreen({super.key});

  @override
  State<StretchGameScreen> createState() => _StretchGameScreenState();
}

class _StretchGameScreenState extends State<StretchGameScreen> {
  static const _flatAnswers = [
    'I like football. It is fun.',
    'My favourite food is nasi lemak. It is nice.',
    'I live in Kuantan. It is a town.',
    'My best friend is Aiman. He is friendly.',
    'I watch TV after school. It is relaxing.',
  ];

  String _original = _flatAnswers.first;
  _Stage _stage = _Stage.intro;
  int _secondsLeft = 30;
  Timer? _timer;
  String? _recordingPath;
  final _typedController = TextEditingController();
  final _voice = Voice();
  StretchResult? _result;
  bool _scoring = false;

  @override
  void dispose() {
    _timer?.cancel();
    _typedController.dispose();
    super.dispose();
  }

  void _start() {
    _original = (_flatAnswers..shuffle()).first;
    _secondsLeft = 30;
    _result = null;
    _typedController.clear();
    setState(() => _stage = _Stage.answering);
    _timer = Timer.periodic(const Duration(seconds: 1), (t) {
      if (_secondsLeft <= 1) {
        t.cancel();
        setState(() {
          _secondsLeft = 0;
          _stage = _Stage.submitting;
        });
      } else {
        setState(() => _secondsLeft--);
      }
    });
  }

  Future<void> _submit(String attempt) async {
    if (attempt.trim().isEmpty || _scoring) return;
    _timer?.cancel();
    setState(() {
      _scoring = true;
      _stage = _Stage.submitting;
    });
    try {
      _result = await Api.stretchScore(original: _original, attempt: attempt.trim());
      await ProgressStore.addXp(_result!.score);
      await ProgressStore.recordPartPractice();
    } catch (_) {
      _result = const StretchResult(
        score: 0,
        tip: 'Scoring is unavailable right now — try again in a moment.',
        source: 'code',
      );
    }
    if (mounted) {
      setState(() {
        _scoring = false;
        _stage = _Stage.result;
      });
    }
  }

  Future<void> _startRecording() async {
    if (_stage != _Stage.answering) return;
    try {
      final path = await _voice.startAnswerRecording();
      setState(() => _recordingPath = path);
    } catch (_) {
      // permission denied: typing still works
    }
  }

  Future<void> _stopRecordingAndSubmit() async {
    final path = _recordingPath;
    if (path == null) return;
    setState(() => _recordingPath = null);
    final result = await _voice.stopAndTranscribe(path);
    if (result.text.trim().isEmpty) return;
    await _submit(result.text);
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(title: const Text('Stretch It!')),
      body: Padding(
        padding: const EdgeInsets.all(20),
        child: switch (_stage) {
          _Stage.intro => _intro(),
          _Stage.answering => _answering(),
          _Stage.submitting => const Center(child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                CircularProgressIndicator(),
                SizedBox(height: 16),
                Text('Scoring your answer…'),
              ],
            )),
          _Stage.result => _resultView(),
        },
      ),
    );
  }

  Widget _intro() => Center(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            const Text('💪', style: TextStyle(fontSize: 48), textAlign: TextAlign.center),
            const SizedBox(height: 8),
            const Text(
              'Stretch It!',
              textAlign: TextAlign.center,
              style: TextStyle(fontSize: 24, fontWeight: FontWeight.bold),
            ),
            const SizedBox(height: 8),
            const Text(
              'You\'ll see a flat, short answer. You have 30 seconds to say '
              'a stronger version — add details, better words, linking words.',
              textAlign: TextAlign.center,
            ),
            const SizedBox(height: 24),
            FilledButton(onPressed: _start, child: const Text('Start (30 s)')),
          ],
        ),
      );

  Widget _answering() {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Card(
          color: LisanTheme.accentYellow.withValues(alpha: 0.25),
          child: Padding(
            padding: const EdgeInsets.all(14),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text('Flat answer:', style: LisanTheme.label()),
                const SizedBox(height: 4),
                Text('"$_original"', style: const TextStyle(fontSize: 16)),
              ],
            ),
          ),
        ),
        const SizedBox(height: 12),
        Text(
          _secondsLeft == 30 ? 'Go!' : '$_secondsLeft s left',
          textAlign: TextAlign.center,
          style: TextStyle(
            fontSize: 32,
            fontWeight: FontWeight.bold,
            color: _secondsLeft <= 10 ? LisanTheme.judgeGuardrail : LisanTheme.primary,
          ),
        ),
        LinearProgressIndicator(value: _secondsLeft / 30, minHeight: 6),
        const SizedBox(height: 16),
        // Tap to start, tap to stop (hold-to-speak loses the gesture to the
        // permission dialog on first ever use).
        FilledButton.icon(
          style: FilledButton.styleFrom(
            backgroundColor: _recordingPath == null ? LisanTheme.primary : LisanTheme.judgeGuardrail,
            foregroundColor: Colors.white,
            minimumSize: const Size.fromHeight(56),
            iconColor: LisanTheme.accentYellow,
            textStyle: LisanTheme.bodyBold(size: 15, color: Colors.white),
            shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(LisanTheme.radiusButton)),
          ),
          onPressed: _recordingPath == null ? _startRecording : _stopRecordingAndSubmit,
          icon: Icon(_recordingPath == null ? Icons.mic_rounded : Icons.stop_rounded),
          label: Text(_recordingPath == null ? 'Tap to speak' : 'Stop and send'),
        ),
        Padding(
          padding: const EdgeInsets.symmetric(vertical: 4),
          child: Text('or type it', textAlign: TextAlign.center, style: LisanTheme.label()),
        ),
        Row(
          children: [
            Expanded(
              child: TextField(
                controller: _typedController,
                maxLines: 2,
                decoration: const InputDecoration(
                  isDense: true,
                  border: OutlineInputBorder(),
                  hintText: 'Type your stronger version…',
                ),
                onSubmitted: _submit,
              ),
            ),
            const SizedBox(width: 8),
            IconButton.filled(
              onPressed: () => _submit(_typedController.text),
              icon: const Icon(Icons.send),
            ),
          ],
        ),
      ],
    );
  }

  Widget _resultView() {
    final r = _result!;
    return Center(
      child: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Text(
            '+$r.score XP',
            textAlign: TextAlign.center,
            style: TextStyle(
              fontSize: 40,
              fontWeight: FontWeight.bold,
              color: r.score >= 20 ? LisanTheme.judgeRule : (r.score >= 10 ? LisanTheme.judgeGuardrail : Colors.red),
            ),
          ),
          const SizedBox(height: 8),
          Card(
            child: Padding(
              padding: const EdgeInsets.all(14),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  const Text('Coach\'s tip', style: TextStyle(fontWeight: FontWeight.bold)),
                  const SizedBox(height: 4),
                  Text(r.tip),
                ],
              ),
            ),
          ),
          const SizedBox(height: 16),
          OutlinedButton(onPressed: _start, child: const Text('Play again')),
        ],
      ),
    );
  }
}

enum _Stage { intro, answering, submitting, result }
