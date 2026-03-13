import 'package:freezed_annotation/freezed_annotation.dart';
import 'package:ghostty_platform_interface/ghostty_platform_interface.dart';

import 'terminal_session_state.dart';

part 'active_session_info.freezed.dart';

@freezed
abstract class ActiveSessionInfo with _$ActiveSessionInfo {
  const factory ActiveSessionInfo({
    required String sessionId,
    required String connectionId,
    required String label,
    required SessionStatus status,
    String? title,
    @Default(null) TerminalScreenState? lastScreenState,
  }) = _ActiveSessionInfo;
}
