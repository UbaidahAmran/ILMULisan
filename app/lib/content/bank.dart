import 'dart:convert';

import 'package:flutter/services.dart' show rootBundle;

/// The SPM 1119/3 question bank, loaded from assets/bank/items.json.
/// "AI where judgement matters, code where fairness matters": all exam
/// wording is fixed data — the test builder (code) picks items, no model
/// ever writes a question.
class QuestionBank {
  final Map<String, String> themes;
  final Map<String, List<Part1Question>> part1Groups;
  final List<Part2Card> part2;
  final List<Part3Task> part3;

  const QuestionBank({
    required this.themes,
    required this.part1Groups,
    required this.part2,
    required this.part3,
  });

  static Future<QuestionBank> load() async {
    final raw = await rootBundle.loadString('assets/bank/items.json');
    final data = jsonDecode(raw) as Map<String, dynamic>;

    final themes = (data['themes'] as Map<String, dynamic>).cast<String, String>();
    final part1Raw = data['part1'] as Map<String, dynamic>;
    final part1Groups = <String, List<Part1Question>>{};
    for (final entry in part1Raw.entries) {
      part1Groups[entry.key] = (entry.value as List)
          .map((q) => Part1Question.fromJson(q as Map<String, dynamic>))
          .toList();
    }
    final part2 = (data['part2'] as List)
        .map((c) => Part2Card.fromJson(c as Map<String, dynamic>))
        .toList();
    final part3 = (data['part3'] as List)
        .map((t) => Part3Task.fromJson(t as Map<String, dynamic>))
        .toList();
    return QuestionBank(themes: themes, part1Groups: part1Groups, part2: part2, part3: part3);
  }

  String themeName(String id) => themes[id] ?? id;
}

class Part1Question {
  final String id;
  final String q;
  const Part1Question({required this.id, required this.q});

  factory Part1Question.fromJson(Map<String, dynamic> json) =>
      Part1Question(id: json['id'] as String, q: json['q'] as String);
}

class Part2Card {
  final String id;
  final String theme; // theme id
  final String topic;
  final List<String> prompts; // 4 "You should say..." prompts
  final String responseQ; // Puan Rohana's rounding-off question
  const Part2Card({
    required this.id,
    required this.theme,
    required this.topic,
    required this.prompts,
    required this.responseQ,
  });

  factory Part2Card.fromJson(Map<String, dynamic> json) => Part2Card(
        id: json['id'] as String,
        theme: json['theme'] as String,
        topic: json['topic'] as String,
        prompts: (json['prompts'] as List).cast<String>(),
        responseQ: json['response_q'] as String,
      );
}

class Part3Task {
  final String id;
  final String theme; // theme id
  final String situation;
  final List<String> options; // 6-option mind map
  final String decisionQ; // asked when the discussion ends
  final String furtherQ; // asked after the decision answer
  const Part3Task({
    required this.id,
    required this.theme,
    required this.situation,
    required this.options,
    required this.decisionQ,
    required this.furtherQ,
  });

  factory Part3Task.fromJson(Map<String, dynamic> json) => Part3Task(
        id: json['id'] as String,
        theme: json['theme'] as String,
        situation: json['situation'] as String,
        options: (json['options'] as List).cast<String>(),
        decisionQ: json['decision_q'] as String,
        furtherQ: json['further_q'] as String,
      );
}
