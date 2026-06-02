import 'dart:math' as math;
import '../models/claim_model.dart';

/// On-device "AI" for the admin side. Pure Dart, deterministic, no network.
///
/// Three capabilities, each a pure function over claim data so they can be
/// unit-tested and, if ever desired, swapped for a Cloud Function + LLM behind
/// the same signatures:
///   1. [clusterDuplicates] — group near-identical reports together.
///   2. [priorityFor]       — score importance so admins triage the worst first.
///   3. [assessFraud]       — flag suspicious / abusive reporting patterns.
///
/// [analyze] runs all three and returns a ready-to-render, priority-sorted list.

// ─────────────────────────────────────────────────────────────────────────────
// Result types
// ─────────────────────────────────────────────────────────────────────────────

enum PriorityLevel { critical, high, medium, low }

class PriorityResult {
  final double score; // 0..100
  final PriorityLevel level;
  final List<String> reasons; // human-readable breakdown ("why this score")

  const PriorityResult({
    required this.score,
    required this.level,
    required this.reasons,
  });
}

enum FraudLevel { high, medium, low, none }

class FraudAssessment {
  final double riskScore; // 0..100
  final FraudLevel level;
  final List<String> reasons;

  const FraudAssessment({
    required this.riskScore,
    required this.level,
    required this.reasons,
  });

  bool get isFlagged => level == FraudLevel.medium || level == FraudLevel.high;
}

/// A group of claims judged to describe the same real-world issue. The
/// [representative] is the earliest report; [members] includes it.
class ClaimCluster {
  final ClaimModel representative;
  final List<ClaimModel> members;

  ClaimCluster({required this.representative, required this.members});

  int get reportCount => members.length;
  bool get isDuplicate => members.length > 1;
}

/// A cluster enriched with priority + fraud, ready for the admin UI.
class AnalyzedClaim {
  final ClaimCluster cluster;
  final PriorityResult priority;
  final FraudAssessment fraud;

  AnalyzedClaim({
    required this.cluster,
    required this.priority,
    required this.fraud,
  });

  ClaimModel get claim => cluster.representative;
}

// ─────────────────────────────────────────────────────────────────────────────
// Engine
// ─────────────────────────────────────────────────────────────────────────────

class ClaimIntelligence {
  ClaimIntelligence._();

  // ── Tunable parameters ──────────────────────────────────────────────────
  static const double _duplicateRadiusMeters = 150;
  static const double _textSimilarityThreshold = 0.4;

  /// Base severity per issue type (0..40). Anything unlisted falls back to a
  /// moderate default.
  static const Map<String, double> _severityByType = {
    'Road Obstruction': 38,
    'Drainage Issue': 34,
    'Pothole': 28,
    'Damaged Signage': 22,
    'Street Lighting': 18,
    'Other': 15,
  };

  static const Set<String> _dangerKeywords = {
    'accident', 'injury', 'injured', 'child', 'children', 'danger',
    'dangerous', 'fire', 'flood', 'flooding', 'blocked', 'collapse',
    'collapsed', 'emergency', 'urgent', 'death', 'dead', 'gas', 'leak',
    'electric', 'exposed', 'sinkhole', 'school',
  };

  static const Set<String> _stopWords = {
    'the', 'a', 'an', 'and', 'or', 'is', 'are', 'on', 'in', 'at', 'to', 'of',
    'for', 'with', 'this', 'that', 'it', 'as', 'by', 'from', 'near', 'there',
    'here', 'has', 'have', 'was', 'were', 'be', 'been', 'i', 'we', 'you',
  };

  // ── Public entry point ──────────────────────────────────────────────────

  /// Cluster, score, and fraud-check every claim, returning one entry per
  /// cluster sorted by priority (highest first). Resolved-only clusters sink
  /// to the bottom because their score is ~0.
  static List<AnalyzedClaim> analyze(List<ClaimModel> all) {
    final clusters = clusterDuplicates(all);

    // Pre-group all claims by reporter once, for fraud velocity checks.
    final byUser = <String, List<ClaimModel>>{};
    for (final c in all) {
      byUser.putIfAbsent(c.citizenId, () => []).add(c);
    }

    final analyzed = clusters.map((cluster) {
      final rep = cluster.representative;
      return AnalyzedClaim(
        cluster: cluster,
        priority: priorityFor(rep, cluster),
        fraud: assessFraud(rep, byUser[rep.citizenId] ?? const []),
      );
    }).toList();

    analyzed.sort((a, b) => b.priority.score.compareTo(a.priority.score));
    return analyzed;
  }

  // ── 1. Duplicate / redundancy detection ─────────────────────────────────

  static List<ClaimCluster> clusterDuplicates(List<ClaimModel> all) {
    // Oldest first so the earliest report becomes each cluster's representative.
    final sorted = [...all]..sort((a, b) => a.createdAt.compareTo(b.createdAt));

    final clusters = <_MutableCluster>[];
    for (final claim in sorted) {
      _MutableCluster? match;
      for (final cluster in clusters) {
        if (_sameIssue(claim, cluster.representative)) {
          match = cluster;
          break;
        }
      }
      if (match != null) {
        match.members.add(claim);
      } else {
        clusters.add(_MutableCluster(representative: claim));
      }
    }

    return clusters
        .map((c) => ClaimCluster(
              representative: c.representative,
              members: c.members,
            ))
        .toList();
  }

  /// Two claims describe the same issue when they share an issue type, sit close
  /// together, and use similar wording.
  static bool _sameIssue(ClaimModel a, ClaimModel b) {
    if (a.issueType != b.issueType) return false;

    // Proximity: prefer real distance; fall back to normalized text equality
    // when coordinates aren't available on both.
    final distance = a.distanceMetersTo(b);
    final bool closeEnough;
    if (distance != null) {
      closeEnough = distance <= _duplicateRadiusMeters;
    } else {
      closeEnough = _normalize(a.location) == _normalize(b.location) &&
          _normalize(a.location).isNotEmpty;
    }
    if (!closeEnough) return false;

    final sim = textSimilarity('${a.title} ${a.description}',
        '${b.title} ${b.description}');
    return sim >= _textSimilarityThreshold;
  }

  // ── 2. Priority scoring ──────────────────────────────────────────────────

  static PriorityResult priorityFor(ClaimModel claim, ClaimCluster cluster) {
    final reasons = <String>[];

    if (claim.status == ClaimStatus.resolved) {
      return const PriorityResult(
        score: 0,
        level: PriorityLevel.low,
        reasons: ['Resolved'],
      );
    }

    // Severity by issue type (0..40).
    final severity = _severityByType[claim.issueType] ?? 15;
    reasons.add('${claim.issueType} severity +${severity.round()}');
    double score = severity;

    // Duplicate weight: more independent reports ⇒ more people affected (0..30).
    if (cluster.reportCount > 1) {
      final dupBoost = math.min((cluster.reportCount - 1) * 6, 30).toDouble();
      score += dupBoost;
      reasons.add('${cluster.reportCount} reports +${dupBoost.round()}');
    }

    // Danger keywords in any member's text (+18 once).
    final hasDanger = cluster.members.any(
        (m) => _matchedKeywords('${m.title} ${m.description}').isNotEmpty);
    if (hasDanger) {
      final words = <String>{};
      for (final m in cluster.members) {
        words.addAll(_matchedKeywords('${m.title} ${m.description}'));
      }
      score += 18;
      reasons.add('Mentions ${words.take(3).join(", ")} +18');
    }

    // Age: unresolved claims slowly rise (0..12, ~+2/day).
    final ageDays = DateTime.now().difference(claim.createdAt).inHours / 24.0;
    final ageBoost = math.min(ageDays * 2, 12).toDouble();
    if (ageBoost >= 1) {
      score += ageBoost;
      reasons.add('Open ${ageDays.toStringAsFixed(0)}d +${ageBoost.round()}');
    }

    score = score.clamp(0, 100).toDouble();
    return PriorityResult(
      score: score,
      level: _priorityLevel(score),
      reasons: reasons,
    );
  }

  static PriorityLevel _priorityLevel(double score) {
    if (score >= 75) return PriorityLevel.critical;
    if (score >= 50) return PriorityLevel.high;
    if (score >= 25) return PriorityLevel.medium;
    return PriorityLevel.low;
  }

  // ── 3. Fraud / abuse detection ───────────────────────────────────────────

  static FraudAssessment assessFraud(
      ClaimModel claim, List<ClaimModel> sameUserClaims) {
    final reasons = <String>[];
    double risk = 0;

    // Velocity: many claims from the same user in a tight window.
    final near = sameUserClaims.where((o) {
      final dt = (o.createdAt.difference(claim.createdAt)).abs();
      return dt <= const Duration(minutes: 10);
    }).length;
    if (near > 3) {
      risk += 40;
      reasons.add('$near reports from this user within 10 minutes');
    }

    // Self-duplication: the same user filed near-identical separate reports.
    final selfDupes = sameUserClaims.where((o) =>
        o.id != claim.id &&
        textSimilarity('${o.title} ${o.description}',
                '${claim.title} ${claim.description}') >=
            0.7).length;
    if (selfDupes >= 1) {
      risk += 30;
      reasons.add('User submitted $selfDupes very similar report(s)');
    }

    // Low-quality / spammy text.
    if (_isLowQualityText(claim.description)) {
      risk += 20;
      reasons.add('Description looks low-quality or spammy');
    }

    // Location anomaly: impossible travel between this user's reports.
    if (_hasImpossibleTravel(claim, sameUserClaims)) {
      risk += 25;
      reasons.add('Locations imply impossible travel speed');
    } else if (!claim.hasCoordinates) {
      risk += 8;
      reasons.add('No verifiable GPS coordinates');
    }

    risk = risk.clamp(0, 100).toDouble();
    return FraudAssessment(
      riskScore: risk,
      level: _fraudLevel(risk),
      reasons: reasons,
    );
  }

  static FraudLevel _fraudLevel(double risk) {
    if (risk >= 60) return FraudLevel.high;
    if (risk >= 30) return FraudLevel.medium;
    if (risk > 0) return FraudLevel.low;
    return FraudLevel.none;
  }

  static bool _hasImpossibleTravel(
      ClaimModel claim, List<ClaimModel> sameUserClaims) {
    if (!claim.hasCoordinates) return false;
    for (final o in sameUserClaims) {
      if (o.id == claim.id || !o.hasCoordinates) continue;
      final meters = claim.distanceMetersTo(o);
      if (meters == null) continue;
      final minutes =
          (o.createdAt.difference(claim.createdAt)).abs().inMinutes;
      if (minutes <= 5 && meters > 50000) return true; // >50km in <=5 min
    }
    return false;
  }

  // ── Text utilities (shared) ──────────────────────────────────────────────

  /// Jaccard similarity over significant word tokens (0..1).
  static double textSimilarity(String a, String b) {
    final sa = _tokens(a);
    final sb = _tokens(b);
    if (sa.isEmpty && sb.isEmpty) return 1;
    if (sa.isEmpty || sb.isEmpty) return 0;
    final inter = sa.intersection(sb).length;
    final union = sa.union(sb).length;
    return inter / union;
  }

  static Set<String> _tokens(String s) {
    return s
        .toLowerCase()
        .split(RegExp(r'[^a-z0-9]+'))
        .where((w) => w.length > 1 && !_stopWords.contains(w))
        .toSet();
  }

  static Set<String> _matchedKeywords(String s) {
    final words = s.toLowerCase().split(RegExp(r'[^a-z0-9]+')).toSet();
    return words.intersection(_dangerKeywords);
  }

  static String _normalize(String s) =>
      s.toLowerCase().replaceAll(RegExp(r'\s+'), ' ').trim();

  static bool _isLowQualityText(String text) {
    final t = text.trim();
    if (t.length < 8) return true;
    // Single character repeated, e.g. "aaaaaa" or "....".
    final unique = t.replaceAll(RegExp(r'\s'), '').split('').toSet();
    if (unique.length <= 2) return true;
    // Almost no distinct meaningful words.
    if (_tokens(t).length <= 1 && t.length < 20) return true;
    return false;
  }
}

class _MutableCluster {
  final ClaimModel representative;
  final List<ClaimModel> members;
  _MutableCluster({required this.representative})
      : members = [representative];
}
