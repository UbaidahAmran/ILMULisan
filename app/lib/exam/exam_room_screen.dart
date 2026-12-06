import 'package:flutter/material.dart';

import '../services/voice.dart';
import '../theme.dart';
import 'exam_controller.dart';
import 'progress_store.dart';
import 'report_screen.dart';

/// The exam room, matched to the designs: purple room panel with the cast,
/// part header with a dark timer, cue card (P2) / idea buttons (P3),
/// speech bubbles for Puan Rohana and Aina, and a hold-to-speak button.
/// Director Dex's decisions live in the judge panel.
class ExamRoomScreen extends StatefulWidget {
  final Map<String, dynamic> test;
  final String partnerName; // Candidate B (e.g. "Aina")
  final String personality;
  final bool silentMode;
  final int? onlyPart; // part practice: 1 | 2 | 3 | null = full test

  const ExamRoomScreen({
    super.key,
    required this.test,
    this.partnerName = 'Aina',
    required this.personality,
    required this.silentMode,
    this.onlyPart,
  });

  @override
  State<ExamRoomScreen> createState() => _ExamRoomScreenState();
}

class _ExamRoomScreenState extends State<ExamRoomScreen> {
  late final ExamController _controller;
  late final Voice _voice;
  final _typedController = TextEditingController();
  bool _showJudge = false;
  bool _partXpAwarded = false;

  @override
  void initState() {
    super.initState();
    _voice = Voice();
    _controller = ExamController(
      test: widget.test,
      partnerName: widget.partnerName,
      partnerPersonality: widget.personality,
      silentMode: widget.silentMode,
      voice: _voice,
      onRecordStart: _voice.startAnswerRecording,
      onRecordStop: _voice.stopAndTranscribe,
    )..onlyPart = widget.onlyPart;
    _controller.addListener(_onControllerChanged);
    _controller.start();
  }

  void _onControllerChanged() {
    if (mounted) setState(() {});
  }

  @override
  void dispose() {
    // Remove the listener BEFORE disposing the controller so late async
    // flows can't call setState on a dead screen; then silence audio.
    _controller.removeListener(_onControllerChanged);
    _controller.dispose();
    _typedController.dispose();
    _voice.stopAll();
    super.dispose();
  }

  /// Partner portrait: Aina has art; other classmates use initials.
  String? _partnerArt() =>
      widget.partnerName == 'Aina' ? LisanTheme.ainaArt : null;

  /// Leaving mid-test throws away the answers — confirm first.
  Future<bool> _confirmLeave() async {
    if (_controller.isFinished) return true;
    final leave = await showDialog<bool>(
      context: context,
      builder: (dialogContext) => AlertDialog(
        title: Text('Leave the test?', style: LisanTheme.heading(size: 18)),
        content: Text(
          'Your answers won\'t be marked.',
          style: LisanTheme.body(),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(dialogContext, false),
            child: const Text('Stay'),
          ),
          FilledButton(
            style: LisanTheme.primaryOnLight(),
            onPressed: () => Navigator.pop(dialogContext, true),
            child: const Text('Leave'),
          ),
        ],
      ),
    );
    return leave ?? false;
  }

  /// Part practice: +40 XP once per run; full tests award via the quests.
  Future<void> _awardPartPracticeXp() async {
    if (_partXpAwarded || widget.onlyPart == null) return;
    _partXpAwarded = true;
    await ProgressStore.addXp(40);
    await ProgressStore.recordPartPractice();
  }

  @override
  Widget build(BuildContext context) {
    final c = _controller;
    final partName = switch (c.part) {
      1 => 'Interview',
      2 => 'Long turn',
      3 => 'Discussion with Aina',
      _ => 'Starting…',
    };
    // Tablets get the side panel; phones a draggable bottom sheet —
    // a 300 px column beside the exam would squeeze a 390 px screen.
    final wide = MediaQuery.of(context).size.width >= 700;
    final body = wide
        ? Row(
            children: [
              Expanded(child: _mainColumn(c, partName)),
              if (_showJudge) SizedBox(width: 300, child: JudgePanel(controller: c)),
            ],
          )
        : Stack(
            children: [
              _mainColumn(c, partName),
              if (_showJudge)
                Positioned(
                  left: 0,
                  right: 0,
                  bottom: 0,
                  height: MediaQuery.of(context).size.height * 0.55,
                  child: _judgeSheet(c),
                ),
            ],
          );
    return PopScope(
      canPop: false,
      onPopInvokedWithResult: (didPop, _) async {
        if (didPop) return;
        final navigator = Navigator.of(context);
        if (await _confirmLeave()) {
          navigator.pop();
        }
      },
      child: Scaffold(
        backgroundColor: LisanTheme.background,
        body: SafeArea(child: body),
      ),
    );
  }

  /// The phone-sized judge view: a dark bottom sheet with a drag handle,
  /// rounded top corners, tap-outside-or-handle to dismiss.
  Widget _judgeSheet(ExamController c) {
    return GestureDetector(
      behavior: HitTestBehavior.translucent,
      onTap: () => setState(() => _showJudge = false),
      child: Container(
        decoration: const BoxDecoration(
          color: LisanTheme.nightPanel,
          borderRadius: BorderRadius.vertical(top: Radius.circular(24)),
        ),
        child: GestureDetector(
          // swallow taps inside the sheet itself
          onTap: () {},
          child: Column(
            children: [
              Padding(
                padding: const EdgeInsets.all(10),
                child: GestureDetector(
                  onVerticalDragEnd: (d) {
                    if (d.primaryVelocity != null && d.primaryVelocity! > 200) {
                      setState(() => _showJudge = false);
                    }
                  },
                  child: Container(
                    width: 44,
                    height: 5,
                    decoration: BoxDecoration(
                      color: Colors.white38,
                      borderRadius: BorderRadius.circular(3),
                    ),
                  ),
                ),
              ),
              Expanded(child: JudgePanel(controller: c)),
            ],
          ),
        ),
      ),
    );
  }

  Widget _mainColumn(ExamController c, String partName) {
    return Column(
      children: [
        _header(c, partName),
        Expanded(
          child: ListView(
            padding: const EdgeInsets.fromLTRB(16, 8, 16, 8),
            children: [
              if (c.part == 2) _cueCard(c),
              if (c.part == 3) _ideaButtons(c),
              const SizedBox(height: 8),
              _lastSpeakerBubble(c),
              const SizedBox(height: 8),
              _castStrip(c),
            ],
          ),
        ),
        if (c.phase == 'awaiting_answer' || c.phase == 'recording' || c.phase == 'uploading')
          _answerControls(c),
        if (c.isFinished) _finishedBar(c),
      ],
    );
  }

  Widget _header(ExamController c, String partName) {
    final left = c.secondsLeft.clamp(0, 999).toInt();
    final mm = (left ~/ 60).toString().padLeft(2, '0');
    final ss = (left % 60).toString().padLeft(2, '0');
    final total = const {1: 240, 2: 100, 3: 150}[c.part] ?? 120;

    return Padding(
      padding: const EdgeInsets.fromLTRB(12, 8, 12, 4),
      child: Column(
        children: [
          Row(
            children: [
              const SizedBox(width: 4),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text('PART ${c.part == 0 ? 1 : c.part} OF 3', style: LisanTheme.label(size: 12, color: LisanTheme.primary)),
                    Text(partName, style: LisanTheme.heading(size: 20)),
                  ],
                ),
              ),
              InkWell(
                onTap: () => setState(() => _showJudge = !_showJudge),
                borderRadius: BorderRadius.circular(LisanTheme.radiusButton),
                child: Container(
                  padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
                  decoration: BoxDecoration(
                    color: LisanTheme.nightPanel,
                    borderRadius: BorderRadius.circular(LisanTheme.radiusButton),
                  ),
                  child: Row(
                    children: [
                      Icon(Icons.visibility, size: 16, color: _showJudge ? LisanTheme.accentYellow : Colors.white),
                      const SizedBox(width: 6),
                      Text('Judge view', style: LisanTheme.bodyBold(size: 11, color: _showJudge ? LisanTheme.accentYellow : Colors.white)),
                    ],
                  ),
                ),
              ),
              const SizedBox(width: 6),
              Container(
                padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
                decoration: BoxDecoration(
                  color: LisanTheme.nightPanel,
                  borderRadius: BorderRadius.circular(LisanTheme.radiusButton),
                ),
                child: Text('$mm:$ss', style: LisanTheme.bodyBold(size: 13, color: LisanTheme.accentYellow)),
              ),
            ],
          ),
          const SizedBox(height: 6),
          // 3-segment part progress
          Row(
            children: [
              for (var i = 1; i <= 3; i++)
                Expanded(
                  child: Container(
                    height: 6,
                    margin: EdgeInsets.only(right: i < 3 ? 6 : 0),
                    decoration: BoxDecoration(
                      color: c.part > i || (c.part == i && (total > 0 ? left / total > 0.5 : true))
                          ? LisanTheme.primary
                          : const Color(0xFFE9D5FF),
                      borderRadius: BorderRadius.circular(4),
                    ),
                  ),
                ),
            ],
          ),
        ],
      ),
    );
  }

  // ---------- Part 2 cue card ----------

  Widget _cueCard(ExamController c) {
    // The active card: A's during the student's long turn, B's during the
    // partner's (the controller tracks whose turn it is).
    final p2 = widget.test['part2'] as Map<String, dynamic>;
    final isBTurn = p2['cardA'] != null && c.speakingWho == 'partner' && c.part == 2;
    final card = (isBTurn ? p2['cardB'] : (p2['cardA'] ?? p2)) as Map<String, dynamic>;
    final label = isBTurn
        ? "${widget.partnerName.toUpperCase()}'S CARD"
        : 'YOUR CARD';
    return Container(
      padding: const EdgeInsets.all(16),
      decoration: BoxDecoration(
        color: LisanTheme.card,
        borderRadius: BorderRadius.circular(LisanTheme.radiusCard),
        border: Border.all(color: LisanTheme.accentYellow, width: 2),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(label, style: LisanTheme.label(size: 11, color: const Color(0xFF9A3412))),
          const SizedBox(height: 4),
          Text(card['topic'] as String, style: LisanTheme.heading(size: 17)),
          const SizedBox(height: 8),
          for (final p in (card['prompts'] as List))
            Padding(
              padding: const EdgeInsets.only(top: 4),
              child: Row(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text('•  ', style: LisanTheme.body(size: 13, color: LisanTheme.primary)),
                  Expanded(child: Text('You should say: $p', style: LisanTheme.body(size: 13))),
                ],
              ),
            ),
        ],
      ),
    );
  }

  // ---------- Part 3 idea buttons ----------

  Widget _ideaButtons(ExamController c) {
    final task = widget.test['part3'] as Map<String, dynamic>;
    final options = (task['options'] as List).cast<String>();
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Container(
          width: double.infinity,
          padding: const EdgeInsets.all(14),
          decoration: LisanTheme.cardBox(),
          child: Text(
            task['situation'] as String,
            style: LisanTheme.body(size: 13, color: LisanTheme.muted),
          ),
        ),
        const SizedBox(height: 8),
        Wrap(
          spacing: 8,
          runSpacing: 8,
          children: [
            for (var i = 0; i < options.length; i++)
              Container(
                padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 10),
                decoration: BoxDecoration(
                  color: i == 1 ? LisanTheme.accentYellow : LisanTheme.rohana.bg,
                  borderRadius: BorderRadius.circular(LisanTheme.radiusChip),
                ),
                child: Text(
                  options[i],
                  style: LisanTheme.bodyBold(size: 12, color: i == 1 ? LisanTheme.ink : LisanTheme.rohana.fg),
                ),
              ),
          ],
        ),
      ],
    );
  }

  // ---------- latest speaker bubble ----------

  Widget _lastSpeakerBubble(ExamController c) {
    if (c.transcript.isEmpty) return const SizedBox.shrink();
    final line = c.transcript.last;
    if (line.speaker == 'student') return const SizedBox.shrink();

    final isRohana = line.speaker == 'interlocutor';
    final palette = isRohana ? LisanTheme.rohana : LisanTheme.aina;
    final art = isRohana ? LisanTheme.rohanaArt : _partnerArt();
    final name = isRohana ? 'PUAN ROHANA' : widget.partnerName.toUpperCase();

    return Row(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        LisanTheme.avatar(
          name,
          art: art,
          size: 44,
          border: c.speakingWho == line.speaker ? LisanTheme.accentYellow : null,
        ),
        const SizedBox(width: 10),
        Expanded(
          child: Container(
            padding: const EdgeInsets.all(14),
            decoration: LisanTheme.cardBox(),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  c.speakingWho == line.speaker ? '$name · speaking' : name,
                  style: LisanTheme.label(size: 10, color: palette.fg),
                ),
                const SizedBox(height: 4),
                Text(line.text, style: LisanTheme.body(size: 13.5)),
              ],
            ),
          ),
        ),
      ],
    );
  }

  // ---------- the cast strip ----------

  Widget _castStrip(ExamController c) {
    Widget seat(String label, String? art, (Color, Color) palette, bool active, {bool isStudent = false}) {
      return Expanded(
        child: Column(
          children: [
            if (isStudent)
              Container(
                width: active ? 54 : 44,
                height: active ? 54 : 44,
                decoration: BoxDecoration(
                  color: LisanTheme.primary,
                  shape: BoxShape.circle,
                  border: active ? Border.all(color: LisanTheme.accentYellow, width: 3) : null,
                ),
                alignment: Alignment.center,
                child: Icon(Icons.mic_rounded, color: active ? LisanTheme.accentYellow : Colors.white, size: 22),
              )
            else
              LisanTheme.avatar(
                label,
                art: art,
                size: active ? 54 : 44,
                border: active ? LisanTheme.accentYellow : null,
              ),
            const SizedBox(height: 6),
            Container(
              padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
              decoration: BoxDecoration(
                color: LisanTheme.card,
                borderRadius: BorderRadius.circular(10),
                border: Border.all(color: LisanTheme.cardBorder),
              ),
              child: Text(label, style: LisanTheme.label(size: 9), textAlign: TextAlign.center),
            ),
          ],
        ),
      );
    }

    return Container(
      padding: const EdgeInsets.symmetric(vertical: 12, horizontal: 8),
      decoration: BoxDecoration(
        color: LisanTheme.rohana.bg.withValues(alpha: 0.4),
        borderRadius: BorderRadius.circular(LisanTheme.radiusCard),
      ),
      child: Row(
        children: [
          seat('Puan Rohana', LisanTheme.rohanaArt, (LisanTheme.rohana.bg, LisanTheme.rohana.fg), c.speakingWho == 'interlocutor'),
          seat('Encik Hafiz', LisanTheme.hafizArt, (LisanTheme.hafiz.bg, LisanTheme.hafiz.fg), false),
          seat('${widget.partnerName} · ${widget.personality}', _partnerArt(), (LisanTheme.aina.bg, LisanTheme.aina.fg), c.speakingWho == 'partner'),
          seat('You', null, (LisanTheme.primary, Colors.white), c.speakingWho == 'student', isStudent: true),
        ],
      ),
    );
  }

  // ---------- answer controls ----------

  Widget _answerControls(ExamController c) {
    return Padding(
      padding: const EdgeInsets.fromLTRB(16, 4, 16, 12),
      child: Column(
        children: [
          if (c.phase == 'recording')
            Padding(
              padding: const EdgeInsets.only(bottom: 6),
              child: Row(
                mainAxisAlignment: MainAxisAlignment.center,
                children: [
                  Icon(Icons.circle, size: 10, color: LisanTheme.judgeGuardrail),
                  const SizedBox(width: 6),
                  Text('RECORDING — tap stop to send', style: LisanTheme.label(size: 11, color: LisanTheme.judgeGuardrail)),
                ],
              ),
            ),
          if (c.phase == 'awaiting_answer' && c.lastFluency != null)
            Padding(
              padding: const EdgeInsets.only(bottom: 4),
              child: Text(c.wpmDisplay, style: LisanTheme.label()),
            ),
          if (c.phase == 'uploading')
            const Padding(
              padding: EdgeInsets.all(8),
              child: SizedBox(height: 24, width: 24, child: CircularProgressIndicator(color: LisanTheme.primary)),
            )
          else if (!widget.silentMode) ...[
            // Tap to start, tap to stop: hold-to-speak lost the gesture to
            // the Android permission dialog on first ever use.
            SizedBox(
              width: double.infinity,
              child: ElevatedButton.icon(
                style: ElevatedButton.styleFrom(
                  backgroundColor: c.phase == 'recording' ? LisanTheme.judgeGuardrail : LisanTheme.primary,
                  foregroundColor: Colors.white,
                  minimumSize: const Size.fromHeight(58),
                  iconColor: LisanTheme.accentYellow,
                  textStyle: LisanTheme.bodyBold(size: 16, color: Colors.white),
                  shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(LisanTheme.radiusButton)),
                ),
                onPressed: c.phase == 'recording'
                    ? () => c.stopRecordingAndSubmit()
                    : (c.phase == 'awaiting_answer' ? () => c.startRecording() : null),
                icon: Icon(c.phase == 'recording' ? Icons.stop_rounded : Icons.mic_rounded),
                label: Text(
                  c.phase == 'recording'
                      ? 'Stop and send'
                      : (c.part == 3 ? 'Tap to reply to Aina' : 'Tap to speak'),
                ),
              ),
            ),
            const SizedBox(height: 8),
          ],
          Row(
            children: [
              Expanded(
                child: Container(
                  height: 52,
                  padding: const EdgeInsets.symmetric(horizontal: 14),
                  decoration: LisanTheme.cardBox(),
                  alignment: Alignment.center,
                  child: TextField(
                    controller: _typedController,
                    enabled: c.phase == 'awaiting_answer',
                    decoration: InputDecoration(
                      border: InputBorder.none,
                      hintText: c.phase == 'awaiting_answer' ? 'Type your answer…' : '…',
                      hintStyle: LisanTheme.body(size: 13, color: LisanTheme.muted),
                      isDense: true,
                    ),
                    style: LisanTheme.body(size: 13),
                    onSubmitted: _submitTyped,
                  ),
                ),
              ),
              const SizedBox(width: 8),
              SizedBox(
                width: 52,
                height: 52,
                child: IconButton.filled(
                  style: IconButton.styleFrom(
                    backgroundColor: LisanTheme.primary,
                    foregroundColor: Colors.white,
                    shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(LisanTheme.radiusButton)),
                  ),
                  onPressed: c.phase == 'awaiting_answer' ? () => _submitTyped(_typedController.text) : null,
                  icon: const Icon(Icons.send_rounded),
                ),
              ),
            ],
          ),
        ],
      ),
    );
  }

  void _submitTyped(String text) {
    if (text.trim().isEmpty) return;
    _typedController.clear();
    _controller.studentAnswered(text.trim());
  }

  Widget _finishedBar(ExamController c) {
    return Padding(
      padding: const EdgeInsets.fromLTRB(16, 4, 16, 12),
      child: SizedBox(
        width: double.infinity,
        child: ElevatedButton.icon(
          style: LisanTheme.primaryButton(),
          onPressed: () {
            _awardPartPracticeXp();
            Navigator.of(context).push(
              MaterialPageRoute(builder: (_) => ReportScreen(controller: c)),
            );
          },
          icon: const Icon(Icons.description_outlined, color: LisanTheme.ink),
          label: const Text('See your report'),
        ),
      ),
    );
  }
}

// ---------- Judge view ----------

/// Director Dex's decisions, colour-coded by source with a legend.
class JudgePanel extends StatelessWidget {
  final ExamController controller;
  const JudgePanel({super.key, required this.controller});

  @override
  Widget build(BuildContext context) {
    final entries = controller.dexLog.reversed.toList(); // newest first
    return Container(
      color: LisanTheme.nightPanel,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Padding(
            padding: const EdgeInsets.fromLTRB(14, 14, 14, 8),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text('Director Dex · decisions', style: LisanTheme.heading(size: 15, color: Colors.white)),
                Text('Every call, with its reason', style: LisanTheme.body(size: 10, color: LisanTheme.judgeScript)),
                const SizedBox(height: 10),
                Wrap(
                  spacing: 8,
                  runSpacing: 4,
                  children: [
                    _legend(LisanTheme.judgeRule, 'Rule'),
                    _legend(LisanTheme.judgeAi, 'AI reasoning'),
                    _legend(LisanTheme.judgeGuardrail, 'Guardrail'),
                    _legend(LisanTheme.judgeScript, 'Exam script'),
                  ],
                ),
              ],
            ),
          ),
          Expanded(
            child: entries.isEmpty
                ? Center(
                    child: Text('No decisions yet', style: LisanTheme.body(size: 12, color: LisanTheme.judgeScript)))
                : ListView.builder(
                    padding: const EdgeInsets.fromLTRB(14, 4, 14, 12),
                    itemCount: entries.length,
                    itemBuilder: (_, i) {
                      final e = entries[i];
                      final decision = e.decision;
                      final color = decision == null
                          ? LisanTheme.judgeScript
                          : switch (decision.source) {
                              'rule' => LisanTheme.judgeRule,
                              'ai' => LisanTheme.judgeAi,
                              'guardrail' => LisanTheme.judgeGuardrail,
                              _ => LisanTheme.judgeScript,
                            };
                      final t = '${e.at.hour.toString().padLeft(2, '0')}:'
                          '${e.at.minute.toString().padLeft(2, '0')}:'
                          '${e.at.second.toString().padLeft(2, '0')}';
                      return Container(
                        margin: const EdgeInsets.only(bottom: 8),
                        padding: const EdgeInsets.all(10),
                        decoration: BoxDecoration(
                          color: Colors.white.withValues(alpha: 0.06),
                          borderRadius: BorderRadius.circular(10),
                          border: Border(left: BorderSide(color: color, width: 3)),
                        ),
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Text(
                              decision == null
                                  ? '$t · ${e.scriptStep}'
                                  : '$t · ${_actionLabel(decision.action)}',
                              style: LisanTheme.bodyBold(size: 11, color: color),
                            ),
                            if (decision != null) ...[
                              const SizedBox(height: 2),
                              Text(decision.reason, style: LisanTheme.body(size: 11, color: Colors.white)),
                            ],
                          ],
                        ),
                      );
                    },
                  ),
          ),
        ],
      ),
    );
  }

  static String _actionLabel(String action) => switch (action) {
        'follow_up' => 'Follow up',
        'ask_more' => 'Ask for more',
        'steer_partner' => 'Steer partner',
        'move_on' => 'Move on',
        _ => action,
      };

  Widget _legend(Color color, String label) => Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          Container(
            width: 8,
            height: 8,
            decoration: BoxDecoration(color: color, shape: BoxShape.circle),
          ),
          const SizedBox(width: 4),
          Text(label, style: LisanTheme.label(size: 9, color: LisanTheme.judgeScript)),
        ],
      );
}
