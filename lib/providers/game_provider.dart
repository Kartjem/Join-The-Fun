// ignore_for_file: avoid_print

import 'dart:async';
import 'dart:convert';
import 'package:flutter/foundation.dart';
import '../models/game_state.dart';
import '../models/game_invitation.dart';
import '../models/user.dart';
import '../services/websocket_service.dart';
import '../services/game_bot.dart';
import '../services/api_client.dart';
import 'auth_provider.dart';

class GameProvider extends ChangeNotifier {
  final AuthProvider _authProvider;
  late final ApiClient _apiClient;
  WebSocketService? _webSocketService;

  GameState? _currentGame;
  List<GameInvitation> _invitations = [];
  Timer? _gameTimer;
  Timer? _botMoveTimer;

  bool _isLoading = false;
  String? _errorMessage;

  GameState? get currentGame => _currentGame;
  List<GameInvitation> get invitations => _invitations;
  bool get isLoading => _isLoading;
  String? get errorMessage => _errorMessage;
  bool get isInGame => _currentGame != null;
  bool get isPlayingWithBot => _currentGame?.player2Id == GameBot.botId;

  GameProvider(this._authProvider) {
    _apiClient = ApiClient(_authProvider.authService);
  }

  void _setupWebSocketListeners() {
    _webSocketService?.gameStateStream.listen((gameState) {
      _currentGame = gameState;
      notifyListeners();
    });

    _webSocketService?.invitationStream.listen((invitation) {
      final index = _invitations.indexWhere((inv) => inv.id == invitation.id);
      if (index != -1) {
        _invitations[index] = invitation;
      } else {
        _invitations.add(invitation);
      }
      notifyListeners();
    });

    _webSocketService?.invitationsListStream.listen((invitations) {
      _invitations = invitations;
      notifyListeners();
    });

    _webSocketService?.errorStream.listen((error) {
      _setError(error['message'] ?? 'An error occurred');
    });

    _webSocketService?.gameStartedStream.listen((gameState) {
      _currentGame = gameState;
      _ensureTimerStarted();
      notifyListeners();
    });
  }

  Future<void> initializeConnection() async {
    _webSocketService = WebSocketService(_authProvider.authService);
    _setupWebSocketListeners();
    await _webSocketService?.connect();
  }

  void makeMove(int position) async {
    if (_currentGame == null ||
        _currentGame!.status != GameStatus.active ||
        _currentGame!.board[position] != null) {
      return;
    }

    if (isPlayingWithBot) {
      _makeBotGameMove(position);
    } else {
      _makeMultiplayerMove(position);
    }
  }

  void _makeMultiplayerMove(int position) async {
    try {
      _setLoading(true);
      _webSocketService?.makeMove(_currentGame!.id, position);
    } catch (e) {
      _setError('Failed to make move: $e');
    } finally {
      _setLoading(false);
    }
  }

  Future<void> loadGameState(String gameId) async {
    if (gameId.startsWith('bot_game_')) {
      return;
    }

    try {
      _setLoading(true);
      _webSocketService?.joinGame(gameId);
      clearError();
    } catch (e) {
      _setError('Failed to load game: $e');
    } finally {
      _setLoading(false);
    }
  }

  Future<void> requestRestart() async {
    if (_currentGame == null) return;

    if (_currentGame!.id.startsWith('bot_game_')) {
      _restartBotGame();
      return;
    }

    try {
      _setLoading(true);

      final response = await _apiClient.post(
        '/games/${_currentGame!.id}/restart',
      );

      if (response.statusCode == 200) {
        final data = jsonDecode(response.body);
        if (data['game'] != null) {
          _currentGame = GameState.fromJson(data['game']);
        }
        clearError();
      } else {
        final error = jsonDecode(response.body);
        _setError(error['message'] ?? 'Failed to request restart');
      }
    } catch (e) {
      _setError('Failed to request restart: $e');
    } finally {
      _setLoading(false);
    }
  }

  Future<void> declineRestart() async {
    if (_currentGame == null) return;

    try {
      _setLoading(true);

      final response = await _apiClient.post(
        '/games/${_currentGame!.id}/restart/decline',
      );

      if (response.statusCode == 200) {
        clearError();
        await loadGameState(_currentGame!.id);
      } else {
        final error = jsonDecode(response.body);
        _setError(error['message'] ?? 'Failed to decline restart');
      }
    } catch (e) {
      _setError('Failed to decline restart: $e');
    } finally {
      _setLoading(false);
    }
  }

  Future<void> recoverFromError({required String errorType}) async {
    if (_currentGame == null) return;

    if (_currentGame!.id.startsWith('bot_game_')) {
      clearError();
      return;
    }

    try {
      _setLoading(true);

      final response = await _apiClient.post(
        '/games/${_currentGame!.id}/recover',
        body: jsonEncode({'errorType': errorType}),
      );

      if (response.statusCode == 200) {
        final data = jsonDecode(response.body);
        if (data['game'] != null) {
          _currentGame = GameState.fromJson(data['game']);
        } else if (data['redirectTo'] == 'lobby') {
          _currentGame = null;
        }
        clearError();
      } else {
        final error = jsonDecode(response.body);
        _setError(error['message'] ?? 'Failed to recover from error');
      }
    } catch (e) {
      _setError('Failed to recover from error: $e');
    } finally {
      _setLoading(false);
    }
  }

  void _makeBotGameMove(int position) {
    if (_currentGame == null) return;

    final currentPlayerId = _currentGame!.player1Id;
    final playerSymbol = _currentGame!.getPlayerSymbol(currentPlayerId);

    if (playerSymbol != _currentGame!.currentTurn) {
      return;
    }

    _currentGame = GameBot.makeMove(_currentGame!, position);
    notifyListeners();

    if (_currentGame!.status == GameStatus.active &&
        _currentGame!.currentTurn == PlayerSymbol.o) {
      _botMoveTimer = Timer(const Duration(milliseconds: 1000), () {
        final botMove = GameBot.getBotMove(_currentGame!);
        if (botMove != null) {
          _currentGame = GameBot.makeMove(_currentGame!, botMove.position);
          notifyListeners();
        }
      });
    }
  }

  void sendInvitation({
    required String toUserId,
    required int gameDurationMinutes,
  }) async {
    try {
      _webSocketService?.sendInvitation(
        toUserId: toUserId,
        gameDurationMinutes: gameDurationMinutes,
      );
    } catch (e) {
      _setError('Failed to send invitation: $e');
    }
  }

  Future<void> respondToInvitation({
    required String invitationId,
    required bool accept,
  }) async {
    try {
      _webSocketService?.respondToInvitation(
        invitationId: invitationId,
        accept: accept,
      );
    } catch (e) {
      _setError('Failed to respond to invitation: $e');
    }
  }

  void requestGameRestart() {
    if (_currentGame != null) {
      if (isPlayingWithBot) {
        _restartBotGame();
      } else {
        _webSocketService?.requestGameRestart(_currentGame!.id);
      }
    }
  }

  void _restartBotGame() {
    if (_currentGame != null) {
      _stopGameTimer();
      _currentGame = GameBot.createBotGame(
        playerId: _currentGame!.player1Id,
        playerUsername: _currentGame!.player1Username ?? 'Guest Player',
        gameDurationMinutes: _currentGame!.gameDurationMinutes,
      );
      _startGameTimer();
      notifyListeners();
    }
  }

  void respondToRestartRequest({required String gameId, required bool accept}) {
    _webSocketService?.respondToRestartRequest(gameId: gameId, accept: accept);
  }

  void startBotGame(int gameDurationMinutes) {
    User? user = _authProvider.currentUser;
    if (user == null) {
      user = User(
        id: 'temp_user_${DateTime.now().millisecondsSinceEpoch}',
        email: 'temp@example.com',
        username: 'Guest Player',
        isOnline: true,
        lastSeen: DateTime.now(),
      );
    }
    _currentGame = GameBot.createBotGame(
      playerId: user.id,
      playerUsername: user.username,
      gameDurationMinutes: gameDurationMinutes,
    );
    _ensureTimerStarted();
    notifyListeners();
  }

  void leaveGame() {
    if (_currentGame != null) {
      if (!isPlayingWithBot) {
        _webSocketService?.leaveGame(_currentGame!.id);
      }
      _currentGame = null;
      _stopGameTimer();
      notifyListeners();
    }
  }

  void getInvitations() async {
    try {
      _webSocketService?.getInvitations();
    } catch (e) {
      _setError('Failed to get invitations: $e');
    }
  }

  void _ensureTimerStarted() {
    if (isPlayingWithBot &&
        _gameTimer == null &&
        _currentGame != null &&
        _currentGame!.status == GameStatus.active) {
      _startGameTimer();
    }
  }

  void _startGameTimer() {
    _stopGameTimer();

    if (_currentGame?.status == GameStatus.active) {
      _gameTimer = Timer.periodic(const Duration(seconds: 1), (timer) {
        if (_currentGame == null || _currentGame!.status != GameStatus.active) {
          timer.cancel();
          return;
        }

        if (_currentGame!.currentTurn == PlayerSymbol.x) {
          final newTime = _currentGame!.player1RemainingTime - 1;
          if (newTime <= 0) {
            _handleTimeUp(PlayerSymbol.x);
            return;
          }
          _currentGame = _currentGame!.copyWith(player1RemainingTime: newTime);
        } else {
          final newTime = _currentGame!.player2RemainingTime - 1;
          if (newTime <= 0) {
            _handleTimeUp(PlayerSymbol.o);
            return;
          }
          _currentGame = _currentGame!.copyWith(player2RemainingTime: newTime);
        }

        notifyListeners();
      });
    }
  }

  void _handleTimeUp(PlayerSymbol timedOutPlayer) {
    if (_currentGame != null) {
      _currentGame = _currentGame!.copyWith(
        status: GameStatus.finished,
        result: timedOutPlayer == PlayerSymbol.x
            ? GameResult.player2Win
            : GameResult.player1Win,
      );
      _stopGameTimer();
      notifyListeners();
    }
  }

  void _stopGameTimer() {
    if (_gameTimer != null) {
      _gameTimer?.cancel();
      _gameTimer = null;
    }
    if (_botMoveTimer != null) {
      _botMoveTimer?.cancel();
      _botMoveTimer = null;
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

  void clearError() {
    _errorMessage = null;
    notifyListeners();
  }

  bool isPlayerConnected(String playerId) {
    return _currentGame?.isPlayerConnected(playerId) ?? true;
  }

  bool get isGameLocked => _currentGame?.isLocked ?? false;
  String? get lockReason => _currentGame?.lockReason;
  DateTime? get lockExpiry => _currentGame?.lockExpiry;

  bool get hasRestartRequest => _currentGame?.hasRestartRequest ?? false;
  bool get hasPendingRestartRequest =>
      _currentGame?.hasPendingRestartRequest ?? false;
  int get restartTimeRemaining => _currentGame?.restartTimeRemaining ?? 0;

  bool get hasDisconnectedPlayer =>
      _currentGame?.hasDisconnectedPlayer ?? false;
  int get disconnectionTimeRemaining =>
      _currentGame?.disconnectionTimeRemaining ?? 0;

  @override
  void dispose() {
    _stopGameTimer();
    _webSocketService?.dispose();
    super.dispose();
  }
}