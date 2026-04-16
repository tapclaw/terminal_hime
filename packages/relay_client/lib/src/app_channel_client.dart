/// AppChannelClient — 通过 mobile-relay 隧道连接 handsoff App Channel。
///
/// 流程:
///   1. WebSocket 连接 wss://relay/rooms/:roomId/guest?token=...
///   2. 发首帧 auth cmd（用 claude/codex agent token）
///   3. 等 res ok
///   4. 收 event 推送 → 转成 AppEvent 流
///   5. 业务命令通过 `call(name, payload)` 发送，等 res
///
/// Relay 透传，本类完全不关心 relay 协议，只看 App Channel 协议。
library;

import 'dart:async';
import 'dart:convert';

import 'package:web_socket_channel/io.dart';
import 'package:web_socket_channel/web_socket_channel.dart';

import 'protocol.dart';

enum AppChannelState {
  disconnected,
  connecting,
  authenticating,
  ready,
  error,
}

typedef AppChannelLogger = void Function(String msg);

class AppChannelException implements Exception {
  AppChannelException(this.code, this.message);
  final String code;
  final String message;

  @override
  String toString() => 'AppChannelException($code): $message';
}

class AppChannelClient {
  AppChannelClient({
    required this.relayUrl,
    required this.roomId,
    required this.guestToken,
    required this.authToken,
    required this.channelId,
    this.logger,
    this.protocolVersion = '1',
    this.commandTimeout = const Duration(seconds: 30),
  });

  final String relayUrl;
  final String roomId;
  final String guestToken;
  final String authToken;
  final String channelId;
  final String protocolVersion;
  final Duration commandTimeout;
  final AppChannelLogger? logger;

  WebSocketChannel? _channel;
  StreamSubscription<dynamic>? _subscription;

  final _stateController = StreamController<AppChannelState>.broadcast();
  final _eventController = StreamController<AppEvent>.broadcast();
  final _pending = <String, Completer<ResFrame>>{};

  AppChannelState _state = AppChannelState.disconnected;
  int _cmdSeq = 0;
  bool _closed = false;
  Object? _closeReason;

  AppChannelState get state => _state;
  Stream<AppChannelState> get stateStream => _stateController.stream;
  Stream<AppEvent> get events => _eventController.stream;

  void _log(String msg) => logger?.call('[AppChannel] $msg');

  void _setState(AppChannelState next) {
    if (_state == next) return;
    _state = next;
    _stateController.add(next);
  }

  // ───────── Lifecycle ─────────

  Future<void> connect() async {
    _setState(AppChannelState.connecting);
    final uri = Uri.parse(
      '$relayUrl/rooms/$roomId/guest?token=${Uri.encodeQueryComponent(guestToken)}',
    );
    _log('connecting to $uri');
    final ws = IOWebSocketChannel.connect(uri);
    _channel = ws;
    await ws.ready;

    _closed = false;
    _closeReason = null;

    _subscription = ws.stream.listen(
      _onMessage,
      onError: (Object err) {
        _log('ws error: $err');
        _closed = true;
        _closeReason = err;
        _failAllPending('ws error: $err');
        _setState(AppChannelState.error);
      },
      onDone: () {
        final code = ws.closeCode;
        final reason = ws.closeReason;
        _log('ws closed code=$code reason=$reason');
        _closed = true;
        _closeReason ??= 'closed (code=$code, reason=$reason)';
        _failAllPending('connection closed (code=$code)');
        _setState(AppChannelState.disconnected);
      },
    );

    _setState(AppChannelState.authenticating);
    try {
      await _authenticate();
    } catch (e) {
      await disconnect();
      rethrow;
    }
    _setState(AppChannelState.ready);
  }

  void _failAllPending(String reason) {
    final pending = Map.of(_pending);
    _pending.clear();
    for (final c in pending.values) {
      if (!c.isCompleted) {
        c.completeError(AppChannelException('DISCONNECTED', reason));
      }
    }
  }

  Future<void> disconnect() async {
    await _subscription?.cancel();
    _subscription = null;
    await _channel?.sink.close();
    _channel = null;
    for (final c in _pending.values) {
      c.completeError(AppChannelException('CANCELLED', 'connection closed'));
    }
    _pending.clear();
    _setState(AppChannelState.disconnected);
  }

  Future<void> dispose() async {
    await disconnect();
    await _stateController.close();
    await _eventController.close();
  }

  // ───────── Auth ─────────

  Future<void> _authenticate() async {
    final res = await _call('auth', {
      'channel': 'app',
      'channelId': channelId,
      'token': authToken,
      'protocolVersion': protocolVersion,
      'clientInfo': {'platform': 'flutter', 'version': '0.2.0'},
    });
    if (!res.ok) {
      throw AppChannelException(
        res.error?.code ?? 'AUTH_FAILED',
        res.error?.message ?? 'auth failed',
      );
    }
    _log('authenticated');
  }

  // ───────── Commands ─────────

  Future<Map<String, dynamic>> ping() async {
    final res = await _call('ping', {'ts': DateTime.now().toIso8601String()});
    if (!res.ok) throw AppChannelException(res.error!.code, res.error!.message);
    return res.result ?? {};
  }

  Future<List<AgentInfo>> listAgents() async {
    final res = await _call('agent.list', {});
    if (!res.ok) throw AppChannelException(res.error!.code, res.error!.message);
    final items = (res.result?['items'] as List?) ?? const [];
    return items
        .map((j) => AgentInfo.fromJson((j as Map).cast<String, dynamic>()))
        .toList();
  }

  /// Fetch Claude Code slash commands installed on the gateway host
  /// (`~/.claude/commands/*.md` + plugin commands).
  Future<List<CommandInfo>> listCommands() async {
    final res = await _call('commands.list', {});
    if (!res.ok) throw AppChannelException(res.error!.code, res.error!.message);
    final items = (res.result?['items'] as List?) ?? const [];
    return items
        .map((j) => CommandInfo.fromJson((j as Map).cast<String, dynamic>()))
        .toList();
  }

  /// Terminate a session and release its agent resources.
  /// The gateway will broadcast a `session.ended` event shortly after.
  Future<void> stopSession(String sessionId) async {
    final res = await _call('session.stop', {'sessionId': sessionId});
    if (!res.ok) throw AppChannelException(res.error!.code, res.error!.message);
  }

  Future<List<SessionInfo>> listSessions({
    required String agentId,
    int? limit,
    String? cursor,
  }) async {
    final res = await _call('session.list', {
      'agentId': agentId,
      if (limit != null) 'limit': limit,
      if (cursor != null) 'cursor': cursor,
    });
    if (!res.ok) throw AppChannelException(res.error!.code, res.error!.message);
    final items = (res.result?['items'] as List?) ?? const [];
    return items
        .map((j) => SessionInfo.fromJson((j as Map).cast<String, dynamic>()))
        .toList();
  }

  Future<SessionInfo> createSession({
    required String agentId,
    String? title,
    String? cwd,
  }) async {
    final res = await _call('session.create', {
      'agentId': agentId,
      if (title != null) 'title': title,
      if (cwd != null) 'cwd': cwd,
    });
    if (!res.ok) throw AppChannelException(res.error!.code, res.error!.message);
    final session = (res.result?['session'] as Map).cast<String, dynamic>();
    return SessionInfo.fromJson(session);
  }

  Future<void> sendMessage({
    required String sessionId,
    required String text,
    String? messageId,
  }) async {
    final res = await _call('message.send', {
      'sessionId': sessionId,
      'message': {
        if (messageId != null) 'id': messageId,
        'type': 'text',
        'text': text,
      },
    });
    if (!res.ok) throw AppChannelException(res.error!.code, res.error!.message);
  }

  Future<void> respondInteraction({
    required String interactionId,
    required InteractionResponse response,
  }) async {
    final res = await _call('interaction.respond', {
      'interactionId': interactionId,
      'response': response.toJson(),
    });
    if (!res.ok) throw AppChannelException(res.error!.code, res.error!.message);
  }

  // ───────── Internals ─────────

  Future<ResFrame> _call(String name, Map<String, dynamic> payload) async {
    if (_closed) {
      throw AppChannelException('DISCONNECTED', 'ws not connected: $_closeReason');
    }
    final id = 'cmd_${++_cmdSeq}_${DateTime.now().millisecondsSinceEpoch}';
    final frame = CmdFrame(id: id, name: name, payload: payload);
    final completer = Completer<ResFrame>();
    _pending[id] = completer;

    try {
      _channel?.sink.add(jsonEncode(frame.toJson()));
    } catch (e) {
      _pending.remove(id);
      throw AppChannelException('SEND_FAILED', 'failed to send $name: $e');
    }
    _log('→ cmd $name id=$id');

    return completer.future.timeout(commandTimeout, onTimeout: () {
      _pending.remove(id);
      throw AppChannelException('TIMEOUT', 'command $name timed out');
    });
  }

  void _onMessage(dynamic raw) {
    try {
      final str = raw is String ? raw : utf8.decode(raw as List<int>);
      final json = jsonDecode(str) as Map<String, dynamic>;
      final type = json['type'] as String?;
      if (type == 'res') {
        final res = ResFrame.fromJson(json);
        final c = _pending.remove(res.id);
        if (c != null && !c.isCompleted) c.complete(res);
      } else if (type == 'event') {
        final ev = EventFrame.fromJson(json);
        _eventController.add(parseEvent(ev));
      } else {
        _log('unknown frame type: $type');
      }
    } catch (e) {
      _log('parse error: $e');
    }
  }
}
