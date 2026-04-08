import 'dart:async';
import 'package:relay_client/relay_client.dart';
import 'package:riverpod_annotation/riverpod_annotation.dart';

import '../models/relay_message.dart';
import 'relay_provider.dart';

part 'relay_messages_provider.g.dart';

@Riverpod(keepAlive: true)
class RelayMessages extends _$RelayMessages {
  StreamSubscription<SessionEnvelope>? _sub;

  @override
  List<RelayMessage> build() {
    ref.listen(relaySessionNotifierProvider, (prev, next) {
      if (next == RelaySessionStatus.connected && prev != RelaySessionStatus.connected) {
        _startListening();
      }
    });
    return [];
  }

  void _startListening() {
    _sub?.cancel();
    final connection = ref.read(relaySessionNotifierProvider.notifier).connection;
    _sub = connection.messages.listen((envelope) {
      final msg = RelayMessage(
        id: envelope.id,
        sessionId: envelope.sessionId,
        role: envelope.role,
        eventType: envelope.eventType,
        event: envelope.event,
        time: envelope.time,
      );
      state = [...state, msg];
    });
    ref.onDispose(() => _sub?.cancel());
  }

  List<RelayMessage> get pendingPermissions =>
    state.where((m) => m.eventType == 'permission-request').toList();

  void removePermission(String requestId) {
    state = state.where((m) =>
      !(m.eventType == 'permission-request' && m.event['requestId'] == requestId)
    ).toList();
  }
}
