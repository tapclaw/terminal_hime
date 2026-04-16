import 'dart:async';
import 'dart:convert';

import 'package:flutter/foundation.dart';
import 'package:relay_client/relay_client.dart';
import 'package:riverpod_annotation/riverpod_annotation.dart';

import '../models/relay_message.dart';
import 'relay_messages_provider.dart';

part 'relay_provider.g.dart';

void _log(String msg) => debugPrint('[RelayProvider] $msg');

@Riverpod(keepAlive: true)
class RelaySessionNotifier extends _$RelaySessionNotifier {
  AppChannelClient? _client;
  String? _activeSessionId;
  StreamSubscription<AppChannelState>? _stateSub;

  @override
  RelaySessionStatus build() {
    // Riverpod 3 still runs onDispose when the provider is invalidated or the
    // container disposed — register cleanup so sockets + stream listeners
    // don't outlive the provider.
    ref.onDispose(() async {
      await _stateSub?.cancel();
      _stateSub = null;
      await _client?.dispose();
      _client = null;
    });
    return RelaySessionStatus.disconnected;
  }

  AppChannelClient? get clientOrNull => _client;
  AppChannelClient get client {
    final c = _client;
    if (c == null) throw StateError('Not connected — call startPairing first');
    return c;
  }

  String? get activeSessionId => _activeSessionId;

  /// 解析 QR 字符串。
  ///
  /// QR 内容格式：
  ///   { "v":1, "relay":"ws://...", "roomId":"...", "token":"..." }
  RoomQrPayload parseQr(String qrJson) {
    final parsed = jsonDecode(qrJson) as Map<String, dynamic>;
    return RoomQrPayload.fromJson(parsed);
  }

  /// 用 QR + agent token 完成配对：
  ///   1. 连 relay (guest socket)
  ///   2. 发 App Channel auth cmd
  ///   3. 拿到 agent 列表，挑默认 agent，找/建一个 session
  Future<void> startPairing({
    required String qrJson,
    required String agentToken,
    String channelId = 'app:mobile',
  }) async {
    _log('startPairing called');
    state = RelaySessionStatus.pairing;
    try {
      final qr = parseQr(qrJson);
      _log('QR parsed: relay=${qr.relay} room=${qr.roomId.substring(0, 8)}...');

      final c = AppChannelClient(
        relayUrl: qr.relay,
        roomId: qr.roomId,
        guestToken: qr.token,
        authToken: agentToken,
        channelId: channelId,
        logger: (m) => debugPrint(m),
      );
      _client = c;
      await c.connect();
      _log('connected & authenticated');

      // bridge state
      _stateSub?.cancel();
      _stateSub = c.stateStream.listen((s) {
        state = switch (s) {
          AppChannelState.ready => RelaySessionStatus.connected,
          AppChannelState.disconnected => RelaySessionStatus.disconnected,
          AppChannelState.error => RelaySessionStatus.error,
          _ => state,
        };
      });

      // bridge events into messages provider
      ref.read(relayMessagesProvider.notifier).startListening(c);

      // Session discovery & creation strategy:
      //   Both claude (remote) and codex (stdio) are bidirectional — the phone
      //   drives them.  On connect: pick the default agent, list existing
      //   sessions, and auto-create one if none exist so the user immediately
      //   has a place to type.  (Gateway's hook-only claude mode is no longer
      //   the default for mobile — `handsoff mobile test claude` now uses the
      //   remote adapter.)
      try {
        final agents = await c.listAgents();
        final agent =
            agents.firstWhere((a) => a.isDefault, orElse: () => agents.first);
        final sessions = await c.listSessions(agentId: agent.id, limit: 50);
        _log('agent=${agent.id} found ${sessions.length} existing session(s)');

        // Seed the messages provider so sessions list isn't empty before events arrive
        for (final s in sessions) {
          ref.read(relayMessagesProvider.notifier).ensureSessionMarker(s.id);
        }

        if (sessions.isEmpty) {
          final created = await c.createSession(agentId: agent.id);
          _activeSessionId = created.id;
          ref.read(relayMessagesProvider.notifier).ensureSessionMarker(created.id);
          _log('auto-created ${agent.id} session ${created.id.substring(0, 8)}');
        } else {
          _activeSessionId = sessions.first.id;
        }
      } catch (e) {
        _log('warning: could not list sessions: $e');
      }

      state = RelaySessionStatus.connected;
    } catch (e, st) {
      _log('Pairing FAILED: $e\n$st');
      state = RelaySessionStatus.error;
      rethrow;
    }
  }

  Future<void> sendPrompt({required String sessionId, required String text}) async {
    final c = _client;
    if (c == null) {
      _log('sendPrompt: no client');
      return;
    }
    _log('Sending prompt to $sessionId: ${text.substring(0, text.length.clamp(0, 50))}...');

    // Optimistic local message
    ref.read(relayMessagesProvider.notifier).addLocalMessage(
          sessionId: sessionId,
          role: 'user',
          eventType: 'text',
          event: {'type': 'text', 'text': text},
        );

    try {
      await c.sendMessage(sessionId: sessionId, text: text);
    } catch (e) {
      _log('sendMessage failed: $e');
      // Note: for hook-based claude, message.send is a no-op (adapter only
      // handles permission:response). For codex agents it works normally.
    }
  }

  Future<void> sendPermission(
    String requestId,
    String decision, {
    String? reason,
    List<dynamic>? permissionUpdates,
  }) async {
    final c = _client;
    if (c == null) return;
    _log('sendPermission: $requestId → $decision');
    await c.respondInteraction(
      interactionId: requestId,
      response: InteractionResponse(
        action: decision,
        message: reason,
        permissionUpdates: permissionUpdates,
      ),
    );
    ref.read(relayMessagesProvider.notifier).removePermission(requestId);
  }

  /// Ask the gateway to terminate [sessionId]. The agent-side session is
  /// closed, tool maps cleared, and a `session.ended` event is broadcast back
  /// so the sessions list drops it automatically.
  Future<void> stopSession(String sessionId) async {
    final c = _client;
    if (c == null) return;
    _log('stopSession: $sessionId');
    await c.stopSession(sessionId);
    if (_activeSessionId == sessionId) _activeSessionId = null;
  }

  Future<void> disconnect() async {
    _log('Disconnecting');
    await _stateSub?.cancel();
    _stateSub = null;
    await _client?.dispose();
    _client = null;
    _activeSessionId = null;
    state = RelaySessionStatus.disconnected;
  }
}
