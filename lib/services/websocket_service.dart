import 'dart:convert';
import 'dart:async';
import 'package:socket_io_client/socket_io_client.dart' as IO;
import '../models/game_state.dart';
import '../models/game_invitation.dart';
import '../config/app_config.dart';
import '../services/server_discovery_service.dart';
import 'auth_service.dart';

enum WebSocketConnectionStatus {
  disconnected,
  connecting,
  connected,
  reconnecting,
}

class WebSocketService {
  IO.Socket? _socket;
  Timer? _reconnectTimer;

  final AuthService _authService;

  WebSocketConnectionStatus _status = WebSocketConnectionStatus.disconnected;
  WebSocketConnectionStatus get status => _status;

  final StreamController<WebSocketConnectionStatus> _statusController =
      StreamController.broadcast();
  Stream<WebSocketConnectionStatus> get statusStream =>
      _statusController.stream;

  final StreamController<GameState> _gameStateController =
      StreamController.broadcast();
  Stream<GameState> get gameStateStream => _gameStateController.stream;

  final StreamController<GameInvitation> _invitationController =
      StreamController.broadcast();
  Stream<GameInvitation> get invitationStream => _invitationController.stream;

  final StreamController<Map<String, dynamic>> _errorController =
      StreamController.broadcast();
  Stream<Map<String, dynamic>> get errorStream => _errorController.stream;

  final StreamController<List<GameInvitation>> _invitationsListController =
      StreamController.broadcast();
  Stream<List<GameInvitation>> get invitationsListStream =>
      _invitationsListController.stream;

  final StreamController<GameState> _gameStartedController =
      StreamController.broadcast();
  Stream<GameState> get gameStartedStream => _gameStartedController.stream;

  WebSocketService(this._authService);

  Future<void> connect() async {
    if (_status == WebSocketConnectionStatus.connected ||
        _status == WebSocketConnectionStatus.connecting) {
      return;
    }

    _setStatus(WebSocketConnectionStatus.connecting);

    try {
      final token = _authService.token;
      if (token == null) {
        throw Exception('No authentication token');
      }

      final serverUrl = ServerDiscoveryService.currentServerUrl;

      _socket = IO.io(
        serverUrl,
        IO.OptionBuilder()
            .setTransports(['websocket'])
            .setAuth({'token': token})
            .enableAutoConnect()
            .setTimeout(10000)
            .build(),
      );

      _setupEventListeners();
    } catch (e) {
      _setStatus(WebSocketConnectionStatus.disconnected);
      _scheduleReconnect();
    }
  }

  void _setupEventListeners() {
    if (_socket == null) return;

    _socket!.onConnect((_) {
      _setStatus(WebSocketConnectionStatus.connected);
      getInvitations();
    });

    _socket!.onDisconnect((_) {
      _setStatus(WebSocketConnectionStatus.disconnected);
      _scheduleReconnect();
    });

    _socket!.onConnectError((error) {
      _setStatus(WebSocketConnectionStatus.disconnected);
      _scheduleReconnect();
    });

    _socket!.onError((error) {
      _errorController.add({'error': error.toString()});
    });

    _socket!.on('game_state', (data) {
      try {
        final gameState = GameState.fromWebSocketJson(data);
        _gameStateController.add(gameState);
      } catch (e) {}
    });

    _socket!.on('gameState', (data) {
      try {
        final gameState = GameState.fromJson(data);
        _gameStateController.add(gameState);
      } catch (e) {}
    });

    _socket!.on('game_started', (data) {
      try {
        final gameState = GameState.fromWebSocketJson(data);
        _gameStartedController.add(gameState);
      } catch (e) {}
    });

    _socket!.on('game_updated', (data) {
      try {
        final gameState = GameState.fromJson(data);
        _gameStateController.add(gameState);
      } catch (e) {}
    });

    _socket!.on('invitation_received', (data) {
      try {
        final invitation = GameInvitation.fromJson(data);
        _invitationController.add(invitation);
      } catch (e) {}
    });

    _socket!.on('invitation_updated', (data) {
      try {
        final invitation = GameInvitation.fromJson(data);
        _invitationController.add(invitation);
        getInvitations();
      } catch (e) {}
    });

    _socket!.on('invitations_list', (data) {
      try {
        final invitations = (data as List)
            .map((e) => GameInvitation.fromJson(e))
            .toList();
        _invitationsListController.add(invitations);
      } catch (e) {}
    });

    _socket!.on('error', (data) {
      _errorController.add(
        data is Map<String, dynamic> ? data : {'error': data.toString()},
      );
    });
  }

  void disconnect() {
    _reconnectTimer?.cancel();
    _socket?.disconnect();
    _socket?.dispose();
    _socket = null;
    _setStatus(WebSocketConnectionStatus.disconnected);
  }

  void _setStatus(WebSocketConnectionStatus newStatus) {
    if (_status != newStatus) {
      _status = newStatus;
      _statusController.add(_status);
    }
  }

  void _scheduleReconnect() {
    if (_status == WebSocketConnectionStatus.reconnecting) return;

    _setStatus(WebSocketConnectionStatus.reconnecting);
    _reconnectTimer?.cancel();
    _reconnectTimer = Timer(const Duration(seconds: 3), () {
      if (_authService.isAuthenticated) {
        connect();
      }
    });
  }

  void makeMove(String gameId, int position) {
    _socket?.emit('make_move', {'gameId': gameId, 'position': position});
  }

  void sendInvitation({
    required String toUserId,
    required int gameDurationMinutes,
  }) {
    _socket?.emit('send_invitation', {
      'toUserId': toUserId,
      'gameDurationMinutes': gameDurationMinutes,
    });
  }

  void respondToInvitation({
    required String invitationId,
    required bool accept,
  }) {
    _socket?.emit('respond_invitation', {
      'invitationId': invitationId,
      'accept': accept,
    });
  }

  void requestGameRestart(String gameId) {
    _socket?.emit('request_restart', {'gameId': gameId});
  }

  void respondToRestartRequest({required String gameId, required bool accept}) {
    _socket?.emit('respond_restart', {'gameId': gameId, 'accept': accept});
  }

  void joinGame(String gameId) {
    _socket?.emit('join_game', {'gameId': gameId});
  }

  void leaveGame(String gameId) {
    _socket?.emit('leave_game', {'gameId': gameId});
  }

  void getInvitations() {
    _socket?.emit('get_invitations');
  }

  void dispose() {
    disconnect();
    _statusController.close();
    _gameStateController.close();
    _invitationController.close();
    _errorController.close();
    _invitationsListController.close();
    _gameStartedController.close();
  }
}