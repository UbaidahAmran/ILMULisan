import 'package:flutter/material.dart';

/// "Meet the agents": one card per AI agent, exact descriptions from the
/// project brief. Dex and Encik Hafiz are never heard — hence no model voice.
class AgentsPage extends StatelessWidget {
  const AgentsPage({super.key});

  static const _agents = [
    (
      name: 'Director Dex',
      avatar: '🎧',
      role: 'Exam director',
      color: Colors.blueGrey,
      personality: 'The calm voice in the headset.',
      does: 'Runs the exam, never heard. Keeps time, gives turns, and logs every decision with a reason.',
      decides: 'At each key moment: follow up, ask for more, steer the partner, or move on. Quick calls by rule; hard calls with AI.',
      never: 'NEVER breaks official part order or time limits.',
      model: 'ILMU ilmu-mini-v3.3 (decisions, JSON)',
    ),
    (
      name: 'Puan Rohana',
      avatar: '👩🏻‍🏫',
      role: 'Interlocutor',
      color: Colors.teal,
      personality: 'Warm, clear, by the book.',
      does: 'Asks questions in official SPM wording (fixed text from the bank) and speaks the follow-ups Dex chooses. After the test, gives the Overall Spoken Performance band 0–6.',
      decides: 'Nothing during the test — she follows the script and Dex\'s choices.',
      never: 'NEVER gives hints, opinions or feedback during the test.',
      model: 'ILMU ilmu-mini-v3.3 (spoken lines) · ilmu-v3.1 (overall band) · voice_1',
    ),
    (
      name: 'Encik Hafiz',
      avatar: '🧑🏽‍📝',
      role: 'Assessor',
      color: Colors.indigo,
      personality: 'Quiet, careful on paper.',
      does: 'Silent during the test. Marks Grammar, Vocabulary and Communicative Competence 0–6 with evidence quotes, checked against what the student actually said.',
      decides: 'The three criterion bands and which quotes support them; re-marks if a quote is wrong.',
      never: 'NEVER marks accent — only how clearly the student is understood.',
      model: 'ILMU ilmu-v3.1 (marking, JSON × 3, median) · never heard',
    ),
    (
      name: 'Coach Lis',
      avatar: '🗣️',
      role: 'Coach',
      color: Colors.deepOrange,
      personality: 'Cheerful, honest.',
      does: 'After the test: plans the next test, writes today\'s 3 quests and a schedule up to the exam day.',
      decides: 'The next practice theme, Aina\'s personality, and which quests to set.',
      never: 'NEVER calls an answer perfect when it isn\'t.',
      model: 'ILMU ilmu-v3.1 (plan, JSON) · voice_3 (reserved)',
    ),
    (
      name: 'Aina',
      avatar: '👧🏽',
      role: 'Partner · Candidate B',
      color: Colors.purple,
      personality: 'Your classmate in the hot seat — a Form 5 Malaysian student. Chatty, average or shy.',
      does: 'Talks, agrees, disagrees and asks questions in the Part 3 discussion; follows Dex\'s cues.',
      decides: 'Which option to back and how to react to your points.',
      never: 'NEVER answers for the student or gives the answers.',
      model: 'ILMU ilmu-mini-v3.3 (discussion turns) · voice_4',
    ),
  ];

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(title: const Text('Meet the agents')),
      body: ListView(
        padding: const EdgeInsets.all(16),
        children: [
          const Text(
            'Five AI agents, each with its own job, decisions and limits. '
            'Exam rules stay fixed in code — the agents only make judgement calls.',
            style: TextStyle(fontSize: 13, color: Colors.grey),
          ),
          const SizedBox(height: 12),
          for (final a in _agents) _agentCard(context, a),
          const SizedBox(height: 8),
          const Text(
            'Everything else is code, not agents: the test builder picks fresh questions from the SPM bank; '
            'guardrails enforce part order, timing, quest checks and all numbers.',
            style: TextStyle(fontSize: 12, color: Colors.grey),
            textAlign: TextAlign.center,
          ),
        ],
      ),
    );
  }

  Widget _agentCard(BuildContext context, a) {
    return Card(
      child: Padding(
        padding: const EdgeInsets.all(16),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              children: [
                Text(a.avatar, style: const TextStyle(fontSize: 28)),
                const SizedBox(width: 10),
                Expanded(
                  child: Text(a.name, style: Theme.of(context).textTheme.titleMedium?.copyWith(fontWeight: FontWeight.bold)),
                ),
                Container(
                  padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 3),
                  decoration: BoxDecoration(
                    color: a.color.withValues(alpha: 0.15),
                    borderRadius: BorderRadius.circular(12),
                  ),
                  child: Text(a.role, style: TextStyle(fontSize: 11, color: a.color, fontWeight: FontWeight.bold)),
                ),
              ],
            ),
            const SizedBox(height: 4),
            Text(a.personality, style: const TextStyle(fontSize: 12, fontStyle: FontStyle.italic, color: Colors.grey)),
            const SizedBox(height: 10),
            _section('WHAT IT DOES', a.does),
            _section('DECIDES ON ITS OWN', a.decides),
            _section('NEVER', a.never, highlight: true),
            const Divider(height: 16),
            Text(a.model, style: const TextStyle(fontSize: 11, color: Colors.grey)),
          ],
        ),
      ),
    );
  }

  Widget _section(String label, String text, {bool highlight = false}) {
    return Padding(
      padding: const EdgeInsets.only(bottom: 8),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            label,
            style: TextStyle(
              fontSize: 10,
              fontWeight: FontWeight.bold,
              letterSpacing: 0.5,
              color: highlight ? Colors.red.shade700 : Colors.grey,
            ),
          ),
          const SizedBox(height: 2),
          Text(text, style: const TextStyle(fontSize: 13)),
        ],
      ),
    );
  }
}
