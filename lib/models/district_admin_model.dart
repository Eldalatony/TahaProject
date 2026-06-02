class DistrictAdminModel {
  final String id;
  final String districtName;
  final String adminName;
  final String phoneNo;
  final String email;

  DistrictAdminModel({
    required this.id,
    required this.districtName,
    required this.adminName,
    required this.phoneNo,
    required this.email,
  });

  Map<String, dynamic> toMap() {
    return {
      'districtName': districtName,
      'adminName': adminName,
      'phoneNo': phoneNo,
      'email': email,
    };
  }

  factory DistrictAdminModel.fromMap(Map<String, dynamic> map, String id) {
    return DistrictAdminModel(
      id: id,
      districtName: map['districtName'] ?? '',
      adminName: map['adminName'] ?? '',
      phoneNo: map['phoneNo'] ?? '',
      email: map['email'] ?? '',
    );
  }
}
