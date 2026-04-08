import 'dart:async';
import 'dart:convert';
import 'package:drift/drift.dart' hide Column;
import 'package:flutter/foundation.dart';
import 'package:relay_client/relay_client.dart';
import 'package:riverpod_annotation/riverpod_annotation.dart';

import '../../../../core/providers/database_provider.dart';
import '../../../../data/local/database.dart';
import '../models/relay_message.dart';
import 'relay_provider.dart';

part 'relay_messages_provider.g.dart';

@Riverpod(keepAlive: true)
class RelayMessages extends _$RelayMessages {
  StreamSubscription<SessionEnvelope>? _sub;

  @override
  List<RelayMessage> build() {
    _loadFromDb();
    _cleanOldMessages();
    ref.listen(relaySessionNotifierProvider, (prev, next) {
      if (next == RelaySessionStatus.connected && prev != RelaySessionStatus.connected) {
        _startListening();
      }
    });
    return [];
  }

  void _startListening() {
    debugPrint('[RelayMessages] Starting message listener');
    _sub?.cancel();
    final connection = ref.read(relaySessionNotifierProvider.notifier).connection;
    _sub = connection.messages.listen((envelope) {
      debugPrint('[RelayMessages] Got message: ${envelope.eventType} role=${envelope.role} id=${envelope.id}');
      final msg = RelayMessage(
        id: envelope.id,
        sessionId: envelope.sessionId,
        role: envelope.role,
        eventType: envelope.eventType,
        event: envelope.event,
        time: envelope.time,
      );
      state = [...state, msg];
      // Clear waiting flag when agent responds
      if (msg.role == 'agent' && (msg.eventType == 'text' || msg.eventType == 'tool-call')) {
        _waitingForReply = false;
      }
      debugPrint('[RelayMessages] State now has ${state.length} messages');
      _insertToDb(msg);
    });
    ref.onDispose(() => _sub?.cancel());
  }

  Future<void> _insertToDb(RelayMessage msg) async {
    try {
      final db = ref.read(appDatabaseProvider);
      await db.into(db.relayMessages).insertOnConflictUpdate(
        RelayMessagesCompanion.insert(
          id: msg.id,
          sessionId: msg.sessionId,
          role: msg.role,
          eventType: msg.eventType,
          payload: jsonEncode(msg.event),
          time: msg.time,
        ),
      );
    } catch (_) {}
  }

  Future<void> _loadFromDb() async {
    try {
      final db = ref.read(appDatabaseProvider);
      final rows = await (db.select(db.relayMessages)
        ..orderBy([(t) => OrderingTerm.asc(t.time)])
      ).get();

      final loaded = rows.map((row) => RelayMessage(
        id: row.id,
        sessionId: row.sessionId,
        role: row.role,
        eventType: row.eventType,
        event: jsonDecode(row.payload) as Map<String, dynamic>,
        time: row.time,
      )).toList();

      if (loaded.isNotEmpty) {
        state = loaded;
      }
    } catch (_) {}
  }

  Future<void> _cleanOldMessages() async {
    try {
      final db = ref.read(appDatabaseProvider);
      final cutoff = DateTime.now().subtract(const Duration(days: 30)).millisecondsSinceEpoch;
      await (db.delete(db.relayMessages)..where((t) => t.time.isSmallerThan(Variable(cutoff)))).go();
    } catch (_) {}
  }

  /// Whether we're waiting for Claude to respond (user sent a prompt, no agent reply yet)
  bool _waitingForReply = false;
  bool get waitingForReply => _waitingForReply;

  /// Add a locally-generated message (e.g., user prompt sent from phone)
  void addLocalMessage({
    required String sessionId,
    required String role,
    required String eventType,
    required Map<String, dynamic> event,
  }) {
    final msg = RelayMessage(
      id: 'local-${DateTime.now().millisecondsSinceEpoch}',
      sessionId: sessionId,
      role: role,
      eventType: eventType,
      event: event,
      time: DateTime.now().millisecondsSinceEpoch,
    );
    state = [...state, msg];
    _waitingForReply = true;
    _insertToDb(msg);
    debugPrint('[RelayMessages] Added local message: $eventType (waitingForReply=true)');
  }

  List<RelayMessage> get pendingPermissions =>
    state.where((m) => m.eventType == 'permission-request').toList();

  void removePermission(String requestId) {
    state = state.where((m) =>
      !(m.eventType == 'permission-request' && m.event['requestId'] == requestId)
    ).toList();
  }
}
