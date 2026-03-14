import 'package:riverpod_annotation/riverpod_annotation.dart';

part 'visible_session_provider.g.dart';

/// Tracks the session ID currently visible on screen.
@Riverpod(keepAlive: true)
class VisibleSessionId extends _$VisibleSessionId {
  @override
  String? build() => null;

  void set(String? sessionId) => state = sessionId;
}
