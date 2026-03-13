import 'package:freezed_annotation/freezed_annotation.dart';

part 'terminal_session_state.freezed.dart';

enum SessionStatus {
  initializing,
  connecting,
  connected,
  reconnecting,
  disconnected,
  error,
}

@freezed
abstract class TerminalSessionState with _$TerminalSessionState {
  const factory TerminalSessionState({
    @Default(SessionStatus.initializing) SessionStatus status,
    String? errorMessage,
    String? title,
    @Default(0) int reconnectAttempt,
  }) = _TerminalSessionState;
}
