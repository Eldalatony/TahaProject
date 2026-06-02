import 'dart:convert';
import 'package:http/http.dart' as http;
import '../models/claim_model.dart';
import 'claim_intelligence.dart';

/// Calls the Python FastAPI service that serves the trained scikit-learn models
/// (fraud / priority / duplicates) and adapts the JSON response back into the
/// app's existing [AnalyzedClaim] structure, so the admin UI is unchanged.
///
/// Configure the base URL at build time, e.g.:
///   flutter run --dart-define=ML_API_URL=http://10.0.2.2:8000   (Android emu)
/// Default targets a desktop/web/iOS-sim localhost.
class MlApiService {
  static const String baseUrl = String.fromEnvironment(
    'ML_API_URL',
    defaultValue: 'http://127.0.0.1:8000',
  );

  /// POSTs all claims to /analyze and returns model-driven analysis.
  /// Throws on any network/parse failure so callers can fall back to the
  /// on-device heuristic baseline.
  static Future<List<AnalyzedClaim>> analyze(List<ClaimModel> claims) async {
    final payload = {
      'claims': claims
          .map((c) => {
                'id': c.id,
                'citizenId': c.citizenId,
                'title': c.title,
                'description': c.description,
                'issueType': c.issueType,
                'status': _statusStr(c.status),
                'location': c.location,
                'createdAt': c.createdAt.toUtc().toIso8601String(),
              })
          .toList(),
    };

    final resp = await http
        .post(
          Uri.parse('$baseUrl/analyze'),
          headers: {'Content-Type': 'application/json'},
          body: jsonEncode(payload),
        )
        .timeout(const Duration(seconds: 8));

    if (resp.statusCode != 200) {
      throw Exception('ML API ${resp.statusCode}: ${resp.body}');
    }

    final data = jsonDecode(resp.body) as Map<String, dynamic>;
    final byId = {for (final c in claims) c.id: c};

    final result = <AnalyzedClaim>[];
    for (final j in (data['clusters'] as List)) {
      final memberIds = (j['memberIds'] as List).cast<String>();
      final members =
          memberIds.map((id) => byId[id]).whereType<ClaimModel>().toList();
      final rep = byId[j['representativeId']] ??
          (members.isNotEmpty ? members.first : null);
      if (rep == null) continue;

      final cluster = ClaimCluster(
        representative: rep,
        members: members.isEmpty ? [rep] : members,
      );

      final pr = j['priority'] as Map<String, dynamic>;
      final priority = PriorityResult(
        score: (pr['score'] as num).toDouble(),
        level: _levelFromStr(pr['label'] as String),
        reasons: _probaReasons(pr['proba'] as Map<String, dynamic>?),
      );

      final fr = j['fraud'] as Map<String, dynamic>;
      final fraud = FraudAssessment(
        riskScore: (fr['riskScore'] as num).toDouble(),
        level: _fraudFromStr(fr['level'] as String),
        reasons: (fr['reasons'] as List).cast<String>(),
      );

      result.add(AnalyzedClaim(
          cluster: cluster, priority: priority, fraud: fraud));
    }
    return result;
  }

  // ── mapping helpers ────────────────────────────────────────────────────
  static String _statusStr(ClaimStatus s) {
    switch (s) {
      case ClaimStatus.reported:   return 'reported';
      case ClaimStatus.assigned:   return 'assigned';
      case ClaimStatus.inProgress: return 'inProgress';
      case ClaimStatus.resolved:   return 'resolved';
    }
  }

  static PriorityLevel _levelFromStr(String s) {
    switch (s) {
      case 'critical': return PriorityLevel.critical;
      case 'high':     return PriorityLevel.high;
      case 'medium':   return PriorityLevel.medium;
      default:         return PriorityLevel.low;
    }
  }

  static FraudLevel _fraudFromStr(String s) {
    switch (s) {
      case 'high':   return FraudLevel.high;
      case 'medium': return FraudLevel.medium;
      case 'low':    return FraudLevel.low;
      default:       return FraudLevel.none;
    }
  }

  /// Turn the model's class probabilities into readable "why" bullets.
  static List<String> _probaReasons(Map<String, dynamic>? proba) {
    if (proba == null || proba.isEmpty) return ['Model: resolved / no signal'];
    final entries = proba.entries
        .map((e) => MapEntry(e.key, (e.value as num).toDouble()))
        .toList()
      ..sort((a, b) => b.value.compareTo(a.value));
    return [
      'Model confidence:',
      ...entries.map((e) => '${e.key}: ${(e.value * 100).round()}%'),
    ];
  }
}
