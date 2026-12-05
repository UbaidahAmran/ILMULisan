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
  static Future<Uint8List> tts(String text, String speaker) async {
    final res = await http
        .post(
          Uri.parse('$baseUrl/api/tts'),
          headers: _headers,
          body: jsonEncode({'text': text, 'speaker': speaker}),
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

  /// POST /api/mark/assessor: Encik Hafiz's analytic bands.
  static Future<Map<String, dynamic>> markAssessor({
    required List<Map<String, dynamic>> history,
  }) => _mark('/mark/assessor', history);

  /// POST /api/mark/interlocutor: Puan Rohana's overall band.
  static Future<Map<String, dynamic>> markInterlocutor({
    required List<Map<String, dynamic>> history,
  }) => _mark('/mark/interlocutor', history);

  static Future<Map<String, dynamic>> _mark(String path, List<Map<String, dynamic>> history) async {
    final res = await http
        .post(
          Uri.parse('$baseUrl/api$path'),
          headers: _headers,
          body: jsonEncode({'history': history}),
        )
        .timeout(_timeout);
    if (res.statusCode != 200) {
      throw _apiError('mark', res, res.body);
    }
    return jsonDecode(res.body) as Map<String, dynamic>;
  }
}

class DexDecision {
  final String action; // follow_up | ask_more | steer_partner | move_on
  final String reason;
  final String source; // rule | ai | guardrail

  const DexDecision({required this.action, required this.reason, required this.source});

  factory DexDecision.fromJson(Map<String, dynamic> json) => DexDecision(
        action: json['action'] as String,
        reason: json['reason'] as String,
        source: json['source'] as String,
      );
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
  final int fillers;
  final String? fillersLabel;
  final int unclearSegmentsCount;

  const Fluency({
    this.wordsPerMinute,
    this.wordsPerMinuteLabel,
    this.speechSeconds,
    required this.longPausesCount,
    this.longPausesLabel,
    required this.fillers,
    this.fillersLabel,
    required this.unclearSegmentsCount,
  });

  factory Fluency.fromJson(Map<String, dynamic> json) => Fluency(
        wordsPerMinute: (json['wordsPerMinute'] as num?)?.toInt(),
        wordsPerMinuteLabel: json['wordsPerMinuteLabel'] as String?,
        speechSeconds: (json['speechSeconds'] as num?)?.toDouble(),
        longPausesCount: (json['longPausesCount'] as num?)?.toInt() ?? 0,
        longPausesLabel: json['longPausesLabel'] as String?,
        fillers: (json['fillers'] as num?)?.toInt() ?? 0,
        fillersLabel: json['fillersLabel'] as String?,
        unclearSegmentsCount: (json['unclearSegmentsCount'] as num?)?.toInt() ?? 0,
      );
}
