/// Represents a single cell in the terminal screen buffer.
class TerminalCell {
  const TerminalCell({
    required this.char,
    this.fg = 0xFFFFFFFF,
    this.bg = 0xFF000000,
    this.bold = false,
    this.italic = false,
    this.underline = false,
    this.strikethrough = false,
    this.inverse = false,
  });

  /// The character displayed in this cell (may be empty for wide char continuation).
  final String char;

  /// Foreground color as ARGB.
  final int fg;

  /// Background color as ARGB.
  final int bg;

  final bool bold;
  final bool italic;
  final bool underline;
  final bool strikethrough;
  final bool inverse;

  static const empty = TerminalCell(char: ' ');
}

/// A snapshot of the terminal screen state.
class TerminalScreenState {
  const TerminalScreenState({
    required this.rows,
    required this.cols,
    required this.cells,
    required this.cursorRow,
    required this.cursorCol,
    this.cursorVisible = true,
  });

  final int rows;
  final int cols;

  /// Row-major list of cells, length = rows * cols.
  final List<TerminalCell> cells;

  final int cursorRow;
  final int cursorCol;
  final bool cursorVisible;

  TerminalCell cellAt(int row, int col) => cells[row * cols + col];
}
