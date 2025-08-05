import 'dart:math' as math;

enum GameStatus { waiting, active, finished, paused }

enum GameResult { none, player1Win, player2Win, draw, forfeit }

enum PlayerSymbol { x, o }

class GameMove {
  final int position;
  final PlayerSymbol symbol;
  final DateTime timestamp;
  final String playerId;

  GameMove({
    required this.position,
    required this.symbol,
    required this.timestamp,
    required this.playerId,
  });

  factory GameMove.fromJson(Map<String, dynamic> json) {
    return GameMove(
      position: json['position'],
      symbol: PlayerSymbol.values[json['symbol']],
      timestamp: DateTime.parse(json['timestamp']),
      playerId: json['playerId'],
    );
  }

  factory GameMove.fromWebSocketJson(Map<String, dynamic> json) {
    return GameMove(
      position: json['position'],
      symbol: json['symbol'] == 'x' ? PlayerSymbol.x : PlayerSymbol.o,
      timestamp: json['timestamp'] != null
          ? DateTime.parse(json['timestamp'])
          : DateTime.now(),
      playerId: json['playerId'] ?? json['playerUsername'] ?? '',
    );
  }

  Map<String, dynamic> toJson() {
    return {
      'position': position,
      'symbol': symbol.index,
      'timestamp': timestamp.toIso8601String(),
      'playerId': playerId,
    };
  }
}

class GameState {
  final String id;
  final String player1Id;
  final String player2Id;
  final String? player1Username;
  final String? player2Username;
  final List<PlayerSymbol?> board;
  final PlayerSymbol currentTurn;
  final GameStatus status;
  final GameResult result;
  final List<GameMove> moveHistory;
  final int gameDurationMinutes;
  final int player1RemainingTime;
  final int player2RemainingTime;
  final DateTime? lastMoveTime;
  final String? disconnectedPlayerId;
  final DateTime? disconnectionTime;
  final bool restartRequested;
  final String? restartRequesterId;
  final DateTime? restartRequestTime;
  final DateTime createdAt;

  final bool isLocked;
  final String? lockReason;
  final DateTime? lockExpiry;
  final Map<String, dynamic>? connectionStatus;
  final DateTime? player1RestartRequest;
  final DateTime? player2RestartRequest;
  final DateTime? restartRequestExpiry;

  GameState({
    required this.id,
    required this.player1Id,
    required this.player2Id,
    this.player1Username,
    this.player2Username,
    required this.board,
    required this.currentTurn,
    required this.status,
    this.result = GameResult.none,
    required this.moveHistory,
    required this.gameDurationMinutes,
    required this.player1RemainingTime,
    required this.player2RemainingTime,
    this.lastMoveTime,
    this.disconnectedPlayerId,
    this.disconnectionTime,
    this.restartRequested = false,
    this.restartRequesterId,
    this.restartRequestTime,
    required this.createdAt,
    this.isLocked = false,
    this.lockReason,
    this.lockExpiry,
    this.connectionStatus,
    this.player1RestartRequest,
    this.player2RestartRequest,
    this.restartRequestExpiry,
  });

  factory GameState.fromJson(Map<String, dynamic> json) {
    return GameState(
      id: json['id'],
      player1Id: json['player1Id'],
      player2Id: json['player2Id'],
      player1Username: json['player1Username'],
      player2Username: json['player2Username'],
      board: (json['board'] as List).map((e) {
        if (e == null) return null;
        if (e == 'x') return PlayerSymbol.x;
        if (e == 'o') return PlayerSymbol.o;
        return null;
      }).toList(),
      currentTurn: json['currentTurn'] == 'x' ? PlayerSymbol.x : PlayerSymbol.o,
      status: _parseGameStatus(json['status']),
      result: _parseGameResult(json['result']),
      moveHistory: (json['moveHistory'] as List? ?? [])
          .map((e) => GameMove.fromWebSocketJson(e))
          .toList(),
      gameDurationMinutes: json['gameDurationMinutes'] ?? 10,
      player1RemainingTime: json['player1RemainingTime'] ?? 600,
      player2RemainingTime: json['player2RemainingTime'] ?? 600,
      lastMoveTime: json['lastMoveTime'] != null
          ? DateTime.parse(json['lastMoveTime'])
          : null,
      disconnectedPlayerId: json['disconnectedPlayerId'],
      disconnectionTime: json['disconnectionTime'] != null
          ? DateTime.parse(json['disconnectionTime'])
          : null,
      restartRequested: json['restartRequested'] ?? false,
      restartRequesterId: json['restartRequesterId'],
      restartRequestTime: json['restartRequestTime'] != null
          ? DateTime.parse(json['restartRequestTime'])
          : null,
      createdAt: json['createdAt'] != null
          ? DateTime.parse(json['createdAt'])
          : DateTime.now(),
      isLocked: json['isLocked'] ?? false,
      lockReason: json['lockReason'],
      lockExpiry: json['lockExpiry'] != null
          ? DateTime.parse(json['lockExpiry'])
          : null,
      connectionStatus: json['connectionStatus'],
      player1RestartRequest: json['player1RestartRequest'] != null
          ? DateTime.parse(json['player1RestartRequest'])
          : null,
      player2RestartRequest: json['player2RestartRequest'] != null
          ? DateTime.parse(json['player2RestartRequest'])
          : null,
      restartRequestExpiry: json['restartRequestExpiry'] != null
          ? DateTime.parse(json['restartRequestExpiry'])
          : null,
    );
  }

  factory GameState.fromWebSocketJson(Map<String, dynamic> json) {
    return GameState(
      id: json['id'],
      player1Id: json['player1Id'],
      player2Id: json['player2Id'],
      player1Username: json['player1Username'],
      player2Username: json['player2Username'],
      board: (json['board'] as List).map((e) {
        if (e == null) return null;
        if (e == 'x') return PlayerSymbol.x;
        if (e == 'o') return PlayerSymbol.o;
        return null;
      }).toList(),
      currentTurn: json['currentTurn'] == 'x' ? PlayerSymbol.x : PlayerSymbol.o,
      status: _parseGameStatus(json['status']),
      result: _parseGameResult(json['result']),
      moveHistory: (json['moveHistory'] as List? ?? [])
          .map((e) => GameMove.fromWebSocketJson(e))
          .toList(),
      gameDurationMinutes: json['gameDurationMinutes'] ?? 10,
      player1RemainingTime: json['player1RemainingTime'] ?? 600,
      player2RemainingTime: json['player2RemainingTime'] ?? 600,
      lastMoveTime: json['lastMoveTime'] != null
          ? DateTime.parse(json['lastMoveTime'])
          : null,
      disconnectedPlayerId: json['disconnectedPlayerId'],
      disconnectionTime: json['disconnectionTime'] != null
          ? DateTime.parse(json['disconnectionTime'])
          : null,
      restartRequested: json['restartRequested'] ?? false,
      restartRequesterId: json['restartRequesterId'],
      restartRequestTime: json['restartRequestTime'] != null
          ? DateTime.parse(json['restartRequestTime'])
          : null,
      createdAt: json['createdAt'] != null
          ? DateTime.parse(json['createdAt'])
          : DateTime.now(),
      isLocked: json['isLocked'] ?? false,
      lockReason: json['lockReason'],
      lockExpiry: json['lockExpiry'] != null
          ? DateTime.parse(json['lockExpiry'])
          : null,
      connectionStatus: json['connectionStatus'],
      player1RestartRequest: json['player1RestartRequest'] != null
          ? DateTime.parse(json['player1RestartRequest'])
          : null,
      player2RestartRequest: json['player2RestartRequest'] != null
          ? DateTime.parse(json['player2RestartRequest'])
          : null,
      restartRequestExpiry: json['restartRequestExpiry'] != null
          ? DateTime.parse(json['restartRequestExpiry'])
          : null,
    );
  }

  static GameStatus _parseGameStatus(String? status) {
    switch (status) {
      case 'waiting':
        return GameStatus.waiting;
      case 'active':
        return GameStatus.active;
      case 'finished':
        return GameStatus.finished;
      case 'paused':
        return GameStatus.paused;
      default:
        return GameStatus.waiting;
    }
  }

  static GameResult _parseGameResult(String? result) {
    switch (result) {
      case 'player1_win':
        return GameResult.player1Win;
      case 'player2_win':
        return GameResult.player2Win;
      case 'draw':
        return GameResult.draw;
      case 'forfeit':
        return GameResult.forfeit;
      default:
        return GameResult.none;
    }
  }

  Map<String, dynamic> toJson() {
    return {
      'id': id,
      'player1Id': player1Id,
      'player2Id': player2Id,
      'player1Username': player1Username,
      'player2Username': player2Username,
      'board': board.map((e) => e?.index).toList(),
      'currentTurn': currentTurn.index,
      'status': status.name,
      'result': result.name,
      'gameDurationMinutes': gameDurationMinutes,
      'player1RemainingTime': player1RemainingTime,
      'player2RemainingTime': player2RemainingTime,
      'lastMoveTime': lastMoveTime?.toIso8601String(),
      'disconnectedPlayerId': disconnectedPlayerId,
      'disconnectionTime': disconnectionTime?.toIso8601String(),
      'restartRequested': restartRequested,
      'restartRequesterId': restartRequesterId,
      'restartRequestTime': restartRequestTime?.toIso8601String(),
      'createdAt': createdAt.toIso8601String(),
      'isLocked': isLocked,
      'lockReason': lockReason,
      'lockExpiry': lockExpiry?.toIso8601String(),
      'connectionStatus': connectionStatus,
      'player1RestartRequest': player1RestartRequest?.toIso8601String(),
      'player2RestartRequest': player2RestartRequest?.toIso8601String(),
      'restartRequestExpiry': restartRequestExpiry?.toIso8601String(),
      'moveHistory': moveHistory.map((e) => e.toJson()).toList(),
    };
  }

  GameState copyWith({
    String? id,
    String? player1Id,
    String? player2Id,
    String? player1Username,
    String? player2Username,
    List<PlayerSymbol?>? board,
    PlayerSymbol? currentTurn,
    GameStatus? status,
    GameResult? result,
    List<GameMove>? moveHistory,
    int? gameDurationMinutes,
    int? player1RemainingTime,
    int? player2RemainingTime,
    DateTime? lastMoveTime,
    String? disconnectedPlayerId,
    DateTime? disconnectionTime,
    bool? restartRequested,
    String? restartRequesterId,
    DateTime? restartRequestTime,
    DateTime? createdAt,
    bool? isLocked,
    String? lockReason,
    DateTime? lockExpiry,
    Map<String, dynamic>? connectionStatus,
    DateTime? player1RestartRequest,
    DateTime? player2RestartRequest,
    DateTime? restartRequestExpiry,
  }) {
    return GameState(
      id: id ?? this.id,
      player1Id: player1Id ?? this.player1Id,
      player2Id: player2Id ?? this.player2Id,
      player1Username: player1Username ?? this.player1Username,
      player2Username: player2Username ?? this.player2Username,
      board: board ?? this.board,
      currentTurn: currentTurn ?? this.currentTurn,
      status: status ?? this.status,
      result: result ?? this.result,
      moveHistory: moveHistory ?? this.moveHistory,
      gameDurationMinutes: gameDurationMinutes ?? this.gameDurationMinutes,
      player1RemainingTime: player1RemainingTime ?? this.player1RemainingTime,
      player2RemainingTime: player2RemainingTime ?? this.player2RemainingTime,
      lastMoveTime: lastMoveTime ?? this.lastMoveTime,
      disconnectedPlayerId: disconnectedPlayerId ?? this.disconnectedPlayerId,
      disconnectionTime: disconnectionTime ?? this.disconnectionTime,
      restartRequested: restartRequested ?? this.restartRequested,
      restartRequesterId: restartRequesterId ?? this.restartRequesterId,
      restartRequestTime: restartRequestTime ?? this.restartRequestTime,
      createdAt: createdAt ?? this.createdAt,
      isLocked: isLocked ?? this.isLocked,
      lockReason: lockReason ?? this.lockReason,
      lockExpiry: lockExpiry ?? this.lockExpiry,
      connectionStatus: connectionStatus ?? this.connectionStatus,
      player1RestartRequest:
          player1RestartRequest ?? this.player1RestartRequest,
      player2RestartRequest:
          player2RestartRequest ?? this.player2RestartRequest,
      restartRequestExpiry: restartRequestExpiry ?? this.restartRequestExpiry,
    );
  }

  bool get isPaused => status == GameStatus.paused;
  bool get isFinished => status == GameStatus.finished;
  bool get isActive => status == GameStatus.active;
  bool get isWaiting => status == GameStatus.waiting;

  bool get hasRestartRequest =>
      player1RestartRequest != null || player2RestartRequest != null;

  bool get hasPendingRestartRequest {
    if (restartRequestExpiry == null) return false;
    return DateTime.now().isBefore(restartRequestExpiry!);
  }

  bool get hasDisconnectedPlayer => disconnectedPlayerId != null;

  bool get isPlayerDisconnected => hasDisconnectedPlayer;

  String? getCurrentPlayerUsername() {
    if (currentTurn == PlayerSymbol.x) {
      return player1Username;
    } else {
      return player2Username;
    }
  }

  int get disconnectionTimeRemaining {
    if (disconnectionTime == null) return 0;
    const twoMinutes = 2 * 60 * 1000;
    final elapsed = DateTime.now()
        .difference(disconnectionTime!)
        .inMilliseconds;
    return math.max(0, twoMinutes - elapsed);
  }

  int get restartTimeRemaining {
    if (restartRequestExpiry == null) return 0;
    return math.max(
      0,
      restartRequestExpiry!.difference(DateTime.now()).inMilliseconds,
    );
  }

  bool isPlayerConnected(String playerId) {
    if (connectionStatus == null) return true;
    if (playerId == player1Id) {
      return connectionStatus!['player1Connected'] ?? true;
    } else if (playerId == player2Id) {
      return connectionStatus!['player2Connected'] ?? true;
    }
    return true;
  }

  String? getPlayerUsername(String playerId) {
    if (playerId == player1Id) return player1Username;
    if (playerId == player2Id) return player2Username;
    return null;
  }

  PlayerSymbol? getPlayerSymbol(String playerId) {
    if (playerId == player1Id) return PlayerSymbol.x;
    if (playerId == player2Id) return PlayerSymbol.o;
    return null;
  }

  bool isPlayerTurn(String playerId) {
    final symbol = getPlayerSymbol(playerId);
    return symbol == currentTurn;
  }

  PlayerSymbol? checkWinner() {
    const List<List<int>> winningCombinations = [
      [0, 1, 2], 
      [3, 4, 5],
      [6, 7, 8],
      [0, 3, 6],
      [1, 4, 7],
      [2, 5, 8],
      [0, 4, 8],
      [2, 4, 6],
    ];

    for (final combination in winningCombinations) {
      final a = combination[0];
      final b = combination[1];
      final c = combination[2];

      if (board[a] != null && board[a] == board[b] && board[a] == board[c]) {
        return board[a];
      }
    }

    return null;
  }

  bool get isBoardFull {
    return board.every((cell) => cell != null);
  }

  bool get shouldGameEnd {
    return checkWinner() != null || isBoardFull;
  }
}
