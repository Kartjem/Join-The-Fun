// ignore_for_file: avoid_print

import 'package:http/http.dart' as http;
import 'auth_service.dart';
import 'server_discovery_service.dart';

class ApiClient {
  final AuthService _authService;

  ApiClient(this._authService);

  Future<http.Response> get(
    String endpoint, {
    Map<String, String>? headers,
  }) async {
    return _makeRequest('GET', endpoint, headers: headers);
  }

  Future<http.Response> post(
    String endpoint, {
    Map<String, String>? headers,
    Object? body,
  }) async {
    return _makeRequest('POST', endpoint, headers: headers, body: body);
  }

  Future<http.Response> put(
    String endpoint, {
    Map<String, String>? headers,
    Object? body,
  }) async {
    return _makeRequest('PUT', endpoint, headers: headers, body: body);
  }

  Future<http.Response> delete(
    String endpoint, {
    Map<String, String>? headers,
  }) async {
    return _makeRequest('DELETE', endpoint, headers: headers);
  }

  Future<http.Response> _makeRequest(
    String method,
    String endpoint, {
    Map<String, String>? headers,
    Object? body,
  }) async {
    final allHeaders = <String, String>{
      'Content-Type': 'application/json',
      ..._authService.authHeaders,
      ...?headers,
    };

    final uri = Uri.parse('${ServerDiscoveryService.apiUrl}$endpoint');
    print('ApiClient: Making $method request to $uri');

    http.Response response;

    try {
      switch (method) {
        case 'GET':
          response = await http.get(uri, headers: allHeaders);
          break;
        case 'POST':
          response = await http.post(uri, headers: allHeaders, body: body);
          break;
        case 'PUT':
          response = await http.put(uri, headers: allHeaders, body: body);
          break;
        case 'DELETE':
          response = await http.delete(uri, headers: allHeaders);
          break;
        default:
          throw Exception('Unsupported HTTP method: $method');
      }

      print('ApiClient: Response status: ${response.statusCode}');

      if (response.statusCode == 401 || response.statusCode == 403) {
        print('ApiClient: Auth error detected, attempting token refresh');

        if (await _authService.handleAuthError()) {
          print('ApiClient: Token refreshed, retrying request');

          final newHeaders = <String, String>{
            'Content-Type': 'application/json',
            ..._authService.authHeaders,
            ...?headers,
          };

          switch (method) {
            case 'GET':
              response = await http.get(uri, headers: newHeaders);
              break;
            case 'POST':
              response = await http.post(uri, headers: newHeaders, body: body);
              break;
            case 'PUT':
              response = await http.put(uri, headers: newHeaders, body: body);
              break;
            case 'DELETE':
              response = await http.delete(uri, headers: newHeaders);
              break;
          }

          print('ApiClient: Retry response status: ${response.statusCode}');
        } else {
          print('ApiClient: Token refresh failed');
        }
      }

      return response;
    } catch (e) {
      print('ApiClient: Request failed: $e');
      rethrow;
    }
  }
}
