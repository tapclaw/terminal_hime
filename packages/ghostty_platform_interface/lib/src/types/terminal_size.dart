class TerminalSize {
  const TerminalSize({
    required this.rows,
    required this.cols,
    this.pixelWidth = 0,
    this.pixelHeight = 0,
  });

  final int rows;
  final int cols;
  final int pixelWidth;
  final int pixelHeight;

  @override
  bool operator ==(Object other) =>
      identical(this, other) ||
      other is TerminalSize &&
          rows == other.rows &&
          cols == other.cols &&
          pixelWidth == other.pixelWidth &&
          pixelHeight == other.pixelHeight;

  @override
  int get hashCode => Object.hash(rows, cols, pixelWidth, pixelHeight);

  @override
  String toString() => 'TerminalSize($cols x $rows)';
}
