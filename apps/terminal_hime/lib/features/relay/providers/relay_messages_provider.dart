import 'dart:async';
import 'dart:convert';

import 'package:drift/drift.dart' hide Column;
import 'package:flutter/foundation.dart';
import 'package:relay_client/relay_client.dart';
import 'package:riverpod_annotation/riverpod_annotation.dart';

import '../../../../core/providers/database_provider.dart';
import '../../../../data/local/database.dart';
import '../models/relay_message.dart';

part 'relay_messages_provider.g.dart';

/// Set of session ids currently awaiting the agent's reply.
///
/// Kept as a separate Notifier so UI widgets can `ref.watch` it and rebuild
/// when the wait ends — mutating a plain field inside `RelayMessages` would
/// not trigger a rebuild since Riverpod only reacts to `state = ...`.
@Riverpod(keepAlive: true)
class WaitingSessions extends _$WaitingSessions {
  @override
  Set<String> build() => const <String>{};

  bool contains(String sessionId) => state.contains(sessionId);

  void markWaiting(String sessionId) {
    if (state.contains(sessionId)) return;
    state = {...state, sessionId};
  }

  void clear(String sessionId) {
    if (!state.contains(sessionId)) return;
    state = state.where((s) => s != sessionId).toSet();
  }
}

/// 把 App Channel 推送过来的事件桥接到本地的 RelayMessage 列表。
///
/// 主要事件映射：
///   message.created       → RelayMessage(role='agent', eventType='text')
///   interaction.requested → RelayMessage(role='system', eventType='permission-request' | 'question-request')
///   agent.finished        → 清除 WaitingSessions 中对应的 sessionId
@Riverpod(keepAlive: true)
class RelayMessages extends _$RelayMessages {
  StreamSubscription<AppEvent>? _sub;

  @override
  List<RelayMessage> build() {
    ref.onDispose(() {
      _sub?.cancel();
      _sub = null;
    });
    _loadFromDb();
    _cleanOldMessages();
    return [];
  }

  /// 由 RelaySessionNotifier 在 connect 完成后调用。
  void startListening(AppChannelClient client) {
    debugPrint('[RelayMessages] startListening called');
    _sub?.cancel();
    _sub = client.events.listen(_onEvent);
  }

  void _onEvent(AppEvent event) {
    switch (event) {
      case MessageCreatedEvent(:final sessionId, :final message):
        _appendAgentMessage(sessionId, message);
      case InteractionRequestedEvent(:final interaction):
        _appendInteractionRequest(interaction);
      case AgentFinishedEvent(:final sessionId):
        ref.read(waitingSessionsProvider.notifier).clear(sessionId);
      case SessionCreatedEvent(:final sessionId):
        _appendSessionMarker(sessionId, 'session-start', null);
      case SessionEndedEvent(:final sessionId, :final reason):
        _appendSessionMarker(sessionId, 'session-end', reason);
      case ToolStartedEvent(
          :final sessionId,
          :final callId,
          :final toolName,
          :final toolInput,
        ):
        _appendToolCall(sessionId, callId, toolName, toolInput);
      case ToolEndedEvent(
          :final sessionId,
          :final callId,
          :final toolName,
          :final output,
          :final error,
        ):
        _appendToolResult(sessionId, callId, toolName, output, error);
      case UnknownEvent(:final name):
        debugPrint('[RelayMessages] unknown event: $name');
    }
  }

  void _appendToolCall(
    String sessionId,
    String callId,
    String toolName,
    Map<String, dynamic>? toolInput,
  ) {
    // Scope by sessionId: two concurrent sessions might reuse the same callId
    // (e.g. codex numbers calls per-session), so a session-unscoped key would
    // let session B's tool call dedupe against session A's.
    final msgId = 'tool-call-$sessionId-$callId';
    if (state.any((m) => m.id == msgId)) return; // dedupe

    final msg = RelayMessage(
      id: msgId,
      sessionId: sessionId,
      role: 'agent',
      eventType: 'tool-call',
      event: {
        'callId': callId,
        'name': toolName,
        'input': toolInput ?? const {},
      },
      time: DateTime.now().millisecondsSinceEpoch,
    );
    state = [...state, msg];
    _insertToDb(msg);
  }

  void _appendToolResult(
    String sessionId,
    String callId,
    String toolName,
    String? output,
    String? error,
  ) {
    final msgId = 'tool-result-$sessionId-$callId';
    if (state.any((m) => m.id == msgId)) return; // dedupe

    final msg = RelayMessage(
      id: msgId,
      sessionId: sessionId,
      role: 'agent',
      eventType: 'tool-result',
      event: {
        'callId': callId,
        'name': toolName,
        if (output != null) 'output': output,
        if (error != null) 'error': error,
      },
      time: DateTime.now().millisecondsSinceEpoch,
    );
    state = [...state, msg];
    _insertToDb(msg);
  }

  void _appendSessionMarker(String sessionId, String eventType, String? reason) {
    // Dedupe: only one session-start / session-end per sessionId
    final alreadyHas = state.any((m) => m.sessionId == sessionId && m.eventType == eventType);
    if (alreadyHas) return;

    final msg = RelayMessage(
      id: '$eventType-$sessionId',
      sessionId: sessionId,
      role: 'system',
      eventType: eventType,
      event: {
        if (reason != null) 'reason': reason,
      },
      time: DateTime.now().millisecondsSinceEpoch,
    );
    state = [...state, msg];
    _insertToDb(msg);
  }

  /// Called on connect with sessions from session.list — makes sure the
  /// sessions screen sees existing claude sessions even before any event fires.
  void ensureSessionMarker(String sessionId) {
    _appendSessionMarker(sessionId, 'session-start', null);
  }

  void _appendAgentMessage(String sessionId, AppMessage message) {
    final msg = RelayMessage(
      id: message.id,
      sessionId: sessionId,
      role: message.role == 'assistant' ? 'agent' : message.role,
      eventType: 'text',
      event: {'type': 'text', 'text': message.text},
      time: _parseTime(message.createdAt),
    );

    // dedupe optimistic local user message vs canonical user echo
    var next = state;
    if (msg.role == 'user') {
      final cutoff = msg.time - 60 * 1000;
      final dupIdx = next.indexWhere((m) =>
          m.id.startsWith('local-') &&
          m.sessionId == sessionId &&
          m.role == 'user' &&
          m.eventType == 'text' &&
          m.time >= cutoff &&
          (m.event['text'] as String?) == message.text);
      if (dupIdx != -1) {
        final stale = next[dupIdx];
        next = [...next.sublist(0, dupIdx), ...next.sublist(dupIdx + 1)];
        _deleteFromDb(stale.id);
      }
    }

    state = [...next, msg];
    if (msg.role == 'agent') {
      ref.read(waitingSessionsProvider.notifier).clear(sessionId);
    }
    _insertToDb(msg);
  }

  void _appendInteractionRequest(InteractionRequest req) {
    final msg = RelayMessage(
      id: req.id,
      sessionId: req.sessionId,
      role: 'system',
      eventType: req.type == 'permission'
          ? 'permission-request'
          : '${req.type}-request',
      event: {
        'requestId': req.id,
        'type': req.type,
        'toolName': req.toolName,
        'toolInput': req.toolInput,
        'cwd': req.cwd,
        'title': req.title,
        'description': req.description,
        'riskLevel': req.riskLevel,
      },
      time: DateTime.now().millisecondsSinceEpoch,
    );
    state = [...state, msg];
    _insertToDb(msg);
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
    ref.read(waitingSessionsProvider.notifier).markWaiting(sessionId);
    _insertToDb(msg);
  }

  List<RelayMessage> get pendingPermissions =>
      state.where((m) => m.eventType == 'permission-request').toList();

  void removePermission(String requestId) {
    state = state
        .where((m) =>
            !(m.eventType == 'permission-request' && m.event['requestId'] == requestId))
        .toList();
  }

  int _parseTime(String iso) {
    try {
      return DateTime.parse(iso).millisecondsSinceEpoch;
    } catch (_) {
      return DateTime.now().millisecondsSinceEpoch;
    }
  }

  // ───────── Persistence ─────────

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

  Future<void> _deleteFromDb(String id) async {
    try {
      final db = ref.read(appDatabaseProvider);
      await (db.delete(db.relayMessages)..where((t) => t.id.equals(id))).go();
    } catch (_) {}
  }

  Future<void> _loadFromDb() async {
    try {
      final db = ref.read(appDatabaseProvider);
      final rows = await (db.select(db.relayMessages)
            ..orderBy([(t) => OrderingTerm.asc(t.time)]))
          .get();
      final loaded = rows
          .map((row) => RelayMessage(
                id: row.id,
                sessionId: row.sessionId,
                role: row.role,
                eventType: row.eventType,
                event: jsonDecode(row.payload) as Map<String, dynamic>,
                time: row.time,
              ))
          .toList();
      if (loaded.isNotEmpty) state = loaded;
    } catch (_) {}
  }

  Future<void> _cleanOldMessages() async {
    try {
      final db = ref.read(appDatabaseProvider);
      final cutoff =
          DateTime.now().subtract(const Duration(days: 30)).millisecondsSinceEpoch;
      await (db.delete(db.relayMessages)..where((t) => t.time.isSmallerThan(Variable(cutoff))))
          .go();
    } catch (_) {}
  }
}
