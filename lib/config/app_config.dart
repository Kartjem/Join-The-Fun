// ignore_for_file: avoid_print, empty_catches

import 'dart:io';
import 'package:flutter/foundation.dart';

class AppConfig {
  static String get baseUrl {
    if (kIsWeb) {
      return 'http://localhost:3000';
    } else if (Platform.isIOS || Platform.isAndroid) {
      return _getMobileUrl();
    } else {
      return 'http://localhost:3000';
    }
  }
  
  static String get apiUrl => '$baseUrl/api';
  static String get wsUrl => baseUrl.replaceFirst('http', 'ws');
  
  static String _getMobileUrl() {
    try {
      if (Platform.isAndroid) {
        return 'http://10.0.2.2:3000';
      }
      
      if (Platform.isIOS) {
        return 'http://localhost:3000';
      }
    } catch (e) {
      print('Error determining mobile URL: $e');
    }
    
    return 'http://localhost:3000';
  }
  
  static String? _overrideUrl;
  
  static void setCustomUrl(String url) {
    _overrideUrl = url;
  }
  
  static String get actualBaseUrl => _overrideUrl ?? baseUrl;
  static String get actualApiUrl => '$actualBaseUrl/api';
  static String get actualWsUrl => actualBaseUrl.replaceFirst('http', 'ws');
  
  static Future<bool> isServerAvailable() async {
    try {
      final client = HttpClient();
      final request = await client.getUrl(Uri.parse('$actualApiUrl/health'));
      request.headers.set('connection', 'close');
      final response = await request.close();
      client.close();
      return response.statusCode == 200;
    } catch (e) {
      return false;
    }
  }
  
  static Future<String?> findAvailableServer() async {
    final candidates = [
      'http://localhost:3000',
      'http://10.0.2.2:3000',
      'http://127.0.0.1:3000',
    ];
    
    for (final url in candidates) {
      try {
        final client = HttpClient();
        client.connectionTimeout = const Duration(seconds: 2);
        final request = await client.getUrl(Uri.parse('$url/api/health'));
        request.headers.set('connection', 'close');
        final response = await request.close();
        client.close();
        
        if (response.statusCode == 200) {
          print('✅ Found server at: $url');
          return url;
        }
      } catch (e) {
      }
    }
    
    print('❌ No available server found');
    return null;
  }
}
