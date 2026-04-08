import 'package:flutter/foundation.dart';
import 'package:relay_client/relay_client.dart';
import 'package:riverpod_annotation/riverpod_annotation.dart';

import '../models/relay_message.dart';
import 'relay_messages_provider.dart';

part 'relay_provider.g.dart';

void _log(String msg) => debugPrint('[RelayProvider] $msg');

@Riverpod(keepAlive: true)
class RelaySessionNotifier extends _$RelaySessionNotifier {
  RelayConnection? _connection;

  @override
  RelaySessionStatus build() => RelaySessionStatus.disconnected;

  RelayConnection get connection {
    _connection ??= RelayConnection(logger: (msg) => debugPrint(msg));
    return _connection!;
  }

  Future<PairingResult> startPairing(String qrJson) async {
    _log('startPairing called');
    state = RelaySessionStatus.pairing;
    try {
      final qrData = QrData.fromJson(qrJson);
      _log('QR parsed: relay=${qrData.relay} session=${qrData.sessionId.substring(0, 8)}...');
      final result = await connection.pair(qrData);
      _log('Pairing complete! fingerprint=${result.fingerprint}');

      connection.stateStream.listen((connState) {
        _log('Connection state: $connState');
        state = switch (connState) {
          RelayConnectionState.connected => RelaySessionStatus.connected,
          RelayConnectionState.disconnected => RelaySessionStatus.disconnected,
          RelayConnectionState.error => RelaySessionStatus.error,
          _ => state,
        };
      });

      connection.messages.listen((envelope) {
        _log('Message received: ${envelope.eventType} role=${envelope.role} session=${envelope.sessionId}');
        _lastSessionId = envelope.sessionId;
      });

      // Start messages provider listening IMMEDIATELY after pairing
      ref.read(relayMessagesProvider.notifier).startListening();

      state = RelaySessionStatus.connected;
      _log('State set to connected. Messages listener started.');
      return result;
    } catch (e, st) {
      _log('Pairing FAILED: $e\n$st');
      state = RelaySessionStatus.error;
      rethrow;
    }
  }

  void sendPermission(String requestId, String decision, {List<String>? allowTools}) {
    _log('Sending permission: $requestId → $decision');
    _connection?.sendPermissionDecision(requestId, decision, allowTools: allowTools);
  }

  void sendPrompt(String text) {
    _log('Sending prompt: ${text.substring(0, text.length.clamp(0, 50))}...');
    _connection?.sendUserPrompt(text);

    // Optimistic update: immediately add user message to local state
    final msgNotifier = ref.read(relayMessagesProvider.notifier);
    msgNotifier.addLocalMessage(
      sessionId: _lastSessionId ?? '',
      role: 'user',
      eventType: 'text',
      event: {'type': 'text', 'text': text},
    );
  }

  String? _lastSessionId;

  Future<void> disconnect() async {
    _log('Disconnecting');
    await _connection?.disconnect();
    _connection = null;
    state = RelaySessionStatus.disconnected;
  }
}
