// ignore_for_file: avoid_print

import 'package:flutter/foundation.dart';
import '../models/user.dart';
import '../services/auth_service.dart';

class AuthProvider extends ChangeNotifier {
  final AuthService _authService = AuthService();

  bool _isLoading = false;
  String? _errorMessage;

  bool get isLoading => _isLoading;
  String? get errorMessage => _errorMessage;
  bool get isAuthenticated => _authService.isAuthenticated;
  User? get currentUser => _authService.currentUser;

  AuthService get authService => _authService;

  Future<void> initialize() async {
    _setLoading(true);
    try {
      await _authService.initialize();
      notifyListeners();
    } catch (e) {
      _setError('Failed to initialize authentication');
    } finally {
      _setLoading(false);
    }
  }

  Future<bool> register({
    required String email,
    required String username,
    required String password,
  }) async {
    _setLoading(true);
    _clearError();

    try {
      final result = await _authService.register(
        email: email,
        username: username,
        password: password,
      );

      if (result['success']) {
        return true;
      } else {
        _setError(result['message']);
        return false;
      }
    } catch (e) {
      _setError('Registration failed');
      return false;
    } finally {
      _setLoading(false);
    }
  }

  Future<bool> login({required String email, required String password}) async {
    _setLoading(true);
    _clearError();

    try {
      print('AuthProvider: Starting login for $email');
      final result = await _authService.login(email: email, password: password);

      print('AuthProvider: Login result: $result');
      print('AuthProvider: Is authenticated: ${_authService.isAuthenticated}');
      print('AuthProvider: Current user: ${_authService.currentUser}');

      if (result['success']) {
        notifyListeners();
        print('AuthProvider: Login successful, notified listeners');
        return true;
      } else {
        _setError(result['message']);
        print('AuthProvider: Login failed: ${result['message']}');
        return false;
      }
    } catch (e) {
      print('AuthProvider: Login exception: $e');
      _setError('Login failed');
      return false;
    } finally {
      _setLoading(false);
    }
  }

  Future<void> logout() async {
    _setLoading(true);
    try {
      await _authService.logout();
      notifyListeners();
    } catch (e) {
      _setError('Logout failed');
    } finally {
      _setLoading(false);
    }
  }

  Future<bool> verifyEmail(String token) async {
    _setLoading(true);
    _clearError();

    try {
      final result = await _authService.verifyEmail(token);

      if (result['success']) {
        notifyListeners();
        return true;
      } else {
        _setError(result['message']);
        return false;
      }
    } catch (e) {
      _setError('Email verification failed');
      return false;
    } finally {
      _setLoading(false);
    }
  }

  Future<bool> resendEmailVerification() async {
    _setLoading(true);
    _clearError();

    try {
      final result = await _authService.resendEmailVerification();

      if (result['success']) {
        return true;
      } else {
        _setError(result['message']);
        return false;
      }
    } catch (e) {
      _setError('Failed to send verification email');
      return false;
    } finally {
      _setLoading(false);
    }
  }

  Future<bool> isEmailVerified() async {
    try {
      return await _authService.isEmailVerified();
    } catch (e) {
      return false;
    }
  }

  Future<bool> requestPasswordReset(String email) async {
    _setLoading(true);
    _clearError();

    try {
      final result = await _authService.requestPasswordReset(email);

      if (result['success']) {
        return true;
      } else {
        _setError(result['message']);
        return false;
      }
    } catch (e) {
      _setError('Password reset request failed');
      return false;
    } finally {
      _setLoading(false);
    }
  }

  void _setLoading(bool loading) {
    _isLoading = loading;
    notifyListeners();
  }

  void _setError(String error) {
    _errorMessage = error;
    notifyListeners();
  }

  void _clearError() {
    _errorMessage = null;
    notifyListeners();
  }

  void clearError() {
    _clearError();
  }
}
