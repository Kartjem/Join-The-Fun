import 'package:flutter/material.dart';
import 'package:provider/provider.dart';
import '../providers/auth_provider.dart';
import '../providers/game_provider.dart';
import '../models/game_state.dart';
import '../widgets/game_board.dart';
import '../widgets/game_timer.dart';
import '../widgets/move_history.dart';
import '../widgets/game_status_overlay.dart';
import '../widgets/connection_status_indicator.dart';
import '../widgets/error_recovery_dialog.dart';
import '../utils/theme.dart';
import 'main_menu_screen.dart';

class GameScreen extends StatefulWidget {
  const GameScreen({super.key});

  @override
  State<GameScreen> createState() => _GameScreenState();
}

class _GameScreenState extends State<GameScreen> {
  bool _showHistory = false;
  bool _showRestartDialog = false;
  GameProvider? _gameProvider;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addPostFrameCallback((_) {
      _gameProvider = Provider.of<GameProvider>(context, listen: false);
      if (_gameProvider?.currentGame != null &&
          !_gameProvider!.currentGame!.id.startsWith('bot_game_')) {
        _gameProvider!.loadGameState(_gameProvider!.currentGame!.id);
      }
    });
  }

  @override
  void dispose() {
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(
        title: const Text('Game'),
        automaticallyImplyLeading: false,
        actions: [
          IconButton(
            icon: Icon(_showHistory ? Icons.close : Icons.history),
            onPressed: () {
              setState(() {
                _showHistory = !_showHistory;
              });
            },
          ),
          PopupMenuButton<String>(
            onSelected: (value) {
              switch (value) {
                case 'restart':
                  _requestRestart();
                  break;
                case 'leave':
                  _leaveGame();
                  break;
              }
            },
            itemBuilder: (context) => [
              const PopupMenuItem(
                value: 'restart',
                child: Row(
                  children: [
                    Icon(Icons.refresh),
                    SizedBox(width: 8),
                    Text('Restart Game'),
                  ],
                ),
              ),
              const PopupMenuItem(
                value: 'leave',
                child: Row(
                  children: [
                    Icon(Icons.exit_to_app),
                    SizedBox(width: 8),
                    Text('Leave Game'),
                  ],
                ),
              ),
            ],
          ),
        ],
      ),
      body: GameErrorHandler(
        child: Consumer2<GameProvider, AuthProvider>(
          builder: (context, gameProvider, authProvider, child) {
            final gameState = gameProvider.currentGame;
            if (gameState == null) {
              return const Center(child: CircularProgressIndicator());
            }

            return Stack(
              children: [
                Column(
                  children: [
                    _buildGameStatus(gameState, authProvider.currentUser?.id),
                    Padding(
                      padding: const EdgeInsets.symmetric(
                        horizontal: 16,
                        vertical: 8,
                      ),
                      child: ConnectionStatusIndicator(),
                    ),
                    if (gameState.restartRequested && !gameState.isLocked)
                      _buildRestartRequestBanner(
                        gameState,
                        authProvider.currentUser?.id,
                      ),
                    if (gameState.isPlayerDisconnected &&
                        !gameProvider.isPlayingWithBot &&
                        !gameState.isLocked)
                      _buildDisconnectionBanner(gameState),
                    GameTimer(
                      gameState: gameState,
                      currentUserId: authProvider.currentUser?.id,
                    ),
                    Expanded(
                      child: _showHistory
                          ? _buildHistoryView(gameState)
                          : _buildGameView(
                              gameState,
                              gameProvider,
                              authProvider.currentUser?.id,
                            ),
                    ),
                  ],
                ),
                GameStatusOverlay(),
              ],
            );
          },
        ),
      ),
    );
  }

  Widget _buildGameStatus(GameState gameState, String? currentUserId) {
    String statusText = '';
    Color statusColor = Colors.blue;

    switch (gameState.status) {
      case GameStatus.waiting:
        statusText = 'Waiting for opponent...';
        statusColor = Colors.orange;
        break;
      case GameStatus.active:
        if (gameState.restartRequested) {
          statusText = 'Restart requested...';
          statusColor = Colors.orange;
        } else {
          final isMyTurn =
              gameState.getPlayerSymbol(currentUserId ?? '') ==
              gameState.currentTurn;
          statusText = isMyTurn
              ? 'Your turn'
              : "${gameState.getCurrentPlayerUsername()}'s turn";
          statusColor = isMyTurn ? Colors.green : Colors.blue;
        }
        break;
      case GameStatus.finished:
        final result = gameState.result;
        final playerSymbol = gameState.getPlayerSymbol(currentUserId ?? '');

        if (result == GameResult.draw) {
          statusText = 'Draw!';
          statusColor = AppTheme.drawColor;
        } else if ((result == GameResult.player1Win &&
                playerSymbol == PlayerSymbol.x) ||
            (result == GameResult.player2Win &&
                playerSymbol == PlayerSymbol.o)) {
          statusText = 'You Win!';
          statusColor = AppTheme.winnerColor;
        } else {
          statusText = 'You Lose!';
          statusColor = AppTheme.loserColor;
        }
        break;
      case GameStatus.paused:
        statusText = 'Game paused';
        statusColor = Colors.orange;
        break;
    }

    return Container(
      width: double.infinity,
      padding: const EdgeInsets.all(16),
      color: statusColor.withOpacity(0.1),
      child: Text(
        statusText,
        style: TextStyle(
          fontSize: 18,
          fontWeight: FontWeight.bold,
          color: statusColor,
        ),
        textAlign: TextAlign.center,
      ),
    );
  }

  Widget _buildRestartRequestBanner(
    GameState gameState,
    String? currentUserId,
  ) {
    final isRequester = gameState.restartRequesterId == currentUserId;
    final timeLeft = gameState.restartRequestTime != null
        ? 30 -
              DateTime.now().difference(gameState.restartRequestTime!).inSeconds
        : 0;

    return Container(
      width: double.infinity,
      padding: const EdgeInsets.all(16),
      color: Colors.orange.withOpacity(0.1),
      child: Column(
        children: [
          Text(
            isRequester
                ? 'Waiting for opponent to respond...'
                : 'Opponent wants to restart the game',
            style: const TextStyle(fontSize: 16, fontWeight: FontWeight.bold),
            textAlign: TextAlign.center,
          ),
          const SizedBox(height: 8),
          Text(
            'Time left: ${timeLeft}s',
            style: TextStyle(
              color: Theme.of(context).textTheme.bodyMedium?.color,
            ),
          ),
          if (!isRequester)
            Padding(
              padding: const EdgeInsets.only(top: 12),
              child: Row(
                mainAxisAlignment: MainAxisAlignment.spaceEvenly,
                children: [
                  ElevatedButton(
                    onPressed: () => _respondToRestart(true),
                    style: ElevatedButton.styleFrom(
                      backgroundColor: Colors.green,
                      foregroundColor: Colors.white,
                    ),
                    child: const Text('Accept'),
                  ),
                  ElevatedButton(
                    onPressed: () => _respondToRestart(false),
                    style: ElevatedButton.styleFrom(
                      backgroundColor: Colors.red,
                      foregroundColor: Colors.white,
                    ),
                    child: const Text('Decline'),
                  ),
                ],
              ),
            ),
        ],
      ),
    );
  }

  Widget _buildDisconnectionBanner(GameState gameState) {
    final disconnectedUsername =
        gameState.disconnectedPlayerId == gameState.player1Id
        ? gameState.player1Username
        : gameState.player2Username;

    final timeLeft = gameState.disconnectionTime != null
        ? 120 -
              DateTime.now().difference(gameState.disconnectionTime!).inSeconds
        : 0;

    return Container(
      width: double.infinity,
      padding: const EdgeInsets.all(16),
      color: Colors.red.withOpacity(0.1),
      child: Column(
        children: [
          Text(
            '$disconnectedUsername disconnected',
            style: const TextStyle(
              fontSize: 16,
              fontWeight: FontWeight.bold,
              color: Colors.red,
            ),
            textAlign: TextAlign.center,
          ),
          const SizedBox(height: 4),
          Text(
            'Waiting for reconnection: ${timeLeft}s',
            style: TextStyle(
              color: Theme.of(context).textTheme.bodyMedium?.color,
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildGameView(
    GameState gameState,
    GameProvider gameProvider,
    String? currentUserId,
  ) {
    return GameBoard(
      gameState: gameState,
      onTileTap: (position) {
        String playerId = gameProvider.isPlayingWithBot
            ? gameState.player1Id
            : (currentUserId ?? '');

        final playerSymbol = gameState.getPlayerSymbol(playerId);

        if (playerSymbol == gameState.currentTurn &&
            gameState.status == GameStatus.active &&
            !gameState.restartRequested) {
          gameProvider.makeMove(position);
        }
      },
      isInteractive: !gameState.restartRequested,
    );
  }

  Widget _buildHistoryView(GameState gameState) {
    return Padding(
      padding: const EdgeInsets.all(16),
      child: MoveHistory(
        moves: gameState.moveHistory,
        player1Username: gameState.player1Username,
        player2Username: gameState.player2Username,
      ),
    );
  }

  void _requestRestart() {
    final gameProvider = Provider.of<GameProvider>(context, listen: false);
    gameProvider.requestRestart();
  }

  void _respondToRestart(bool accept) {
    final gameProvider = Provider.of<GameProvider>(context, listen: false);

    if (accept) {
      gameProvider.requestRestart();
    } else {
      gameProvider.declineRestart();
    }
  }

  void _leaveGame() {
    showDialog(
      context: context,
      builder: (context) => AlertDialog(
        title: const Text('Leave Game'),
        content: const Text(
          'Are you sure you want to leave this game? You will forfeit the match.',
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.of(context).pop(),
            child: const Text('Cancel'),
          ),
          TextButton(
            onPressed: () {
              Navigator.of(context).pop();
              final gameProvider = Provider.of<GameProvider>(
                context,
                listen: false,
              );
              gameProvider.leaveGame();
              Navigator.of(context).pushAndRemoveUntil(
                MaterialPageRoute(builder: (context) => const MainMenuScreen()),
                (route) => false,
              );
            },
            style: TextButton.styleFrom(foregroundColor: Colors.red),
            child: const Text('Leave'),
          ),
        ],
      ),
    );
  }
}