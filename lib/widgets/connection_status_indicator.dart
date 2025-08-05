import 'package:flutter/material.dart';
import 'package:provider/provider.dart';
import '../providers/game_provider.dart';
import '../providers/auth_provider.dart';

class ConnectionStatusIndicator extends StatelessWidget {
  const ConnectionStatusIndicator({super.key});

  @override
  Widget build(BuildContext context) {
    return Consumer2<GameProvider, AuthProvider>(
      builder: (context, gameProvider, authProvider, child) {
        final game = gameProvider.currentGame;
        if (game == null) return const SizedBox.shrink();

        final currentUserId = authProvider.currentUser?.id;
        if (currentUserId == null) return const SizedBox.shrink();

        return Container(
          padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 8),
          decoration: BoxDecoration(
            color: Theme.of(context).cardColor,
            borderRadius: BorderRadius.circular(8),
            boxShadow: [
              BoxShadow(
                color: Colors.black.withOpacity(0.1),
                blurRadius: 4,
                offset: const Offset(0, 2),
              ),
            ],
          ),
          child: Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              _buildPlayerConnectionStatus(
                context,
                game.player1Username ?? 'Player 1',
                game.player1Id,
                game.isPlayerConnected(game.player1Id),
                currentUserId == game.player1Id,
              ),
              const SizedBox(width: 16),
              Text(
                'VS',
                style: Theme.of(context).textTheme.bodyMedium?.copyWith(
                  fontWeight: FontWeight.bold,
                  color: Colors.grey,
                ),
              ),
              const SizedBox(width: 16),
              _buildPlayerConnectionStatus(
                context,
                game.player2Username ?? 'Player 2',
                game.player2Id,
                game.isPlayerConnected(game.player2Id),
                currentUserId == game.player2Id,
              ),
            ],
          ),
        );
      },
    );
  }

  Widget _buildPlayerConnectionStatus(
    BuildContext context,
    String username,
    String playerId,
    bool isConnected,
    bool isCurrentUser,
  ) {
    return Row(
      mainAxisSize: MainAxisSize.min,
      children: [
        Container(
          width: 12,
          height: 12,
          decoration: BoxDecoration(
            shape: BoxShape.circle,
            color: isConnected ? Colors.green : Colors.red,
            border: Border.all(
              color: isCurrentUser ? Colors.blue : Colors.transparent,
              width: 2,
            ),
          ),
          child: isConnected
              ? const Icon(Icons.check, size: 8, color: Colors.white)
              : const Icon(Icons.close, size: 8, color: Colors.white),
        ),
        const SizedBox(width: 8),
        Text(
          isCurrentUser ? 'You' : username,
          style: Theme.of(context).textTheme.bodyMedium?.copyWith(
            fontWeight: isCurrentUser ? FontWeight.bold : FontWeight.normal,
            color: isConnected ? Colors.black87 : Colors.red,
          ),
        ),
      ],
    );
  }
}
