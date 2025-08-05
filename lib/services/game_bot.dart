import 'dart:math';
import '../models/game_state.dart';

class GameBot {
  static const String botId = 'bot_player';
  static const String botUsername = 'AI Bot';

  static GameMove? getBotMove(GameState gameState) {
    if (gameState.status != GameStatus.active ||
        gameState.currentTurn != PlayerSymbol.o) {
      return null;
    }

    final availableMoves = <int>[];
    for (int i = 0; i < gameState.board.length; i++) {
      if (gameState.board[i] == null) {
        availableMoves.add(i);
      }
    }

    if (availableMoves.isEmpty) return null;

    int selectedMove = _getBestMove(gameState.board, availableMoves);

    return GameMove(
      position: selectedMove,
      symbol: PlayerSymbol.o,
      timestamp: DateTime.now(),
      playerId: botId,
    );
  }

  static int _getBestMove(List<PlayerSymbol?> board, List<int> availableMoves) {
    int? winningMove = _findWinningMove(board, PlayerSymbol.o);
    if (winningMove != null) return winningMove;

    int? blockingMove = _findWinningMove(board, PlayerSymbol.x);
    if (blockingMove != null) return blockingMove;

    if (board[4] == null) return 4;

    final corners = [0, 2, 6, 8];
    final availableCorners = corners
        .where((corner) => availableMoves.contains(corner))
        .toList();
    if (availableCorners.isNotEmpty) {
      return availableCorners[Random().nextInt(availableCorners.length)];
    }

    final edges = [1, 3, 5, 7];
    final availableEdges = edges
        .where((edge) => availableMoves.contains(edge))
        .toList();
    if (availableEdges.isNotEmpty) {
      return availableEdges[Random().nextInt(availableEdges.length)];
    }

    return availableMoves[Random().nextInt(availableMoves.length)];
  }

  static int? _findWinningMove(List<PlayerSymbol?> board, PlayerSymbol symbol) {
    const winPatterns = [
      [0, 1, 2],
      [3, 4, 5],
      [6, 7, 8],
      [0, 3, 6],
      [1, 4, 7],
      [2, 5, 8],
      [0, 4, 8],
      [2, 4, 6],
    ];

    for (final pattern in winPatterns) {
      int symbolCount = 0;
      int? emptyPosition;

      for (int pos in pattern) {
        if (board[pos] == symbol) {
          symbolCount++;
        } else if (board[pos] == null) {
          emptyPosition = pos;
        } else {
          break;
        }
      }

      if (symbolCount == 2 && emptyPosition != null) {
        return emptyPosition;
      }
    }

    return null;
  }

  static GameState createBotGame({
    required String playerId,
    required String playerUsername,
    required int gameDurationMinutes,
  }) {
    final gameId = 'bot_game_${DateTime.now().millisecondsSinceEpoch}';
    final now = DateTime.now();

    return GameState(
      id: gameId,
      player1Id: playerId,
      player2Id: botId,
      player1Username: playerUsername,
      player2Username: botUsername,
      board: List.filled(9, null),
      currentTurn: PlayerSymbol.x,
      status: GameStatus.active,
      moveHistory: [],
      gameDurationMinutes: gameDurationMinutes,
      player1RemainingTime: gameDurationMinutes * 60,
      player2RemainingTime: gameDurationMinutes * 60,
      createdAt: now,
    );
  }

  static GameState makeMove(GameState gameState, int position) {
    if (gameState.status != GameStatus.active ||
        gameState.board[position] != null) {
      return gameState;
    }

    final newBoard = List<PlayerSymbol?>.from(gameState.board);
    newBoard[position] = gameState.currentTurn;

    final move = GameMove(
      position: position,
      symbol: gameState.currentTurn,
      timestamp: DateTime.now(),
      playerId: gameState.currentTurn == PlayerSymbol.x
          ? gameState.player1Id
          : gameState.player2Id,
    );

    final newMoveHistory = List<GameMove>.from(gameState.moveHistory);
    newMoveHistory.add(move);

    final newGameState = gameState.copyWith(
      board: newBoard,
      currentTurn: gameState.currentTurn == PlayerSymbol.x
          ? PlayerSymbol.o
          : PlayerSymbol.x,
      moveHistory: newMoveHistory,
      lastMoveTime: DateTime.now(),
    );

    final winner = newGameState.checkWinner();
    if (winner != null) {
      GameResult result;
      if (winner == PlayerSymbol.x) {
        result = GameResult.player1Win;
      } else {
        result = GameResult.player2Win;
      }

      return newGameState.copyWith(status: GameStatus.finished, result: result);
    }

    if (newGameState.isBoardFull) {
      return newGameState.copyWith(
        status: GameStatus.finished,
        result: GameResult.draw,
      );
    }

    return newGameState;
  }
}
