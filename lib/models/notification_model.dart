class NotificationModel {
  final String id;
  final String citizenId;
  final String claimId;
  final String type;
  final String message;
  final DateTime sentAt;
  final bool read;

  NotificationModel({
    required this.id,
    required this.citizenId,
    required this.claimId,
    required this.type,
    required this.message,
    required this.sentAt,
    this.read = false,
  });
}
