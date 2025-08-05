// ignore_for_file: avoid_print

import 'package:flutter/material.dart';
import 'package:provider/provider.dart';
import 'package:firebase_core/firebase_core.dart';
import 'firebase_options.dart';
import 'providers/auth_provider.dart';
import 'providers/game_provider.dart';
import 'screens/splash_screen.dart';
import 'screens/game_screen.dart';
import 'screens/main_menu_screen.dart';
import 'screens/login_screen.dart';
import 'screens/find_opponent_screen.dart';
import 'screens/invitations_screen.dart';
import 'utils/theme.dart';

void main() async {
  WidgetsFlutterBinding.ensureInitialized();

  try {
    await Firebase.initializeApp(
      options: DefaultFirebaseOptions.currentPlatform,
    );
    print('Firebase initialized successfully');
  } catch (e) {
    print('Firebase initialization failed: $e');
  }

  runApp(const MyApp());
}

class MyApp extends StatelessWidget {
  const MyApp({super.key});

  @override
  Widget build(BuildContext context) {
    return MultiProvider(
      providers: [
        ChangeNotifierProvider(create: (_) => AuthProvider()),
        ChangeNotifierProxyProvider<AuthProvider, GameProvider>(
          create: (context) {
            final authProvider = context.read<AuthProvider>();
            return GameProvider(authProvider);
          },
          update: (_, authProvider, gameProvider) =>
              gameProvider ?? GameProvider(authProvider),
        ),
      ],
      child: MaterialApp(
        title: 'Multiplayer Tic Tac Toe',
        theme: AppTheme.lightTheme,
        darkTheme: AppTheme.darkTheme,
        themeMode: ThemeMode.system,
        home: const SplashScreen(),
        debugShowCheckedModeBanner: false,
        routes: {
          '/login': (context) => const LoginScreen(),
          '/main': (context) => const MainMenuScreen(),
          '/game': (context) => const GameScreen(),
          '/find-opponent': (context) => const FindOpponentScreen(),
          '/invitations': (context) => const InvitationsScreen(),
        },
      ),
    );
  }
}
