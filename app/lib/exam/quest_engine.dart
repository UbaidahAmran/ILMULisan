import 'dart:convert';

import 'package:shared_preferences/shared_preferences.dart';

import '../services/api.dart';
import 'exam_controller.dart';

/// Quest checking, entirely in code. The same whitelist as the backend;
/// a quest is "checkable" only if this file knows how to verify it from the
/// exam transcript and fluency data. XP and streaks live on the phone only.
class QuestEngine {
  static const _xpKey = 'lisan.xp';
  static const _activeQuestsKey = 'lisan.active_quests';
  static const _completedKey = 'lisan.completed_quests';
  static const _streakKey = 'lisan.streak';
  static const _lastTestKey = 'lisan.last_test_day';

  static const questXp = 20;
  static const testCompleteXp = 50;

  /// Quest types this engine can verify (mirrors the backend whitelist).
  static const checkableTypes = {
    'part2_30s',
    'part2_fill',
    'ask_partner',
    'respond_partner',
    'agree_disagree',
    'linking_words',
    'long_answer',
    'no_long_pause',
  };

  static Future<void> setActiveQuests(List<CoachQuest> quests) async {
    final prefs = await SharedPreferences.getInstance();
    await prefs.setString(
      _activeQuestsKey,
      jsonEncode(quests.map((q) => {'type': q.type, 'title': q.title}).toList()),
    );
  }

  static Future<List<CoachQuest>> activeQuests() async {
    final prefs = await SharedPreferences.getInstance();
    final raw = prefs.getString(_activeQuestsKey);
    if (raw == null) return [];
    try {
      return ((jsonDecode(raw) as List))
          .map((q) => CoachQuest.fromJson(q as Map<String, dynamic>))
          .toList();
    } catch (_) {
      return [];
    }
  }

  /// Check the active quests against a finished exam. Pure code: no AI.
  /// Returns {quest: done?} and awards XP (phone-only storage).
  static Future<Map<CoachQuest, bool>> checkAndAward(ExamController exam) async {
    final quests = await activeQuests();
    final results = <CoachQuest, bool>{};
    var xpEarned = 0;

    for (final q in quests) {
      final done = _check(q.type, exam);
      results[q] = done;
      if (done) xpEarned += questXp;
    }
    xpEarned += testCompleteXp;
    await _awardXp(xpEarned);
    await _recordCompletion(
      quests.where((q) => results[q] == true).map((q) => '${q.type}::${q.title}').toList(),
    );
    await _updateStreak();
    await clearActiveQuests();
    return results;
  }

  /// One quest, one deterministic rule. Evidence comes from the exam
  /// transcript and per-answer fluency snapshots taken during the test.
  static bool _check(String type, ExamController exam) {
    final studentP1 = exam.transcript.where((l) => l.part == 1 && l.speaker == 'student').toList();
    final studentP3 = exam.transcript.where((l) => l.part == 3 && l.speaker == 'student').toList();
    final allStudent = exam.transcript.where((l) => l.speaker == 'student').toList();
    final allText = allStudent.map((l) => l.text.toLowerCase()).join(' ');

    switch (type) {
      case 'part2_30s':
        return exam.part2SpeechSeconds >= 30;
      case 'part2_fill':
        return exam.part2SpeechSeconds >= 50; // "most of" a ~60-90s turn
      case 'ask_partner':
        return studentP3.any((l) => _isQuestion(l.text));
      case 'respond_partner':
        return studentP3.length >= 2;
      case 'agree_disagree':
        return studentP3.any((l) => _hasAgreementWord(l.text));
      case 'linking_words':
        return _linkingWordCount(allText) >= 2;
      case 'long_answer':
        return studentP1.any((l) => _wordCount(l.text) >= 25);
      case 'no_long_pause':
        return exam.maxLongPauseSeconds <= 3.0;
      default:
        return false; // unknown type: never auto-award
    }
  }

  static bool _isQuestion(String text) {
    final t = text.trim();
    if (t.endsWith('?')) return true;
    final q = RegExp(r"\b(what|why|how|do you|did you|are you|can you|would you|don't you)\b");
    return q.hasMatch(t.toLowerCase());
  }

  static bool _hasAgreementWord(String text) {
    return RegExp(r"\b(agree|disagree|i think so too|that'?s? (a )?good (idea|point))\b")
        .hasMatch(text.toLowerCase());
  }

  static int _linkingWordCount(String allText) {
    return RegExp(
      r'\b(however|for example|in my opinion|on the other hand|therefore|also|besides|moreover|firstly|secondly|finally)\b',
    ).allMatches(allText).length;
  }

  static int _wordCount(String text) =>
      text.split(RegExp(r'\s+')).where((w) => w.isNotEmpty).length;

  // ---------- XP / streak storage (phone only) ----------

  static Future<void> _awardXp(int xp) async {
    final prefs = await SharedPreferences.getInstance();
    await prefs.setInt(_xpKey, (prefs.getInt(_xpKey) ?? 0) + xp);
  }

  static Future<int> totalXp() async {
    final prefs = await SharedPreferences.getInstance();
    return prefs.getInt(_xpKey) ?? 0;
  }

  static Future<void> _recordCompletion(List<String> done) async {
    if (done.isEmpty) return;
    final prefs = await SharedPreferences.getInstance();
    final raw = prefs.getStringList(_completedKey) ?? [];
    await prefs.setStringList(_completedKey, [...raw, ...done].take(200).toList());
  }

  static Future<int> streakDays() async {
    final prefs = await SharedPreferences.getInstance();
    return prefs.getInt(_streakKey) ?? 0;
  }

  static Future<void> _updateStreak() async {
    final prefs = await SharedPreferences.getInstance();
    final today = DateTime.now().toIso8601String().substring(0, 10);
    final last = prefs.getString(_lastTestKey);
    if (last == today) return; // already counted today
    var streak = prefs.getInt(_streakKey) ?? 0;
    final yesterday = DateTime.now()
        .subtract(const Duration(days: 1))
        .toIso8601String()
        .substring(0, 10);
    streak = (last == yesterday) ? streak + 1 : 1;
    await prefs.setInt(_streakKey, streak);
    await prefs.setString(_lastTestKey, today);
  }

  static Future<void> clearActiveQuests() async {
    final prefs = await SharedPreferences.getInstance();
    await prefs.remove(_activeQuestsKey);
  }
}
