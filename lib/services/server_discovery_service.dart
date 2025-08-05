// ignore_for_file: unnecessary_brace_in_string_interps, avoid_print

import 'dart:io';
import 'package:flutter/foundation.dart';
import 'package:http/http.dart' as http;
import '../config/app_config.dart';

class ServerDiscoveryService {
  static String? _discoveredServerUrl;

  static Future<String> discoverServer() async {
    if (_discoveredServerUrl != null) {
      return _discoveredServerUrl!;
    }

    print('🔍 Searching for available server...');

    List<String> candidates = [];

    if (kIsWeb) {
      candidates = ['http://localhost:3000'];
    } else if (Platform.isAndroid) {
      candidates = ['http://10.0.2.2:3000', 'http://localhost:3000'];
    } else if (Platform.isIOS) {
      candidates = [
        'http://192.168.57.214:3000',
        'http://localhost:3000',
        'http://127.0.0.1:3000',
        'http://172.20.10.6:3000',
        'http://192.168.1.100:3000',
        'http://192.168.1.101:3000',
        'http://192.168.0.100:3000',
        'http://10.0.0.100:3000',
      ];
    } else {
      candidates = ['http://localhost:3000', 'http://127.0.0.1:3000'];
    }

    if (!kIsWeb && (Platform.isAndroid || Platform.isIOS)) {
      candidates.addAll([
        'http://192.168.57.214:3000',
        'http://192.168.1.100:3000',
        'http://192.168.0.100:3000',
        'http://10.0.0.100:3000',
      ]);
    }

    for (final url in candidates) {
      try {
        print('🔗 Trying: $url');
        final response = await http
            .get(Uri.parse('$url/api/health'))
            .timeout(const Duration(seconds: 2));

        if (response.statusCode == 200) {
          print('✅ Found server at: $url');
          _discoveredServerUrl = url;
          return url;
        }
      } catch (e) {
        print('❌ Failed to connect to: $url');
      }
    }

    print('⚠️ No server found, using default URL');
    final defaultUrl = AppConfig.baseUrl;
    _discoveredServerUrl = defaultUrl;
    return defaultUrl;
  }

  static String get currentServerUrl {
    return _discoveredServerUrl ?? AppConfig.baseUrl;
  }

  static String get apiUrl {
    return '${currentServerUrl}/api';
  }

  static String get wsUrl {
    return currentServerUrl.replaceFirst('http', 'ws');
  }

  static void reset() {
    _discoveredServerUrl = null;
  }

  static Future<bool> isCurrentServerAvailable() async {
    try {
      final response = await http
          .get(Uri.parse('$apiUrl/health'))
          .timeout(const Duration(seconds: 3));

      return response.statusCode == 200;
    } catch (e) {
      return false;
    }
  }
}
