import 'dart:async';

import 'package:flutter/foundation.dart';

import '../services/api.dart';
import '../services/voice.dart';

/// The exam state machine. Fixed structure in code; AI only for Dex's
/// decisions and Puan Rohana's/Aina's free lines. Every AI failure falls
/// back to a stock line or rule default — the exam never gets stuck.
class ExamController extends ChangeNotifier {
  // ---- exam content (injected by the test builder) ----
  final Map<String, dynamic> test;
  final String partnerPersonality; // chatty | average | shy
  final bool silentMode; // type only, no mic

  // ---- dependencies ----
  final Voice _voice;
  final Future<String?> Function()? _onRecordStart;
  final Future<TranscribeResult?> Function(String path)? _onRecordStop;

  // ---- transcript + dex log ----
  final List<ExamLine> transcript = [];
  final List<DexLogEntry> dexLog = [];

  // ---- state ----
  int part = 0; // 0 = not started, 1..3
  int qIndex = 0; // question index within the part
  int followUpsUsed = 0;
  int partnerTurn = 0;
  String phase = 'idle'; // idle | speaking | awaiting_answer | recording | uploading | finished
  String? speakingWho; // interlocutor | partner | student (for highlight)
  String? cueCardTopic;
  Timer? _timer;
  DateTime _partStart = DateTime.now();
  String? _recordingPath;
  bool _running = true;

  static const _partSeconds = {1: 240, 2: 100, 3: 150};

  ExamController({
    required this.test,
    required this.partnerPersonality,
    required this.silentMode,
    required Voice voice,
    Future<String?> Function()? onRecordStart,
    Future<TranscribeResult?> Function(String path)? onRecordStop,
  })  : _voice = voice,
        _onRecordStart = onRecordStart,
        _onRecordStop = onRecordStop;

  double get secondsLeft {
    if (part == 0) return 0;
    final elapsed = DateTime.now().difference(_partStart).inSeconds;
    return ((_partSeconds[part] ?? 120) - elapsed).toDouble();
  }

  // =================================================================
  // Fixed exam script — official wording, decided in code.
  // =================================================================

  static const _p1Intro =
      'Good morning. This is the speaking test for SPM 1119/3. '
      'In Part One, I will ask you some questions about yourself. '
      'Please answer clearly.';
  static const _p2Intro =
      'Thank you. Now Part Two. You will be given a topic to talk about. '
      'You have twenty seconds to prepare, and about one minute to speak. '
      'You may look at the card while you are speaking.';
  static const _p2PrepDone = 'Your preparation time is over. Please begin.';
  static const _p2TimeUp =
      'Thank you. That is the end of Part Two.';
  static const _p3Lead =
      'Now Part Three. In this part, you and your partner will discuss a '
      'situation together. Here is the situation.';
  static const _p3Look =
      'You have twenty seconds to look at the mind map. '
      'Try to reach an agreement.';
  static const _p3TimeUp =
      'Thank you. That is the end of the speaking test.';
  static const _askMoreLine =
      'Could you tell me a little more about that, please?';
  static const _steerFallbackCue =
      'Give your view on one of the other options, then ask the candidate what they think.';

  bool get _canHear => !silentMode;

  /// For part practice: 1 = only Part 1, 2 = only Part 2, 3 = only Part 3,
  /// null = the full test. Set before start().
  int? onlyPart;

  /// Fixed exam-script steps (grey in the judge view): part starts, prep
  /// time, part ends. Logged like Dex's decisions so the whole exam flow
  /// is visible in one timeline.
  void _logScript(String step) {
    dexLog.add(DexLogEntry.script(DateTime.now(), step));
    notifyListeners();
  }

  Future<void> start() async {
    phase = 'speaking';
    notifyListeners();
    if (onlyPart == 2) {
      await _beginPart2();
      return;
    }
    if (onlyPart == 3) {
      await _beginPart3();
      return;
    }
    _logScript('Exam starts — Part 1: Interview');
    await _sayInterlocutor(_p1Intro);
    part = 1;
    qIndex = 0;
    followUpsUsed = 0;
    _partStart = DateTime.now();
    _startTimer();
    await _askNextP1Question();
  }

  Future<void> _askNextP1Question() async {
    final questions = (test['part1']['questions'] as List).cast<String>();
    if (qIndex >= questions.length) {
      await _finishPart1();
      return;
    }
    phase = 'awaiting_answer';
    notifyListeners();
    await _sayInterlocutor(questions[qIndex]);
  }

  Future<void> _finishPart1() async {
    _stopTimer();
    _logScript('Part 1 ends');
    if (onlyPart == 1) {
      phase = 'finished';
      notifyListeners();
      return;
    }
    phase = 'speaking';
    notifyListeners();
    await _sayInterlocutor(_p2Intro);
    await _beginPart2Core();
  }

  Future<void> _beginPart2() async {
    phase = 'speaking';
    notifyListeners();
    await _sayInterlocutor(_p2Intro);
    await _beginPart2Core();
  }

  Future<void> _beginPart2Core() async {
    final card = test['part2'] as Map<String, dynamic>;
    cueCardTopic = card['topic'] as String;
    notifyListeners();
    part = 2;
    followUpsUsed = 0;
    _logScript('Part 2 begins: Long turn — 20 s preparation');
    _partStart = DateTime.now().add(const Duration(seconds: -20)); // prep counts
    _startTimer();

    // 20 s preparation (code, never AI)
    await Future.delayed(const Duration(seconds: 20));
    if (!_running) return;
    _logScript('Preparation time over — speaking begins');
    phase = 'awaiting_answer';
    notifyListeners();
    await _sayInterlocutor(_p2PrepDone);
  }

  Future<void> _finishPart2() async {
    _stopTimer();
    _logScript('Part 2 ends');
    phase = 'speaking';
    notifyListeners();
    // Rounding-off question from the cue card itself: Dex has no call to
    // make here — the code asks it.
    _logScript('Rounding-off question (fixed script)');
    await _sayInterlocutor(_p2RoundingOff);
    // Actually wait for the student's short answer before ending the part.
    await _waitForStudentAnswer();
    await _sayInterlocutor(_p2TimeUp);

    if (onlyPart == 2) {
      phase = 'finished';
      notifyListeners();
      return;
    }
    await _sayInterlocutor(_p3Lead);
    await _sayInterlocutor(_p3Situation);
    await _sayInterlocutor(_p3Look);
    await _beginPart3Core();
  }

  Completer<void>? _answerCompleter;

  /// Sets awaiting_answer and waits until studentAnswered() fires (or the
  /// controller is disposed). Part 2's rounding-off answer needs a real wait,
  /// unlike the timed parts where the answer loop drives the flow.
  Future<void> _waitForStudentAnswer() async {
    _answerCompleter = Completer<void>();
    phase = 'awaiting_answer';
    notifyListeners();
    await _answerCompleter!.future;
    _answerCompleter = null;
  }

  Future<void> _beginPart3() async {
    phase = 'speaking';
    notifyListeners();
    await _sayInterlocutor(_p3Lead);
    await _sayInterlocutor(_p3Situation);
    await _sayInterlocutor(_p3Look);
    await _beginPart3Core();
  }

  Future<void> _beginPart3Core() async {
    part = 3;
    partnerTurn = 0;
    _logScript('Part 3 begins: Discussion — 20 s to look at the mind map');
    _partStart = DateTime.now().add(const Duration(seconds: -20)); // look time
    _startTimer();

    // 20 s to look at the mind map
    await Future.delayed(const Duration(seconds: 20));
    if (!_running) return;
    await _partnerOpens();
  }

  String get _p3Situation =>
      (test['part3'] as Map<String, dynamic>)['situation'] as String? ?? '';

  /// Rounding-off question from the Part 2 card (falls back to a stock
  /// line if a hand-built test lacks it).
  String get _p2RoundingOff =>
      (test['part2'] as Map<String, dynamic>)['responseQ'] as String? ??
      'Do you think your friends would enjoy that too?';

  Future<void> _partnerOpens() async {
    partnerTurn = 1; // Aina opens: exchange 1 of 3
    phase = 'awaiting_answer';
    notifyListeners();
    await _sayPartner(null);
  }

  Future<void> _finishPart3() async {
    _stopTimer();
    _logScript('Part 3 ends — discussion over');
    // Fixed script close: the decision question, one answer, the further
    // question, one answer, then the test close.
    phase = 'speaking';
    notifyListeners();
    _logScript('Decision question (fixed script)');
    await _sayInterlocutor(_p3DecisionQ);
    await _waitForStudentAnswer();
    _logScript('Further question (fixed script)');
    await _sayInterlocutor(_p3FurtherQ);
    await _waitForStudentAnswer();
    _logScript('Speaking test over');
    phase = 'finished';
    notifyListeners();
    await _sayInterlocutor(_p3TimeUp);
  }

  String get _p3DecisionQ =>
      (test['part3'] as Map<String, dynamic>)['decisionQ'] as String? ??
      'So, which option have you and your partner decided on?';

  String get _p3FurtherQ =>
      (test['part3'] as Map<String, dynamic>)['furtherQ'] as String? ??
      'Why do you think that is the best choice?';

  /// True once the whole test has ended — the UI then offers the report.
  bool get isFinished => phase == 'finished';

  // =================================================================
  // Student answer intake: voice or typed.
  // =================================================================

  Future<void> studentAnswered(String text, {int? wpm}) async {
    // Ignore anything once the test is over (late UI callbacks).
    if (phase == 'finished') return;

    // The answer belongs to a pending rounding-off wait (Part 2): record
    // it, release the waiting flow, and RETURN — the caller continues the
    // exam. Carrying on here would run Dex in parallel with _finishPart2.
    final completer = _answerCompleter;
    if (completer != null) {
      _answerCompleter = null;
      transcript.add(ExamLine('student', part, text));
      phase = 'thinking';
      notifyListeners();
      completer.complete();
      return;
    }

    transcript.add(ExamLine('student', part, text));
    phase = 'thinking';
    notifyListeners();

    // If the clock ran out during this answer, end the part — no Dex call.
    if (_timeUp) {
      await _endCurrentPart();
      return;
    }

    // Fluency note: only report WPM when speech >= 10s (handled by the UI
    // receiving the fluency object; the controller just carries the text).

    if (part == 3) {
      await _handlePart3Exchange();
      return;
    }

    // Parts 1 & 2: ask Dex what to do next.
    final wordCount = text.split(RegExp(r'\s+')).where((w) => w.isNotEmpty).length;
    DexDecision decision;
    try {
      decision = await Api.dexDecide(
        part: part,
        lastAnswer: text,
        wordCount: wordCount,
        secondsLeft: secondsLeft,
        followUpsUsed: followUpsUsed,
        partnerPersonality: partnerPersonality,
        history: _historyForApi(),
      );
    } catch (_) {
      decision = const DexDecision(action: 'move_on', reason: 'network', source: 'guardrail');
    }
    dexLog.add(DexLogEntry(DateTime.now(), decision));
    notifyListeners();

    switch (decision.action) {
      case 'follow_up':
      case 'ask_more':
        followUpsUsed++;
        if (decision.action == 'ask_more' && decision.source != 'ai') {
          await _sayInterlocutor(_askMoreLine);
        } else {
          await _sayAiInterlocutor();
        }
        phase = 'awaiting_answer';
        notifyListeners();
        return;
      case 'move_on':
        await _advanceToNext();
        return;
      case 'steer_partner':
        if (part == 3) {
          await steerFromDecision(_steerFallbackCue);
        } else {
          // steer_partner outside Part 3 is unexpected: treat as move_on.
          await _advanceToNext();
        }
        return;
      default:
        // Unknown action: never leave the exam sitting in 'thinking'.
        dexLog.add(DexLogEntry(
          DateTime.now(),
          DexDecision(
            action: 'move_on',
            reason: 'unknown action "${decision.action}" treated as move_on',
            source: 'guardrail',
          ),
        ));
        notifyListeners();
        await _advanceToNext();
        return;
    }
  }

  /// Advance the exam after a move_on-equivalent decision: next question
  /// in Part 1, or the part-end flow otherwise.
  Future<void> _advanceToNext() async {
    if (part == 1) {
      qIndex++;
      followUpsUsed = 0;
      await _askNextP1Question();
    } else if (part == 2) {
      await _finishPart2();
    } else {
      await _finishPart3();
    }
  }

  Future<void> _handlePart3Exchange() async {
    // Finish after Aina's turn 3 and the student's reply to it.
    if (secondsLeft < 15 || partnerTurn >= 3) {
      await _finishPart3();
      return;
    }
    partnerTurn++; // the student just answered exchange N; Aina speaks N+1
    // After the student speaks, Aina responds; then it's the student's turn.
    phase = 'awaiting_answer';
    notifyListeners();
    await _sayPartner(null);
  }

  // =================================================================
  // Speaking helpers — every AI failure has a stock fallback.
  // =================================================================

  Future<void> _sayInterlocutor(String fixedLine) async {
    final phaseBefore = phase;
    speakingWho = 'interlocutor';
    phase = 'speaking';
    notifyListeners();
    transcript.add(ExamLine('interlocutor', part, fixedLine));
    notifyListeners();
    if (_canHear) {
      await _voice.say(fixedLine, 'interlocutor').catchError((_) {});
    }
    speakingWho = null;
    await Future.delayed(const Duration(milliseconds: 300));
    // Restore the caller's phase: if the student's turn was open before
    // Puan Rohana spoke (e.g. she asked the question), keep it open —
    // otherwise the answer controls never reappear.
    if (_timeUp) {
      // Clock ran out while she was speaking: end the part now.
      await _endCurrentPart();
      return;
    }
    if (phaseBefore == 'awaiting_answer' && _running) {
      phase = 'awaiting_answer';
      notifyListeners();
    }
  }

  Future<void> _sayAiInterlocutor() async {
    String line;
    try {
      line = await Api.turn(
        role: 'interlocutor',
        part: part,
        context: part == 2 ? {'topic': cueCardTopic} : {},
        history: _historyForApi(),
      );
    } catch (_) {
      line = _askMoreLine; // stock fallback
    }
    await _sayInterlocutor(line);
  }

  Future<void> _sayPartner(String? cue) async {
    speakingWho = 'partner';
    phase = 'speaking';
    notifyListeners();
    String line;
    try {
      line = await Api.turn(
        role: 'partner',
        part: 3,
        context: {
          'situation': (test['part3'] as Map<String, dynamic>)['situation'],
          'options': (test['part3'] as Map<String, dynamic>)['options'],
          // Aina's turn number starts at 1 (the backend rejects 0);
          // partnerTurn counts completed exchanges before this one.
          'partnerTurn': partnerTurn + 1,
          'personality': partnerPersonality,
          if (cue != null) 'cue': cue,
        },
        history: _historyForApi(),
      );
    } catch (_) {
      line = "I think that's a good point. Which option do you prefer?"; // stock fallback
    }
    transcript.add(ExamLine('partner', 3, line));
    notifyListeners();
    if (_canHear) {
      await _voice.say(line, 'partner').catchError((_) {});
    }
    speakingWho = null;
    // If the clock ran out while Aina was speaking, end the part now
    // instead of handing the turn back.
    if (_timeUp) {
      await _endCurrentPart();
      return;
    }
    phase = 'awaiting_answer';
    notifyListeners();
  }

  Future<void> steerFromDecision(String cue) => _sayPartner(cue);

  List<Map<String, dynamic>> _historyForApi() => transcript
      .takeLast(20)
      .map((l) => {'speaker': l.speaker, 'part': l.part, 'text': l.text})
      .toList();

  // =================================================================
  // Recording (wired by the UI when not in silent mode).
  // =================================================================

  Future<void> startRecording() async {
    if (silentMode || _onRecordStart == null) return;
    phase = 'recording';
    notifyListeners();
    _recordingPath = await _onRecordStart();
    if (_recordingPath == null) {
      phase = 'awaiting_answer';
      notifyListeners();
      return;
    }
    // A forgotten mic must not upload a huge file: auto-stop after 120 s.
    _recordingGuard?.cancel();
    _recordingGuard = Timer(const Duration(seconds: 120), () {
      if (phase == 'recording') {
        stopRecordingAndSubmit();
      }
    });
  }

  Timer? _recordingGuard;

  Future<void> stopRecordingAndSubmit() async {
    _recordingGuard?.cancel();
    _recordingGuard = null;
    final path = _recordingPath;
    final stop = _onRecordStop;
    if (path == null || stop == null) return;
    phase = 'uploading';
    notifyListeners();
    final result = await stop(path);
    _recordingPath = null;
    if (result == null) {
      // If the clock ran out during this answer, end the part now.
      if (_timeUp) {
        await _endCurrentPart();
        return;
      }
      phase = 'awaiting_answer';
      notifyListeners();
      return;
    }
    lastFluency = result.fluency;
    _recordFluency(result.fluency);
    // studentAnswered consults Dex only when time remains; on time-up the
    // part ends directly instead.
    if (_timeUp) {
      transcript.add(ExamLine('student', part, result.text));
      phase = 'speaking';
      notifyListeners();
      await _endCurrentPart();
      return;
    }
    await studentAnswered(result.text);
  }

  Fluency? lastFluency;

  // Per-answer fluency snapshots — quest checks run in code over these.
  final List<Fluency> fluencySnapshots = [];
  double part2SpeechSeconds = 0;
  double maxLongPauseSeconds = 0;

  void _recordFluency(Fluency? f) {
    if (f == null) return;
    fluencySnapshots.add(f);
    if (part == 2) {
      part2SpeechSeconds += f.speechSeconds ?? 0;
    }
    for (final s in f.longPauseSecondsList) {
      if (s > maxLongPauseSeconds) maxLongPauseSeconds = s;
    }
  }

  /// WPM shown only when speech >= 10s, else a fixed message.
  String get wpmDisplay {
    final f = lastFluency;
    if (f == null) return 'Fluency not available for this answer';
    if ((f.speechSeconds ?? 0) < 10) return 'Answer too short to measure pace';
    return '${f.wordsPerMinute} wpm — ${f.wordsPerMinuteLabel}';
  }

  void _startTimer() {
    _timer?.cancel();
    _timeUp = false;
    _timer = Timer.periodic(const Duration(seconds: 1), (_) {
      if (secondsLeft <= 0) {
        _onTimeUp();
      }
      notifyListeners();
    });
  }

  bool _timeUp = false;

  /// Part time limit reached. Never fires twice (guard flag), and never
  /// cuts off someone mid-turn: if Puan Rohana or Aina is speaking, or the
  /// student is recording/uploading, the part ends right after that turn
  /// finishes instead of immediately.
  Future<void> _onTimeUp() async {
    if (_timeUp) return;
    _timeUp = true;
    _stopTimer();
    notifyListeners();

    final busy = speakingWho != null ||
        phase == 'recording' ||
        phase == 'uploading';
    if (busy) {
      // The turn in flight will see _timeUp when it ends and finish the
      // part from there (see _sayInterlocutor / _sayPartner /
      // stopRecordingAndSubmit).
      return;
    }
    await _endCurrentPart();
  }

  bool get timeUp => _timeUp;

  Future<void> _endCurrentPart() async {
    if (part == 1) {
      qIndex = 999; // skip remaining questions
      await _finishPart1();
    } else if (part == 2) {
      await _finishPart2();
    } else {
      await _finishPart3();
    }
  }

  void _stopTimer() {
    _timer?.cancel();
    _timer = null;
  }

  /// Late async flows (TTS, waits) may still complete after dispose();
  /// notifying a disposed ChangeNotifier throws, so silence them here.
  @override
  void notifyListeners() {
    if (!_running) return;
    super.notifyListeners();
  }

  @override
  void dispose() {
    _running = false;
    _stopTimer();
    super.dispose();
  }
}

extension<T> on List<T> {
  List<T> takeLast(int n) => length <= n ? this : sublist(length - n);
}

class ExamLine {
  final String speaker; // interlocutor | partner | student
  final int part;
  final String text;
  ExamLine(this.speaker, this.part, this.text);
}

class DexLogEntry {
  final DateTime at;
  final DexDecision? decision; // null => a fixed exam-script step (grey)
  final String? scriptStep; // the grey entry's label, e.g. "Part 2 begins"
  DexLogEntry(this.at, this.decision) : scriptStep = null;
  DexLogEntry.script(this.at, this.scriptStep) : decision = null;
}

/// Minimal ChangeNotifier stand-in so this file has no Flutter imports
/// beyond foundation-free logic. (Using ChangeNotifier from widgets.)
