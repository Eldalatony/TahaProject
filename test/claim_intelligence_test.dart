import 'package:flutter_test/flutter_test.dart';
import 'package:safercity/models/claim_model.dart';
import 'package:safercity/services/claim_intelligence.dart';

ClaimModel claim({
  String id = 'id',
  String citizenId = 'user1',
  String title = 'Big pothole',
  String description = 'There is a large pothole on the main road',
  String issueType = 'Pothole',
  ClaimStatus status = ClaimStatus.reported,
  String location = '12.34000, 56.78000',
  DateTime? createdAt,
}) {
  return ClaimModel(
    id: id,
    citizenId: citizenId,
    title: title,
    description: description,
    issueType: issueType,
    status: status,
    location: location,
    createdAt: createdAt ?? DateTime(2026, 6, 1, 12),
  );
}

void main() {
  group('coordinate parsing & distance', () {
    test('parses "lat, lng" location', () {
      final c = claim(location: '12.5, 56.5');
      expect(c.lat, 12.5);
      expect(c.lng, 56.5);
      expect(c.hasCoordinates, isTrue);
    });

    test('free-text location has no coordinates', () {
      final c = claim(location: 'Near the old bridge');
      expect(c.hasCoordinates, isFalse);
      expect(c.lat, isNull);
    });

    test('rejects out-of-range coordinates', () {
      expect(claim(location: '999, 10').hasCoordinates, isFalse);
    });

    test('distance between two nearby points is small', () {
      final a = claim(id: 'a', location: '12.34000, 56.78000');
      final b = claim(id: 'b', location: '12.34050, 56.78000');
      final d = a.distanceMetersTo(b)!;
      expect(d, lessThan(150));
      expect(d, greaterThan(0));
    });
  });

  group('text similarity', () {
    test('identical text scores 1', () {
      expect(ClaimIntelligence.textSimilarity('big pothole', 'big pothole'), 1);
    });

    test('disjoint text scores 0', () {
      expect(
        ClaimIntelligence.textSimilarity('broken light', 'flooded drain'),
        0,
      );
    });

    test('partial overlap is between 0 and 1', () {
      final s = ClaimIntelligence.textSimilarity(
          'large pothole road', 'huge pothole road');
      expect(s, greaterThan(0));
      expect(s, lessThan(1));
    });
  });

  group('duplicate clustering', () {
    test('groups same-type nearby similar reports', () {
      final claims = [
        claim(id: 'a', citizenId: 'u1', location: '12.34000, 56.78000'),
        claim(id: 'b', citizenId: 'u2', location: '12.34050, 56.78000'),
        claim(id: 'c', citizenId: 'u3', location: '12.34030, 56.78010'),
      ];
      final clusters = ClaimIntelligence.clusterDuplicates(claims);
      expect(clusters.length, 1);
      expect(clusters.first.reportCount, 3);
      expect(clusters.first.isDuplicate, isTrue);
    });

    test('does not group different issue types', () {
      final claims = [
        claim(id: 'a', issueType: 'Pothole'),
        claim(id: 'b', issueType: 'Street Lighting'),
      ];
      expect(ClaimIntelligence.clusterDuplicates(claims).length, 2);
    });

    test('does not group far-apart reports', () {
      final claims = [
        claim(id: 'a', location: '12.34000, 56.78000'),
        claim(id: 'b', location: '40.00000, 56.78000'),
      ];
      expect(ClaimIntelligence.clusterDuplicates(claims).length, 2);
    });

    test('earliest report becomes representative', () {
      final claims = [
        claim(id: 'late', createdAt: DateTime(2026, 6, 2)),
        claim(id: 'early', createdAt: DateTime(2026, 6, 1)),
      ];
      final clusters = ClaimIntelligence.clusterDuplicates(claims);
      expect(clusters.first.representative.id, 'early');
    });
  });

  group('priority scoring', () {
    test('resolved claims score 0', () {
      final c = claim(status: ClaimStatus.resolved);
      final cluster = ClaimCluster(representative: c, members: [c]);
      expect(ClaimIntelligence.priorityFor(c, cluster).score, 0);
    });

    test('more reports raises the score', () {
      final c = claim();
      final single = ClaimCluster(representative: c, members: [c]);
      final many = ClaimCluster(representative: c, members: [c, c, c, c]);
      expect(
        ClaimIntelligence.priorityFor(c, many).score,
        greaterThan(ClaimIntelligence.priorityFor(c, single).score),
      );
    });

    test('danger keywords raise the score and level', () {
      final danger = claim(
          description: 'A child was injured, very dangerous accident here');
      final plain = claim(description: 'small crack in the road surface');
      final dc = ClaimCluster(representative: danger, members: [danger]);
      final pc = ClaimCluster(representative: plain, members: [plain]);
      expect(
        ClaimIntelligence.priorityFor(danger, dc).score,
        greaterThan(ClaimIntelligence.priorityFor(plain, pc).score),
      );
    });
  });

  group('fraud detection', () {
    test('clean single report is not flagged', () {
      final c = claim();
      final f = ClaimIntelligence.assessFraud(c, [c]);
      expect(f.isFlagged, isFalse);
    });

    test('rapid-fire reporting is flagged', () {
      final base = DateTime(2026, 6, 1, 12);
      final user = List.generate(
        5,
        (i) => claim(
          id: 'r$i',
          description: 'pothole report number $i on a different street area',
          createdAt: base.add(Duration(minutes: i)),
        ),
      );
      final f = ClaimIntelligence.assessFraud(user.first, user);
      expect(f.isFlagged, isTrue);
      expect(f.reasons.any((r) => r.contains('within 10 minutes')), isTrue);
    });

    test('self-duplicated reports are flagged', () {
      final a = claim(id: 'a', description: 'huge pothole near the school gate');
      final b = claim(id: 'b', description: 'huge pothole near the school gate');
      final f = ClaimIntelligence.assessFraud(a, [a, b]);
      expect(f.reasons.any((r) => r.contains('similar report')), isTrue);
    });

    test('low-quality text is flagged', () {
      final c = claim(description: 'aaaa');
      final f = ClaimIntelligence.assessFraud(c, [c]);
      expect(f.reasons.any((r) => r.contains('low-quality')), isTrue);
    });
  });

  group('end-to-end analyze', () {
    test('returns clusters sorted by priority descending', () {
      final claims = [
        claim(
            id: 'low',
            issueType: 'Street Lighting',
            location: '1.0, 1.0',
            description: 'dim street light on a quiet lane'),
        claim(
            id: 'high1',
            issueType: 'Road Obstruction',
            location: '2.0, 2.0',
            description: 'dangerous accident, road blocked, child injured'),
        claim(
            id: 'high2',
            citizenId: 'u2',
            issueType: 'Road Obstruction',
            location: '2.0001, 2.0',
            description: 'dangerous accident, road blocked, child injured'),
      ];
      final result = ClaimIntelligence.analyze(claims);
      // high1 + high2 cluster together, leaving 2 clusters.
      expect(result.length, 2);
      expect(result.first.priority.score,
          greaterThanOrEqualTo(result.last.priority.score));
      expect(result.first.cluster.reportCount, 2);
    });
  });
}
