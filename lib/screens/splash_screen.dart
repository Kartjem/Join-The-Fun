import 'package:flutter/material.dart';
import 'package:provider/provider.dart';
import '../providers/auth_provider.dart';
import '../services/server_discovery_service.dart';
import 'login_screen.dart';
import 'main_menu_screen.dart';
import 'email_verification_screen.dart';

class SplashScreen extends StatefulWidget {
  const SplashScreen({super.key});

  @override
  State<SplashScreen> createState() => _SplashScreenState();
}

class _SplashScreenState extends State<SplashScreen> {
  String _statusMessage = 'Initializing...';
  bool _hasError = false;

  @override
  void initState() {
    super.initState();
    _initializeApp();
  }

  Future<void> _initializeApp() async {
    try {
      setState(() {
        _statusMessage = '🔍 Searching for server...';
      });

      final serverUrl = await ServerDiscoveryService.discoverServer();

      setState(() {
        _statusMessage =
            '✅ Server found at: ${serverUrl.replaceAll('http://', '')}';
      });

      await Future.delayed(const Duration(milliseconds: 800));

      setState(() {
        _statusMessage = '🔐 Checking authentication...';
      });

      final authProvider = Provider.of<AuthProvider>(context, listen: false);
      await authProvider.initialize();

      await Future.delayed(const Duration(milliseconds: 500));

      if (!mounted) return;

      if (authProvider.isAuthenticated) {
        final isEmailVerified = await authProvider.isEmailVerified();
        if (isEmailVerified) {
          Navigator.pushReplacement(
            context,
            MaterialPageRoute(builder: (context) => const MainMenuScreen()),
          );
        } else {
          Navigator.pushReplacement(
            context,
            MaterialPageRoute(
              builder: (context) => const EmailVerificationScreen(),
            ),
          );
        }
      } else {
        Navigator.pushReplacement(
          context,
          MaterialPageRoute(builder: (context) => const LoginScreen()),
        );
      }
    } catch (e) {
      setState(() {
        _statusMessage = '❌ Error: ${e.toString()}';
        _hasError = true;
      });
    }
  }

  Future<void> _retry() async {
    setState(() {
      _hasError = false;
      _statusMessage = 'Retrying...';
    });
    ServerDiscoveryService.reset();
    await _initializeApp();
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: Theme.of(context).primaryColor,
      body: Center(
        child: Column(
          mainAxisAlignment: MainAxisAlignment.center,
          children: [
            Icon(Icons.games, size: 100, color: Colors.white),
            const SizedBox(height: 24),
            const Text(
              'Tic Tac Toe',
              style: TextStyle(
                fontSize: 32,
                fontWeight: FontWeight.bold,
                color: Colors.white,
              ),
            ),
            const SizedBox(height: 8),
            const Text(
              'Multiplayer Edition',
              style: TextStyle(fontSize: 18, color: Colors.white70),
            ),
            const SizedBox(height: 48),
            const CircularProgressIndicator(
              valueColor: AlwaysStoppedAnimation<Color>(Colors.white),
            ),
          ],
        ),
      ),
    );
  }
}
