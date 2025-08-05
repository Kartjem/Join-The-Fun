import 'package:flutter/material.dart';
import 'package:provider/provider.dart';
import '../providers/auth_provider.dart';
import '../providers/game_provider.dart';
import 'find_opponent_screen.dart';
import 'invitations_screen.dart';
import 'login_screen.dart';

class MainMenuScreen extends StatefulWidget {
  const MainMenuScreen({super.key});

  @override
  State<MainMenuScreen> createState() => _MainMenuScreenState();
}

class _MainMenuScreenState extends State<MainMenuScreen> {
  GameProvider? _gameProvider;
  bool _hasNavigatedToGame = false;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addPostFrameCallback((_) {
      _gameProvider = Provider.of<GameProvider>(context, listen: false);
      _gameProvider?.initializeConnection();
      _gameProvider?.getInvitations();

      // Слушаем изменения в GameProvider для автоматического перехода на игру
      _gameProvider?.addListener(_handleGameStateChange);
    });
  }

  void _handleGameStateChange() {
    final gameProvider = _gameProvider;

    // Если игра создалась и мы на главном экране, переходим на экран игры
    if (gameProvider?.currentGame != null && mounted && !_hasNavigatedToGame) {
      _hasNavigatedToGame = true;
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (mounted) {
          Navigator.of(context).pushReplacementNamed('/game');
        }
      });
    }

    // Сбрасываем флаг, если игра закончилась или игрок вышел
    if (gameProvider?.currentGame == null) {
      _hasNavigatedToGame = false;
    }
  }

  @override
  void dispose() {
    _gameProvider?.removeListener(_handleGameStateChange);
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(
        title: const Text('Tic Tac Toe'),
        automaticallyImplyLeading: false,
        actions: [
          Consumer<AuthProvider>(
            builder: (context, authProvider, child) {
              return PopupMenuButton<String>(
                onSelected: (value) async {
                  if (value == 'logout') {
                    await authProvider.logout();
                    if (mounted) {
                      Navigator.of(context).pushReplacement(
                        MaterialPageRoute(
                          builder: (context) => const LoginScreen(),
                        ),
                      );
                    }
                  }
                },
                itemBuilder: (context) => [
                  PopupMenuItem(
                    value: 'profile',
                    child: Row(
                      children: [
                        const Icon(Icons.person),
                        const SizedBox(width: 8),
                        Text(authProvider.currentUser?.username ?? 'Profile'),
                      ],
                    ),
                  ),
                  const PopupMenuItem(
                    value: 'logout',
                    child: Row(
                      children: [
                        Icon(Icons.logout),
                        SizedBox(width: 8),
                        Text('Logout'),
                      ],
                    ),
                  ),
                ],
              );
            },
          ),
        ],
      ),
      body: Consumer<GameProvider>(
        builder: (context, gameProvider, child) {
          return SafeArea(
            child: Padding(
              padding: const EdgeInsets.all(24),
              child: Column(
                mainAxisAlignment: MainAxisAlignment.center,
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  Icon(
                    Icons.games,
                    size: 100,
                    color: Theme.of(context).primaryColor,
                  ),
                  const SizedBox(height: 32),
                  Text(
                    'Welcome to Tic Tac Toe!',
                    style: Theme.of(context).textTheme.headlineMedium?.copyWith(
                      fontWeight: FontWeight.bold,
                    ),
                    textAlign: TextAlign.center,
                  ),
                  const SizedBox(height: 8),
                  Consumer<AuthProvider>(
                    builder: (context, authProvider, child) {
                      return Text(
                        'Hello, ${authProvider.currentUser?.username ?? 'Player'}!',
                        style: Theme.of(context).textTheme.bodyLarge?.copyWith(
                          color: Theme.of(context).textTheme.bodyMedium?.color,
                        ),
                        textAlign: TextAlign.center,
                      );
                    },
                  ),
                  const SizedBox(height: 64),
                  _buildMenuButton(context, 'Find Opponent', Icons.search, () {
                    Navigator.push(
                      context,
                      MaterialPageRoute(
                        builder: (context) => const FindOpponentScreen(),
                      ),
                    );
                  }),
                  const SizedBox(height: 16),
                  _buildMenuButton(
                    context,
                    'Play vs Bot',
                    Icons.smart_toy,
                    () => _showGameDurationDialog(context, true),
                  ),
                  const SizedBox(height: 16),
                  Consumer<GameProvider>(
                    builder: (context, gameProvider, child) {
                      final pendingInvitations = gameProvider.invitations
                          .where((inv) => inv.status.index == 0)
                          .length;

                      return _buildMenuButton(
                        context,
                        'Invitations${pendingInvitations > 0 ? ' ($pendingInvitations)' : ''}',
                        Icons.mail,
                        () {
                          Navigator.push(
                            context,
                            MaterialPageRoute(
                              builder: (context) => const InvitationsScreen(),
                            ),
                          );
                        },
                        badge: pendingInvitations > 0,
                      );
                    },
                  ),
                  const SizedBox(height: 32),
                  Consumer<GameProvider>(
                    builder: (context, gameProvider, child) {
                      if (gameProvider.errorMessage != null) {
                        WidgetsBinding.instance.addPostFrameCallback((_) {
                          ScaffoldMessenger.of(context).showSnackBar(
                            SnackBar(
                              content: Text(gameProvider.errorMessage!),
                              backgroundColor: Colors.red,
                            ),
                          );
                          gameProvider.clearError();
                        });
                      }
                      return const SizedBox.shrink();
                    },
                  ),
                ],
              ),
            ),
          );
        },
      ),
    );
  }

  Widget _buildMenuButton(
    BuildContext context,
    String title,
    IconData icon,
    VoidCallback onPressed, {
    bool badge = false,
  }) {
    return ElevatedButton(
      onPressed: onPressed,
      style: ElevatedButton.styleFrom(
        padding: const EdgeInsets.symmetric(vertical: 16),
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
      ),
      child: Row(
        mainAxisAlignment: MainAxisAlignment.center,
        children: [
          Stack(
            children: [
              Icon(icon, size: 24),
              if (badge)
                Positioned(
                  right: -2,
                  top: -2,
                  child: Container(
                    width: 8,
                    height: 8,
                    decoration: const BoxDecoration(
                      color: Colors.red,
                      shape: BoxShape.circle,
                    ),
                  ),
                ),
            ],
          ),
          const SizedBox(width: 12),
          Text(
            title,
            style: const TextStyle(fontSize: 16, fontWeight: FontWeight.bold),
          ),
        ],
      ),
    );
  }

  void _showGameDurationDialog(BuildContext context, bool isBot) {
    showDialog(
      context: context,
      builder: (context) => AlertDialog(
        title: Text('Select Game Duration'),
        content: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            _buildDurationButton(context, 5, isBot),
            const SizedBox(height: 8),
            _buildDurationButton(context, 10, isBot),
            const SizedBox(height: 8),
            _buildDurationButton(context, 15, isBot),
          ],
        ),
      ),
    );
  }

  Widget _buildDurationButton(BuildContext context, int minutes, bool isBot) {
    return SizedBox(
      width: double.infinity,
      child: ElevatedButton(
        onPressed: () {
          Navigator.of(context).pop();
          if (isBot) {
            final gameProvider = Provider.of<GameProvider>(
              context,
              listen: false,
            );
            gameProvider.startBotGame(minutes);
            // Навигация будет обработана через listener _handleGameStateChange
          }
        },
        child: Text('$minutes Minutes'),
      ),
    );
  }
}
