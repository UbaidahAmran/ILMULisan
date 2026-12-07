import 'dart:async';

import 'package:flutter/foundation.dart';

import '../services/api.dart';
import '../services/voice.dart';

/// The exam state machine. Fixed structure in code; AI only for Dex's
/// decisions, Puan Rohana's free lines and the partner's turns. Every AI
/// failure falls back to a stock line or rule default — the exam never
/// gets stuck.
///
/// Paired format (SPM interlocutor frame): Candidate A = the student,
/// Candidate B = the chosen classmate partner. Only Candidate A's lines
/// are marked.
class ExamController extends ChangeNotifier {
  // ---- exam content (injected by the test builder) ----
  final Map<String, dynamic> test;
  final String partnerName; // Candidate B's name (e.g. "Aina")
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
    this.partnerName = 'Aina',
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

  // Paired-format interlocutor frame (SPM wording).
  static const _p1Greeting =
      'Good morning. My name is Puan Rohana, and this is my colleague, '
      'Encik Hafiz. He will just be listening. We are going to ask you '
      'some questions about yourselves.';
  static const _askNameA = "What's your name?";
  static const _askNameB = "And what's your name?";
  static const _p1ToA = 'First, some questions for you.';
  static const _p1ToB = 'Now, some questions for you.';
  static const _p1ToA2 = 'Back to you.';
  static const _p2Intro =
      'Thank you. Now Part Two. Each of you will talk on your own for '
      'about a minute. You will also answer a short question about your '
      "partner's talk. Here is your card.";
  static const _p2PrepDone = 'Your preparation time is over. Please begin.';
  static const _p2BTurn = "Thank you. Now it's your turn. Here is your card.";
  static const _p2TimeUp =
      'Thank you. That is the end of Part Two.';
  static const _p3Lead =
      'Now Part Three. In this part, you and your partner will discuss a '
      'situation together. Here is the situation.';
  static const _p3Talk =
      'Now, talk to each other for about two minutes.';
  static const _p3Look =
      'You have twenty seconds to look at the mind map.';
  static const _p3Decide = 'Now you have about a minute to decide together.';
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

  // Part 1 plan: A gets 3 questions (home, routine, interests), B gets 2,
  // then A gets one final question. Dex's follow-up check runs after each
  // A answer only — B's answers just pass the turn on.
  List<String> get _questionsA => _p1List('questionsA');
  List<String> get _questionsB => _p1List('questionsB');
  List<String> _p1List(String key) {
    final raw = (test['part1'] as Map<String, dynamic>?)?[key];
    if (raw is List) return raw.cast<String>();
    // legacy single-set tests
    final single = (test['part1'] as Map<String, dynamic>?)?['questions'];
    if (single is List && key == 'questionsA') return single.cast<String>();
    return const [];
  }

  Future<void> start() async {
    phase = 'speaking';
    notifyListeners();
    // No transcript line may ever carry part 0: set the part BEFORE the
    // first line is spoken/added (part practice sets its part likewise).
    if (onlyPart == 2) {
      part = 2;
      await _beginPart2();
      return;
    }
    if (onlyPart == 3) {
      part = 3;
      await _beginPart3();
      return;
    }
    part = 1;
    _logScript('Exam starts — Part 1: Interview');
    await _sayInterlocutor(_p1Greeting);
    qIndex = 0;
    followUpsUsed = 0;
    _partStart = DateTime.now();
    _startTimer();

    // Names: A then B (the partner says its own name).
    await _sayInterlocutor(_askNameA);
    await _waitForStudentAnswer();
    await _sayInterlocutor(_askNameB);
    await _sayPartnerName();
    await _sayInterlocutor(_p1ToA);
    await _askNextP1Question();
  }

  /// The partner states its name (one short scripted line).
  Future<void> _sayPartnerName() async {
    await _sayPartnerFixed('My name is $partnerName.');
  }

  Future<void> _askNextP1Question() async {
    final bCount = _questionsB.length;
    // Sequence: A's questions 0..2, then B's 0..bCount-1, then A's last.
    if (qIndex < _questionsA.length - 1) {
      await _askA(_questionsA[qIndex]);
      return;
    }
    final bIndex = qIndex - (_questionsA.length - 1);
    if (bIndex < bCount) {
      await _askB(_questionsB[bIndex]);
      return;
    }
    if (qIndex == _questionsA.length + bCount - 1) {
      // A's final question
      await _sayInterlocutor(_p1ToA2);
      await _askA(_questionsA.last);
      return;
    }
    await _finishPart1();
  }

  Future<void> _askA(String question) async {
    phase = 'awaiting_answer';
    notifyListeners();
    await _sayInterlocutor(question);
    // The student's answer goes through studentAnswered() -> Dex.
  }

  Future<void> _askB(String question) async {
    phase = 'speaking';
    notifyListeners();
    if (qIndex == _questionsA.length - 1) {
      await _sayInterlocutor(_p1ToB); // B's first question
    }
    await _sayInterlocutor(question);
    // B answers (Dex not consulted): an AI answer in character.
    await _sayPartnerAnswerP1(question);
    qIndex++;
    await _askNextP1Question();
  }

  // Interview-style fallbacks, rotated so the same sentence never
  // repeats twice in a row.
  static const _p1Fallbacks = [
    "I'm not sure, but I think it depends on the situation.",
    "That's a hard one. For me, it changes from day to day.",
    "Hmm, I've never thought about it much, but I suppose it's different for everyone.",
  ];
  int _p1FallbackIndex = 0;

  String get _nextP1Fallback {
    final line = _p1Fallbacks[_p1FallbackIndex % _p1Fallbacks.length];
    _p1FallbackIndex++;
    return line;
  }

  /// Candidate B answers a Part 1 interview question: /api/turn with the
  /// question as the cue, in the chosen personality; rotated stock
  /// fallbacks that fit an interview answer.
  Future<void> _sayPartnerAnswerP1(String question) async {
    await _sayPartnerTurn(
      part: 1,
      cue: 'Answer this interview question as Candidate B, in character, '
          'in 1-2 sentences: $question',
      fallback: _nextP1Fallback,
    );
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

  Map<String, dynamic> get _cardA {
    final p2 = test['part2'] as Map<String, dynamic>;
    return (p2['cardA'] as Map<String, dynamic>?) ??
        p2; // legacy single-card tests
  }

  Map<String, dynamic> get _cardB {
    final p2 = test['part2'] as Map<String, dynamic>;
    final cardB = p2['cardB'] as Map<String, dynamic>?;
    return cardB ?? _cardA;
  }

  /// The card currently in play: A's card during A's turn, B's during B's.
  bool _isBTurn = false;

  Future<void> _beginPart2Core() async {
    _isBTurn = false;
    cueCardTopic = _cardA['topic'] as String?;
    notifyListeners();
    part = 2;
    followUpsUsed = 0;
    _logScript("Part 2 begins: A's card — 20 s preparation");
    _partStart = DateTime.now().add(const Duration(seconds: -20)); // prep counts
    _startTimer();

    // 20 s preparation (code, never AI)
    await Future.delayed(const Duration(seconds: 20));
    if (!_running) return;
    _logScript('Preparation time over — A speaks');
    phase = 'awaiting_answer';
    notifyListeners();
    await _sayInterlocutor(_p2PrepDone);
  }

  Future<void> _finishPart2() async {
    _stopTimer();
    if (_isBTurn) {
      // A just answered B's response question: Part 2 complete.
      _logScript('Part 2 ends');
      phase = 'speaking';
      notifyListeners();
      await _sayInterlocutor(_p2TimeUp);
      if (onlyPart == 2) {
        phase = 'finished';
        notifyListeners();
        return;
      }
      await _sayInterlocutor(_p3Lead);
      await _sayInterlocutor(_p3Situation);
      await _sayInterlocutor(_p3Look);
      await _sayInterlocutor(_p3Talk);
      await _beginPart3Core();
      return;
    }

    // A finished the long turn: B answers A's card response_q.
    _logScript("B answers A's response question (fixed script)");
    phase = 'speaking';
    notifyListeners();
    await _sayInterlocutor(_aCardResponseQ);
    await _sayPartnerAnswerCard();

    // B's turn: show B's card, then B's long turn (5-6 sentences).
    _isBTurn = true;
    cueCardTopic = _cardB['topic'] as String?;
    notifyListeners();
    _logScript("B's card — B's long turn");
    await _sayInterlocutor(_p2BTurn);
    await _sayPartnerLongTurn();
    // A answers B's card response_q, then the part ends.
    _logScript("A answers B's response question (fixed script)");
    phase = 'speaking';
    notifyListeners();
    await _sayInterlocutor(_bCardResponseQ);
    await _waitForStudentAnswer();
    await _finishPart2();
  }

  String get _aCardResponseQ =>
      _cardA['responseQ'] as String? ?? 'Do you think your friends would enjoy that too?';
  String get _bCardResponseQ =>
      _cardB['responseQ'] as String? ?? 'Do you think your partner made good points?';

  Completer<void>? _answerCompleter;

  /// Sets awaiting_answer and waits until studentAnswered() fires (or the
  /// controller is disposed). Part 2's rounding-off answer needs a real wait,
  /// unlike the timed parts where the answer loop drives the flow.
  Future<void> _waitForStudentAnswer() async {
    _answerCompleter = Completer<void>();
    phase = 'awaiting_answer';
    if (part == 3) turnHint = 'Your turn';
    notifyListeners();
    await _answerCompleter!.future;
    _answerCompleter = null;
  }

  Future<void> _beginPart3() async {
    // part set FIRST so the mind-map card is visible while Puan Rohana
    // introduces the situation (BUG 2).
    part = 3;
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
    _decisionStarted = false;
    turnHint = 'Look at the mind map — 20 seconds';
    notifyListeners();
    _logScript('Part 3 begins: Discussion — 20 s to look at the mind map');
    _partStart = DateTime.now().add(const Duration(seconds: -20)); // look time
    _startTimer();

    // 20 s to look at the mind map (countdown shown via turnHint)
    for (var remaining = 20; remaining > 0 && _running; remaining--) {
      await Future.delayed(const Duration(seconds: 1));
      if (!_running) return;
      turnHint = remaining > 1 ? 'Look at the mind map — $remaining seconds' : 'Look at the mind map — 1 second';
      notifyListeners();
    }
    if (!_running) return;
    // Who starts: Puan Rohana asks the partner (fixed script line).
    _logScript('Partner starts (fixed script)');
    await _sayInterlocutor('$partnerName, would you like to start?');
    turnHint = '$partnerName starts';
    notifyListeners();
    await _partnerOpens();
  }

  /// Dex picks B's next move (respond_and_move_on | ask_A_direct_question |
  /// challenge_A; rules first, AI for hard calls). Falls back to
  /// respond_and_move_on on any failure.
  Future<String> _dexPartnerMove() async {
    try {
      final move = await Api.dexPartnerMove(
        phase: 'discussion',
        history: _historyForApi(),
      );
      dexLog.add(DexLogEntry(DateTime.now(), move));
      notifyListeners();
      return move.cue ?? 'Reply briefly to Candidate A, then bring up another option from the mind map.';
    } catch (_) {
      final fallback = const DexDecision(
        action: 'respond_and_move_on',
        reason: 'network',
        source: 'guardrail',
      );
      dexLog.add(DexLogEntry(DateTime.now(), fallback));
      notifyListeners();
      return 'Reply briefly to Candidate A, then bring up another option from the mind map.';
    }
  }

  String get _p3Situation =>
      (test['part3'] as Map<String, dynamic>)['situation'] as String? ?? '';

  Future<void> _partnerOpens() async {
    partnerTurn = 1;
    phase = 'awaiting_answer';
    turnHint = 'Your turn — reply to $partnerName';
    notifyListeners();
    await _sayPartner(null);
  }

  /// Part 3 exchange flow: A answers -> Dex picks B's move -> B speaks ->
  /// A answers. After 2 exchanges, the decision phase begins.
  Future<void> _handlePart3Exchange() async {
    // The decision phase owns the flow now: its answers arrive through the
    // _answerCompleter path, never here.
    if (_decisionStarted) return;
    if (secondsLeft < 25 || partnerTurn >= 2) {
      await _beginDecisionPhase();
      return;
    }
    // Dex directs B's move for this exchange.
    final cue = await _dexPartnerMove();
    partnerTurn++;
    phase = 'awaiting_answer';
    notifyListeners();
    await _sayPartner(cue);
  }

  /// Decision phase, following the FOI script: 'decide together' +
  /// decision_q -> A answers -> Dex picks B's decision move (so B's
  /// question, when Dex picks ask_reason, is actually answered) ->
  /// partner speaks -> A answers -> partner concludes -> further_q to A ->
  /// A answers -> partner answers -> 'Do you agree?' -> A answers -> end.
  Future<void> _beginDecisionPhase() async {
    if (_decisionStarted) return; // re-entry guard (see comment on the flag)
    _decisionStarted = true;
    _logScript('Decision phase — one minute to decide together');
    phase = 'speaking';
    notifyListeners();
    await _sayInterlocutor(_p3Decide);

    // decision_q FIRST, then A's answer.
    _logScript('Decision question (fixed script)');
    await _sayInterlocutor(_p3DecisionQ);
    await _waitForStudentAnswer();

    // NOW Dex picks B's decision move — after A's answer, so an
    // ask_reason question lands on A's real turn instead of being
    // steamrolled by decision_q.
    String cue;
    try {
      final move = await Api.dexPartnerMove(
        phase: 'decision',
        history: _historyForApi(),
      );
      dexLog.add(DexLogEntry(DateTime.now(), move));
      notifyListeners();
      cue = move.cue ?? "Agree with Candidate A's choice and add one short supporting reason.";
    } catch (_) {
      cue = "Agree with Candidate A's choice and add one short supporting reason.";
    }
    await _sayPartner(cue);
    // A answers B's move (agreement, negotiation or reason).
    await _waitForStudentAnswer();

    // B concludes the decision based on everything said.
    _logScript('Partner concludes');
    await _sayPartnerConclude();

    // further_q to A, then A's answer.
    _logScript('Further question to A (fixed script)');
    await _sayInterlocutor(_p3FurtherQ);
    await _waitForStudentAnswer();

    // B answers the further question too.
    _logScript('Further question to B (fixed script)');
    await _sayPartnerAnswerQuestion();

    // Final agreement check.
    await _sayInterlocutor('Do you agree?');
    await _waitForStudentAnswer();

    _stopTimer();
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

  /// The finished report, cached after the first marking. Opening the
  /// report screen again (back + "See your report") reuses this instead
  /// of re-marking: no duplicate history entry, no double XP/quests.
  Map<String, dynamic>? reportResult;
  Map<CoachQuest, bool>? questResults;
  int? xpEarned;
  CoachPlan? coachPlan;

  /// The single in-flight marking run. The report screen stores its
  /// work here; a screen opened while marking is running (or after the
  /// previous screen left) awaits the SAME future instead of starting a
  /// second run or hanging on loading.
  Future<void>? reportFuture;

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

    // If the clock ran out during this answer, end the part — no Dex call
    // (unless the decision phase owns the flow now).
    if (_timeUpStillApplies) {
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
      await _beginDecisionPhase();
    }
  }


  // =================================================================
  // Speaking helpers — every AI failure has a stock fallback.
  // =================================================================

  Future<void> _sayInterlocutor(String fixedLine) async {
    final line = fixedLine.trim().isNotEmpty
        ? fixedLine
        : _askMoreLine; // never add an empty line to the transcript
    final phaseBefore = phase;
    speakingWho = 'interlocutor';
    phase = 'speaking';
    if (part == 3 && _decisionStarted && phaseBefore == 'awaiting_answer' && _answerCompleter != null) {
      turnHint = 'Your turn'; // decision-phase questions come back to you
    } else {
      turnHint = null;
    }
    notifyListeners();
    transcript.add(ExamLine('interlocutor', part, line));
    notifyListeners();
    if (_canHear) {
      await _voice.say(fixedLine, 'interlocutor').catchError((_) {});
    }
    speakingWho = null;
    await Future.delayed(const Duration(milliseconds: 300));
    // Restore the caller's phase: if the student's turn was open before
    // Puan Rohana spoke (e.g. she asked the question), keep it open —
    // otherwise the answer controls never reappear.
    if (_timeUpStillApplies) {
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

  /// The partner's discussion turn: /api/turn with the move as the cue.
  /// Dex's cue shapes the line; every AI failure keeps a stock fallback.
  Future<void> _sayPartner(String? cue) async {
    await _sayPartnerTurn(part: 3, cue: cue);
  }

  /// The partner answers a response/decision question about a talk: a
  /// short 1-2 sentence reaction in character (the last interlocutor
  /// question is in the history the model sees).
  Future<void> _sayPartnerAnswerCard() async {
    await _sayPartnerTurn(
      part: 2,
      partnerTask: 'answer_card',
      fallback: 'I think my partner made some good points about that.',
    );
  }

  /// Part 3's further_q to the partner: B answers the interlocutor's
  /// question with its own opinion and reason.
  Future<void> _sayPartnerAnswerQuestion() async {
    await _sayPartnerTurn(
      part: 3,
      partnerTask: 'answer_question',
      fallback: 'I think it would be really useful for us, because it helps us work together.',
    );
  }

  /// B concludes the decision phase: an AI line based on the actual
  /// discussion (never a hard-coded claim of agreement), with a neutral
  /// stock fallback.
  Future<void> _sayPartnerConclude() async {
    await _sayPartnerTurn(
      part: 3,
      cue: 'Conclude the decision with Candidate A in 1-2 sentences: say '
          'clearly which ONE idea you both choose, based on the discussion. '
          "Address Candidate A as 'you', never by your own name.",
      fallback: 'So which idea shall we choose together?',
    );
  }

  /// Candidate B's own long turn: the cue carries the topic + prompts.
  Future<void> _sayPartnerLongTurn() async {
    final card = _cardB;
    final topic = card['topic'] as String? ?? '';
    final prompts = (card['prompts'] as List?)?.cast<String>() ?? const <String>[];
    final cue = 'Topic: "$topic". Prompts to cover: ${prompts.join('; ')}.';
    await _sayPartnerTurn(
      part: 2,
      partnerTask: 'long_turn',
      cue: cue,
      fallback: "I'd like to talk about $topic. It's important to me because it's part of my daily life.",
    );
  }

  /// A scripted partner line (name, conclusions) — spoken as-is.
  Future<void> _sayPartnerFixed(String? line) async {
    var text = (line ?? '').trim().isNotEmpty
        ? line!
        : "I think that's a good point. What do you think?";
    speakingWho = 'partner';
    phase = 'speaking';
    turnHint = null; // clear while B speaks
    notifyListeners();
    transcript.add(ExamLine('partner', part, text));
    notifyListeners();
    if (_canHear) {
      await _voice.say(text, 'partner', partnerName).catchError((_) {});
    }
    speakingWho = null;
    if (_timeUpStillApplies) {
      await _endCurrentPart();
      return;
    }
    phase = 'awaiting_answer';
    notifyListeners();
  }

  /// Shared partner-turn machinery: /api/turn with the partner's name,
  /// personality and optional cue; stock fallback on failure.
  Future<void> _sayPartnerTurn({
    required int part,
    String? cue,
    String? partnerTask,
    String? fallback,
  }) async {
    speakingWho = 'partner';
    phase = 'speaking';
    turnHint = null; // clear while B speaks
    notifyListeners();
    String line;
    try {
      final context = <String, dynamic>{
        'partnerName': partnerName,
        'personality': partnerPersonality,
        if (part == 3) ...{
          'situation': (test['part3'] as Map<String, dynamic>)['situation'],
          'options': (test['part3'] as Map<String, dynamic>)['options'],
          'partnerTurn': partnerTurn + 1,
        },
        if (partnerTask != null) 'partnerTask': partnerTask,
        if (cue != null) 'cue': cue,
      };
      line = await Api.turn(
        role: 'partner',
        part: part,
        context: context,
        history: _historyForApi(),
      );
    } catch (_) {
      // Never speak a cue/instruction aloud: fallback only.
      line = fallback ?? 'Sorry, could you say that again?';
    }
    if (line.trim().isEmpty) {
      line = fallback ?? 'Sorry, could you say that again?';
    }
    transcript.add(ExamLine('partner', part, line));
    notifyListeners();
    if (_canHear) {
      await _voice.say(line, 'partner', partnerName).catchError((_) {});
    }
    speakingWho = null;
    // If the clock ran out while B was speaking, end the part now
    // instead of handing the turn back (unless the decision phase runs).
    if (_timeUpStillApplies) {
      await _endCurrentPart();
      return;
    }
    phase = 'awaiting_answer';
    if (part == 3) turnHint = 'Your turn — reply to $partnerName';
    notifyListeners();
  }

  Future<void> steerFromDecision(String cue) => _sayPartner(cue);

  List<Map<String, dynamic>> _historyForApi() => transcript
      .takeLast(20)
      .where((l) => l.text.trim().isNotEmpty)
      .map((l) => {
            'speaker': l.speaker,
            // Never send part 0 (a pre-part line): clamp to part 1.
            'part': l.part >= 1 && l.part <= 3 ? l.part : 1,
            'text': l.text,
          })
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
      if (_timeUpStillApplies) {
        await _endCurrentPart();
        return;
      }
      phase = 'awaiting_answer';
      notifyListeners();
      return;
    }
    lastFluency = result.fluency;
    _recordFluency(result.fluency);

    // Empty/whisper-empty transcript: don't record it, don't advance —
    // ask the student to try again.
    if (result.text.trim().isEmpty) {
      if (_timeUpStillApplies) {
        // Time up with no words: keep the transcript honest.
        transcript.add(ExamLine('student', part, '(no answer)'));
        phase = 'speaking';
        notifyListeners();
        await _endCurrentPart();
        return;
      }
      phase = 'awaiting_answer';
      _retryMessage = 'Sorry, I didn\'t catch that. Try again or type your answer.';
      notifyListeners();
      return;
    }
    _retryMessage = null;

    // studentAnswered consults Dex only when time remains; on time-up the
    // part ends directly instead (unless the decision phase runs).
    if (_timeUpStillApplies) {
      transcript.add(ExamLine('student', part, result.text));
      phase = 'speaking';
      notifyListeners();
      await _endCurrentPart();
      return;
    }
    await studentAnswered(result.text);
  }

  /// Shown under the answer controls when a transcription came back empty.
  String? _retryMessage;
  String? get retryMessage => _retryMessage;

  /// Who should speak next (shown as a pill under the subtitles).
  String? turnHint;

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

  /// Whole-test fluency aggregate across every answer's snapshot.
  /// All numbers computed in code:
  /// - wordsPerMinute: weighted by each answer's speech seconds
  /// - longPausesPerMinute: total long pauses per minute of speech
  /// - fillers/unclear: totals across answers
  /// Returns null when no snapshots exist; speechSeconds < 10 when the
  /// whole test's speech is too short to measure pace.
  Map<String, dynamic>? get fluencyAggregate {
    if (fluencySnapshots.isEmpty) return null;

    var totalSpeech = 0.0;
    var totalWords = 0.0; // words implied by each snapshot's wpm * seconds
    var totalPauses = 0;
    var totalFillers = 0;
    var totalUnclear = 0;
    for (final f in fluencySnapshots) {
      final secs = f.speechSeconds ?? 0;
      final wpm = f.wordsPerMinute ?? 0;
      totalSpeech += secs;
      totalWords += wpm * secs / 60; // words spoken in this answer
      totalPauses += f.longPausesCount;
      totalFillers += f.fillers;
      totalUnclear += f.unclearSegmentsCount;
    }
    if (totalSpeech <= 0) return null;

    final wpm = (totalWords / (totalSpeech / 60)).round();
    final usedGroqFillers = fluencySnapshots.any((f) => f.fillerSource == 'groq');
    return {
      'wordsPerMinute': totalSpeech >= 10 ? wpm : null,
      'speechSeconds': (totalSpeech * 10).round() / 10,
      'longPauses': totalPauses,
      'longPausesPerMinute': totalSpeech >= 10
          ? (totalPauses / (totalSpeech / 60) * 10).round() / 10
          : null,
      'fillers': totalFillers,
      'unclear': totalUnclear,
      if (usedGroqFillers) 'fillerSource': 'groq',
    };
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

  /// Part 3's decision phase is a fixed script that must always run to the
  /// end. Once _decisionStarted is true, every time-up shortcut is ignored
  /// (else _sayInterlocutor(_p3Decide) would call _endCurrentPart ->
  /// _beginDecisionPhase again -> infinite recursion) and _beginDecisionPhase
  /// itself is re-entry safe.
  bool _decisionStarted = false;

  /// Time-up only short-circuits turns OUTSIDE the decision phase.
  bool get _timeUpStillApplies => _timeUp && !(part == 3 && _decisionStarted);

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
    } else if (!_decisionStarted) {
      // Part 3's time-up flows INTO the decision phase (which then runs
      // to the end, ignoring further time-ups).
      await _beginDecisionPhase();
    }
    // If the decision phase already started, it owns the ending.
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
