import 'package:flutter/material.dart';
import 'package:provider/provider.dart';
import '../providers/game_provider.dart';

class ErrorRecoveryDialog extends StatelessWidget {
  final String errorMessage;
  final VoidCallback? onRetry;
  final VoidCallback? onGoToLobby;

  const ErrorRecoveryDialog({
    super.key,
    required this.errorMessage,
    this.onRetry,
    this.onGoToLobby,
  });

  @override
  Widget build(BuildContext context) {
    return AlertDialog(
      title: Row(
        children: [
          Icon(Icons.error_outline, color: Colors.red, size: 28),
          const SizedBox(width: 8),
          const Text('Game Error'),
        ],
      ),
      content: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(errorMessage, style: Theme.of(context).textTheme.bodyLarge),
          const SizedBox(height: 16),
          Text(
            'What would you like to do?',
            style: Theme.of(
              context,
            ).textTheme.bodyMedium?.copyWith(fontWeight: FontWeight.bold),
          ),
        ],
      ),
      actions: [
        TextButton.icon(
          onPressed: onGoToLobby ?? () => Navigator.of(context).pop('lobby'),
          icon: const Icon(Icons.home),
          label: const Text('Go to Lobby'),
          style: TextButton.styleFrom(foregroundColor: Colors.orange),
        ),
        const SizedBox(width: 8),
        ElevatedButton.icon(
          onPressed: onRetry ?? () => Navigator.of(context).pop('retry'),
          icon: const Icon(Icons.refresh),
          label: const Text('Try Again'),
          style: ElevatedButton.styleFrom(
            backgroundColor: Colors.blue,
            foregroundColor: Colors.white,
          ),
        ),
      ],
    );
  }

  static Future<String?> show({
    required BuildContext context,
    required String errorMessage,
    VoidCallback? onRetry,
    VoidCallback? onGoToLobby,
  }) {
    return showDialog<String>(
      context: context,
      barrierDismissible: false,
      builder: (context) => ErrorRecoveryDialog(
        errorMessage: errorMessage,
        onRetry: onRetry,
        onGoToLobby: onGoToLobby,
      ),
    );
  }
}

class GameErrorHandler extends StatefulWidget {
  final Widget child;

  const GameErrorHandler({super.key, required this.child});

  @override
  State<GameErrorHandler> createState() => _GameErrorHandlerState();
}

class _GameErrorHandlerState extends State<GameErrorHandler> {
  String? _lastError;

  @override
  Widget build(BuildContext context) {
    return Consumer<GameProvider>(
      builder: (context, gameProvider, child) {
        final currentError = gameProvider.errorMessage;

        if (currentError != null && currentError != _lastError) {
          _lastError = currentError;
          WidgetsBinding.instance.addPostFrameCallback((_) {
            _showErrorDialog(context, gameProvider, currentError);
          });
        } else if (currentError == null) {
          _lastError = null;
        }

        return widget.child;
      },
    );
  }

  void _showErrorDialog(
    BuildContext context,
    GameProvider gameProvider,
    String errorMessage,
  ) async {
    final result = await ErrorRecoveryDialog.show(
      context: context,
      errorMessage: errorMessage,
    );

    if (result == 'retry') {
      await gameProvider.recoverFromError(errorType: 'non-critical');
    } else if (result == 'lobby') {
      await gameProvider.recoverFromError(errorType: 'critical');
      if (context.mounted) {
        Navigator.of(
          context,
        ).pushNamedAndRemoveUntil('/lobby', (route) => false);
      }
    }
  }
}

class CriticalErrorScreen extends StatefulWidget {
  final String errorMessage;

  const CriticalErrorScreen({super.key, required this.errorMessage});

  @override
  State<CriticalErrorScreen> createState() => _CriticalErrorScreenState();
}

class _CriticalErrorScreenState extends State<CriticalErrorScreen>
    with TickerProviderStateMixin {
  late AnimationController _controller;
  late Animation<double> _fadeAnimation;
  int _countdown = 5;

  @override
  void initState() {
    super.initState();
    _controller = AnimationController(
      duration: const Duration(seconds: 2),
      vsync: this,
    );
    _fadeAnimation = Tween<double>(
      begin: 0.0,
      end: 1.0,
    ).animate(CurvedAnimation(parent: _controller, curve: Curves.easeIn));
    _controller.forward();
    _startCountdown();
  }

  void _startCountdown() {
    Future.delayed(const Duration(seconds: 1), () {
      if (mounted) {
        setState(() {
          _countdown--;
        });
        if (_countdown > 0) {
          _startCountdown();
        } else {
          Navigator.of(
            context,
          ).pushNamedAndRemoveUntil('/lobby', (route) => false);
        }
      }
    });
  }

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: Colors.red.shade50,
      body: FadeTransition(
        opacity: _fadeAnimation,
        child: Center(
          child: Padding(
            padding: const EdgeInsets.all(32),
            child: Column(
              mainAxisAlignment: MainAxisAlignment.center,
              children: [
                Icon(Icons.error_outline, size: 100, color: Colors.red),
                const SizedBox(height: 24),
                Text(
                  'Critical Error',
                  style: Theme.of(context).textTheme.headlineMedium?.copyWith(
                    color: Colors.red,
                    fontWeight: FontWeight.bold,
                  ),
                  textAlign: TextAlign.center,
                ),
                const SizedBox(height: 16),
                Text(
                  widget.errorMessage,
                  style: Theme.of(context).textTheme.bodyLarge,
                  textAlign: TextAlign.center,
                ),
                const SizedBox(height: 32),
                Card(
                  child: Padding(
                    padding: const EdgeInsets.all(16),
                    child: Column(
                      children: [
                        Text(
                          'Redirecting to lobby in:',
                          style: Theme.of(context).textTheme.bodyMedium,
                        ),
                        const SizedBox(height: 8),
                        Text(
                          '$_countdown',
                          style: Theme.of(context).textTheme.headlineLarge
                              ?.copyWith(
                                color: Colors.orange,
                                fontWeight: FontWeight.bold,
                              ),
                        ),
                      ],
                    ),
                  ),
                ),
                const SizedBox(height: 24),
                ElevatedButton.icon(
                  onPressed: () {
                    Navigator.of(
                      context,
                    ).pushNamedAndRemoveUntil('/lobby', (route) => false);
                  },
                  icon: const Icon(Icons.home),
                  label: const Text('Go to Lobby Now'),
                  style: ElevatedButton.styleFrom(
                    backgroundColor: Colors.blue,
                    foregroundColor: Colors.white,
                    padding: const EdgeInsets.symmetric(
                      horizontal: 24,
                      vertical: 12,
                    ),
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}
