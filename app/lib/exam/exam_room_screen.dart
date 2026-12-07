import 'dart:async';

import 'package:flutter/material.dart';

import '../services/voice.dart';
import '../theme.dart';
import 'exam_room.dart';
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
  final int _roomLevel = 1;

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

  int _seenTranscriptLength = 0;

  void _onControllerChanged() {
    if (!mounted) return;
    // New student line: show "You said: ..." for at least 3 s.
    final lines = _controller.transcript;
    if (lines.length > _seenTranscriptLength) {
      final last = lines.last;
      if (last.speaker == 'student' && _controller.phase != 'recording') {
        _showYouSaid(last.text);
      }
    }
    _seenTranscriptLength = lines.length;
    setState(() {});
  }

  @override
  void dispose() {
    _youSaidTimer?.cancel();
    // Remove the listener BEFORE disposing the controller so late async
    // flows can't call setState on a dead screen; then silence audio.
    _controller.removeListener(_onControllerChanged);
    _controller.dispose();
    _typedController.dispose();
    _voice.stopAll();
    super.dispose();
  }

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
            padding: const EdgeInsets.fromLTRB(12, 4, 12, 4),
            children: [
              ExamRoom(
                partnerName: widget.partnerName,
                speakingWho: c.speakingWho,
                roomLevel: _roomLevel,
              ),
              const SizedBox(height: 8),
              _subtitleBar(c),
              if (c.turnHint != null) ...[
                const SizedBox(height: 6),
                Align(
                  alignment: Alignment.centerLeft,
                  child: Container(
                    padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
                    decoration: BoxDecoration(
                      color: LisanTheme.accentYellow.withValues(alpha: 0.25),
                      borderRadius: BorderRadius.circular(40),
                      border: Border.all(color: LisanTheme.accentYellow),
                    ),
                    child: Text(
                      c.turnHint!,
                      style: LisanTheme.bodyBold(size: 11),
                    ),
                  ),
                ),
              ],
              const SizedBox(height: 8),
              _activeCard(c),
            ],
          ),
        ),
        if (c.phase == 'awaiting_answer' || c.phase == 'recording' || c.phase == 'uploading')
          _answerControls(c),
        if (c.isFinished) _finishedBar(c),
      ],
    );
  }

  // ---------- header chips ----------

  Widget _headerChip({
    required VoidCallback onTap,
    required IconData icon,
    required String label,
    bool iconOnly = false,
    bool active = false,
  }) {
    final fg = active ? LisanTheme.accentYellow : Colors.white;
    Widget child = iconOnly
        ? Icon(icon, size: 18, color: fg)
        : Row(
            children: [
              Icon(icon, size: 16, color: fg),
              const SizedBox(width: 6),
              Text(label, style: LisanTheme.bodyBold(size: 11, color: fg)),
            ],
          );
    return Tooltip(
      message: label,
      child: Semantics(
        label: label,
        button: true,
        child: InkWell(
          onTap: onTap,
          borderRadius: BorderRadius.circular(LisanTheme.radiusButton),
          child: Container(
            padding: EdgeInsets.symmetric(
              horizontal: iconOnly ? 10 : 11,
              vertical: iconOnly ? 8 : 7,
            ),
            decoration: BoxDecoration(
              color: LisanTheme.nightPanel,
              borderRadius: BorderRadius.circular(LisanTheme.radiusButton),
            ),
            child: child,
          ),
        ),
      ),
    );
  }

  // ---------- Dex chip ----------

  Widget _dexChip({bool compact = false}) {
    return Tooltip(
      message: 'Dex directing',
      child: Container(
        padding: EdgeInsets.symmetric(horizontal: compact ? 8 : 8, vertical: 4),
        decoration: BoxDecoration(
          color: LisanTheme.nightPanel,
          borderRadius: BorderRadius.circular(LisanTheme.radiusButton),
        ),
        child: Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            SizedBox(
              width: 20,
              height: 20,
              child: ClipOval(
                child: Image.asset(
                  LisanTheme.dexArt,
                  fit: BoxFit.cover,
                  alignment: Alignment.topCenter,
                ),
              ),
            ),
            const SizedBox(width: 6),
            if (!compact)
              Text('Dex directing', style: LisanTheme.bodyBold(size: 10, color: Colors.white)),
          ],
        ),
      ),
    );
  }

  // ---------- the card on your desk (Part 2 / 3) ----------

  // ---------- the active card (below the subtitles, full width) ----------

  Widget _activeCard(ExamController c) {
    if (c.part == 2) return _part2Card(c);
    if (c.part == 3) return _part3MindMap();
    return const SizedBox.shrink();
  }

  Widget _part2Card(ExamController c) {
    final p2 = widget.test['part2'] as Map<String, dynamic>;
    final isBTurn = p2['cardA'] != null && c.speakingWho == 'partner';
    final card = (isBTurn ? p2['cardB'] : (p2['cardA'] ?? p2)) as Map<String, dynamic>;
    final topic = card['topic'] as String? ?? '';
    final prompts = (card['prompts'] as List?)?.cast<String>() ?? const <String>[];
    final label = isBTurn ? "${widget.partnerName.toUpperCase()}'S CARD" : 'YOUR CARD';
    return Container(
      width: double.infinity,
      padding: const EdgeInsets.all(16),
      decoration: BoxDecoration(
        color: LisanTheme.card,
        borderRadius: BorderRadius.circular(18),
        border: isBTurn
            ? Border.all(color: LisanTheme.cardBorder, width: 1.4)
            : DashedBorder(color: const Color(0xFFE0B800), width: 2),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(label, style: LisanTheme.label(size: 11, color: LisanTheme.primary)),
          const SizedBox(height: 4),
          Text(topic, style: LisanTheme.heading(size: 17)),
          const SizedBox(height: 8),
          Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    for (var i = 0; i < prompts.length; i += 2)
                      _promptRow(prompts[i], light: isBTurn),
                  ],
                ),
              ),
              const SizedBox(width: 10),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    for (var i = 1; i < prompts.length; i += 2)
                      _promptRow(prompts[i], light: isBTurn),
                  ],
                ),
              ),
            ],
          ),
        ],
      ),
    );
  }

  Widget _promptRow(String text, {bool light = false}) {
    return Padding(
      padding: const EdgeInsets.only(bottom: 4),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text('\u2022  ', style: LisanTheme.body(size: 12, color: LisanTheme.primary)),
          Expanded(
            child: Text(
              'You should say: $text',
              style: LisanTheme.body(size: 12, color: light ? LisanTheme.muted : LisanTheme.ink),
            ),
          ),
        ],
      ),
    );
  }

  Widget _part3MindMap() {
    final task = widget.test['part3'] as Map<String, dynamic>;
    final options = (task['options'] as List?)?.cast<String>() ?? const <String>[];
    return Container(
      width: double.infinity,
      padding: const EdgeInsets.all(16),
      decoration: BoxDecoration(
        color: LisanTheme.card,
        borderRadius: BorderRadius.circular(18),
        border: DashedBorder(color: const Color(0xFFE0B800), width: 2),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text('PART 3 \u00b7 MIND MAP', style: LisanTheme.label(size: 11, color: LisanTheme.primary)),
          const SizedBox(height: 4),
          Text(task['situation'] as String? ?? '', style: LisanTheme.body(size: 13)),
          const SizedBox(height: 8),
          Column(
            children: [
              for (var i = 0; i < options.length; i += 2)
                Padding(
                  padding: const EdgeInsets.only(bottom: 6),
                  child: Row(
                    children: [
                      Expanded(child: _optionChip(options[i])),
                      const SizedBox(width: 8),
                      Expanded(child: i + 1 < options.length ? _optionChip(options[i + 1]) : const SizedBox.shrink()),
                    ],
                  ),
                ),
            ],
          ),
        ],
      ),
    );
  }

  Widget _optionChip(String text) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
      decoration: BoxDecoration(
        color: LisanTheme.rohana.bg,
        borderRadius: BorderRadius.circular(40),
      ),
      child: Text(
        text,
        textAlign: TextAlign.center,
        style: LisanTheme.bodyBold(size: 11, color: LisanTheme.rohana.fg),
      ),
    );
  }

  // ---------- subtitles ----------

  String? _youSaid; // shown for >= 3s after the student's transcript returns
  Timer? _youSaidTimer;

  void _showYouSaid(String text) {
    _youSaidTimer?.cancel();
    setState(() => _youSaid = text);
    _youSaidTimer = Timer(const Duration(seconds: 3), () {
      if (mounted) setState(() => _youSaid = null);
    });
  }

  Widget _subtitleBar(ExamController c) {
    // Recording: "Listening..." + a live mic meter so the student sees
    // the mic works.
    if (c.phase == 'recording') {
      return Container(
        width: double.infinity,
        padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 10),
        decoration: LisanTheme.cardBox(),
        child: Row(
          children: [
            Icon(Icons.mic_rounded, size: 18, color: LisanTheme.judgeGuardrail),
            const SizedBox(width: 8),
            Text('Listening…', style: LisanTheme.bodyBold(size: 14)),
            const SizedBox(width: 12),
            Expanded(child: _MicMeter(stream: _voice.amplitudeStream)),
          ],
        ),
      );
    }

    // The student's just-returned answer shows for at least 3 s.
    if (_youSaid != null) {
      return Container(
        width: double.infinity,
        padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 10),
        decoration: LisanTheme.cardBox(),
        child: Text(
          'You said: $_youSaid',
          style: LisanTheme.body(size: 14, color: LisanTheme.primary),
        ),
      );
    }

    // Otherwise the current line with the speaker's name.
    final line = c.transcript.isEmpty ? null : c.transcript.last;
    if (line == null) {
      return const SizedBox.shrink();
    }
    final who = switch (line.speaker) {
      'interlocutor' => 'Puan Rohana',
      'partner' => widget.partnerName,
      _ => 'You',
    };
    final color = switch (line.speaker) {
      'interlocutor' => LisanTheme.ink,
      'partner' => LisanTheme.aina.fg,
      _ => LisanTheme.primary,
    };
    return Semantics(
      label: 'Current line: \$who says \${line.text}',
      liveRegion: true,
      child: Container(
        width: double.infinity,
        padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 10),
        decoration: LisanTheme.cardBox(),
        child: RichText(
          text: TextSpan(
            children: [
              TextSpan(text: '$who: ', style: LisanTheme.bodyBold(size: 14, color: color)),
              TextSpan(text: line.text, style: LisanTheme.body(size: 14)),
            ],
          ),
        ),
      ),
    );
  }

  // ---------- transcript sheet ----------

  void _showTranscript() {
    final c = _controller;
    showModalBottomSheet(
      context: context,
      isScrollControlled: true,
      backgroundColor: LisanTheme.background,
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(24)),
      ),
      builder: (sheetContext) => DraggableScrollableSheet(
        expand: false,
        initialChildSize: 0.7,
        maxChildSize: 0.9,
        builder: (_, scrollController) => Column(
          children: [
            Padding(
              padding: const EdgeInsets.all(14),
              child: Text('Transcript', style: LisanTheme.heading(size: 18)),
            ),
            Expanded(
              child: TranscriptList(controller: c, scrollController: scrollController),
            ),
          ],
        ),
      ),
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
          // Row 1: part label + title (Expanded, single line) and the timer.
          Row(
            children: [
              const SizedBox(width: 4),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text('PART ${c.part == 0 ? 1 : c.part} OF 3', style: LisanTheme.label(size: 12, color: LisanTheme.primary)),
                    Text(
                      partName,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: LisanTheme.heading(size: 20),
                    ),
                  ],
                ),
              ),
              const SizedBox(width: 8),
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
          // Row 2: compact pills on ONE line; icon-only under 380 px.
          Builder(
            builder: (context) {
              final narrow = MediaQuery.of(context).size.width < 380;
              return SizedBox(
                width: double.infinity,
                child: Wrap(
                  spacing: 8,
                  runSpacing: 4,
                  children: [
                    _dexChip(compact: narrow),
                    _headerChip(
                      onTap: _showTranscript,
                      icon: Icons.receipt_long,
                      label: 'Transcript',
                      iconOnly: narrow,
                    ),
                    _headerChip(
                      onTap: () => setState(() => _showJudge = !_showJudge),
                      icon: Icons.visibility,
                      label: 'Judge view',
                      iconOnly: narrow,
                      active: _showJudge,
                    ),
                  ],
                ),
              );
            },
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

  // ---------- Part 3 idea buttons ----------

  // ---------- latest speaker bubble ----------

  // ---------- the cast strip ----------

  // ---------- answer controls ----------

  Widget _answerControls(ExamController c) {
    return Padding(
      padding: const EdgeInsets.fromLTRB(16, 4, 16, 12),
      child: Column(
        children: [
          if (c.retryMessage != null && c.phase == 'awaiting_answer')
            Padding(
              padding: const EdgeInsets.only(bottom: 6),
              child: Text(
                c.retryMessage!,
                textAlign: TextAlign.center,
                style: LisanTheme.body(size: 12, color: LisanTheme.judgeGuardrail),
              ),
            ),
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
                      : (c.part == 3 ? 'Tap to reply to ${widget.partnerName}' : 'Tap to speak'),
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

/// Live mic level meter: 10 bars driven by the recorder's amplitude
/// stream, so the student can see the mic is working while recording.
class _MicMeter extends StatelessWidget {
  final Stream<double>? stream;
  const _MicMeter({required this.stream});

  @override
  Widget build(BuildContext context) {
    return StreamBuilder<double>(
      stream: stream,
      builder: (context, snap) {
        final level = snap.data ?? 0.0;
        return ClipRRect(
          borderRadius: BorderRadius.circular(4),
          child: SizedBox(
            height: 12,
            child: Row(
              children: [
                for (var i = 0; i < 10; i++)
                  Expanded(
                    child: Container(
                      margin: const EdgeInsets.symmetric(horizontal: 1),
                      color: level * 10 > i
                          ? (i > 7 ? LisanTheme.judgeGuardrail : LisanTheme.primary)
                          : LisanTheme.cardBorder,
                    ),
                  ),
              ],
            ),
          ),
        );
      },
    );
  }
}

/// Every transcript line in order: Part headers, Puan Rohana, the partner,
/// You (typed answers too). Newest at the bottom, auto-scrolling.
class TranscriptList extends StatefulWidget {
  final ExamController controller;
  final ScrollController? scrollController;

  const TranscriptList({super.key, required this.controller, this.scrollController});

  @override
  State<TranscriptList> createState() => _TranscriptListState();
}

class _TranscriptListState extends State<TranscriptList> {
  @override
  void initState() {
    super.initState();
    widget.controller.addListener(_onChanged);
    WidgetsBinding.instance.addPostFrameCallback((_) => _jumpToBottom());
  }

  @override
  void dispose() {
    widget.controller.removeListener(_onChanged);
    super.dispose();
  }

  void _onChanged() {
    if (mounted) {
      setState(() {});
      _jumpToBottom();
    }
  }

  void _jumpToBottom() {
    final sc = widget.scrollController;
    if (sc != null && sc.hasClients) {
      sc.jumpTo(sc.position.maxScrollExtent);
    }
  }

  @override
  Widget build(BuildContext context) {
    final c = widget.controller;
    final entries = <Widget>[];
    var lastPart = -1;
    for (final line in c.transcript) {
      if (line.part != lastPart && line.part >= 1 && line.part <= 3) {
        lastPart = line.part;
        final partName = switch (line.part) {
          1 => 'Part 1 · Interview',
          2 => 'Part 2 · Long turn',
          _ => 'Part 3 · Discussion',
        };
        entries.add(Padding(
          padding: const EdgeInsets.fromLTRB(16, 12, 16, 4),
          child: Text(partName, style: LisanTheme.heading(size: 15, color: LisanTheme.primary)),
        ));
      }
      final who = switch (line.speaker) {
        'interlocutor' => 'Puan Rohana',
        'partner' => (widget.controller.partnerName),
        _ => 'You',
      };
      final color = switch (line.speaker) {
        'interlocutor' => LisanTheme.ink,
        'partner' => LisanTheme.aina.fg,
        _ => LisanTheme.primary,
      };
      entries.add(Padding(
        padding: const EdgeInsets.fromLTRB(16, 2, 16, 2),
        child: RichText(
          text: TextSpan(
            children: [
              TextSpan(text: '$who: ', style: LisanTheme.bodyBold(size: 13, color: color)),
              TextSpan(text: line.text, style: LisanTheme.body(size: 13)),
            ],
          ),
        ),
      ));
    }
    if (entries.isEmpty) {
      return Center(child: Text('Nothing said yet', style: LisanTheme.body(size: 13, color: LisanTheme.muted)));
    }
    return ListView(
      controller: widget.scrollController,
      padding: const EdgeInsets.only(bottom: 16),
      children: entries,
    );
  }
}
