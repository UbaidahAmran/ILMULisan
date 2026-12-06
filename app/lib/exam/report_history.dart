import 'dart:convert';

import 'package:shared_preferences/shared_preferences.dart';

/// Report history, on the phone only — the server stores nothing about
/// students. Keeps the last 20 reports.
class ReportHistory {
  static const _key = 'lisan.reports';

  static Future<void> save(Map<String, dynamic> report) async {
    try {
      final prefs = await SharedPreferences.getInstance();
      final raw = prefs.getString(_key);
      final list = raw == null
          ? <Map<String, dynamic>>[]
          : (jsonDecode(raw) as List).cast<Map<String, dynamic>>().toList();
      list.insert(0, report);
      if (list.length > 20) list.removeRange(20, list.length);
      await prefs.setString(_key, jsonEncode(list));
    } catch (_) {
      // History is best-effort; never block the report on it.
    }
  }

  static Future<List<Map<String, dynamic>>> load() async {
    try {
      final prefs = await SharedPreferences.getInstance();
      final raw = prefs.getString(_key);
      if (raw == null) return [];
      return (jsonDecode(raw) as List).cast<Map<String, dynamic>>();
    } catch (_) {
      return [];
    }
  }
}
