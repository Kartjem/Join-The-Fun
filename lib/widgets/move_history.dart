// ignore_for_file: deprecated_member_use

import 'package:flutter/material.dart';
import '../models/game_state.dart';
import '../utils/theme.dart';

class MoveHistory extends StatelessWidget {
  final List<GameMove> moves;
  final String? player1Username;
  final String? player2Username;

  const MoveHistory({
    super.key,
    required this.moves,
    this.player1Username,
    this.player2Username,
  });

  @override
  Widget build(BuildContext context) {
    return Container(
      decoration: BoxDecoration(
        color: Theme.of(context).cardColor,
        borderRadius: BorderRadius.circular(12),
        border: Border.all(
          color: Theme.of(context).dividerColor,
        ),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Padding(
            padding: const EdgeInsets.all(16),
            child: Text(
              'Move History',
              style: Theme.of(context).textTheme.titleMedium?.copyWith(
                fontWeight: FontWeight.bold,
              ),
            ),
          ),
          const Divider(height: 1),
          Expanded(
            child: moves.isEmpty
                ? Center(
                    child: Text(
                      'No moves yet',
                      style: TextStyle(
                        color: Theme.of(context).disabledColor,
                      ),
                    ),
                  )
                : ListView.builder(
                    padding: const EdgeInsets.symmetric(vertical: 8),
                    itemCount: moves.length,
                    itemBuilder: (context, index) {
                      final move = moves[index];
                      final moveNumber = index + 1;
                      return _buildMoveItem(context, move, moveNumber);
                    },
                  ),
          ),
        ],
      ),
    );
  }

  Widget _buildMoveItem(BuildContext context, GameMove move, int moveNumber) {
    final isPlayerX = move.symbol == PlayerSymbol.x;
    final playerName = isPlayerX 
        ? player1Username ?? 'Player 1'
        : player2Username ?? 'Player 2';
    
    final position = _getPositionText(move.position);
    final symbolColor = isPlayerX ? AppTheme.playerXColor : AppTheme.playerOColor;
    
    return Container(
      margin: const EdgeInsets.symmetric(horizontal: 16, vertical: 2),
      padding: const EdgeInsets.all(12),
      decoration: BoxDecoration(
        color: Theme.of(context).colorScheme.surface,
        borderRadius: BorderRadius.circular(8),
      ),
      child: Row(
        children: [
          Container(
            width: 32,
            height: 32,
            decoration: BoxDecoration(
              color: symbolColor.withOpacity(0.1),
              borderRadius: BorderRadius.circular(16),
              border: Border.all(
                color: symbolColor,
                width: 1,
              ),
            ),
            child: Center(
              child: Text(
                moveNumber.toString(),
                style: TextStyle(
                  fontSize: 14,
                  fontWeight: FontWeight.bold,
                  color: symbolColor,
                ),
              ),
            ),
          ),
          const SizedBox(width: 12),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Row(
                  children: [
                    Text(
                      move.symbol == PlayerSymbol.x ? 'X' : 'O',
                      style: TextStyle(
                        fontSize: 16,
                        fontWeight: FontWeight.bold,
                        color: symbolColor,
                      ),
                    ),
                    const SizedBox(width: 8),
                    Expanded(
                      child: Text(
                        playerName,
                        style: const TextStyle(
                          fontSize: 14,
                          fontWeight: FontWeight.w500,
                        ),
                        overflow: TextOverflow.ellipsis,
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: 4),
                Text(
                  'Position: $position',
                  style: TextStyle(
                    fontSize: 12,
                    color: Theme.of(context).textTheme.bodySmall?.color,
                  ),
                ),
              ],
            ),
          ),
          Text(
            _formatTime(move.timestamp),
            style: TextStyle(
              fontSize: 12,
              color: Theme.of(context).textTheme.bodySmall?.color,
            ),
          ),
        ],
      ),
    );
  }

  String _getPositionText(int position) {
    final row = (position ~/ 3) + 1;
    final col = (position % 3) + 1;
    return '$row,$col';
  }

  String _formatTime(DateTime timestamp) {
    final now = DateTime.now();
    final difference = now.difference(timestamp);
    
    if (difference.inMinutes < 1) {
      return 'Just now';
    } else if (difference.inMinutes < 60) {
      return '${difference.inMinutes}m ago';
    } else {
      return '${timestamp.hour.toString().padLeft(2, '0')}:${timestamp.minute.toString().padLeft(2, '0')}';
    }
  }
}
