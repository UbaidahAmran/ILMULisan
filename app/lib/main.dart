import 'package:flutter/material.dart';

import 'services/api.dart';
import 'services/voice.dart';

void main() {
  runApp(const LisanApp());
}

class LisanApp extends StatelessWidget {
  const LisanApp({super.key});

  @override
  Widget build(BuildContext context) {
    return MaterialApp(
      title: 'Lisan',
      debugShowCheckedModeBanner: false,
      theme: ThemeData(
        colorScheme: ColorScheme.fromSeed(seedColor: const Color(0xFF0B7A75)),
        useMaterial3: true,
      ),
      home: const TestScreen(),
    );
  }
}

/// Single smoke-test screen: TTS playback and record → transcribe.
class TestScreen extends StatefulWidget {
  const TestScreen({super.key});

  @override
  State<TestScreen> createState() => _TestScreenState();
}

enum _MicState { idle, recording, uploading }

class _TestScreenState extends State<TestScreen> {
  final _voice = Voice();
  var _busy = false;
  var _micState = _MicState.idle;
  String? _recordingPath;
  String _status = '';
  TranscribeResult? _result;

  Future<void> _examinerHello() async {
    if (_busy) return;
    setState(() => _busy = true);
    try {
      setState(() => _status = 'speaking...');
      await _voice.say('Good morning. Welcome to your speaking test.', 'interlocutor');
      setState(() => _status = '');
    } catch (e) {
      setState(() => _status = 'tts error: $e');
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  Future<void> _micButton() async {
    if (_micState != _MicState.idle) {
      // stop → upload → show result
      setState(() => _micState = _MicState.uploading);
      try {
        final result = await _voice.stopAndTranscribe(_recordingPath!);
        setState(() {
          _result = result;
          _status = '';
        });
      } catch (e) {
        setState(() => _status = 'transcribe error: $e');
      } finally {
        if (mounted) setState(() => _micState = _MicState.idle);
      }
      return;
    }
    if (_busy) return;
    setState(() => _busy = true);
    try {
      final path = await _voice.startAnswerRecording();
      setState(() {
        _recordingPath = path;
        _micState = _MicState.recording;
        _result = null;
        _status = 'recording... tap again to stop';
      });
    } catch (e) {
      setState(() => _status = 'mic error: $e');
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final f = _result?.fluency;
    return Scaffold(
      appBar: AppBar(title: const Text('Lisan — build test')),
      body: Padding(
        padding: const EdgeInsets.all(24),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            FilledButton.icon(
              onPressed: _busy || _micState != _MicState.idle ? null : _examinerHello,
              icon: const Icon(Icons.record_voice_over),
              label: const Text('Examiner says hello'),
            ),
            const SizedBox(height: 16),
            FilledButton.tonalIcon(
              onPressed: _micState == _MicState.uploading ? null : _micButton,
              icon: Icon(
                _micState == _MicState.recording ? Icons.stop : Icons.mic,
                color: _micState == _MicState.recording ? Colors.red : null,
              ),
              label: Text(
                _micState == _MicState.recording
                    ? 'Stop'
                    : _micState == _MicState.uploading
                        ? 'Uploading...'
                        : 'Record answer',
              ),
            ),
            if (_status.isNotEmpty) ...[
              const SizedBox(height: 16),
              Text(_status, style: const TextStyle(color: Colors.blueGrey)),
            ],
            if (_result != null) ...[
              const SizedBox(height: 24),
              const Text('Transcript', style: TextStyle(fontWeight: FontWeight.bold)),
              Text(_result!.text),
              const SizedBox(height: 16),
              if (f != null) ...[
                const Text('Fluency', style: TextStyle(fontWeight: FontWeight.bold)),
                Text('${f.wordsPerMinute} wpm — ${f.wordsPerMinuteLabel}'),
                Text('${f.longPausesCount} long pauses — ${f.longPausesLabel}'),
                Text('${f.fillers} fillers — ${f.fillersLabel}'),
              ] else
                const Text('Fluency not available for this answer'),
            ],
          ],
        ),
      ),
    );
  }
}
