import 'package:flutter/widgets.dart';
import 'package:ghostty_platform_interface/ghostty_platform_interface.dart';

import 'terminal_theme.dart';

/// Position in the terminal grid.
typedef CellPos = ({int row, int col});

/// Renders a [TerminalScreenState] onto a Flutter [Canvas] using [CustomPainter].
class TerminalPainter extends CustomPainter {
  TerminalPainter({
    required this.screenState,
    required this.theme,
    required this.cellWidth,
    required this.cellHeight,
    required this.fontSize,
    this.fontFamily = 'Menlo',
    this.selectionStart,
    this.selectionEnd,
  });

  final TerminalScreenState screenState;
  final TerminalTheme theme;
  final double cellWidth;
  final double cellHeight;
  final double fontSize;
  final String fontFamily;
  final CellPos? selectionStart;
  final CellPos? selectionEnd;

  @override
  void paint(Canvas canvas, Size size) {
    _paintBackground(canvas, size);
    _paintCells(canvas);
    _paintSelection(canvas);
    _paintCursor(canvas);
  }

  void _paintBackground(Canvas canvas, Size size) {
    final paint = Paint()..color = theme.background;
    canvas.drawRect(Offset.zero & size, paint);
  }

  void _paintCells(Canvas canvas) {
    final bgPaint = Paint();

    for (var row = 0; row < screenState.rows; row++) {
      for (var col = 0; col < screenState.cols; col++) {
        final cell = screenState.cellAt(row, col);
        final x = col * cellWidth;
        final y = row * cellHeight;

        // Cell background (if different from terminal background)
        final bgColor = cell.inverse ? Color(cell.fg) : Color(cell.bg);
        if (bgColor != theme.background) {
          bgPaint.color = bgColor;
          canvas.drawRect(Rect.fromLTWH(x, y, cellWidth, cellHeight), bgPaint);
        }

        // Character
        if (cell.char != ' ' && cell.char.isNotEmpty) {
          final fgColor = cell.inverse ? Color(cell.bg) : Color(cell.fg);
          final style = TextStyle(
            color: fgColor,
            fontSize: fontSize,
            fontFamily: fontFamily,
            height: 1.2,
            fontWeight: cell.bold ? FontWeight.bold : FontWeight.normal,
            fontStyle: cell.italic ? FontStyle.italic : FontStyle.normal,
            decoration: _textDecoration(cell),
          );

          final span = TextSpan(text: cell.char, style: style);
          final tp = TextPainter(text: span, textDirection: TextDirection.ltr)
            ..layout();
          tp.paint(canvas, Offset(x, y));
        }
      }
    }
  }

  void _paintSelection(Canvas canvas) {
    if (selectionStart == null || selectionEnd == null) return;

    var start = selectionStart!;
    var end = selectionEnd!;

    // Normalize: start before end
    if (start.row > end.row || (start.row == end.row && start.col > end.col)) {
      final tmp = start;
      start = end;
      end = tmp;
    }

    final paint = Paint()
      ..color = theme.selectionBackground.withValues(alpha: 0.45);

    for (var r = start.row; r <= end.row; r++) {
      if (r < 0 || r >= screenState.rows) continue;
      final colStart = r == start.row ? start.col : 0;
      final colEnd = r == end.row ? end.col : screenState.cols - 1;
      final x = colStart * cellWidth;
      final y = r * cellHeight;
      final w = (colEnd - colStart + 1) * cellWidth;
      canvas.drawRect(Rect.fromLTWH(x, y, w, cellHeight), paint);
    }
  }

  void _paintCursor(Canvas canvas) {
    if (!screenState.cursorVisible) return;

    final x = screenState.cursorCol * cellWidth;
    final y = screenState.cursorRow * cellHeight;
    final paint = Paint()
      ..color = theme.cursor
      ..style = PaintingStyle.fill;

    canvas.drawRect(Rect.fromLTWH(x, y, cellWidth, cellHeight), paint);
  }

  TextDecoration? _textDecoration(TerminalCell cell) {
    final decorations = <TextDecoration>[];
    if (cell.underline) decorations.add(TextDecoration.underline);
    if (cell.strikethrough) decorations.add(TextDecoration.lineThrough);
    if (decorations.isEmpty) return null;
    return TextDecoration.combine(decorations);
  }

  @override
  bool shouldRepaint(TerminalPainter oldDelegate) {
    return !identical(screenState, oldDelegate.screenState) ||
        selectionStart != oldDelegate.selectionStart ||
        selectionEnd != oldDelegate.selectionEnd ||
        fontSize != oldDelegate.fontSize ||
        fontFamily != oldDelegate.fontFamily ||
        theme != oldDelegate.theme;
  }
}
