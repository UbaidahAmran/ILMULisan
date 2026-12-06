import 'package:flutter/material.dart';

import '../theme.dart';

/// "Meet the agents", matched to the design: one card per agent with an
/// avatar square, a coloured role tag, description, DECIDES ON ITS OWN,
/// NEVER, and the model version. Dex and Encik Hafiz are never heard.
class AgentsPage extends StatelessWidget {
  const AgentsPage({super.key});

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: LisanTheme.background,
      appBar: AppBar(
        backgroundColor: LisanTheme.background,
        title: Text('Meet the agents', style: LisanTheme.heading(size: 22)),
      ),
      body: ListView(
        padding: const EdgeInsets.fromLTRB(16, 4, 16, 32),
        children: [
          Text(
            'Five AI agents, each with its own job and limits. The exam rules '
            'are fixed in code, so every test follows the SPM format.',
            style: LisanTheme.body(size: 13, color: LisanTheme.muted),
          ),
          const SizedBox(height: 14),
          for (final a in _agents) _agentCard(a),
          const SizedBox(height: 10),
          Container(
            padding: const EdgeInsets.all(14),
            decoration: BoxDecoration(
              color: LisanTheme.card,
              borderRadius: BorderRadius.circular(LisanTheme.radiusCard),
              border: Border.all(color: LisanTheme.muted, width: 1.2),
            ),
            child: Text(
              'Fixed in code, not AI: question selection, part order, timing, '
              'quest checks and every number on your report.',
              style: LisanTheme.body(size: 12, color: LisanTheme.muted),
              textAlign: TextAlign.center,
            ),
          ),
        ],
      ),
    );
  }

  Widget _agentCard(_Agent a) {
    return Container(
      margin: const EdgeInsets.only(bottom: 12),
      padding: const EdgeInsets.all(16),
      decoration: LisanTheme.cardBox(),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Container(
                width: 48,
                height: 48,
                decoration: BoxDecoration(
                  color: a.avatarBg,
                  borderRadius: BorderRadius.circular(14),
                ),
                alignment: Alignment.center,
                child: Text(
                  a.avatarText,
                  style: LisanTheme.heading(size: a.avatarText.length > 2 ? 16 : 20, color: a.avatarFg),
                ),
              ),
              const SizedBox(width: 12),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(a.name, style: LisanTheme.heading(size: 18)),
                  ],
                ),
              ),
              LisanTheme.tag(a.tag, bg: a.tagBg, fg: a.tagFg),
            ],
          ),
          const SizedBox(height: 10),
          Text(a.description, style: LisanTheme.body(size: 13, color: LisanTheme.muted)),
          const SizedBox(height: 10),
          _section('DECIDES ON ITS OWN', a.decides),
          _section('NEVER', a.never, color: LisanTheme.judgeGuardrail),
          const Divider(height: 10, color: LisanTheme.cardBorder),
          Text(a.model, style: LisanTheme.label(size: 10)),
        ],
      ),
    );
  }

  Widget _section(String label, String text, {Color color = LisanTheme.muted}) => Padding(
        padding: const EdgeInsets.only(bottom: 8),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(label, style: LisanTheme.label(size: 9, color: color)),
            const SizedBox(height: 2),
            Text(text, style: LisanTheme.body(size: 12.5)),
          ],
        ),
      );
}

class _Agent {
  final String name;
  final String tag;
  final Color tagBg;
  final Color tagFg;
  final String avatarText;
  final Color avatarBg;
  final Color avatarFg;
  final String description;
  final String decides;
  final String never;
  final String model;

  const _Agent({
    required this.name,
    required this.tag,
    required this.tagBg,
    this.tagFg = Colors.white,
    required this.avatarText,
    required this.avatarBg,
    required this.avatarFg,
    required this.description,
    required this.decides,
    required this.never,
    required this.model,
  });
}

const _agents = [
  _Agent(
    name: 'Director Dex',
    tag: 'RUNS THE EXAM',
    tagBg: Color(0xFFFFD700),
    tagFg: Color(0xFF1F1535),
    avatarText: '🎧',
    avatarBg: Color(0xFF2A1650),
    avatarFg: Color(0xFFFFD700),
    description: 'The calm voice in the headset. You never hear Dex, but Dex decides what happens next.',
    decides: 'Follow up, ask for more, steer the partner or move on. Quick calls by rule, hard calls with AI, every one logged.',
    never: 'Breaks the official part order or time limits.',
    model: 'ilmu-mini-v3.3 · never heard',
  ),
  _Agent(
    name: 'Puan Rohana',
    tag: 'INTERLOCUTOR',
    tagBg: Color(0xFF8A16F5),
    avatarText: 'PR',
    avatarBg: Color(0xFFE9D5FF),
    avatarFg: Color(0xFF4B0A8C),
    description: 'Warm, clear and by the book, just like on exam day.',
    decides: 'Asks the questions in official SPM wording, then gives your Overall band (0–6).',
    never: 'Gives hints, opinions or feedback during the test.',
    model: 'ilmu-mini-v3.3 · band on ilmu-v3.1 · voice_1',
  ),
  _Agent(
    name: 'Encik Hafiz',
    tag: 'ASSESSOR',
    tagBg: Color(0xFF0F5E54),
    avatarText: 'EH',
    avatarBg: Color(0xFFCCF2EC),
    avatarFg: Color(0xFF0F5E54),
    description: 'Quiet in the room, careful on paper.',
    decides: 'Checks every quote against what you actually said, and re-marks if one is wrong.',
    never: 'Marks your accent — only how clearly you\'re understood.',
    model: 'ilmu-v3.1 · never heard',
  ),
  _Agent(
    name: 'Coach Lis',
    tag: 'YOUR COACH',
    tagBg: Color(0xFF9A3412),
    avatarText: '💬',
    avatarBg: Color(0xFFFFD700),
    avatarFg: Color(0xFF1F1535),
    description: 'Cheerful, honest, and always planning your next step.',
    decides: 'Looks at your history, themes and days left, then picks your next test, quests and schedule.',
    never: 'Calls an answer perfect when it isn\'t.',
    model: 'ilmu-v3.1 · text only',
  ),
  _Agent(
    name: 'Aina',
    tag: 'CANDIDATE B',
    tagBg: Color(0xFF9A3412),
    avatarText: 'A',
    avatarBg: Color(0xFFFFD9C7),
    avatarFg: Color(0xFF9A3412),
    description: 'Your classmate in the hot seat: chatty, average or shy.',
    decides: 'Plays her personality, agrees, disagrees and asks you questions, following Dex\'s cues.',
    never: 'Answers for you or gives the answers.',
    model: 'ilmu-mini-v3.3 · voice_4',
  ),
];
