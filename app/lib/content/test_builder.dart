import 'dart:convert';
import 'dart:math';

import 'package:shared_preferences/shared_preferences.dart';

import 'bank.dart';

/// Test builder (code, not agents): picks a fresh test the student hasn't
/// seen recently. Seen-item history lives on the phone only
/// (SharedPreferences) — the server stores nothing about students.
///
/// Selection rules:
/// - Part 1: one question from each group (home, routine, interests),
///   not seen in the last 3 tests.
/// - Part 2 and Part 3: one item each, matching the theme Coach Lis picked
///   when she picked one, otherwise any theme; not seen in the last 3 tests
///   (tracked by item ids). When everything matching is seen, the full pool
///   is used.
class TestBuilder {
  static const _seenKey = 'lisan.seen_items';
  static const _recentWindow = 3; // tests

  static Future<Map<String, dynamic>> build({String? themeId}) async {
    final bank = await QuestionBank.load();
    final prefs = await SharedPreferences.getInstance();
    final seen = _loadSeen(prefs);

    // ---- Part 1: paired format — one set of questions for Candidate A
    // (3) and one for Candidate B (2), one per group each ----
    final questionsA = <String>[];
    final questionsB = <String>[];
    final newSeen = <String>[];
    for (final group in const ['home', 'routine', 'interests']) {
      final items = bank.part1Groups[group] ?? const <Part1Question>[];
      if (items.isEmpty) continue;
      final a = _pickFresh<Part1Question>(items, seen['part1'] ?? [], (q) => q.id);
      questionsA.add(a.q);
      newSeen.add(a.id);
      // B gets 2 questions total: home + one of routine/interests.
      if (group == 'home' || group == 'routine') {
        final bItems = items.where((q) => q.id != a.id).toList();
        if (bItems.isNotEmpty) {
          final b = bItems[Random().nextInt(bItems.length)];
          questionsB.add(b.q);
          newSeen.add(b.id);
        }
      }
    }

    // ---- Part 2: paired — two cards (A's and B's), different topics ----
    final pickedCards = <Part2Card>[];
    while (pickedCards.length < 2) {
      final card = _pickThemed<Part2Card>(
        bank.part2,
        themeId,
        [...seen['part2'] ?? [], ...pickedCards.map((c) => c.id)],
        (c) => c.id,
        (c) => c.theme,
      );
      pickedCards.add(card);
    }

    // ---- Part 3: one task ----
    final task = _pickThemed<Part3Task>(
      bank.part3,
      themeId,
      seen['part3'] ?? [],
      (t) => t.id,
      (t) => t.theme,
    );

    await _recordSeen(prefs, {
      'part1': newSeen,
      'part2': pickedCards.map((c) => c.id).toList(),
      'part3': [task.id],
    });

    return {
      'part1': {'questionsA': questionsA, 'questionsB': questionsB},
      'part2': {
        'cardA': {
          'topic': pickedCards[0].topic,
          'prompts': pickedCards[0].prompts,
          'responseQ': pickedCards[0].responseQ,
        },
        'cardB': {
          'topic': pickedCards[1].topic,
          'prompts': pickedCards[1].prompts,
          'responseQ': pickedCards[1].responseQ,
        },
      },
      'part3': {
        'situation': task.situation,
        'options': task.options,
        'decisionQ': task.decisionQ,
        'furtherQ': task.furtherQ,
      },
    };
  }

  /// Not in the recently-seen ids; if all are seen, the full pool again.
  static T _pickFresh<T>(List<T> items, List<String> recentIds, String Function(T) idOf) {
    final fresh = items.where((it) => !recentIds.contains(idOf(it))).toList();
    final pool = fresh.isNotEmpty ? fresh : items;
    return pool[Random().nextInt(pool.length)];
  }

  /// Theme-matched when a theme is given, then freshness within the theme;
  /// falls back to any theme if the matched pool is empty.
  static T _pickThemed<T>(
    List<T> items,
    String? themeId,
    List<String> recentIds,
    String Function(T) idOf,
    String Function(T) themeOf,
  ) {
    if (themeId != null) {
      final matched = items.where((it) => themeOf(it) == themeId).toList();
      if (matched.isNotEmpty) {
        return _pickFresh(matched, recentIds, idOf);
      }
    }
    return _pickFresh(items, recentIds, idOf);
  }

  static Map<String, List<String>> _loadSeen(SharedPreferences prefs) {
    try {
      final raw = prefs.getString(_seenKey);
      if (raw == null) return {};
      final decoded = jsonDecode(raw);
      if (decoded is Map<String, dynamic>) {
        return decoded.map((k, v) => MapEntry(k, (v as List).cast<String>()));
      }
    } catch (_) {}
    return {};
  }

  static Future<void> _recordSeen(SharedPreferences prefs, Map<String, List<String>> picked) async {
    final seen = _loadSeen(prefs);
    for (final entry in picked.entries) {
      final list = <String>[...(seen[entry.key] ?? []), ...entry.value];
      // The last 3 tests' worth of ids per part (3 questions per P1 test,
      // 1 item per P2/P3 test).
      final cap = entry.key == 'part1' ? _recentWindow * 3 : _recentWindow;
      seen[entry.key] = list.length > cap ? list.sublist(list.length - cap) : list;
    }
    await prefs.setString(_seenKey, jsonEncode(seen));
  }
}
