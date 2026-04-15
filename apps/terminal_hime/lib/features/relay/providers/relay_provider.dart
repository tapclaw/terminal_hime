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
  RelaySessionStatus build() => RelaySessionStatus.disconnected;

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

      // discover an active session (or create one with default agent)
      try {
        final agents = await c.listAgents();
        final agent =
            agents.firstWhere((a) => a.isDefault, orElse: () => agents.first);
        final sessions = await c.listSessions(agentId: agent.id, limit: 1);
        if (sessions.isNotEmpty) {
          _activeSessionId = sessions.first.id;
          _log('using existing session ${_activeSessionId!.substring(0, 8)}');
        } else {
          final created = await c.createSession(agentId: agent.id);
          _activeSessionId = created.id;
          _log('created session ${_activeSessionId!.substring(0, 8)}');
        }
      } catch (e) {
        _log('warning: could not auto-pick session: $e');
      }

      state = RelaySessionStatus.connected;
    } catch (e, st) {
      _log('Pairing FAILED: $e\n$st');
      state = RelaySessionStatus.error;
      rethrow;
    }
  }

  Future<void> sendPrompt(String text) async {
    final c = _client;
    if (c == null) {
      _log('sendPrompt: no client');
      return;
    }
    final sid = _activeSessionId;
    if (sid == null) {
      _log('sendPrompt: no active session');
      return;
    }
    _log('Sending prompt: ${text.substring(0, text.length.clamp(0, 50))}...');

    // Optimistic local message
    ref.read(relayMessagesProvider.notifier).addLocalMessage(
          sessionId: sid,
          role: 'user',
          eventType: 'text',
          event: {'type': 'text', 'text': text},
        );

    try {
      await c.sendMessage(sessionId: sid, text: text);
    } catch (e) {
      _log('sendMessage failed: $e');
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
