import 'dart:typed_data';

sealed class TerminalEvent {
  const TerminalEvent();
}

class TerminalOutputEvent extends TerminalEvent {
  const TerminalOutputEvent(this.data);
  final Uint8List data;
}

class TerminalBellEvent extends TerminalEvent {
  const TerminalBellEvent();
}

class TerminalTitleChangeEvent extends TerminalEvent {
  const TerminalTitleChangeEvent(this.title);
  final String title;
}

class TerminalResizeRequestEvent extends TerminalEvent {
  const TerminalResizeRequestEvent(this.rows, this.cols);
  final int rows;
  final int cols;
}
