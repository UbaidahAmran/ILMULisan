import 'package:flutter/material.dart';

import '../content/test_builder.dart';
import '../services/voice.dart';
import 'agents_page.dart';
import 'coach_pick.dart';
import 'exam_controller.dart';
import 'progress_screen.dart';
import 'progress_store.dart';
import 'report_screen.dart';
import 'stretch_game_screen.dart';

/// Start screen: pick Aina's personality, optionally silent mode, then
/// enter the exam room.
class ExamStartScreen extends StatefulWidget {
  const ExamStartScreen({super.key});

  @override
  State<ExamStartScreen> createState() => _ExamStartScreenState();
}

class _ExamStartScreenState extends State<ExamStartScreen> {
  String _personality = 'average';
  bool _silent = false;
  CoachPick? _pick;
  String _nickname = '';
  int _xp = 0;
  int _streak = 0;

  @override
  void initState() {
    super.initState();
    _loadState();
    CoachPick.load().then((p) {
      if (p != null && mounted) {
        setState(() {
          _pick = p;
          _personality = p.personality;
        });
      }
    });
  }

  Future<void> _loadState() async {
    final nick = await ProgressStore.nickname();
    final xp = await ProgressStore.xp();
    final streak = await ProgressStore.streakDays();
    if (mounted) {
      setState(() {
        _nickname = nick;
        _xp = xp;
        _streak = streak;
      });
    }
  }

  Future<void> _editNickname() async {
    final controller = TextEditingController(text: _nickname);
    final name = await showDialog<String>(
      context: context,
      builder: (context) => AlertDialog(
        title: const Text('Pick a nickname'),
        content: TextField(
          controller: controller,
          maxLength: 20,
          decoration: const InputDecoration(
            hintText: 'A fun nickname — not your real name',
            isDense: true,
          ),
        ),
        actions: [
          TextButton(onPressed: () => Navigator.pop(context), child: const Text('Cancel')),
          FilledButton(onPressed: () => Navigator.pop(context, controller.text), child: const Text('Save')),
        ],
      ),
    );
    if (name == null) return;
    await ProgressStore.setNickname(name);
    await _loadState();
  }

  @override
  Widget build(BuildContext context) {
    final (level, levelName, emoji) = ProgressStore.levelFor(_xp);
    return Scaffold(
      appBar: AppBar(
        title: const Text('Lisan — SPM Speaking Practice'),
        actions: [
          IconButton(
            icon: const Icon(Icons.groups),
            tooltip: 'Meet the agents',
            onPressed: () => Navigator.of(context).push(
              MaterialPageRoute(builder: (_) => const AgentsPage()),
            ),
          ),
          IconButton(
            icon: const Icon(Icons.insights),
            tooltip: 'Your progress',
            onPressed: () => Navigator.of(context).push(
              MaterialPageRoute(builder: (_) => const ProgressScreen()),
            ),
          ),
        ],
      ),
      body: Padding(
        padding: const EdgeInsets.all(24),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            // XP / level / streak header
            Row(
              children: [
                Text(emoji, style: const TextStyle(fontSize: 26)),
                const SizedBox(width: 8),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        _nickname.isEmpty ? 'Set a nickname' : 'Hi $_nickname!',
                        style: const TextStyle(fontWeight: FontWeight.bold, fontSize: 16),
                      ),
                      Text('$levelName · Lv $level · $_xp XP', style: const TextStyle(fontSize: 12, color: Colors.grey)),
                    ],
                  ),
                ),
                Text('🔥 $_streak', style: const TextStyle(fontSize: 16)),
                const SizedBox(width: 8),
                InkWell(
                  onTap: _editNickname,
                  borderRadius: BorderRadius.circular(16),
                  child: CircleAvatar(
                    radius: 16,
                    backgroundColor: Theme.of(context).colorScheme.primaryContainer,
                    child: Text(_nickname.isEmpty ? '✏️' : _nickname[0].toUpperCase(), style: const TextStyle(fontSize: 14)),
                  ),
                ),
              ],
            ),
            const SizedBox(height: 16),
            const Text(
              'Your practice test is ready',
              style: TextStyle(fontSize: 22, fontWeight: FontWeight.bold),
            ),
            const SizedBox(height: 8),
            const Text(
              'Puan Rohana will examine you, Encik Hafiz is listening '
              '(silently), and Aina will be your discussion partner in Part 3.',
            ),
            const SizedBox(height: 12),
            // Meet your exam team
            InkWell(
              onTap: () => Navigator.of(context).push(
                MaterialPageRoute(builder: (_) => const AgentsPage()),
              ),
              borderRadius: BorderRadius.circular(12),
              child: Container(
                width: double.infinity,
                padding: const EdgeInsets.symmetric(vertical: 10),
                decoration: BoxDecoration(
                  color: Colors.grey.shade100,
                  borderRadius: BorderRadius.circular(12),
                ),
                child: Column(
                  children: [
                    Row(
                      mainAxisAlignment: MainAxisAlignment.spaceEvenly,
                      children: const [
                        Text('🎧', style: TextStyle(fontSize: 24)),
                        Text('👩🏻‍🏫', style: TextStyle(fontSize: 24)),
                        Text('🧑🏽‍📝', style: TextStyle(fontSize: 24)),
                        Text('🗣️', style: TextStyle(fontSize: 24)),
                        Text('👧🏽', style: TextStyle(fontSize: 24)),
                      ],
                    ),
                    const SizedBox(height: 4),
                    const Text(
                      'Meet your exam team',
                      style: TextStyle(fontSize: 11, color: Colors.grey),
                      textAlign: TextAlign.center,
                    ),
                  ],
                ),
              ),
            ),
            const SizedBox(height: 12),
            if (_pick != null)
              Container(
                width: double.infinity,
                padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
                decoration: BoxDecoration(
                  color: Colors.teal.shade50,
                  borderRadius: BorderRadius.circular(10),
                  border: Border.all(color: Colors.teal.shade200),
                ),
                child: Row(
                  children: [
                    const Text('🗣️ ', style: TextStyle(fontSize: 16)),
                    Expanded(
                      child: Text(
                        'Coach\'s pick: theme ${_pick!.theme}, focus Part ${_pick!.focusPart}',
                        style: const TextStyle(fontSize: 13),
                      ),
                    ),
                    const Text(
                      'COACH\'S PICK',
                      style: TextStyle(fontSize: 9, fontWeight: FontWeight.bold, color: Colors.teal),
                    ),
                  ],
                ),
              ),
            const SizedBox(height: 24),
            const Text('Choose Aina\'s style', style: TextStyle(fontWeight: FontWeight.bold)),
            Wrap(
              spacing: 8,
              children: [
                for (final p in const ['chatty', 'average', 'shy'])
                  ChoiceChip(
                    label: Text(p),
                    selected: _personality == p,
                    onSelected: (_) => setState(() => _personality = p),
                  ),
              ],
            ),
            const SizedBox(height: 16),
            SwitchListTile(
              title: const Text('Silent mode'),
              subtitle: const Text('Type your answers instead of speaking'),
              value: _silent,
              onChanged: (v) => setState(() => _silent = v),
            ),
            const SizedBox(height: 24),
            FilledButton(
              onPressed: () => _start(),
              child: const Text('Begin the test'),
            ),
            const SizedBox(height: 24),
            const Text('Practise one part', style: TextStyle(fontWeight: FontWeight.bold)),
            const SizedBox(height: 8),
            Row(
              children: [
                for (final p in const [1, 2, 3])
                  Expanded(child: _partCard(p)),
              ],
            ),
            const SizedBox(height: 20),
            const Text('Mini-games', style: TextStyle(fontWeight: FontWeight.bold)),
            const SizedBox(height: 8),
            Row(
              children: [
                Expanded(child: _gameTile(
                  emoji: '💪',
                  title: 'Stretch It!',
                  subtitle: 'Make a flat answer stronger',
                  onTap: () => Navigator.of(context).push(
                    MaterialPageRoute(builder: (_) => const StretchGameScreen()),
                  ),
                )),
                const SizedBox(width: 8),
                Expanded(child: _gameTile(
                  emoji: '🎯',
                  title: 'Guess the Band',
                  subtitle: 'Coming soon',
                  locked: true,
                )),
                const SizedBox(width: 8),
                Expanded(child: _gameTile(
                  emoji: '🔧',
                  title: 'Fix It',
                  subtitle: 'Coming soon',
                  locked: true,
                )),
              ],
            ),
            const SizedBox(height: 12),
            const Text(
              'AI practice estimate, not an official SPM grade.',
              textAlign: TextAlign.center,
              style: TextStyle(fontSize: 12, color: Colors.grey),
            ),
          ],
        ),
      ),
    );
  }

  Future<void> _start() async {
    final test = await TestBuilder.build();
    if (!mounted) return;
    // Coach's pick (if any) overrides the theme for this test.
    final pick = await CoachPick.load();
    final effective = pick?.applyTo(test) ?? test;
    if (!mounted) return;
    Navigator.of(context).push(
      MaterialPageRoute(
        builder: (_) => ExamRoomScreen(
          test: effective,
          personality: pick?.personality ?? _personality,
          silentMode: _silent,
        ),
      ),
    );
  }

  Future<void> _startPart(int part) async {
    final test = await TestBuilder.build();
    if (!mounted) return;
    Navigator.of(context).push(
      MaterialPageRoute(
        builder: (_) => ExamRoomScreen(
          test: test,
          personality: _personality,
          silentMode: _silent,
          onlyPart: part,
        ),
      ),
    );
  }

  /// Part practice card: ~4-5 minutes, 40 XP. Badged when it's the coach's
  /// suggested focus part.
  Widget _partCard(int part) {
    final isPick = _pick?.focusPart == part;
    final names = {1: 'Part 1', 2: 'Part 2', 3: 'Part 3'};
    final subs = {1: 'Interview', 2: 'Long turn', 3: 'Discussion'};
    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: 4),
      child: InkWell(
        onTap: () => _startPart(part),
        borderRadius: BorderRadius.circular(12),
        child: Container(
          padding: const EdgeInsets.symmetric(vertical: 12, horizontal: 6),
          decoration: BoxDecoration(
            color: isPick ? Colors.teal.shade50 : Colors.grey.shade100,
            borderRadius: BorderRadius.circular(12),
            border: isPick ? Border.all(color: Colors.teal) : null,
          ),
          child: Column(
            children: [
              Stack(
                clipBehavior: Clip.none,
                children: [
                  Text(names[part]!, style: const TextStyle(fontWeight: FontWeight.bold, fontSize: 13)),
                  if (isPick)
                    const Positioned(
                      right: -10,
                      top: -14,
                      child: Text('COACH\'S PICK', style: TextStyle(fontSize: 7, fontWeight: FontWeight.bold, color: Colors.teal)),
                    ),
                ],
              ),
              Text(subs[part]!, style: const TextStyle(fontSize: 11, color: Colors.grey)),
              const SizedBox(height: 4),
              const Text('~5 min · 40 XP', style: TextStyle(fontSize: 10, color: Colors.grey)),
            ],
          ),
        ),
      ),
    );
  }

  Widget _gameTile({
    required String emoji,
    required String title,
    required String subtitle,
    VoidCallback? onTap,
    bool locked = false,
  }) {
    return InkWell(
      onTap: locked ? null : onTap,
      borderRadius: BorderRadius.circular(12),
      child: Container(
        padding: const EdgeInsets.symmetric(vertical: 12, horizontal: 8),
        decoration: BoxDecoration(
          color: locked ? Colors.grey.shade100 : Colors.teal.shade50,
          borderRadius: BorderRadius.circular(12),
          border: Border.all(color: locked ? Colors.grey.shade300 : Colors.teal.shade200),
        ),
        child: Column(
          children: [
            Opacity(opacity: locked ? 0.5 : 1, child: Text(emoji, style: const TextStyle(fontSize: 24))),
            const SizedBox(height: 4),
            Text(title, style: TextStyle(fontWeight: FontWeight.bold, fontSize: 13, color: locked ? Colors.grey : null)),
            Text(subtitle, style: const TextStyle(fontSize: 10, color: Colors.grey)),
          ],
        ),
      ),
    );
  }
}

/// The exam room: the cast around a table, whoever is speaking is
/// highlighted; cue card (Part 2) and mind map (Part 3) as cards;
/// live transcript; hold-to-speak or type; judge panel toggle.
class ExamRoomScreen extends StatefulWidget {
  final Map<String, dynamic> test;
  final String personality;
  final bool silentMode;
  final int? onlyPart; // part practice: 1 | 2 | 3 | null = full test

  const ExamRoomScreen({
    super.key,
    required this.test,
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
  int _roomLevel = 1;

  @override
  void initState() {
    super.initState();
    _voice = Voice();
    _controller = ExamController(
      test: widget.test,
      partnerPersonality: widget.personality,
      silentMode: widget.silentMode,
      voice: _voice,
      onRecordStart: _voice.startAnswerRecording,
      onRecordStop: _voice.stopAndTranscribe,
    )..onlyPart = widget.onlyPart;
    _controller.addListener(() => setState(() {}));
    ProgressStore.xp().then((xp) {
      final (level, _, _) = ProgressStore.levelFor(xp);
      if (mounted) setState(() => _roomLevel = level);
    });
    _controller.start();
  }

  @override
  void dispose() {
    _controller.dispose();
    _typedController.dispose();
    super.dispose();
  }

  bool _partXpAwarded = false;

  /// Part practice: +40 XP and a practice counter, once per run. The full
  /// test awards XP through the quest engine instead.
  Future<void> _awardPartPracticeXp() async {
    if (_partXpAwarded || widget.onlyPart == null) return;
    _partXpAwarded = true;
    await ProgressStore.addXp(40);
    await ProgressStore.recordPartPractice();
  }

  @override
  Widget build(BuildContext context) {
    final c = _controller;
    // Unlockable exam rooms: Classroom (Lv1), Sunset (Lv3), Night Library (Lv4).
    final room = ProgressStore.rooms.lastWhere((r) => r.level <= _roomLevel);
    return Scaffold(
      appBar: AppBar(
        title: Text('Part ${c.part == 0 ? '—' : c.part} · ${_phaseLabel(c.phase)}'),
        actions: [
          Padding(
            padding: const EdgeInsets.only(right: 4),
            child: Center(child: Text(room.name, style: const TextStyle(fontSize: 12, color: Colors.white70))),
          ),
          IconButton(
            icon: Icon(_showJudge ? Icons.visibility_off : Icons.visibility),
            tooltip: 'Director Dex — decisions',
            onPressed: () => setState(() => _showJudge = !_showJudge),
          ),
        ],
      ),
      body: Container(
        decoration: BoxDecoration(
          gradient: LinearGradient(
            begin: Alignment.topCenter,
            end: Alignment.bottomCenter,
            colors: room.gradient.map((c) => Color(c)).toList(),
          ),
        ),
        child: Row(
          children: [
            Expanded(child: _mainColumn()),
            if (_showJudge) SizedBox(width: 300, child: JudgePanel(controller: c)),
          ],
        ),
      ),
    );
  }

  String _phaseLabel(String phase) => switch (phase) {
        'idle' => 'starting…',
        'speaking' => 'listen',
        'awaiting_answer' => 'your turn',
        'recording' => 'recording…',
        'uploading' => 'sending…',
        'thinking' => '…',
        'finished' => 'done',
        _ => phase,
      };

  Widget _mainColumn() {
    final c = _controller;
    return Column(
      children: [
        _castRow(c),
        if (c.secondsLeft > 0 && c.part > 0) _timeBar(c),
        if (c.part == 2) _cueCard(c),
        if (c.part == 3) _mindMap(c),
        Expanded(child: _transcriptView(c)),
        if (c.phase == 'awaiting_answer') _answerControls(c),
        if (c.isFinished)
          Padding(
            padding: const EdgeInsets.all(12),
            child: FilledButton(
              onPressed: () {
                _awardPartPracticeXp();
                Navigator.of(context).push(
                  MaterialPageRoute(builder: (_) => ReportScreen(controller: c)),
                );
              },
              child: const Text('See your report'),
            ),
          ),
      ],
    );
  }

  // ---------- the illustrated room ----------

  Widget _castRow(ExamController c) {
    Widget seat(String name, String emoji, String subtitle, bool active) {
      final color = active ? Theme.of(context).colorScheme.primaryContainer : Colors.grey.shade200;
      return Expanded(
        child: AnimatedContainer(
          duration: const Duration(milliseconds: 250),
          margin: const EdgeInsets.all(6),
          padding: const EdgeInsets.symmetric(vertical: 10),
          decoration: BoxDecoration(
            color: color,
            borderRadius: BorderRadius.circular(16),
            border: active ? Border.all(color: Theme.of(context).colorScheme.primary, width: 2) : null,
          ),
          child: Column(
            children: [
              Text(emoji, style: const TextStyle(fontSize: 30)),
              const SizedBox(height: 4),
              Text(name, style: const TextStyle(fontWeight: FontWeight.bold, fontSize: 13)),
              Text(subtitle, style: const TextStyle(fontSize: 11, color: Colors.grey)),
            ],
          ),
        ),
      );
    }

    return Padding(
      padding: const EdgeInsets.all(8),
      child: Row(
        children: [
          seat('Puan Rohana', '👩🏻‍🏫', 'interlocutor', c.speakingWho == 'interlocutor'),
          seat('Encik Hafiz', '🧑🏽‍📝', 'assessor · silent', false),
          seat('Aina', '👧🏽', 'partner · ${widget.personality}', c.speakingWho == 'partner'),
          seat('You', '🎤', 'candidate', c.speakingWho == 'student'),
        ],
      ),
    );
  }

  Widget _timeBar(ExamController c) {
    final left = c.secondsLeft.clamp(0, 999).toInt();
    final total = const {1: 240, 2: 100, 3: 150}[c.part] ?? 120;
    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: 16),
      child: LinearProgressIndicator(
        value: total > 0 ? (left / total).clamp(0.0, 1.0) : 0,
        minHeight: 6,
      ),
    );
  }

  Widget _cueCard(ExamController c) {
    final card = widget.test['part2'] as Map<String, dynamic>;
    return _card(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(card['topic'] as String, style: const TextStyle(fontWeight: FontWeight.bold)),
          const SizedBox(height: 6),
          for (final p in (card['prompts'] as List))
            Text('• You should say: $p', style: const TextStyle(fontSize: 13)),
        ],
      ),
    );
  }

  Widget _mindMap(ExamController c) {
    final task = widget.test['part3'] as Map<String, dynamic>;
    return _card(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(task['situation'] as String, style: const TextStyle(fontWeight: FontWeight.bold)),
          const SizedBox(height: 6),
          Wrap(
            spacing: 6,
            runSpacing: 4,
            children: [
              for (final o in (task['options'] as List))
                Chip(label: Text('$o', style: const TextStyle(fontSize: 12))),
            ],
          ),
        ],
      ),
    );
  }

  Widget _card({required Widget child}) => Container(
        width: double.infinity,
        margin: const EdgeInsets.symmetric(horizontal: 16, vertical: 6),
        padding: const EdgeInsets.all(12),
        decoration: BoxDecoration(
          color: Colors.amber.shade50,
          borderRadius: BorderRadius.circular(12),
          border: Border.all(color: Colors.amber.shade200),
        ),
        child: child,
      );

  // ---------- transcript ----------

  Widget _transcriptView(ExamController c) {
    if (c.transcript.isEmpty) {
      return const Center(child: Text('…'));
    }
    return ListView.builder(
      padding: const EdgeInsets.symmetric(horizontal: 16),
      itemCount: c.transcript.length,
      itemBuilder: (_, i) {
        final line = c.transcript[i];
        final who = switch (line.speaker) {
          'interlocutor' => 'Puan Rohana',
          'partner' => 'Aina',
          _ => 'You',
        };
        final align = line.speaker == 'student' ? TextAlign.right : TextAlign.left;
        final color = switch (line.speaker) {
          'interlocutor' => Colors.teal.shade700,
          'partner' => Colors.purple.shade400,
          _ => Colors.black87,
        };
        return Padding(
          padding: const EdgeInsets.symmetric(vertical: 2),
          child: Text.rich(
            TextSpan(
              children: [
                TextSpan(text: '$who: ', style: TextStyle(fontWeight: FontWeight.bold, color: color)),
                TextSpan(text: line.text),
              ],
            ),
            textAlign: align,
            style: const TextStyle(fontSize: 13),
          ),
        );
      },
    );
  }

  // ---------- answer intake ----------

  Widget _answerControls(ExamController c) {
    return Padding(
      padding: const EdgeInsets.all(12),
      child: Column(
        children: [
          if (c.phase == 'awaiting_answer' && c.wpmDisplay.isNotEmpty && c.lastFluency != null)
            Padding(
              padding: const EdgeInsets.only(bottom: 4),
              child: Text(c.wpmDisplay, style: const TextStyle(fontSize: 12, color: Colors.grey)),
            ),
          if (!widget.silentMode)
            GestureDetector(
              onLongPressStart: (_) => c.startRecording(),
              onLongPressEnd: (_) => c.stopRecordingAndSubmit(),
              child: AbsorbPointer(
                child: FilledButton.tonalIcon(
                  onPressed: null,
                  icon: const Icon(Icons.mic),
                  label: Text(c.phase == 'recording' ? 'release to send' : 'Hold to speak'),
                ),
              ),
            ),
          if (!widget.silentMode)
            const Padding(
              padding: EdgeInsets.symmetric(vertical: 4),
              child: Text('or type it', style: TextStyle(fontSize: 12, color: Colors.grey)),
            ),
          Row(
            children: [
              Expanded(
                child: TextField(
                  controller: _typedController,
                  enabled: c.phase == 'awaiting_answer',
                  decoration: const InputDecoration(
                    isDense: true,
                    border: OutlineInputBorder(),
                    hintText: 'Type your answer…',
                  ),
                  onSubmitted: _submitTyped,
                ),
              ),
              const SizedBox(width: 8),
              IconButton.filled(
                onPressed: c.phase == 'awaiting_answer' ? () => _submitTyped(_typedController.text) : null,
                icon: const Icon(Icons.send),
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
}

/// Judge view: Director Dex's decisions, colour-coded by source.
class JudgePanel extends StatelessWidget {
  final ExamController controller;
  const JudgePanel({super.key, required this.controller});

  @override
  Widget build(BuildContext context) {
    return Container(
      color: Colors.grey.shade100,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Container(
            padding: const EdgeInsets.all(12),
            color: Colors.blueGrey.shade700,
            child: const Text(
              'Director Dex · decisions',
              style: TextStyle(color: Colors.white, fontWeight: FontWeight.bold),
            ),
          ),
          Expanded(
            child: controller.dexLog.isEmpty
                ? const Center(child: Text('No decisions yet', style: TextStyle(color: Colors.grey)))
                : ListView.builder(
                    itemCount: controller.dexLog.length,
                    itemBuilder: (_, i) {
                      final e = controller.dexLog[i];
                      final color = switch (e.decision.source) {
                        'rule' => Colors.green.shade700,
                        'ai' => Colors.blue.shade700,
                        'guardrail' => Colors.orange.shade800,
                        _ => Colors.grey,
                      };
                      final t = '${e.at.hour.toString().padLeft(2, '0')}:'
                          '${e.at.minute.toString().padLeft(2, '0')}:'
                          '${e.at.second.toString().padLeft(2, '0')}';
                      return Container(
                        margin: const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
                        padding: const EdgeInsets.all(8),
                        decoration: BoxDecoration(
                          color: color.withValues(alpha: 0.08),
                          border: Border(left: BorderSide(color: color, width: 3)),
                          borderRadius: BorderRadius.circular(4),
                        ),
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Text('$t · ${e.decision.action} · ${e.decision.source}',
                                style: TextStyle(color: color, fontWeight: FontWeight.bold, fontSize: 12)),
                            const SizedBox(height: 2),
                            Text(e.decision.reason, style: const TextStyle(fontSize: 12)),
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
}
