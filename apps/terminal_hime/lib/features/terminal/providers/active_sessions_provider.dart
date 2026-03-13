import 'package:riverpod_annotation/riverpod_annotation.dart';
import 'package:uuid/uuid.dart';

import '../models/active_session_info.dart';
import '../models/terminal_session_state.dart';
import 'terminal_provider.dart';
import 'terminal_session_provider.dart';

part 'active_sessions_provider.g.dart';

/// Lightweight sessionId → connectionId lookup (non-reactive, no provider dep).
/// Written by [ActiveSessions.openSession], read by [TerminalSession._connect].
final sessionConnectionMap = <String, String>{};

@Riverpod(keepAlive: true)
class ActiveSessions extends _$ActiveSessions {
  @override
  List<ActiveSessionInfo> build() => [];

  /// Opens a new session for the given connection. Returns the sessionId.
  String openSession(String connectionId, String label) {
    final sessionId = const Uuid().v4();
    sessionConnectionMap[sessionId] = connectionId;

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
    ref.listen(
      terminalSessionProvider(sessionId),
      (_, next) {
        _updateSession(sessionId, status: next.status, title: next.title);
      },
    );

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
    await ref
        .read(terminalSessionProvider(sessionId).notifier)
        .closeSession();
    ref.invalidate(terminalNotifierProvider(sessionId));
    sessionConnectionMap.remove(sessionId);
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
