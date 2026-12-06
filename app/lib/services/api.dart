import 'dart:convert';
import 'dart:typed_data';

import 'package:http/http.dart' as http;

/// Backend access. Config comes from --dart-define so no secrets live in the
/// repo: flutter run --dart-define=API_BASE=http://10.0.2.2:3000
/// and --dart-define=APP_KEY=[the key]
class Api {
  static const String baseUrl = String.fromEnvironment('API_BASE');
  static const String appKey = String.fromEnvironment('APP_KEY');

  static const _timeout = Duration(seconds: 60);

  /// Marking runs 3 parallel ilmu-v3.1 calls (plus a possible evidence
  /// re-run), which can exceed the normal 60 s budget.
  static const _markTimeout = Duration(seconds: 120);

  static Map<String, String> get _headers => {
        'x-app-key': appKey,
        'Content-Type': 'application/json',
      };

  /// Turn a non-200 response into an exception that carries the backend's
  /// {"error": "..."} message, so the UI can show *why* it failed.
  static Exception _apiError(String what, http.BaseResponse res, String body) {
    String detail = '';
    try {
      final decoded = jsonDecode(body);
      if (decoded is Map<String, dynamic> && decoded['error'] is String) {
        detail = decoded['error'] as String;
      }
    } catch (_) {}
    return Exception('$what failed (${res.statusCode})${detail.isEmpty ? '' : ': $detail'}');
  }

  /// GET /health: connectivity warm-up. Throws on failure so the caller can
  /// show "can't reach the server" before the test starts.
  static Future<void> warmUp() async {
    final res = await http
        .get(Uri.parse('$baseUrl/health'))
        .timeout(_timeout);
    if (res.statusCode != 200) {
      throw Exception('health check failed (${res.statusCode})');
    }
    final body = jsonDecode(res.body);
    if (body is! Map<String, dynamic> || body['ok'] != true) {
      throw Exception('unexpected health response');
    }
  }

  /// POST /api/transcribe: audio file → transcript + fluency metrics.
  static Future<TranscribeResult> transcribe(String filePath) async {
    final req = http.MultipartRequest('POST', Uri.parse('$baseUrl/api/transcribe'))
      ..headers['x-app-key'] = appKey
      ..files.add(await http.MultipartFile.fromPath('audio', filePath));
    final res = await req.send().timeout(_timeout);
    final body = await res.stream.bytesToString();
    if (res.statusCode != 200) {
      throw _apiError('transcribe', res, body);
    }
    return TranscribeResult.fromJson(jsonDecode(body));
  }

  /// POST /api/turn: Puan Rohana's or Aina's next line.
  static Future<String> turn({
    required String role, // interlocutor | partner
    required int part,
    Map<String, dynamic>? context,
    List<Map<String, dynamic>>? history,
  }) async {
    final res = await http
        .post(
          Uri.parse('$baseUrl/api/turn'),
          headers: _headers,
          body: jsonEncode({
            'role': role,
            'part': part,
            if (context != null) 'context': context,
            'history': history ?? [],
          }),
        )
        .timeout(_timeout);
    if (res.statusCode != 200) {
      throw _apiError('turn', res, res.body);
    }
    final body = jsonDecode(res.body);
    return body['text'] as String;
  }

  /// POST /api/tts: text → mp3 bytes.
  static Future<Uint8List> tts(String text, String speaker, [String? partnerName]) async {
    final res = await http
        .post(
          Uri.parse('$baseUrl/api/tts'),
          headers: _headers,
          body: jsonEncode({
            'text': text,
            'speaker': speaker,
            if (speaker == 'partner' && partnerName != null) 'partnerName': partnerName,
          }),
        )
        .timeout(_timeout);
    if (res.statusCode != 200) {
      throw _apiError('tts', res, res.body);
    }
    return res.bodyBytes;
  }

  /// POST /api/dex/decide: Director Dex's next-exam-action decision.
  static Future<DexDecision> dexDecide({
    required int part,
    required String lastAnswer,
    required int wordCount,
    required double secondsLeft,
    required int followUpsUsed,
    String partnerPersonality = 'average',
    List<Map<String, dynamic>>? history,
  }) async {
    final res = await http
        .post(
          Uri.parse('$baseUrl/api/dex/decide'),
          headers: _headers,
          body: jsonEncode({
            'part': part,
            'lastAnswer': lastAnswer,
            'wordCount': wordCount,
            'secondsLeft': secondsLeft,
            'followUpsUsed': followUpsUsed,
            'partnerPersonality': partnerPersonality,
            'history': history ?? [],
          }),
        )
        .timeout(_timeout);
    if (res.statusCode != 200) {
      throw _apiError('dex', res, res.body);
    }
    return DexDecision.fromJson(jsonDecode(res.body));
  }

  /// POST /api/dex/partner-move: Dex's pick of the partner's next move in
  /// Part 3 (discussion or decision phase).
  static Future<DexDecision> dexPartnerMove({
    required String phase, // discussion | decision
    List<Map<String, dynamic>>? history,
  }) async {
    final res = await http
        .post(
          Uri.parse('$baseUrl/api/dex/partner-move'),
          headers: _headers,
          body: jsonEncode({
            'phase': phase,
            'history': history ?? [],
          }),
        )
        .timeout(_timeout);
    if (res.statusCode != 200) {
      throw _apiError('dex', res, res.body);
    }
    return DexDecision.fromJson(jsonDecode(res.body));
  }

  /// POST /api/mark/assessor: Encik Hafiz's analytic bands.
  static Future<Map<String, dynamic>> markAssessor({
    required List<Map<String, dynamic>> history,
  }) => _mark('/mark/assessor', history);

  /// POST /api/mark/interlocutor: Puan Rohana's overall band.
  static Future<Map<String, dynamic>> markInterlocutor({
    required List<Map<String, dynamic>> history,
  }) => _mark('/mark/interlocutor', history);

  /// POST /api/coach/plan: Coach Lis's plan for the next test.
  static Future<CoachPlan> coachPlan({
    required List<Map<String, dynamic>> reports,
    required List<String> themes,
    required int daysLeft,
    String nickname = '',
  }) async {
    final res = await http
        .post(
          Uri.parse('$baseUrl/api/coach/plan'),
          headers: _headers,
          body: jsonEncode({
            'reports': reports,
            'themes': themes,
            'daysLeft': daysLeft,
            if (nickname.isNotEmpty) 'nickname': nickname,
          }),
        )
        .timeout(_timeout);
    if (res.statusCode != 200) {
      throw _apiError('coach', res, res.body);
    }
    return CoachPlan.fromJson(jsonDecode(res.body));
  }

  /// POST /api/game/stretch: Stretch It! score (0-30) + tip.
  static Future<StretchResult> stretchScore({
    required String original,
    required String attempt,
  }) async {
    final res = await http
        .post(
          Uri.parse('$baseUrl/api/game/stretch'),
          headers: _headers,
          body: jsonEncode({'original': original, 'attempt': attempt}),
        )
        .timeout(_timeout);
    if (res.statusCode != 200) {
      throw _apiError('stretch', res, res.body);
    }
    return StretchResult.fromJson(jsonDecode(res.body));
  }

  static Future<Map<String, dynamic>> _mark(String path, List<Map<String, dynamic>> history) async {
    final res = await http
        .post(
          Uri.parse('$baseUrl/api$path'),
          headers: _headers,
          body: jsonEncode({'history': history}),
        )
        .timeout(_markTimeout);
    if (res.statusCode != 200) {
      throw _apiError('mark', res, res.body);
    }
    return jsonDecode(res.body) as Map<String, dynamic>;
  }
}

class DexDecision {
  final String action; // exam flow: follow_up|ask_more|steer_partner|move_on;
                       // partner moves: respond_and_move_on|ask_A_direct_question|
                       // challenge_A|agree_and_add|negotiate|ask_reason
  final String reason;
  final String source; // rule | ai | guardrail
  final String? cue; // partner-move cue (what B should do), else null

  const DexDecision({required this.action, required this.reason, required this.source, this.cue});

  factory DexDecision.fromJson(Map<String, dynamic> json) => DexDecision(
        action: json['action'] as String,
        reason: json['reason'] as String,
        source: json['source'] as String,
        cue: json['cue'] as String?,
      );
}

class StretchResult {
  final int score;
  final String tip;
  final String source; // ai | code

  const StretchResult({required this.score, required this.tip, required this.source});

  factory StretchResult.fromJson(Map<String, dynamic> json) => StretchResult(
        score: (json['score'] as num?)?.toInt() ?? 0,
        tip: json['tip'] as String? ?? '',
        source: json['source'] as String? ?? 'code',
      );
}

class CoachQuest {
  final String type;
  final String title;
  const CoachQuest({required this.type, required this.title});

  factory CoachQuest.fromJson(Map<String, dynamic> json) => CoachQuest(
        type: json['type'] as String,
        title: json['title'] as String,
      );
}

class CoachPlan {
  final String source; // ai | default
  final String message;
  final String nextTheme;
  final String nextPersonality; // chatty | average | shy
  final int nextFocusPart; // 1 | 2 | 3
  final List<CoachQuest> quests;
  final List<Map<String, dynamic>> schedule; // {date, activity}

  const CoachPlan({
    required this.source,
    required this.message,
    required this.nextTheme,
    required this.nextPersonality,
    required this.nextFocusPart,
    required this.quests,
    required this.schedule,
  });

  factory CoachPlan.fromJson(Map<String, dynamic> json) {
    final nextTest = json['nextTest'] as Map<String, dynamic>? ?? {};
    return CoachPlan(
      source: json['source'] as String? ?? 'default',
      message: json['message'] as String? ?? '',
      nextTheme: nextTest['theme'] as String? ?? 'People & Culture',
      nextPersonality: nextTest['partnerPersonality'] as String? ?? 'average',
      nextFocusPart: (nextTest['focusPart'] as num?)?.toInt() ?? 2,
      quests: ((json['quests'] as List?) ?? [])
          .map((q) => CoachQuest.fromJson(q as Map<String, dynamic>))
          .toList(),
      schedule: ((json['schedule'] as List?) ?? [])
          .map((s) => s as Map<String, dynamic>)
          .toList(),
    );
  }
}

class TranscribeResult {
  final String text;
  final String provider;
  final Fluency? fluency;

  const TranscribeResult({required this.text, required this.provider, this.fluency});

  factory TranscribeResult.fromJson(Map<String, dynamic> json) {
    final fluencyJson = json['fluency'];
    return TranscribeResult(
      text: json['text'] as String,
      provider: json['provider'] as String,
      fluency: fluencyJson == null ? null : Fluency.fromJson(fluencyJson),
    );
  }
}

class Fluency {
  final int? wordsPerMinute;
  final String? wordsPerMinuteLabel;
  final double? speechSeconds;
  final int longPausesCount;
  final String? longPausesLabel;
  final List<double> longPauseSecondsList;
  final int fillers;
  final String? fillersLabel;
  final String? fillerSource; // 'groq' = counted from Groq's word list
  final int unclearSegmentsCount;

  const Fluency({
    this.wordsPerMinute,
    this.wordsPerMinuteLabel,
    this.speechSeconds,
    required this.longPausesCount,
    this.longPausesLabel,
    this.longPauseSecondsList = const [],
    required this.fillers,
    this.fillersLabel,
    this.fillerSource,
    required this.unclearSegmentsCount,
  });

  factory Fluency.fromJson(Map<String, dynamic> json) => Fluency(
        wordsPerMinute: (json['wordsPerMinute'] as num?)?.toInt(),
        wordsPerMinuteLabel: json['wordsPerMinuteLabel'] as String?,
        speechSeconds: (json['speechSeconds'] as num?)?.toDouble(),
        longPausesCount: (json['longPausesCount'] as num?)?.toInt() ?? 0,
        longPausesLabel: json['longPausesLabel'] as String?,
        longPauseSecondsList: ((json['longPauses'] as List?) ?? [])
            .map((p) => ((p as Map<String, dynamic>)['seconds'] as num?)?.toDouble() ?? 0.0)
            .toList(),
        fillers: (json['fillers'] as num?)?.toInt() ?? 0,
        fillersLabel: json['fillersLabel'] as String?,
        fillerSource: json['fillerSource'] as String?,
        unclearSegmentsCount: (json['unclearSegmentsCount'] as num?)?.toInt() ?? 0,
      );
}
