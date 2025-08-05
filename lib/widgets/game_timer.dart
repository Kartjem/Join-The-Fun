// ignore_for_file: deprecated_member_use

import 'package:flutter/material.dart';
import '../models/game_state.dart';
import '../utils/theme.dart';

class GameTimer extends StatelessWidget {
  final GameState gameState;
  final String? currentUserId;

  const GameTimer({
    super.key,
    required this.gameState,
    required this.currentUserId,
  });

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.all(16),
      child: Row(
        children: [
          Expanded(
            child: _buildPlayerTimer(
              context,
              gameState.player1Username ?? 'Player 1',
              gameState.player1RemainingTime,
              PlayerSymbol.x,
              gameState.currentTurn == PlayerSymbol.x,
              gameState.player1Id == currentUserId,
            ),
          ),
          const SizedBox(width: 16),
          Expanded(
            child: _buildPlayerTimer(
              context,
              gameState.player2Username ?? 'Player 2',
              gameState.player2RemainingTime,
              PlayerSymbol.o,
              gameState.currentTurn == PlayerSymbol.o,
              gameState.player2Id == currentUserId,
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildPlayerTimer(
    BuildContext context,
    String username,
    int remainingTime,
    PlayerSymbol symbol,
    bool isCurrentTurn,
    bool isCurrentUser,
  ) {
    final minutes = remainingTime ~/ 60;
    final seconds = remainingTime % 60;
    final timeText = '${minutes.toString().padLeft(2, '0')}:${seconds.toString().padLeft(2, '0')}';

    final isLowTime = remainingTime <= 60;
    final symbolColor = symbol == PlayerSymbol.x 
        ? AppTheme.playerXColor 
        : AppTheme.playerOColor;

    return Container(
      padding: const EdgeInsets.symmetric(vertical: 12, horizontal: 16),
      decoration: BoxDecoration(
        color: isCurrentTurn 
            ? symbolColor.withOpacity(0.1)
            : Theme.of(context).cardColor,
        borderRadius: BorderRadius.circular(12),
        border: Border.all(
          color: isCurrentTurn 
              ? symbolColor 
              : Theme.of(context).dividerColor,
          width: isCurrentTurn ? 2 : 1,
        ),
      ),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          Row(
            mainAxisAlignment: MainAxisAlignment.center,
            children: [
              Text(
                symbol == PlayerSymbol.x ? 'X' : 'O',
                style: TextStyle(
                  fontSize: 18,
                  fontWeight: FontWeight.bold,
                  color: symbolColor,
                ),
              ),
              const SizedBox(width: 4),
              if (isCurrentUser)
                const Icon(
                  Icons.person,
                  size: 16,
                  color: Colors.green,
                ),
            ],
          ),
          const SizedBox(height: 4),
          Text(
            username,
            style: TextStyle(
              fontSize: 14,
              fontWeight: FontWeight.w500,
              color: Theme.of(context).textTheme.bodyMedium?.color,
            ),
            overflow: TextOverflow.ellipsis,
          ),
          const SizedBox(height: 8),
          AnimatedDefaultTextStyle(
            duration: const Duration(milliseconds: 300),
            style: TextStyle(
              fontSize: 20,
              fontWeight: FontWeight.bold,
              color: isLowTime && isCurrentTurn 
                  ? AppTheme.errorColor
                  : Theme.of(context).textTheme.headlineSmall?.color,
            ),
            child: Text(timeText),
          ),
          if (isCurrentTurn && gameState.status == GameStatus.active)
            Container(
              margin: const EdgeInsets.only(top: 4),
              padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 2),
              decoration: BoxDecoration(
                color: symbolColor,
                borderRadius: BorderRadius.circular(4),
              ),
              child: const Text(
                'Your Turn',
                style: TextStyle(
                  fontSize: 10,
                  color: Colors.white,
                  fontWeight: FontWeight.bold,
                ),
              ),
            ),
        ],
      ),
    );
  }
}
