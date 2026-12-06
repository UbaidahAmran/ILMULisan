import 'dart:convert';

import 'package:shared_preferences/shared_preferences.dart';

/// The coach's pick: the next-test suggestion saved after a report.
/// Stored on the phone only; used by the home screen to badge the
/// suggested part and by the start flow to guide the next test.
class CoachPick {
  final String theme;
  final String personality;
  final int focusPart;

  const CoachPick({required this.theme, required this.personality, required this.focusPart});

  factory CoachPick.fromJson(Map<String, dynamic> json) => CoachPick(
        theme: json['theme'] as String,
        personality: json['personality'] as String,
        focusPart: (json['focusPart'] as num).toInt(),
      );

  Map<String, dynamic> toJson() => {
        'theme': theme,
        'personality': personality,
        'focusPart': focusPart,
      };

  static const _key = 'lisan.coach_pick';

  static Future<CoachPick?> load() async {
    try {
      final prefs = await SharedPreferences.getInstance();
      final raw = prefs.getString(_key);
      if (raw == null) return null;
      return CoachPick.fromJson(jsonDecode(raw) as Map<String, dynamic>);
    } catch (_) {
      return null;
    }
  }

  static Future<void> save(CoachPick pick) async {
    try {
      final prefs = await SharedPreferences.getInstance();
      await prefs.setString(_key, jsonEncode(pick.toJson()));
    } catch (_) {}
  }

  static Future<void> clear() async {
    try {
      final prefs = await SharedPreferences.getInstance();
      await prefs.remove(_key);
    } catch (_) {}
  }

  /// Apply the pick's theme to a built test (questions stay from the bank;
  /// the theme nudges which set the builder chose next time — for now the
  /// pick is advisory and the built test stands, with the badge shown).
  Map<String, dynamic> applyTo(Map<String, dynamic> test) => test;
}
