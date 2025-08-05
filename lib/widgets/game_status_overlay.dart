import 'package:flutter/material.dart';
import 'package:provider/provider.dart';
import '../providers/game_provider.dart';
import '../models/game_state.dart';

class GameStatusOverlay extends StatefulWidget {
  const GameStatusOverlay({super.key});

  @override
  State<GameStatusOverlay> createState() => _GameStatusOverlayState();
}

class _GameStatusOverlayState extends State<GameStatusOverlay>
    with TickerProviderStateMixin {
  late AnimationController _pulseController;
  late Animation<double> _pulseAnimation;

  @override
  void initState() {
    super.initState();
    _pulseController = AnimationController(
      duration: const Duration(seconds: 1),
      vsync: this,
    );
    _pulseAnimation = Tween<double>(begin: 1.0, end: 1.1).animate(
      CurvedAnimation(parent: _pulseController, curve: Curves.easeInOut),
    );
    _pulseController.repeat(reverse: true);
  }

  @override
  void dispose() {
    _pulseController.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return Consumer<GameProvider>(
      builder: (context, gameProvider, child) {
        final game = gameProvider.currentGame;
        if (game == null) return const SizedBox.shrink();

        if (game.isLocked) {
          return _buildLockedOverlay(context, game);
        }

        if (game.hasPendingRestartRequest) {
          return _buildRestartRequestOverlay(context, game, gameProvider);
        }

        if (game.hasDisconnectedPlayer) {
          return _buildDisconnectionOverlay(context, game);
        }

        return const SizedBox.shrink();
      },
    );
  }

  Widget _buildLockedOverlay(BuildContext context, GameState game) {
    return Container(
      color: Colors.black.withOpacity(0.7),
      child: Center(
        child: AnimatedBuilder(
          animation: _pulseAnimation,
          builder: (context, child) {
            return Transform.scale(
              scale: _pulseAnimation.value,
              child: Card(
                margin: const EdgeInsets.all(32),
                child: Padding(
                  padding: const EdgeInsets.all(24),
                  child: Column(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      const Icon(
                        Icons.lock_outline,
                        size: 64,
                        color: Colors.orange,
                      ),
                      const SizedBox(height: 16),
                      Text(
                        'Game Locked',
                        style: Theme.of(context).textTheme.headlineSmall,
                        textAlign: TextAlign.center,
                      ),
                      const SizedBox(height: 8),
                      Text(
                        _getLockReasonText(game.lockReason),
                        style: Theme.of(context).textTheme.bodyLarge,
                        textAlign: TextAlign.center,
                      ),
                      if (game.lockExpiry != null) ...[
                        const SizedBox(height: 16),
                        StreamBuilder(
                          stream: Stream.periodic(const Duration(seconds: 1)),
                          builder: (context, snapshot) {
                            final remaining = game.lockExpiry!
                                .difference(DateTime.now())
                                .inSeconds;
                            if (remaining <= 0) {
                              return const Text('Unlocking...');
                            }
                            return Text(
                              'Unlocks in: ${remaining}s',
                              style: Theme.of(context).textTheme.bodyMedium,
                            );
                          },
                        ),
                      ],
                    ],
                  ),
                ),
              ),
            );
          },
        ),
      ),
    );
  }

  Widget _buildRestartRequestOverlay(
    BuildContext context,
    GameState game,
    GameProvider gameProvider,
  ) {
    return Container(
      color: Colors.black.withOpacity(0.7),
      child: Center(
        child: Card(
          margin: const EdgeInsets.all(32),
          child: Padding(
            padding: const EdgeInsets.all(24),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                const Icon(Icons.refresh, size: 64, color: Colors.blue),
                const SizedBox(height: 16),
                Text(
                  'Restart Request',
                  style: Theme.of(context).textTheme.headlineSmall,
                  textAlign: TextAlign.center,
                ),
                const SizedBox(height: 8),
                Text(
                  'Your opponent wants to restart the game',
                  style: Theme.of(context).textTheme.bodyLarge,
                  textAlign: TextAlign.center,
                ),
                const SizedBox(height: 16),
                StreamBuilder(
                  stream: Stream.periodic(const Duration(seconds: 1)),
                  builder: (context, snapshot) {
                    final remaining = game.restartTimeRemaining ~/ 1000;
                    if (remaining <= 0) {
                      return const Text('Request expired');
                    }
                    return Text(
                      'Time remaining: ${remaining}s',
                      style: Theme.of(context).textTheme.bodyMedium?.copyWith(
                        color: Colors.orange,
                        fontWeight: FontWeight.bold,
                      ),
                    );
                  },
                ),
                const SizedBox(height: 24),
                Row(
                  mainAxisAlignment: MainAxisAlignment.spaceEvenly,
                  children: [
                    ElevatedButton.icon(
                      onPressed: gameProvider.isLoading
                          ? null
                          : () => gameProvider.declineRestart(),
                      icon: const Icon(Icons.close),
                      label: const Text('Decline'),
                      style: ElevatedButton.styleFrom(
                        backgroundColor: Colors.red,
                        foregroundColor: Colors.white,
                      ),
                    ),
                    ElevatedButton.icon(
                      onPressed: gameProvider.isLoading
                          ? null
                          : () => gameProvider.requestRestart(),
                      icon: const Icon(Icons.check),
                      label: const Text('Accept'),
                      style: ElevatedButton.styleFrom(
                        backgroundColor: Colors.green,
                        foregroundColor: Colors.white,
                      ),
                    ),
                  ],
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }

  Widget _buildDisconnectionOverlay(BuildContext context, GameState game) {
    return Container(
      color: Colors.black.withOpacity(0.7),
      child: Center(
        child: Card(
          margin: const EdgeInsets.all(32),
          child: Padding(
            padding: const EdgeInsets.all(24),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                const Icon(Icons.wifi_off, size: 64, color: Colors.red),
                const SizedBox(height: 16),
                Text(
                  'Player Disconnected',
                  style: Theme.of(context).textTheme.headlineSmall,
                  textAlign: TextAlign.center,
                ),
                const SizedBox(height: 8),
                Text(
                  'Waiting for opponent to reconnect...',
                  style: Theme.of(context).textTheme.bodyLarge,
                  textAlign: TextAlign.center,
                ),
                const SizedBox(height: 16),
                StreamBuilder(
                  stream: Stream.periodic(const Duration(seconds: 1)),
                  builder: (context, snapshot) {
                    final remaining = game.disconnectionTimeRemaining ~/ 1000;
                    if (remaining <= 0) {
                      return const Text('You win! Opponent did not reconnect.');
                    }
                    final minutes = remaining ~/ 60;
                    final seconds = remaining % 60;
                    return Column(
                      children: [
                        Text(
                          'Auto-win in: ${minutes}:${seconds.toString().padLeft(2, '0')}',
                          style: Theme.of(context).textTheme.bodyMedium
                              ?.copyWith(
                                color: Colors.orange,
                                fontWeight: FontWeight.bold,
                              ),
                        ),
                        const SizedBox(height: 8),
                        LinearProgressIndicator(
                          value: remaining / (2 * 60),
                          backgroundColor: Colors.grey.shade300,
                          valueColor: AlwaysStoppedAnimation<Color>(
                            remaining > 60 ? Colors.green : Colors.red,
                          ),
                        ),
                      ],
                    );
                  },
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }

  String _getLockReasonText(String? reason) {
    switch (reason) {
      case 'restart_request':
        return 'Processing restart request...';
      case 'disconnection':
        return 'Handling player disconnection...';
      case 'error_recovery':
        return 'Recovering from error...';
      default:
        return 'Game is temporarily locked';
    }
  }
}
