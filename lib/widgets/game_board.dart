// ignore_for_file: deprecated_member_use, avoid_print

import 'package:flutter/material.dart';
import '../models/game_state.dart';
import '../utils/theme.dart';

class GameBoard extends StatelessWidget {
  final GameState gameState;
  final Function(int) onTileTap;
  final bool isInteractive;

  const GameBoard({
    super.key,
    required this.gameState,
    required this.onTileTap,
    this.isInteractive = true,
  });

  @override
  Widget build(BuildContext context) {
    return AspectRatio(
      aspectRatio: 1.0,
      child: Container(
        margin: const EdgeInsets.all(16),
        decoration: BoxDecoration(
          color: Theme.of(context).cardColor,
          borderRadius: BorderRadius.circular(16),
          boxShadow: [
            BoxShadow(
              color: Colors.black.withOpacity(0.1),
              blurRadius: 8,
              offset: const Offset(0, 4),
            ),
          ],
        ),
        child: GridView.builder(
          padding: const EdgeInsets.all(8),
          gridDelegate: const SliverGridDelegateWithFixedCrossAxisCount(
            crossAxisCount: 3,
            crossAxisSpacing: 4,
            mainAxisSpacing: 4,
          ),
          itemCount: 9,
          itemBuilder: (context, index) {
            return _buildGameTile(context, index);
          },
        ),
      ),
    );
  }

  Widget _buildGameTile(BuildContext context, int index) {
    final symbol = gameState.board[index];
    final isEmpty = symbol == null;
    final canTap = isInteractive && 
                   isEmpty && 
                   gameState.status == GameStatus.active &&
                   !gameState.restartRequested;

    return GestureDetector(
      onTap: canTap ? () {
        print('GameBoard: Tile tapped at index $index');
        onTileTap(index);
      } : null,
      child: Container(
        decoration: BoxDecoration(
          color: isEmpty 
              ? Theme.of(context).colorScheme.surface
              : Colors.transparent,
          borderRadius: BorderRadius.circular(8),
          border: Border.all(
            color: Theme.of(context).dividerColor,
            width: 1,
          ),
        ),
        child: Center(
          child: _buildSymbol(context, symbol, canTap),
        ),
      ),
    );
  }

  Widget _buildSymbol(BuildContext context, PlayerSymbol? symbol, bool canTap) {
    if (symbol == null) {
      return canTap
          ? Icon(
              Icons.add,
              size: 24,
              color: Theme.of(context).disabledColor,
            )
          : const SizedBox.shrink();
    }

    return AnimatedScale(
      scale: 1.0,
      duration: const Duration(milliseconds: 300),
      child: Text(
        symbol == PlayerSymbol.x ? 'X' : 'O',
        style: TextStyle(
          fontSize: 48,
          fontWeight: FontWeight.bold,
          color: symbol == PlayerSymbol.x 
              ? AppTheme.playerXColor 
              : AppTheme.playerOColor,
        ),
      ),
    );
  }
}
