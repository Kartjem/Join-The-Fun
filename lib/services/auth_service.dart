// ignore_for_file: avoid_print, unused_import, unused_element

import 'dart:convert';
import 'package:http/http.dart' as http;
import 'package:flutter_secure_storage/flutter_secure_storage.dart';
import 'package:firebase_auth/firebase_auth.dart' as firebase_auth;
import '../models/user.dart';
import '../config/app_config.dart';
import 'server_discovery_service.dart';
import 'firebase_auth_service.dart';

class AuthService {
  static const FlutterSecureStorage _storage = FlutterSecureStorage();

  String? _token;
  User? _currentUser;

  User? get currentUser => _currentUser;
  bool get isAuthenticated =>
      _currentUser != null &&
      FirebaseAuthService.getCurrentUser()?.emailVerified == true;

  Future<void> initialize() async {
    await ServerDiscoveryService.discoverServer();

    // Проверяем Firebase Auth состояние
    final firebaseUser = FirebaseAuthService.getCurrentUser();
    if (firebaseUser != null && firebaseUser.emailVerified) {
      print(
        'AuthService: Firebase user found and verified, syncing with backend...',
      );
      // Пользователь авторизован в Firebase, синхронизируем с нашим сервером
      await _syncWithFirebaseUser(firebaseUser);
    } else {
      print('AuthService: No Firebase user or not verified');
      // Очищаем локальные данные если нет Firebase пользователя
      _token = null;
      _currentUser = null;
      await _storage.deleteAll();
    }
  }

  // Синхронизация с Firebase пользователем
  Future<void> _syncWithFirebaseUser(firebase_auth.User firebaseUser) async {
    try {
      print(
        'AuthService: Starting sync with Firebase user: ${firebaseUser.email}',
      );

      // Получаем Firebase ID token
      final idToken = await firebaseUser.getIdToken();
      print('AuthService: Got Firebase ID token');

      // Отправляем на наш сервер для создания/получения пользователя
      final response = await http.post(
        Uri.parse('${ServerDiscoveryService.apiUrl}/auth/firebase'),
        headers: {'Content-Type': 'application/json'},
        body: json.encode({
          'firebaseToken': idToken,
          'email': firebaseUser.email,
          'username':
              firebaseUser.displayName ?? firebaseUser.email?.split('@')[0],
        }),
      );

      print(
        'AuthService: Firebase sync response status: ${response.statusCode}',
      );
      print('AuthService: Firebase sync response body: ${response.body}');

      if (response.statusCode == 200) {
        final data = json.decode(response.body);
        _token = data['token'];
        _currentUser = User.fromJson(data['user']);

        await _storage.write(key: 'auth_token', value: _token);
        await _storage.write(
          key: 'user_data',
          value: json.encode(_currentUser!.toJson()),
        );

        print(
          'AuthService: Successfully synced user: ${_currentUser?.username}',
        );
        print('AuthService: Token available: ${_token != null}');
      } else {
        print(
          'AuthService: Failed to sync with backend: ${response.statusCode}',
        );
      }
    } catch (e) {
      print('AuthService: Error syncing with Firebase user: $e');
    }
  }

  Future<Map<String, dynamic>> register({
    required String email,
    required String username,
    required String password,
  }) async {
    try {
      // Используем Firebase для регистрации
      final result = await FirebaseAuthService.registerWithEmail(
        email: email,
        password: password,
      );

      return result;
    } catch (e) {
      return {'success': false, 'message': 'Registration failed'};
    }
  }

  Future<Map<String, dynamic>> login({
    required String email,
    required String password,
  }) async {
    try {
      // Используем Firebase для входа
      final result = await FirebaseAuthService.signInWithEmail(
        email: email,
        password: password,
      );

      if (result['success']) {
        final firebaseUser = result['user'] as firebase_auth.User?;
        if (firebaseUser != null && firebaseUser.emailVerified) {
          // Синхронизируем с нашим сервером
          await _syncWithFirebaseUser(firebaseUser);
          return {'success': true, 'user': _currentUser};
        } else {
          return {
            'success': false,
            'message': 'Please verify your email before logging in',
          };
        }
      }

      return result;
    } catch (e) {
      return {'success': false, 'message': 'Login failed'};
    }
  }

  Future<void> logout() async {
    _token = null;
    _currentUser = null;
    await _storage.deleteAll();
    await FirebaseAuthService.signOut();
  }

  Future<Map<String, dynamic>> verifyEmail(String token) async {
    final isVerified = await FirebaseAuthService.isEmailVerified();
    if (isVerified) {
      final firebaseUser = FirebaseAuthService.getCurrentUser();
      if (firebaseUser != null) {
        await _syncWithFirebaseUser(firebaseUser);
        return {'success': true, 'message': 'Email verified successfully'};
      }
    }
    return {'success': false, 'message': 'Email not verified'};
  }

  Future<Map<String, dynamic>> resendEmailVerification() async {
    return await FirebaseAuthService.resendEmailVerification();
  }

  Future<Map<String, dynamic>> requestPasswordReset(String email) async {
    return await FirebaseAuthService.resetPassword(email);
  }


  Future<void> _loadCurrentUser() async {
    final userData = await _storage.read(key: 'user_data');
    if (userData != null) {
      _currentUser = User.fromJson(json.decode(userData));
    }
  }

  Map<String, String> get authHeaders {
    return {
      'Content-Type': 'application/json',
      'Authorization': 'Bearer $_token',
    };
  }

  String? get token => _token;

  Future<bool> isEmailVerified() async {
    return await FirebaseAuthService.isEmailVerified();
  }

  Future<String?> getFirebaseIdToken() async {
    return await FirebaseAuthService.getIdToken();
  }

  Future<bool> refreshTokenIfNeeded() async {
    try {
      final firebaseUser = FirebaseAuthService.getCurrentUser();
      if (firebaseUser == null) {
        print('AuthService: No Firebase user, clearing local data');
        _token = null;
        _currentUser = null;
        await _storage.deleteAll();
        return false;
      }

      if (!firebaseUser.emailVerified) {
        print('AuthService: Email not verified');
        return false;
      }

      final idToken = await firebaseUser.getIdToken(
        true,
      );
      print('AuthService: Refreshed Firebase ID token');

      if (_token != idToken) {
        print('AuthService: Token changed, syncing with backend');
        await _syncWithFirebaseUser(firebaseUser);
      }

      return _token != null && _currentUser != null;
    } catch (e) {
      print('AuthService: Error refreshing token: $e');
      return false;
    }
  }

  Future<bool> handleAuthError() async {
    print('AuthService: Handling auth error, attempting token refresh');

    if (await refreshTokenIfNeeded()) {
      return true;
    }

    print('AuthService: Token refresh failed, logging out');
    await logout();
    return false;
  }
}
