import 'package:flutter/material.dart';

import '../content/bank.dart';
import '../content/test_builder.dart';
import '../theme.dart';
import 'coach_pick.dart';
import 'exam_room_screen.dart';
import 'partners.dart';

/// "Before you go in": pick your exam partner (Candidate B) and how they
/// behave, then enter the exam room. Shown between Home and the exam room
/// for both the full test and part practice.
class BeforeYouGoInScreen extends StatefulWidget {
  final int? onlyPart; // null = full test, 1|2|3 = part practice

  const BeforeYouGoInScreen({super.key, this.onlyPart});

  @override
  State<BeforeYouGoInScreen> createState() => _BeforeYouGoInScreenState();
}

class _BeforeYouGoInScreenState extends State<BeforeYouGoInScreen> {
  String _partnerName = 'Aina';
  String _personality = 'coach'; // coach = use Coach Lis's pick
  CoachPick? _coachPick;

  @override
  void initState() {
    super.initState();
    PartnerChoice.load().then((choice) {
      if (!mounted) return;
      setState(() {
        _partnerName = choice.name;
        _personality = choice.personality;
      });
    });
    CoachPick.load().then((pick) {
      if (mounted) setState(() => _coachPick = pick);
    });
  }

  /// Resolve the effective personality: 'coach' means Coach Lis's saved
  /// pick (her nextTest.partnerPersonality), else average.
  String get _effectivePersonality {
    if (_personality != 'coach') return _personality;
    final p = _coachPick?.personality;
    if (p != null) return p;
    return 'average';
  }

  Future<void> _continue() async {
    await PartnerChoice(name: _partnerName, personality: _personality).save();
    final themeId = await _themeIdForCoachPick();
    final test = await TestBuilder.build(themeId: themeId);
    if (!mounted) return;
    Navigator.of(context).pushReplacement(
      MaterialPageRoute(
        builder: (_) => ExamRoomScreen(
          test: test,
          partnerName: _partnerName,
          personality: _effectivePersonality,
          silentMode: false,
          onlyPart: widget.onlyPart,
        ),
      ),
    );
  }

  Future<String?> _themeIdForCoachPick() async {
    final name = _coachPick?.theme;
    if (name == null) return null;
    final bank = await QuestionBank.load();
    for (final e in bank.themes.entries) {
      if (e.value.toLowerCase() == name.toLowerCase()) return e.key;
    }
    return null;
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: LisanTheme.background,
      appBar: AppBar(
        backgroundColor: LisanTheme.background,
        title: Text(
          widget.onlyPart == null
              ? 'Before you go in'
              : 'Before you go in · Part ${widget.onlyPart}',
          style: LisanTheme.heading(size: 20),
        ),
      ),
      body: ListView(
        padding: const EdgeInsets.fromLTRB(20, 8, 20, 24),
        children: [
          Text('1 · Pick your exam partner', style: LisanTheme.heading(size: 18)),
          Text('Their look doesn\'t change how they behave.', style: LisanTheme.label()),
          const SizedBox(height: 10),
          _partnerGrid(),
          const SizedBox(height: 20),
          Text('2 · Pick how they behave', style: LisanTheme.heading(size: 18)),
          const SizedBox(height: 10),
          _personalityOption(
            value: 'coach',
            title: 'Coach picks',
            subtitle: _coachPick == null
                ? 'Coach Lis decides (default: average)'
                : 'Coach Lis decides — she picked ${_coachPick!.personality}',
          ),
          _personalityOption(
            value: 'chatty',
            title: 'Chatty · B2',
            subtitle: 'Talks a lot. Practise polite interrupting',
          ),
          _personalityOption(
            value: 'average',
            title: 'Average · B1',
            subtitle: 'Agrees and adds ideas. Balanced practice',
          ),
          _personalityOption(
            value: 'shy',
            title: 'Shy · A2–B1',
            subtitle: 'Short answers. Practise inviting them in',
          ),
          const SizedBox(height: 20),
          Container(
            padding: const EdgeInsets.all(14),
            decoration: LisanTheme.cardBox(),
            child: Text(
              'Partner: $_partnerName · Personality: ${_personalityLabel(_personality)}',
              style: LisanTheme.bodyBold(size: 14),
            ),
          ),
          const SizedBox(height: 16),
          SizedBox(
            width: double.infinity,
            child: ElevatedButton.icon(
              style: LisanTheme.primaryButton(),
              onPressed: _continue,
              icon: const Icon(Icons.play_arrow_rounded, color: LisanTheme.ink),
              label: const Text('Continue'),
            ),
          ),
        ],
      ),
    );
  }

  String _personalityLabel(String value) => switch (value) {
        'coach' => 'Coach picks (${_coachPick?.personality ?? 'average'})',
        'chatty' => 'Chatty B2',
        'average' => 'Average B1',
        'shy' => 'Shy A2–B1',
        _ => value,
      };

  Widget _partnerGrid() {
    return Semantics(
      label: 'Pick your exam partner',
      child: Wrap(
        spacing: 10,
        runSpacing: 10,
        children: [
          for (final c in classmates)
            _partnerTile(c),
        ],
      ),
    );
  }

  Widget _partnerTile(Classmate c) {
    final selected = _partnerName == c.name;
    return Semantics(
      button: true,
      selected: selected,
      label: '${c.name}, ${c.female ? 'female' : 'male'} partner',
      child: InkWell(
        onTap: () => setState(() => _partnerName = c.name),
        borderRadius: BorderRadius.circular(16),
        child: Container(
          width: 100,
          padding: const EdgeInsets.symmetric(vertical: 12, horizontal: 8),
          decoration: BoxDecoration(
            color: selected ? LisanTheme.rohana.bg : LisanTheme.card,
            borderRadius: BorderRadius.circular(16),
            border: Border.all(
              color: selected ? LisanTheme.primary : LisanTheme.cardBorder,
              width: selected ? 2 : 1.2,
            ),
          ),
          child: Column(
            children: [
              LisanTheme.avatar(
                c.name,
                art: c.art,
                bg: c.palette.bg,
                fg: c.palette.fg,
                size: 48,
                border: selected ? LisanTheme.accentYellow : null,
              ),
              const SizedBox(height: 6),
              Text(c.name, style: LisanTheme.bodyBold(size: 12)),
              Text(c.female ? 'F' : 'M', style: LisanTheme.label(size: 10)),
            ],
          ),
        ),
      ),
    );
  }

  Widget _personalityOption({required String value, required String title, required String subtitle}) {
    final selected = _personality == value;
    return Semantics(
      button: true,
      selected: selected,
      label: '$title. $subtitle',
      child: InkWell(
        onTap: () => setState(() => _personality = value),
        borderRadius: BorderRadius.circular(16),
        child: Container(
          constraints: const BoxConstraints(minHeight: 56), // 44+ px touch target
          padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 10),
          margin: const EdgeInsets.only(bottom: 8),
          decoration: BoxDecoration(
            color: selected ? LisanTheme.rohana.bg : LisanTheme.card,
            borderRadius: BorderRadius.circular(16),
            border: Border.all(
              color: selected ? LisanTheme.primary : LisanTheme.cardBorder,
              width: selected ? 2 : 1.2,
            ),
          ),
          child: Row(
            children: [
              Icon(
                selected ? Icons.radio_button_checked : Icons.radio_button_off,
                color: selected ? LisanTheme.primary : LisanTheme.muted,
              ),
              const SizedBox(width: 12),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(title, style: LisanTheme.bodyBold(size: 14)),
                    Text(subtitle, style: LisanTheme.label()),
                  ],
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}
