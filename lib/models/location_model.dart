class LocationModel {
  final String id;
  final double latitude;
  final double longitude;
  final String areaName;

  LocationModel({
    required this.id,
    required this.latitude,
    required this.longitude,
    required this.areaName,
  });

  Map<String, dynamic> toMap() {
    return {
      'latitude': latitude,
      'longitude': longitude,
      'areaName': areaName,
    };
  }

  factory LocationModel.fromMap(Map<String, dynamic> map, String id) {
    return LocationModel(
      id: id,
      latitude: (map['latitude'] as num).toDouble(),
      longitude: (map['longitude'] as num).toDouble(),
      areaName: map['areaName'] ?? '',
    );
  }
}
