import 'dart:typed_data';

import 'package:ghostty_platform_interface/ghostty_platform_interface.dart';

/// High-level Dart API for a Ghostty terminal instance.
///
/// Wraps the platform-specific FFI implementation via the federated plugin
/// pattern. Create an instance, write data to it, read screen state, and
/// listen for events.
class GhosttyTerminal {
  GhosttyTerminal({
    GhosttyTerminalConfig config = const GhosttyTerminalConfig(),
  }) : _platform = GhosttyPlatform.instance {
    _handle = _platform.createTerminal(config);
  }

  final GhosttyPlatform _platform;
  late final int _handle;
  bool _disposed = false;

  /// Stream of terminal events (output data, bell, title changes, etc.).
  Stream<TerminalEvent> get events => _platform.terminalEvents(_handle);

  /// Writes data into the terminal as if received from a PTY.
  void write(Uint8List data) {
    assert(!_disposed, 'Cannot write to a disposed terminal');
    _platform.writeToTerminal(_handle, data);
  }

  /// Resizes the terminal to the given dimensions.
  void resize(int rows, int cols) {
    assert(!_disposed, 'Cannot resize a disposed terminal');
    _platform.resizeTerminal(_handle, rows, cols);
  }

  /// Gets a snapshot of the current screen state for rendering.
  TerminalScreenState get screenState {
    assert(!_disposed, 'Cannot read state of a disposed terminal');
    return _platform.getScreenState(_handle);
  }

  /// Gets screen state with scrollback offset.
  TerminalScreenState getScreenStateWithScrollback(int scrollOffset) {
    assert(!_disposed);
    return _platform.getScreenStateWithScrollback(_handle, scrollOffset);
  }

  /// Gets the number of scrollback lines available.
  int get scrollbackLength {
    assert(!_disposed);
    return _platform.getScrollbackLength(_handle);
  }

  /// Releases native resources.
  void dispose() {
    if (!_disposed) {
      _disposed = true;
      _platform.destroyTerminal(_handle);
    }
  }
}
