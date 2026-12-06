import 'package:shared_preferences/shared_preferences.dart';

import 'report_history.dart';

/// All progress lives on the phone only: nickname (never a real name),
/// XP, day streak with freezes, level badges and unlockable exam rooms.
/// The server stores nothing about students.
class ProgressStore {
  static const _nicknameKey = 'lisan.nickname';
  static const _xpKey = 'lisan.xp';
  static const _streakKey = 'lisan.streak';
  static const _lastDayKey = 'lisan.last_test_day';
  static const _freezesKey = 'lisan.streak_freezes';
  static const _freezeUsedKey = 'lisan.freeze_used_day';
  static const _testsKey = 'lisan.tests_done';
  static const _partPracticesKey = 'lisan.part_practices';

  // ---------- levels ----------

  static const levels = [
    (xp: 0, name: 'Warming Up', emoji: '🌱'),
    (xp: 300, name: 'Getting Talkative', emoji: '💬'),
    (xp: 800, name: 'Confident Speaker', emoji: '🎤'),
    (xp: 1500, name: 'Smooth Talker', emoji: '✨'),
    (xp: 2500, name: 'Band 5 Ready', emoji: '🏆'),
  ];

  // ---------- rooms ----------

  static const rooms = [
    (level: 1, name: 'Classroom', gradient: [0xFF1B4965, 0xFF62B6CB]),
    (level: 3, name: 'Sunset', gradient: [0xFF7A3B2E, 0xFFF2A65A]),
    (level: 4, name: 'Night Library', gradient: [0xFF121A2B, 0xFF3E4C6D]),
  ];

  static (int, String, String) levelFor(int xp) {
    var idx = 0;
    for (var i = 0; i < levels.length; i++) {
      if (xp >= levels[i].xp) idx = i;
    }
    final l = levels[idx];
    return (idx + 1, l.name, l.emoji);
  }

  static int xpForNextLevel(int xp) {
    for (final l in levels) {
      if (xp < l.xp) return l.xp;
    }
    return levels.last.xp; // maxed
  }

  /// Unlocked rooms for the current level. Level 1 is always the Classroom.
  static List<(String, List<int>)> unlockedRooms(int xp) {
    final (level, _, _) = levelFor(xp);
    return rooms.where((r) => r.level <= level).map((r) => (r.name, r.gradient)).toList();
  }

  // ---------- nickname ----------

  static Future<String> nickname() async {
    final prefs = await SharedPreferences.getInstance();
    return prefs.getString(_nicknameKey) ?? '';
  }

  static Future<void> setNickname(String name) async {
    final trimmed = name.trim();
    final clean = trimmed.length > 20 ? trimmed.substring(0, 20) : trimmed;
    final prefs = await SharedPreferences.getInstance();
    await prefs.setString(_nicknameKey, clean);
  }

  // ---------- XP ----------

  static Future<int> xp() async {
    final prefs = await SharedPreferences.getInstance();
    return prefs.getInt(_xpKey) ?? 0;
  }

  static Future<void> addXp(int amount, {String reason = ''}) async {
    final prefs = await SharedPreferences.getInstance();
    await prefs.setInt(_xpKey, (prefs.getInt(_xpKey) ?? 0) + amount);
  }

  // ---------- streak (with freezes) ----------

  /// A freeze protects the streak for one missed day. The student banks a
  /// freeze every 3-day streak (max 2 held); it auto-consumes on a gap day.
  static Future<int> streakDays() async {
    final prefs = await SharedPreferences.getInstance();
    return prefs.getInt(_streakKey) ?? 0;
  }

  static Future<int> freezesHeld() async {
    final prefs = await SharedPreferences.getInstance();
    return prefs.getInt(_freezesKey) ?? 0;
  }

  /// Call after any test/practice completes. Applies freeze logic for gaps.
  static Future<int> recordActivity() async {
    final prefs = await SharedPreferences.getInstance();
    final today = _day(DateTime.now());
    final last = prefs.getString(_lastDayKey);
    if (last == today) return prefs.getInt(_streakKey) ?? 0;

    var streak = prefs.getInt(_streakKey) ?? 0;
    final gapDays = last == null ? 0 : DateTime.parse(today).difference(DateTime.parse(last)).inDays;

    if (last == null) {
      streak = 1;
    } else if (gapDays <= 0) {
      // same day (shouldn't happen) — no change
    } else if (gapDays == 1) {
      streak += 1;
    } else {
      // a real gap: consume a freeze if we have one and the gap is 2 days
      final freezes = prefs.getInt(_freezesKey) ?? 0;
      if (gapDays == 2 && freezes > 0) {
        await prefs.setInt(_freezesKey, freezes - 1);
        await prefs.setString(_freezeUsedKey, today);
        streak += 1; // freeze bridged the single missed day
      } else {
        streak = 1;
      }
    }

    // bank a freeze every 3-day streak, max 2 held
    if (streak % 3 == 0) {
      final held = prefs.getInt(_freezesKey) ?? 0;
      if (held < 2) await prefs.setInt(_freezesKey, held + 1);
    }

    await prefs.setInt(_streakKey, streak);
    await prefs.setString(_lastDayKey, today);
    return streak;
  }

  static String _day(DateTime d) =>
      '${d.year}-${d.month.toString().padLeft(2, '0')}-${d.day.toString().padLeft(2, '0')}';

  // ---------- counters ----------

  static Future<void> recordTestDone() async {
    final prefs = await SharedPreferences.getInstance();
    await prefs.setInt(_testsKey, (prefs.getInt(_testsKey) ?? 0) + 1);
    await recordActivity();
  }

  static Future<void> recordPartPractice() async {
    final prefs = await SharedPreferences.getInstance();
    await prefs.setInt(_partPracticesKey, (prefs.getInt(_partPracticesKey) ?? 0) + 1);
    await recordActivity();
  }

  static Future<int> testsDone() async {
    final prefs = await SharedPreferences.getInstance();
    return prefs.getInt(_testsKey) ?? 0;
  }

  static Future<int> partPractices() async {
    final prefs = await SharedPreferences.getInstance();
    return prefs.getInt(_partPracticesKey) ?? 0;
  }

  // ---------- report-derived stats ----------

  static Future<int> bestOverallBand() async {
    final reports = await ReportHistory.load();
    var best = 0;
    for (final r in reports) {
      final band = ((r['interlocutor'] as Map<String, dynamic>?)?['band'] as num?)?.toInt();
      if (band != null && band > best) best = band;
    }
    return best;
  }

  /// (date, overall band) over time, oldest first.
  static Future<List<(String, int)>> bandHistory() async {
    final reports = await ReportHistory.load();
    final points = <(String, int)>[];
    for (final r in reports.reversed) {
      final band = ((r['interlocutor'] as Map<String, dynamic>?)?['band'] as num?)?.toInt();
      if (band != null) {
        points.add(((r['at'] as String? ?? '').substring(0, 10), band));
      }
    }
    return points;
  }

  /// Encik Hafiz's analytic bands: latest report vs the one before.
  /// Returns nulls when there aren't two reports to compare.
  static Future<({Map<String, int?> latest, Map<String, int?>? before})> hafizBands() async {
    final reports = await ReportHistory.load();
    if (reports.isEmpty) {
      return (latest: <String, int?>{}, before: null);
    }

    Map<String, int?> extract(Map<String, dynamic> r) {
      final criteria = (r['assessor'] as Map<String, dynamic>?)?['criteria'] as Map<String, dynamic>? ?? {};
      int? band(String key) => ((criteria[key] as Map<String, dynamic>?)?['band'] as num?)?.toInt();
      return {
        'Grammar': band('grammar'),
        'Vocabulary': band('vocabulary'),
        'Comm. Competence': band('communicativeCompetence'),
      };
    }

    return (
      latest: extract(reports.first),
      before: reports.length > 1 ? extract(reports[1]) : null,
    );
  }
}

// ---------- exam date ----------

/// The student's real speaking-test date, stored on the phone only.
/// Coach Lis uses the days left to pace the practice schedule.
extension ExamDate on ProgressStore {
  static const _examDateKey = 'lisan.exam_date';

  /// null when not set yet (first launch).
  static Future<DateTime?> examDate() async {
    final prefs = await SharedPreferences.getInstance();
    final iso = prefs.getString(_examDateKey);
    if (iso == null) return null;
    return DateTime.tryParse(iso);
  }

  static Future<void> setExamDate(DateTime date) async {
    final prefs = await SharedPreferences.getInstance();
    await prefs.setString(_examDateKey, date.toIso8601String());
  }

  /// Whole days from today to the exam date (>= 0); null if unset.
  static Future<int?> daysLeft() async {
    final date = await examDate();
    if (date == null) return null;
    final today = DateTime.now();
    final todayMidnight = DateTime(today.year, today.month, today.day);
    final examMidnight = DateTime(date.year, date.month, date.day);
    return examMidnight.difference(todayMidnight).inDays;
  }
}
