enum InvitationStatus { pending, accepted, declined, expired }

class GameInvitation {
  final String id;
  final String fromUserId;
  final String toUserId;
  final String fromUsername;
  final String toUsername;
  final int gameDurationMinutes;
  final InvitationStatus status;
  final DateTime createdAt;
  final DateTime? respondedAt;

  GameInvitation({
    required this.id,
    required this.fromUserId,
    required this.toUserId,
    required this.fromUsername,
    required this.toUsername,
    required this.gameDurationMinutes,
    required this.status,
    required this.createdAt,
    this.respondedAt,
  });

  factory GameInvitation.fromJson(Map<String, dynamic> json) {
    // Handle both server response formats
    String fromUsername;
    String toUsername;

    if (json['FromUser'] != null) {
      // Server format with FromUser/ToUser objects
      fromUsername = json['FromUser']['username'] ?? '';
      toUsername = json['ToUser']?['username'] ?? '';
    } else {
      // Direct format with fromUsername/toUsername
      fromUsername = json['fromUsername'] ?? '';
      toUsername = json['toUsername'] ?? '';
    }

    // Handle status - server sends string, model expects enum index
    InvitationStatus status;
    if (json['status'] is String) {
      switch (json['status']) {
        case 'pending':
          status = InvitationStatus.pending;
          break;
        case 'accepted':
          status = InvitationStatus.accepted;
          break;
        case 'declined':
          status = InvitationStatus.declined;
          break;
        case 'expired':
          status = InvitationStatus.expired;
          break;
        default:
          status = InvitationStatus.pending;
      }
    } else {
      status = InvitationStatus.values[json['status']];
    }

    return GameInvitation(
      id: json['id'],
      fromUserId: json['fromUserId'],
      toUserId: json['toUserId'],
      fromUsername: fromUsername,
      toUsername: toUsername,
      gameDurationMinutes: json['gameDurationMinutes'],
      status: status,
      createdAt: DateTime.parse(json['createdAt']),
      respondedAt: json['respondedAt'] != null
          ? DateTime.parse(json['respondedAt'])
          : null,
    );
  }

  factory GameInvitation.fromWebSocketJson(Map<String, dynamic> json) {
    return GameInvitation(
      id: json['id'],
      fromUserId: json['fromUser']?['id'] ?? json['fromUserId'] ?? '',
      toUserId: json['toUser']?['id'] ?? json['toUserId'] ?? '',
      fromUsername: json['fromUser']?['username'] ?? json['fromUsername'] ?? '',
      toUsername: json['toUser']?['username'] ?? json['toUsername'] ?? '',
      gameDurationMinutes: json['gameDurationMinutes'] ?? 10,
      status: _parseInvitationStatus(json['status']),
      createdAt: json['createdAt'] != null
          ? DateTime.parse(json['createdAt'])
          : DateTime.now(),
      respondedAt: json['respondedAt'] != null
          ? DateTime.parse(json['respondedAt'])
          : null,
    );
  }

  static InvitationStatus _parseInvitationStatus(String? status) {
    switch (status) {
      case 'pending':
        return InvitationStatus.pending;
      case 'accepted':
        return InvitationStatus.accepted;
      case 'declined':
        return InvitationStatus.declined;
      case 'expired':
        return InvitationStatus.expired;
      default:
        return InvitationStatus.pending;
    }
  }

  Map<String, dynamic> toJson() {
    return {
      'id': id,
      'fromUserId': fromUserId,
      'toUserId': toUserId,
      'fromUsername': fromUsername,
      'toUsername': toUsername,
      'gameDurationMinutes': gameDurationMinutes,
      'status': status.index,
      'createdAt': createdAt.toIso8601String(),
      'respondedAt': respondedAt?.toIso8601String(),
    };
  }

  bool get isExpired {
    return DateTime.now().difference(createdAt).inMinutes > 5;
  }
}
