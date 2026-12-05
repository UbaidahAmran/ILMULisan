import 'dart:convert';
import 'dart:math';

import 'package:shared_preferences/shared_preferences.dart';

import 'bank.dart';

/// Test builder (code, not agents): picks a fresh set the student hasn't
/// seen recently. History of seen item ids lives on the phone only
/// (shared_preferences) — the server stores nothing about students.
class TestBuilder {
  static const _seenKey = 'lisan.seen_items';
  static const _recentWindow = 3; // last N tests considered "recent"

  static Future<Map<String, dynamic>> build() async {
    final prefs = await SharedPreferences.getInstance();
    final seen = _loadSeen(prefs);

    final set = _pickFresh<Part1Set>(part1Sets, seen['part1'] ?? []);
    final card = _pickFresh<Part2Card>(part2Cards, seen['part2'] ?? []);
    final task = _pickFresh<Part3Task>(part3Tasks, seen['part3'] ?? []);

    await _recordSeen(prefs, set, card, task);

    return {
      'part1': {'theme': set.theme, 'questions': set.questions},
      'part2': {'topic': card.topic, 'prompts': card.prompts},
      'part3': {'situation': task.situation, 'options': task.options},
    };
  }

  /// Pick an item not in the recently-seen ids; if everything has been seen,
  /// pick the least-recently-seen one. Falls back to random.
  static T _pickFresh<T>(List<T> items, List<String> recentIds) {
    final fresh = items.where((it) => !recentIds.contains(_id(it as Object))).toList();
    final pool = fresh.isNotEmpty ? fresh : items;
    return pool[Random().nextInt(pool.length)];
  }

  static String _id(Object item) {
    if (item is Part1Set) return 'p1:${item.theme}';
    if (item is Part2Card) return 'p2:${item.topic}';
    if (item is Part3Task) return 'p3:${item.situation}';
    return item.toString();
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

  static Future<void> _recordSeen(SharedPreferences prefs, Part1Set set, Part2Card card, Part3Task task) async {
    final seen = _loadSeen(prefs);
    void push(String key, String id) {
      final list = <String>[...(seen[key] ?? []), id];
      seen[key] = list.length > _recentWindow * 3 ? list.sublist(list.length - _recentWindow * 3) : list;
    }

    push('part1', _id(set));
    push('part2', _id(card));
    push('part3', _id(task));
    await prefs.setString(_seenKey, jsonEncode(seen));
  }
}
