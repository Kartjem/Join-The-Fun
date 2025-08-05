// ignore_for_file: avoid_print, unused_import, empty_catches

import 'dart:convert';
import 'package:http/http.dart' as http;
import '../models/user.dart';
import '../config/app_config.dart';
import 'auth_service.dart';
import 'server_discovery_service.dart';

class UserService {
  final AuthService _authService;

  UserService(this._authService);

  Future<List<User>> searchUsers(String query) async {
    try {
      print('UserService: Searching users with query: "$query"');
      print('UserService: Auth headers: ${_authService.authHeaders}');
      print('UserService: API URL: ${ServerDiscoveryService.apiUrl}');

      final response = await http.get(
        Uri.parse(
          '${ServerDiscoveryService.apiUrl}/users/search?query=${Uri.encodeComponent(query)}',
        ),
        headers: _authService.authHeaders,
      );

      print('UserService: Response status: ${response.statusCode}');
      print('UserService: Response body: ${response.body}');

      if (response.statusCode == 200) {
        final data = json.decode(response.body);
        return (data['users'] as List)
            .map((userJson) => User.fromJson(userJson))
            .toList();
      } else {
        throw Exception(
          'Failed to search users: ${response.statusCode} - ${response.body}',
        );
      }
    } catch (e) {
      print('UserService: Error searching users: $e');
      throw Exception('Network error occurred: $e');
    }
  }

  Future<User?> getUserById(String userId) async {
    try {
      final response = await http.get(
        Uri.parse('${ServerDiscoveryService.apiUrl}/users/$userId'),
        headers: _authService.authHeaders,
      );

      if (response.statusCode == 200) {
        final data = json.decode(response.body);
        return User.fromJson(data['user']);
      } else {
        return null;
      }
    } catch (e) {
      return null;
    }
  }

  Future<List<User>> getOnlineUsers() async {
    try {
      final response = await http.get(
        Uri.parse('${ServerDiscoveryService.apiUrl}/users/online'),
        headers: _authService.authHeaders,
      );

      if (response.statusCode == 200) {
        final data = json.decode(response.body);
        return (data['users'] as List)
            .map((userJson) => User.fromJson(userJson))
            .toList();
      } else {
        throw Exception('Failed to get online users');
      }
    } catch (e) {
      throw Exception('Network error occurred');
    }
  }

  Future<void> updateOnlineStatus(bool isOnline) async {
    try {
      await http.put(
        Uri.parse('${ServerDiscoveryService.apiUrl}/users/status'),
        headers: _authService.authHeaders,
        body: json.encode({'isOnline': isOnline}),
      );
    } catch (e) {}
  }
}
