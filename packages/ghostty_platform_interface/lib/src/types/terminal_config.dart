class GhosttyTerminalConfig {
  const GhosttyTerminalConfig({
    this.rows = 24,
    this.cols = 80,
    this.scrollbackLines = 10000,
    this.defaultFg = 0xFFFFFFFF,
    this.defaultBg = 0xFF000000,
  });

  final int rows;
  final int cols;
  final int scrollbackLines;

  /// Default foreground color (ARGB). Set from the active terminal theme.
  final int defaultFg;

  /// Default background color (ARGB). Set from the active terminal theme.
  final int defaultBg;
}
