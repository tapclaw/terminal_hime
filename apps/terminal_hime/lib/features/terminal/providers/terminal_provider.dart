import 'dart:typed_data';

import 'package:ghostty/ghostty.dart';
import 'package:riverpod_annotation/riverpod_annotation.dart';

part 'terminal_provider.g.dart';

@Riverpod(keepAlive: true)
class TerminalNotifier extends _$TerminalNotifier {
  GhosttyTerminal? _terminal;

  @override
  TerminalScreenState? build(String sessionId) {
    ref.onDispose(() {
      _terminal?.dispose();
      _terminal = null;
    });
    return null;
  }

  GhosttyTerminal createTerminal({
    int rows = 24,
    int cols = 80,
    int defaultFg = 0xFFC0CAF5,
    int defaultBg = 0xFF1A1B26,
  }) {
    _terminal?.dispose();
    _terminal = GhosttyTerminal(
      config: GhosttyTerminalConfig(
        rows: rows,
        cols: cols,
        defaultFg: defaultFg,
        defaultBg: defaultBg,
      ),
    );
    return _terminal!;
  }

  void writeAndUpdate(Uint8List data) {
    _terminal?.write(data);
    updateScreenState();
  }

  void updateScreenState() {
    if (_terminal != null) {
      state = _terminal!.screenState;
    }
  }

  int get scrollbackLength => _terminal?.scrollbackLength ?? 0;

  /// Get screen state with scrollback without updating the provider state.
  TerminalScreenState? getScrollbackState(int scrollOffset) {
    if (_terminal == null || scrollOffset <= 0) return null;
    return _terminal!.getScreenStateWithScrollback(scrollOffset);
  }

  void resize(int rows, int cols) {
    _terminal?.resize(rows, cols);
    updateScreenState();
  }
}
