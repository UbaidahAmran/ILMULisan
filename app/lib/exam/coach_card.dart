import 'package:flutter/material.dart';

import '../services/api.dart';

/// Coach Lis's speech bubble: message (text only — no TTS), today's 3
/// quests, and the schedule up to exam day. Shown after the report.
class CoachCard extends StatelessWidget {
  final CoachPlan plan;
  final Map<CoachQuest, bool> questResults;
  final int xpEarned;

  const CoachCard({super.key, required this.plan, required this.questResults, required this.xpEarned});

  @override
  Widget build(BuildContext context) {
    return Card(
      color: Colors.teal.shade50,
      child: Padding(
        padding: const EdgeInsets.all(16),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              children: [
                const Text('🗣️ ', style: TextStyle(fontSize: 24)),
                Expanded(
                  child: Text(
                    'Coach Lis',
                    style: Theme.of(context).textTheme.titleMedium?.copyWith(fontWeight: FontWeight.bold),
                  ),
                ),
                if (plan.source == 'ai')
                  const Tooltip(
                    message: 'Planned by ILMU AI',
                    child: Text('AI', style: TextStyle(fontSize: 10, color: Colors.teal)),
                  ),
              ],
            ),
            const SizedBox(height: 8),
            // Her message: a text-only speech bubble (no TTS in the app UI).
            Container(
              width: double.infinity,
              padding: const EdgeInsets.all(12),
              decoration: BoxDecoration(
                color: Colors.white,
                borderRadius: BorderRadius.circular(12),
                border: Border.all(color: Colors.teal.shade200),
              ),
              child: Text(plan.message),
            ),
            const SizedBox(height: 12),
            Text("Today's quests (+$xpEarned XP)", style: Theme.of(context).textTheme.titleSmall),
            const SizedBox(height: 4),
            for (final entry in questResults.entries)
              _questRow(entry.key, entry.value),
            if (questResults.isEmpty)
              for (final q in plan.quests.take(3))
                _questRow(q, false),
            const SizedBox(height: 12),
            Text('Coach\'s next test for you', style: Theme.of(context).textTheme.titleSmall),
            const SizedBox(height: 4),
            Text(
              'Theme: ${plan.nextTheme} · Aina: ${plan.nextPersonality} · focus: Part ${plan.nextFocusPart}',
              style: const TextStyle(fontSize: 13),
            ),
            if (plan.schedule.isNotEmpty) ...[
              const SizedBox(height: 12),
              Text('Up to exam day', style: Theme.of(context).textTheme.titleSmall),
              const SizedBox(height: 4),
              for (final s in plan.schedule.take(14))
                Padding(
                  padding: const EdgeInsets.only(top: 2),
                  child: Text(
                    '${s['date']} — ${s['activity']}',
                    style: const TextStyle(fontSize: 12, color: Colors.grey),
                  ),
                ),
            ],
          ],
        ),
      ),
    );
  }

  Widget _questRow(CoachQuest q, bool done) {
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 2),
      child: Row(
        children: [
          Icon(done ? Icons.check_circle : Icons.circle_outlined,
              size: 18, color: done ? Colors.green : Colors.grey),
          const SizedBox(width: 8),
          Expanded(child: Text(q.title, style: const TextStyle(fontSize: 13))),
          if (done)
            const Text('+20', style: TextStyle(fontSize: 11, color: Colors.green, fontWeight: FontWeight.bold)),
        ],
      ),
    );
  }
}
