import 'package:flutter/foundation.dart';
import 'package:relay_client/relay_client.dart';
import 'package:riverpod_annotation/riverpod_annotation.dart';

import '../models/relay_message.dart';

part 'relay_provider.g.dart';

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
    state = RelaySessionStatus.pairing;
    try {
      final qrData = QrData.fromJson(qrJson);
      final result = await connection.pair(qrData);

      connection.stateStream.listen((connState) {
        state = switch (connState) {
          RelayConnectionState.connected => RelaySessionStatus.connected,
          RelayConnectionState.disconnected => RelaySessionStatus.disconnected,
          RelayConnectionState.error => RelaySessionStatus.error,
          _ => state,
        };
      });

      state = RelaySessionStatus.connected;
      return result;
    } catch (e) {
      state = RelaySessionStatus.error;
      rethrow;
    }
  }

  void sendPermission(String requestId, String decision, {List<String>? allowTools}) {
    _connection?.sendPermissionDecision(requestId, decision, allowTools: allowTools);
  }

  void sendPrompt(String text) {
    _connection?.sendUserPrompt(text);
  }

  Future<void> disconnect() async {
    await _connection?.disconnect();
    _connection = null;
    state = RelaySessionStatus.disconnected;
  }
}
