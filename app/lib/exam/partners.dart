import 'package:flutter/material.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../theme.dart';

/// The classmate roster for the paired exam (Candidate B). Aina has real
/// art; the rest use coloured initial avatars until their art lands.
/// Their look doesn't change how they behave.
class Classmate {
  final String name;
  final bool female;
  final String? art; // asset path, null = initials avatar
  final ({Color bg, Color fg}) palette; // colours for the initials avatar

  const Classmate({
    required this.name,
    required this.female,
    this.art,
    required this.palette,
  });
}

const _ainacolors = (bg: Color(0xFFFFD9C7), fg: Color(0xFF9A3412));
const _hafizColors = (bg: Color(0xFFCCF2EC), fg: Color(0xFF0F5E54));
const _rohanaColors = (bg: Color(0xFFE9D5FF), fg: Color(0xFF4B0A8C));

const classmates = [
  Classmate(name: 'Aina', female: true, art: LisanTheme.ainaArt, palette: _ainacolors),
  Classmate(name: 'Haziq', female: false, palette: _hafizColors),
  Classmate(name: 'Mei Ling', female: true, palette: _rohanaColors),
  Classmate(name: 'Wei Jie', female: false, palette: (bg: Color(0xFF6EA8FF), fg: Colors.white)),
  Classmate(name: 'Priya', female: true, palette: (bg: Color(0xFFFFD700), fg: Color(0xFF1F1535))),
  Classmate(name: 'Arvin', female: false, palette: (bg: Color(0xFFFF9A52), fg: Colors.white)),
];

Classmate classmateByName(String name) =>
    classmates.firstWhere((c) => c.name == name, orElse: () => classmates.first);

/// Persisted partner choice: partner name + personality (chatty | average |
/// shy | coach). Stored on the phone only.
class PartnerChoice {
  final String name;
  final String personality; // may be 'coach' = use Coach Lis's pick

  const PartnerChoice({required this.name, required this.personality});

  static const _key = 'lisan.partner_choice';

  static Future<PartnerChoice> load() async {
    try {
      final prefs = await SharedPreferences.getInstance();
      final raw = prefs.getString(_key);
      if (raw != null) {
        final parts = raw.split('|');
        if (parts.length == 2) return PartnerChoice(name: parts[0], personality: parts[1]);
      }
    } catch (_) {}
    return const PartnerChoice(name: 'Aina', personality: 'coach');
  }

  Future<void> save() async {
    try {
      final prefs = await SharedPreferences.getInstance();
      await prefs.setString(_key, '$name|$personality');
    } catch (_) {}
  }
}
