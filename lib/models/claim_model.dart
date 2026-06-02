import 'dart:math' as math;
import 'package:cloud_firestore/cloud_firestore.dart';

enum ClaimStatus { reported, assigned, inProgress, resolved }

class ClaimModel {
  final String id;
  final String citizenId;
  final String title;
  final String description;
  final String issueType;
  final ClaimStatus status;
  final String location;
  final DateTime createdAt;

  // ── Admin-action fields (optional, backward-compatible) ──────────────
  final String? assignedDistrict;
  final String? adminNote;

  ClaimModel({
    required this.id,
    required this.citizenId,
    required this.title,
    required this.description,
    required this.issueType,
    this.status = ClaimStatus.reported,
    required this.location,
    required this.createdAt,
    this.assignedDistrict,
    this.adminNote,
  });

  factory ClaimModel.fromMap(String id, Map<String, dynamic> map) {
    return ClaimModel(
      id: id,
      citizenId: map['citizenId'] ?? '',
      title: map['title'] ?? '',
      description: map['description'] ?? '',
      issueType: map['issueType'] ?? '',
      status: _statusFromString(map['status'] ?? 'reported'),
      location: map['location'] ?? '',
      createdAt: (map['createdAt'] as Timestamp?)?.toDate() ?? DateTime.now(),
      assignedDistrict: map['assignedDistrict'] as String?,
      adminNote: map['adminNote'] as String?,
    );
  }

  Map<String, dynamic> toMap() {
    return {
      'citizenId': citizenId,
      'title': title,
      'description': description,
      'issueType': issueType,
      'status': _statusToString(status),
      'location': location,
      'createdAt': FieldValue.serverTimestamp(),
      if (assignedDistrict != null) 'assignedDistrict': assignedDistrict,
      if (adminNote != null) 'adminNote': adminNote,
    };
  }

  // ── Parsed coordinates ────────────────────────────────────────────────
  // The `location` field is stored as free text, but the report screen writes
  // detected coords as "lat, lng". Parse those when present so the
  // intelligence layer can compute real distances.

  static final RegExp _coordPattern =
      RegExp(r'^\s*(-?\d+(?:\.\d+)?)\s*,\s*(-?\d+(?:\.\d+)?)\s*$');

  double? get lat {
    final m = _coordPattern.firstMatch(location);
    if (m == null) return null;
    final v = double.tryParse(m.group(1)!);
    if (v == null || v < -90 || v > 90) return null;
    return v;
  }

  double? get lng {
    final m = _coordPattern.firstMatch(location);
    if (m == null) return null;
    final v = double.tryParse(m.group(2)!);
    if (v == null || v < -180 || v > 180) return null;
    return v;
  }

  bool get hasCoordinates => lat != null && lng != null;

  /// Great-circle distance to another claim in meters, or `null` when either
  /// claim lacks parseable coordinates.
  double? distanceMetersTo(ClaimModel other) {
    final lat1 = lat, lng1 = lng, lat2 = other.lat, lng2 = other.lng;
    if (lat1 == null || lng1 == null || lat2 == null || lng2 == null) {
      return null;
    }
    const earthRadius = 6371000.0; // meters
    double toRad(double d) => d * math.pi / 180.0;
    final dLat = toRad(lat2 - lat1);
    final dLng = toRad(lng2 - lng1);
    final a = math.sin(dLat / 2) * math.sin(dLat / 2) +
        math.cos(toRad(lat1)) *
            math.cos(toRad(lat2)) *
            math.sin(dLng / 2) *
            math.sin(dLng / 2);
    final c = 2 * math.atan2(math.sqrt(a), math.sqrt(1 - a));
    return earthRadius * c;
  }

  static ClaimStatus _statusFromString(String s) {
    switch (s) {
      case 'assigned':   return ClaimStatus.assigned;
      case 'inProgress': return ClaimStatus.inProgress;
      case 'resolved':   return ClaimStatus.resolved;
      default:           return ClaimStatus.reported;
    }
  }

  static String _statusToString(ClaimStatus s) {
    switch (s) {
      case ClaimStatus.reported:   return 'reported';
      case ClaimStatus.assigned:   return 'assigned';
      case ClaimStatus.inProgress: return 'inProgress';
      case ClaimStatus.resolved:   return 'resolved';
    }
  }
}
