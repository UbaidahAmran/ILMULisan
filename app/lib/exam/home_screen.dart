import 'package:flutter/material.dart';

import '../services/api.dart';
import 'before_you_go_in_screen.dart';
import 'coach_pick.dart';
import 'progress_store.dart';
import 'quest_engine.dart';
import 'report_history.dart';
import 'stretch_game_screen.dart';
import '../theme.dart';

/// Home: greeting, Coach Lis's message, the full mock test card, part
/// practice with the coach's pick, today's quests, mini-games and the
/// exam-team strip. Matches the attached design.
class HomeScreen extends StatefulWidget {
  const HomeScreen({super.key});

  @override
  State<HomeScreen> createState() => _HomeScreenState();
}

class _HomeScreenState extends State<HomeScreen> {
  String _nickname = '';
  int _xp = 0;
  int _streak = 0;
  CoachPick? _pick;
  CoachPlan? _coachPlan;
  List<CoachQuest> _quests = [];
  bool _loading = true;
  int? _daysLeft; // null = no exam date set yet

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load() async {
    final nickname = await ProgressStore.nickname();
    final xp = await ProgressStore.xp();
    final streak = await ProgressStore.streakDays();
    final pick = await CoachPick.load();
    final quests = await QuestEngine.activeQuests();
    final daysLeft = await ExamDate.daysLeft();
    if (!mounted) return;
    setState(() {
      _nickname = nickname;
      _xp = xp;
      _streak = streak;
      _pick = pick;
      _quests = quests;
      _daysLeft = daysLeft;
      _loading = false;
    });
    // First launch: no exam date yet — ask once before the coach plans.
    if (daysLeft == null) {
      if (mounted) await _pickExamDate(firstLaunch: true);
      return; // _pickExamDate reloads once a date is set (or skipped)
    }
    // Coach's message for the home bubble (best-effort; offline shows the
    // last pick only).
    try {
      final reports = await _reportSummaries();
      final plan = await Api.coachPlan(
        reports: reports,
        themes: _themesPractised(),
        daysLeft: daysLeft,
        nickname: nickname,
      );
      if (mounted) setState(() => _coachPlan = plan);
    } catch (_) {
      // offline: the rest of the home screen still works
    }
  }

  Future<List<Map<String, dynamic>>> _reportSummaries() async {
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

  List<String> _themesPractised() => const ['People & Culture', 'Health & Environment'];

  Future<void> _startFullTest() async {
    Navigator.of(context).push(
      MaterialPageRoute(builder: (_) => const BeforeYouGoInScreen()),
    );
  }

  Future<void> _startPart(int part) async {
    Navigator.of(context).push(
      MaterialPageRoute(builder: (_) => BeforeYouGoInScreen(onlyPart: part)),
    );
  }

  String _daysLeftText() {
    final d = _daysLeft;
    if (d == null) return 'Set your test date';
    if (d == 0) return 'Your speaking test is today. Good luck!';
    if (d == 1) return "1 day to your speaking test. Let's get you exam-ready.";
    if (d < 0) return 'Your speaking test has passed — set a new date.';
    return "$d days to your speaking test. Let's get you exam-ready.";
  }

  /// "When is your speaking test?" — a date picker, shown on first launch
  /// and whenever the header line is tapped. Skippable on first launch
  /// (the header then reads 'Set your test date').
  Future<void> _pickExamDate({bool firstLaunch = false}) async {
    final today = DateTime.now();
    final current = await ExamDate.examDate();
    final initialDate = (current ?? today).isBefore(today)
        ? today
        : (current ?? today.add(const Duration(days: 14)));
    if (!mounted) return;
    final picked = await showDatePicker(
      context: context,
      helpText: 'When is your speaking test?',
      initialDate: initialDate,
      firstDate: today,
      lastDate: today.add(const Duration(days: 730)),
    );
    if (picked == null) return; // skipped: header keeps 'Set your test date'
    await ExamDate.setExamDate(picked);
    await _load();
  }

  Future<void> _editNickname() async {
    final controller = TextEditingController(text: _nickname);
    final name = await showDialog<String>(
      context: context,
      builder: (context) => AlertDialog(
        title: Text('Pick a nickname', style: LisanTheme.heading(size: 18)),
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
          FilledButton(
            style: LisanTheme.primaryOnLight(),
            onPressed: () => Navigator.pop(context, controller.text),
            child: const Text('Save'),
          ),
        ],
      ),
    );
    if (name == null) return;
    await ProgressStore.setNickname(name);
    await _load();
  }

  @override
  Widget build(BuildContext context) {
    if (_loading) {
      return const Center(child: CircularProgressIndicator(color: LisanTheme.primary));
    }
    return Scaffold(
      backgroundColor: LisanTheme.background,
      body: SafeArea(
        child: ListView(
          padding: const EdgeInsets.fromLTRB(20, 12, 20, 24),
          children: [
            _header(),
            const SizedBox(height: 16),
            InkWell(
              onTap: _editNickname,
              borderRadius: BorderRadius.circular(8),
              child: Row(
                mainAxisSize: MainAxisSize.min,
                children: [
                  Text(
                    _nickname.isEmpty ? 'Welcome! · set a nickname' : 'Hi, $_nickname!',
                    style: LisanTheme.heading(size: 26),
                  ),
                  const SizedBox(width: 6),
                  Icon(Icons.edit_rounded, size: 16, color: LisanTheme.muted),
                ],
              ),
            ),
            const SizedBox(height: 4),
            InkWell(
              onTap: _pickExamDate,
              borderRadius: BorderRadius.circular(6),
              child: Row(
                mainAxisSize: MainAxisSize.min,
                children: [
                  Text(
                    _daysLeftText(),
                    style: LisanTheme.body(size: 13, color: LisanTheme.muted),
                  ),
                  const SizedBox(width: 4),
                  Icon(Icons.event_rounded, size: 14, color: LisanTheme.muted),
                ],
              ),
            ),
            const SizedBox(height: 16),
            _coachMessage(),
            const SizedBox(height: 16),
            _mockTestCard(),
            const SizedBox(height: 20),
            Text('Practise one part', style: LisanTheme.heading(size: 18)),
            const SizedBox(height: 10),
            _partCards(),
            const SizedBox(height: 20),
            if (_quests.isNotEmpty) ...[
              Row(
                children: [
                  Expanded(child: Text('Today\'s quests', style: LisanTheme.heading(size: 18))),
                  Text('0 of ${_quests.length} done', style: LisanTheme.label()),
                ],
              ),
              const SizedBox(height: 8),
              ..._quests.map(_questRow),
              const SizedBox(height: 20),
            ],
            Text('Mini-games', style: LisanTheme.heading(size: 18)),
            const SizedBox(height: 10),
            _miniGames(),
          ],
        ),
      ),
    );
  }

  Widget _header() {
    return Row(
      children: [
        Container(
          width: 42,
          height: 42,
          decoration: BoxDecoration(
            borderRadius: BorderRadius.circular(12),
            image: const DecorationImage(
              image: AssetImage(LisanTheme.logoArt),
              fit: BoxFit.cover,
            ),
          ),
        ),
        const SizedBox(width: 10),
        Expanded(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text('Lisan', style: LisanTheme.heading(size: 20, color: LisanTheme.primaryDark)),
              Text('SPM Speaking Test', style: LisanTheme.label()),
            ],
          ),
        ),
        Container(
          width: 40,
          height: 40,
          decoration: BoxDecoration(
            color: LisanTheme.accentYellow,
            shape: BoxShape.circle,
          ),
          alignment: Alignment.center,
          child: Text('🔥$_streak', style: LisanTheme.bodyBold(size: 12)),
        ),
        const SizedBox(width: 8),
        Container(
          padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
          decoration: BoxDecoration(
            color: LisanTheme.primary,
            borderRadius: BorderRadius.circular(LisanTheme.radiusChip),
          ),
          child: Text(
            '$_xp XP',
            style: LisanTheme.bodyBold(size: 12, color: Colors.white),
          ),
        ),
      ],
    );
  }

  Widget _coachMessage() {
    final message = _coachPlan?.message ??
        'Let\'s keep the streak going! A mock test today keeps your exam '
        'muscles warm.';
    return Container(
      padding: const EdgeInsets.all(14),
      decoration: BoxDecoration(
        color: LisanTheme.card,
        borderRadius: BorderRadius.circular(LisanTheme.radiusCard),
        border: Border.all(color: LisanTheme.accentYellow, width: 1.6),
      ),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          LisanTheme.portrait(LisanTheme.coachArt, size: 40, radius: 12),
          const SizedBox(width: 10),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text('COACH LIS', style: LisanTheme.label(size: 11, color: const Color(0xFF9A3412))),
                const SizedBox(height: 4),
                Text(message, style: LisanTheme.body(size: 13)),
                if (_pick != null) ...[
                  const SizedBox(height: 6),
                  LisanTheme.tag("COACH'S PICK: Part ${_pick!.focusPart}", bg: LisanTheme.primary),
                ],
              ],
            ),
          ),
        ],
      ),
    );
  }

  Widget _mockTestCard() {
    return Container(
      padding: const EdgeInsets.all(18),
      decoration: BoxDecoration(
        color: LisanTheme.primary,
        borderRadius: BorderRadius.circular(LisanTheme.radiusCard),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              LisanTheme.tag('FULL MOCK TEST', bg: LisanTheme.accentYellow, fg: LisanTheme.ink),
              const SizedBox(width: 10),
              Text('about 10 min · +120 XP', style: LisanTheme.body(size: 12, color: Colors.white)),
            ],
          ),
          const SizedBox(height: 10),
          Text('All 3 parts, just like exam day', style: LisanTheme.heading(size: 21, color: Colors.white)),
          const SizedBox(height: 12),
          Row(
            children: [
              LisanTheme.avatar('PR', art: LisanTheme.rohanaArt, size: 34),
              const SizedBox(width: 6),
              LisanTheme.avatar('EH', art: LisanTheme.hafizArt, size: 34),
              const SizedBox(width: 6),
              LisanTheme.avatar('A', art: LisanTheme.ainaArt, size: 34),
              const SizedBox(width: 10),
              Expanded(
                child: Text(
                  'Puan Rohana, Encik Hafiz & Aina are ready',
                  style: LisanTheme.body(size: 12, color: Colors.white),
                ),
              ),
            ],
          ),
          const SizedBox(height: 14),
          SizedBox(
            width: double.infinity,
            child: ElevatedButton.icon(
              style: LisanTheme.primaryButton(),
              onPressed: _startFullTest,
              icon: const Icon(Icons.play_arrow_rounded, color: LisanTheme.ink),
              label: const Text('Start mock test'),
            ),
          ),
        ],
      ),
    );
  }

  Widget _partCards() {
    Widget part(int n, String name, String time) {
      final isPick = _pick?.focusPart == n;
      return Expanded(
        child: Column(
          children: [
            if (isPick)
              Container(
                margin: const EdgeInsets.only(bottom: 6),
                padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 3),
                decoration: BoxDecoration(
                  color: LisanTheme.primary,
                  borderRadius: BorderRadius.circular(LisanTheme.radiusChip),
                ),
                child: Text('COACH\'S PICK', style: LisanTheme.label(size: 9, color: Colors.white)),
              )
            else
              const SizedBox(height: 25),
            InkWell(
              onTap: () => _startPart(n),
              borderRadius: BorderRadius.circular(18),
              child: Container(
                padding: const EdgeInsets.symmetric(vertical: 14, horizontal: 8),
                decoration: BoxDecoration(
                  color: isPick ? LisanTheme.accentYellow : LisanTheme.card,
                  borderRadius: BorderRadius.circular(18),
                  border: Border.all(
                    color: isPick ? LisanTheme.ink : LisanTheme.primary,
                    width: 1.6,
                  ),
                ),
                child: Column(
                  children: [
                    LisanTheme.avatar(
                      '$n',
                      bg: isPick ? LisanTheme.card : LisanTheme.rohana.bg,
                      fg: isPick ? LisanTheme.ink : LisanTheme.rohana.fg,
                      size: 36,
                    ),
                    const SizedBox(height: 8),
                    Text(name, style: LisanTheme.bodyBold(size: 13)),
                    Text(time, style: LisanTheme.label(size: 10)),
                  ],
                ),
              ),
            ),
          ],
        ),
      );
    }

    return Row(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        part(1, 'Interview', '4 min · 40 XP'),
        const SizedBox(width: 10),
        part(2, 'Long turn', '4 min · 40 XP'),
        const SizedBox(width: 10),
        part(3, 'Discussion', '5 min · 40 XP'),
      ],
    );
  }

  Widget _questRow(CoachQuest q) {
    return Container(
      margin: const EdgeInsets.only(bottom: 8),
      padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 12),
      decoration: LisanTheme.cardBox(),
      child: Row(
        children: [
          Container(
            width: 26,
            height: 26,
            decoration: const BoxDecoration(
              color: Color(0xFFE4F8EC),
              shape: BoxShape.circle,
            ),
            alignment: Alignment.center,
            child: Icon(Icons.circle_outlined, size: 16, color: LisanTheme.muted),
          ),
          const SizedBox(width: 12),
          Expanded(child: Text(q.title, style: LisanTheme.body(size: 13))),
          Text('+50', style: LisanTheme.bodyBold(size: 13, color: LisanTheme.primary)),
        ],
      ),
    );
  }

  Widget _miniGames() {
    return Row(
      children: [
        Expanded(
          child: InkWell(
            onTap: () => Navigator.of(context).push(
              MaterialPageRoute(builder: (_) => const StretchGameScreen()),
            ),
            borderRadius: BorderRadius.circular(18),
            child: Container(
              padding: const EdgeInsets.all(14),
              decoration: BoxDecoration(
                color: LisanTheme.accentYellow,
                borderRadius: BorderRadius.circular(18),
                border: Border.all(color: LisanTheme.ink, width: 1.6),
              ),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text('💪 Stretch It!', style: LisanTheme.bodyBold(size: 14)),
                  const SizedBox(height: 4),
                  Text('Turn a flat answer into a strong one · 30 s', style: LisanTheme.body(size: 11)),
                ],
              ),
            ),
          ),
        ),
        const SizedBox(width: 10),
        Expanded(
          child: Container(
            padding: const EdgeInsets.all(14),
            decoration: BoxDecoration(
              color: LisanTheme.card,
              borderRadius: BorderRadius.circular(18),
              border: Border.all(color: LisanTheme.muted, width: 1.2),
            ),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text('🎯 Guess the Band', style: LisanTheme.bodyBold(size: 14)),
                const SizedBox(height: 4),
                Text('Coming soon', style: LisanTheme.body(size: 11, color: LisanTheme.muted)),
              ],
            ),
          ),
        ),
      ],
    );
  }

}
