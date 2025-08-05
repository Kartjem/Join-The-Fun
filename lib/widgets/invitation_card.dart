import 'package:flutter/material.dart';
import '../models/game_invitation.dart';
import '../utils/theme.dart';

class InvitationCard extends StatelessWidget {
  final GameInvitation invitation;
  final VoidCallback? onAccept;
  final VoidCallback? onDecline;
  final bool isOutgoing;

  const InvitationCard({
    super.key,
    required this.invitation,
    this.onAccept,
    this.onDecline,
    this.isOutgoing = false,
  });

  @override
  Widget build(BuildContext context) {
    return Card(
      margin: const EdgeInsets.symmetric(horizontal: 16, vertical: 8),
      child: Padding(
        padding: const EdgeInsets.all(16),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              children: [
                CircleAvatar(
                  backgroundColor: AppTheme.primaryColor,
                  child: Text(
                    isOutgoing 
                        ? invitation.toUsername[0].toUpperCase()
                        : invitation.fromUsername[0].toUpperCase(),
                    style: const TextStyle(
                      color: Colors.white,
                      fontWeight: FontWeight.bold,
                    ),
                  ),
                ),
                const SizedBox(width: 12),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        isOutgoing 
                            ? 'Invitation to ${invitation.toUsername}'
                            : 'Invitation from ${invitation.fromUsername}',
                        style: const TextStyle(
                          fontSize: 16,
                          fontWeight: FontWeight.bold,
                        ),
                      ),
                      const SizedBox(height: 4),
                      Text(
                        '${invitation.gameDurationMinutes} minutes game',
                        style: TextStyle(
                          fontSize: 14,
                          color: Theme.of(context).textTheme.bodyMedium?.color,
                        ),
                      ),
                    ],
                  ),
                ),
                _buildStatusIcon(context),
              ],
            ),
            const SizedBox(height: 12),
            Text(
              _getTimeText(),
              style: TextStyle(
                fontSize: 12,
                color: Theme.of(context).textTheme.bodySmall?.color,
              ),
            ),
            if (invitation.status == InvitationStatus.pending && !isOutgoing)
              Padding(
                padding: const EdgeInsets.only(top: 12),
                child: Row(
                  children: [
                    Expanded(
                      child: ElevatedButton(
                        onPressed: onAccept,
                        style: ElevatedButton.styleFrom(
                          backgroundColor: Colors.green,
                          foregroundColor: Colors.white,
                        ),
                        child: const Text('Accept'),
                      ),
                    ),
                    const SizedBox(width: 12),
                    Expanded(
                      child: OutlinedButton(
                        onPressed: onDecline,
                        style: OutlinedButton.styleFrom(
                          foregroundColor: Colors.red,
                          side: const BorderSide(color: Colors.red),
                        ),
                        child: const Text('Decline'),
                      ),
                    ),
                  ],
                ),
              ),
          ],
        ),
      ),
    );
  }

  Widget _buildStatusIcon(BuildContext context) {
    switch (invitation.status) {
      case InvitationStatus.pending:
        return const Icon(
          Icons.access_time,
          color: Colors.orange,
        );
      case InvitationStatus.accepted:
        return const Icon(
          Icons.check_circle,
          color: Colors.green,
        );
      case InvitationStatus.declined:
        return const Icon(
          Icons.cancel,
          color: Colors.red,
        );
      case InvitationStatus.expired:
        return const Icon(
          Icons.timer_off,
          color: Colors.grey,
        );
    }
  }

  String _getTimeText() {
    final now = DateTime.now();
    final difference = now.difference(invitation.createdAt);
    
    if (difference.inDays > 0) {
      return '${difference.inDays} day${difference.inDays == 1 ? '' : 's'} ago';
    } else if (difference.inHours > 0) {
      return '${difference.inHours} hour${difference.inHours == 1 ? '' : 's'} ago';
    } else if (difference.inMinutes > 0) {
      return '${difference.inMinutes} minute${difference.inMinutes == 1 ? '' : 's'} ago';
    } else {
      return 'Just now';
    }
  }
}
