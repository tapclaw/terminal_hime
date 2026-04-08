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
  bool _waitingForReply = false;
  bool get waitingForReply => _waitingForReply;

  @override
  List<RelayMessage> build() {
    _loadFromDb();
    _cleanOldMessages();
    return [];
  }

  /// Call this AFTER pairing is complete to start listening for messages.
  /// Must be called explicitly — do NOT rely on ref.listen state detection.
  void startListening() {
    debugPrint('[RelayMessages] startListening called');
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
      if (msg.role == 'agent' && (msg.eventType == 'text' || msg.eventType == 'tool-call')) {
        _waitingForReply = false;
      }
      debugPrint('[RelayMessages] State now has ${state.length} messages');
      _insertToDb(msg);
    });
  }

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
    debugPrint('[RelayMessages] Added local message: $eventType');
  }

  List<RelayMessage> get pendingPermissions =>
    state.where((m) => m.eventType == 'permission-request').toList();

  void removePermission(String requestId) {
    state = state.where((m) =>
      !(m.eventType == 'permission-request' && m.event['requestId'] == requestId)
    ).toList();
  }

  Future<void> _insertToDb(RelayMessage msg) async {
    try {
      final db = ref.read(appDatabaseProvider);
      await db.into(db.relayMessages).insertOnConflictUpdate(
        RelayMessagesCompanion.insert(
          id: msg.id, sessionId: msg.sessionId, role: msg.role,
          eventType: msg.eventType, payload: jsonEncode(msg.event), time: msg.time,
        ),
      );
    } catch (_) {}
  }

  Future<void> _loadFromDb() async {
    try {
      final db = ref.read(appDatabaseProvider);
      final rows = await (db.select(db.relayMessages)..orderBy([(t) => OrderingTerm.asc(t.time)])).get();
      final loaded = rows.map((row) => RelayMessage(
        id: row.id, sessionId: row.sessionId, role: row.role,
        eventType: row.eventType, event: jsonDecode(row.payload) as Map<String, dynamic>, time: row.time,
      )).toList();
      if (loaded.isNotEmpty) state = loaded;
      debugPrint('[RelayMessages] Loaded ${loaded.length} messages from DB');
    } catch (_) {}
  }

  Future<void> _cleanOldMessages() async {
    try {
      final db = ref.read(appDatabaseProvider);
      final cutoff = DateTime.now().subtract(const Duration(days: 30)).millisecondsSinceEpoch;
      await (db.delete(db.relayMessages)..where((t) => t.time.isSmallerThan(Variable(cutoff)))).go();
    } catch (_) {}
  }
}
