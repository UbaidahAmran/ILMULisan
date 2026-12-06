import 'dart:async';
import 'dart:io';

import 'package:flutter_tts/flutter_tts.dart';
import 'package:just_audio/just_audio.dart';
import 'package:path_provider/path_provider.dart';
import 'package:record/record.dart';

import 'api.dart';

/// Recording and playback.
///
/// Privacy: answer recordings live only in the temp dir and are deleted
/// immediately after upload — nothing about a student stays on the phone
/// or the server.
class Voice {
  final AudioRecorder _recorder = AudioRecorder();
  final AudioPlayer _player = AudioPlayer();
  final FlutterTts _phoneTts = FlutterTts();

  /// Mic level while recording (dBFS, negative; 0 = clipping). Null when
  /// not recording — the UI shows a live meter from this so the student
  /// can see the mic is working.
  Stream<double>? amplitudeStream;

  Future<String> startAnswerRecording() async {
    final dir = await getTemporaryDirectory();
    final path =
        '${dir.path}/lisan_answer_${DateTime.now().millisecondsSinceEpoch}.m4a';
    final ok = await _recorder.hasPermission();
    if (!ok) {
      throw Exception('microphone permission denied');
    }
    await _recorder.start(
      const RecordConfig(
        encoder: AudioEncoder.aacLc,
        sampleRate: 16000,
        numChannels: 1,
        bitRate: 64000,
      ),
      path: path,
    );
    // dBFS: -45 (quiet) .. 0 (clipping). Normalize to 0..1 for meters.
    amplitudeStream = _recorder
        .onAmplitudeChanged(const Duration(milliseconds: 200))
        .map((a) => ((a.current + 45) / 45).clamp(0.0, 1.0));
    return path;
  }

  /// Stops the amplitude stream (call on every recording end).
  void stopAmplitude() {
    amplitudeStream = null;
  }

  /// Speak `text` as the given speaker via /api/tts and await completion.
  /// `partnerName` selects the partner's voice (female voice_4, male
  /// voice_2). Falls back to phone TTS (en-GB) if the call fails or takes
  /// more than 8s — the test must never get stuck waiting on audio.
  Future<void> say(String text, String speaker, [String? partnerName]) async {
    try {
      final bytes = await Api.tts(text, speaker, partnerName).timeout(
        const Duration(seconds: 8),
        onTimeout: () => throw TimeoutException('tts timed out'),
      );
      // Play from a temp file; deleted after playback.
      final dir = await getTemporaryDirectory();
      final file = File('${dir.path}/lisan_tts.mp3');
      await file.writeAsBytes(bytes);
      try {
        await _player.setFilePath(file.path);
        await _player.play();
        await _player.playerStateStream
            .firstWhere((s) => s.processingState == ProcessingState.completed)
            .timeout(const Duration(seconds: 60));
      } finally {
        await _player.stop();
        try {
          await file.delete();
        } catch (_) {}
      }
      return;
    } catch (e) {
      // fall through to phone TTS
    }
    await _phoneSay(text, speaker, partnerName);
  }

  /// The known male partners — their fallback phone voice sits lower.
  static const _malePartners = {'Haziq', 'Wei Jie', 'Arvin'};

  Future<void> _phoneSay(String text, String speaker, [String? partnerName]) async {
    await _phoneTts.setLanguage('en-GB');
    // Fallback phone voice: interlocutor measured; female partners
    // higher, male partners (Haziq, Wei Jie, Arvin) lower. Unknown names
    // default to the female pitch. (Coach Lis is text-only and never
    // goes through say().)
    double pitch;
    if (speaker != 'partner') {
      pitch = 0.95;
    } else {
      pitch = (partnerName != null && _malePartners.contains(partnerName)) ? 0.9 : 1.25;
    }
    await _phoneTts.setPitch(pitch);
    await _phoneTts.setSpeechRate(0.5);
    await _phoneTts.awaitSpeakCompletion(true);
    await _phoneTts.speak(text);
  }

  /// Stop recording, upload, then delete the local file. Returns the
  /// transcript (and fluency) — never the audio.
  Future<TranscribeResult> stopAndTranscribe(String path) async {
    await _recorder.stop();
    stopAmplitude();
    try {
      return await Api.transcribe(path);
    } finally {
      try {
        await File(path).delete();
      } catch (_) {}
    }
  }

  /// Tear everything down when the exam screen closes: stop playback and
  /// phone TTS mid-sentence if needed, stop the recorder and delete any
  /// in-progress recording (privacy: no orphaned answer audio on disk).
  Future<void> stopAll() async {
    stopAmplitude();
    try {
      await _player.stop();
    } catch (_) {}
    try {
      await _phoneTts.stop();
    } catch (_) {}
    String? pending;
    try {
      pending = await _recorder.stop();
    } catch (_) {}
    if (pending != null) {
      try {
        await File(pending).delete();
      } catch (_) {}
    }
  }
}
