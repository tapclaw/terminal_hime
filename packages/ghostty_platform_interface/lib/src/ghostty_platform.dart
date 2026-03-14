import 'dart:typed_data';

import 'package:plugin_platform_interface/plugin_platform_interface.dart';

import 'types/terminal_cell.dart';
import 'types/terminal_config.dart';
import 'types/terminal_event.dart';

/// The interface that platform-specific implementations must implement.
abstract class GhosttyPlatform extends PlatformInterface {
  GhosttyPlatform() : super(token: _token);

  static final Object _token = Object();

  static GhosttyPlatform? _instance;

  static GhosttyPlatform get instance {
    if (_instance == null) {
      throw StateError(
        'GhosttyPlatform has not been initialized. '
        'Ensure a platform implementation is registered.',
      );
    }
    return _instance!;
  }

  static set instance(GhosttyPlatform instance) {
    PlatformInterface.verify(instance, _token);
    _instance = instance;
  }

  /// Creates a new terminal instance. Returns an opaque handle.
  int createTerminal(GhosttyTerminalConfig config);

  /// Destroys a terminal instance.
  void destroyTerminal(int handle);

  /// Writes data into the terminal (as if received from the PTY).
  void writeToTerminal(int handle, Uint8List data);

  /// Resizes the terminal.
  void resizeTerminal(int handle, int rows, int cols);

  /// Stream of events from the terminal (output, bell, title change, etc.).
  Stream<TerminalEvent> terminalEvents(int handle);

  /// Gets the current screen state for rendering.
  TerminalScreenState getScreenState(int handle);

  /// Gets screen state with scrollback offset (0 = live, positive = scrolled up).
  TerminalScreenState getScreenStateWithScrollback(
    int handle,
    int scrollOffset,
  ) {
    return getScreenState(handle);
  }

  /// Gets the number of scrollback lines available.
  int getScrollbackLength(int handle) => 0;
}
