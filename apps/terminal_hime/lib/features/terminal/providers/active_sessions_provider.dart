import 'package:riverpod_annotation/riverpod_annotation.dart';
import 'package:uuid/uuid.dart';

import '../models/active_session_info.dart';
import '../models/terminal_session_state.dart';
import 'terminal_provider.dart';
import 'terminal_session_provider.dart';

part 'active_sessions_provider.g.dart';

@Riverpod(keepAlive: true)
class ActiveSessions extends _$ActiveSessions {
  @override
  List<ActiveSessionInfo> build() => [];

  /// Look up the connectionId for a given sessionId.
  String? connectionIdForSession(String sessionId) {
    return state
        .where((s) => s.sessionId == sessionId)
        .map((s) => s.connectionId)
        .firstOrNull;
  }

  /// Opens a new session for the given connection. Returns the sessionId.
  String openSession(String connectionId, String label) {
    final sessionId = const Uuid().v4();

    state = [
      ...state,
      ActiveSessionInfo(
        sessionId: sessionId,
        connectionId: connectionId,
        label: label,
        status: SessionStatus.initializing,
      ),
    ];

    // Listen to session status/title changes
    ref.listen(terminalSessionProvider(sessionId), (_, next) {
      _updateSession(sessionId, status: next.status, title: next.title);
    });

    return sessionId;
  }

  /// Capture the current terminal screen as a thumbnail snapshot.
  void captureSnapshot(String sessionId) {
    final screenState = ref.read(terminalNotifierProvider(sessionId));
    if (screenState != null) {
      _updateSession(sessionId, screenState: screenState);
    }
  }

  /// Close and remove a session entirely.
  Future<void> closeSession(String sessionId) async {
    await ref.read(terminalSessionProvider(sessionId).notifier).closeSession();
    ref.invalidate(terminalNotifierProvider(sessionId));
    state = state.where((s) => s.sessionId != sessionId).toList();
  }

  void _updateSession(
    String sessionId, {
    SessionStatus? status,
    String? title,
    dynamic screenState,
  }) {
    state = [
      for (final s in state)
        if (s.sessionId == sessionId)
          s.copyWith(
            status: status ?? s.status,
            title: title ?? s.title,
            lastScreenState: screenState ?? s.lastScreenState,
          )
        else
          s,
    ];
  }
}
