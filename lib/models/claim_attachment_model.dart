class ClaimAttachmentModel {
  final String id;
  final String claimId;
  final String storageUrl;
  final int size;
  final String fileType;

  ClaimAttachmentModel({
    required this.id,
    required this.claimId,
    required this.storageUrl,
    required this.size,
    required this.fileType,
  });

  Map<String, dynamic> toMap() {
    return {
      'claimId': claimId,
      'storageUrl': storageUrl,
      'size': size,
      'fileType': fileType,
    };
  }

  factory ClaimAttachmentModel.fromMap(Map<String, dynamic> map, String id) {
    return ClaimAttachmentModel(
      id: id,
      claimId: map['claimId'] ?? '',
      storageUrl: map['storageUrl'] ?? '',
      size: (map['size'] as num?)?.toInt() ?? 0,
      fileType: map['fileType'] ?? '',
    );
  }
}
