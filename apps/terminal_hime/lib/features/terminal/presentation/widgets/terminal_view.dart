import 'dart:io' show Platform;

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:ghostty_platform_interface/ghostty_platform_interface.dart';
import 'package:terminal_core/terminal_core.dart';
import 'package:url_launcher/url_launcher.dart';

/// Platform-aware monospace font family.
final String _defaultMonoFont = Platform.isIOS || Platform.isMacOS
    ? 'Menlo'
    : 'monospace';

/// Regex to find URLs in text.
final _urlRegex = RegExp(
  r'https?://[^\s<>\[\]{}|\\^`"]+',
  caseSensitive: false,
);

class TerminalView extends StatefulWidget {
  TerminalView({
    super.key,
    required this.screenState,
    this.theme = TerminalTheme.tokyoNight,
    this.fontSize = 14.0,
    String? fontFamily,
    this.padding = const EdgeInsets.symmetric(horizontal: 4, vertical: 2),
    this.scrollbackLength = 0,
    this.scrollOffset = 0,
    this.onSizeCalculated,
    this.onScrollOffsetChanged,
  }) : fontFamily = fontFamily ?? _defaultMonoFont;

  final TerminalScreenState? screenState;
  final TerminalTheme theme;
  final double fontSize;
  final String fontFamily;
  final EdgeInsets padding;
  final int scrollbackLength;
  final int scrollOffset;
  final void Function(int rows, int cols)? onSizeCalculated;
  final void Function(int offset)? onScrollOffsetChanged;

  @override
  State<TerminalView> createState() => _TerminalViewState();
}

class _TerminalViewState extends State<TerminalView> {
  double _cellWidth = 0;
  double _cellHeight = 0;

  int _lastRows = -1;
  int _lastCols = -1;

  double _scrollAccumulator = 0;

  // Text selection
  CellPos? _selectionStart;
  CellPos? _selectionEnd;
  bool _selecting = false;
  bool _showHandles = false;
  Offset? _lastLongPressGlobal;

  @override
  void initState() {
    super.initState();
    _measureCell();
  }

  void _measureCell() {
    final tp = TextPainter(
      text: TextSpan(
        text: 'M',
        style: TextStyle(
          fontSize: widget.fontSize,
          fontFamily: widget.fontFamily,
          height: 1.2,
        ),
      ),
      textDirection: TextDirection.ltr,
    )..layout();
    _cellWidth = tp.width;
    _cellHeight = tp.height;
  }

  @override
  void didUpdateWidget(TerminalView oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.fontSize != widget.fontSize ||
        oldWidget.fontFamily != widget.fontFamily) {
      _measureCell();
      _lastRows = -1;
      _lastCols = -1;
    }
  }

  CellPos _posFromOffset(Offset local) {
    final col = ((local.dx - widget.padding.left) / _cellWidth).floor();
    final row = ((local.dy - widget.padding.top) / _cellHeight).floor();
    return (
      row: row.clamp(0, (_lastRows > 0 ? _lastRows : 24) - 1),
      col: col.clamp(0, (_lastCols > 0 ? _lastCols : 80) - 1),
    );
  }

  /// Pixel offset for the top-left corner of a cell.
  Offset _offsetFromPos(CellPos pos) {
    return Offset(
      pos.col * _cellWidth + widget.padding.left,
      pos.row * _cellHeight + widget.padding.top,
    );
  }

  void _clearSelection() {
    if (_selectionStart != null || _selectionEnd != null || _showHandles) {
      setState(() {
        _selectionStart = null;
        _selectionEnd = null;
        _selecting = false;
        _showHandles = false;
      });
    }
  }

  /// Normalized start/end (start always before end).
  (CellPos, CellPos)? get _normalizedSelection {
    if (_selectionStart == null || _selectionEnd == null) return null;
    var s = _selectionStart!;
    var e = _selectionEnd!;
    if (s.row > e.row || (s.row == e.row && s.col > e.col)) {
      final tmp = s;
      s = e;
      e = tmp;
    }
    return (s, e);
  }

  String _getSelectedText() {
    final sel = _normalizedSelection;
    if (sel == null || widget.screenState == null) return '';

    final (start, end) = sel;
    final ss = widget.screenState!;
    final buf = StringBuffer();
    for (var r = start.row; r <= end.row; r++) {
      final colStart = r == start.row ? start.col : 0;
      final colEnd = r == end.row ? end.col : ss.cols - 1;
      for (var c = colStart; c <= colEnd; c++) {
        if (r < ss.rows && c < ss.cols) {
          buf.write(ss.cellAt(r, c).char);
        }
      }
      if (r < end.row) buf.writeln();
    }
    return buf.toString().trimRight();
  }

  String? _findUrl(String selectedText) {
    final match = _urlRegex.firstMatch(selectedText);
    if (match != null) return match.group(0);

    if (_selectionStart != null && widget.screenState != null) {
      final ss = widget.screenState!;
      final row = _selectionStart!.row;
      if (row < ss.rows) {
        final buf = StringBuffer();
        for (var c = 0; c < ss.cols; c++) {
          buf.write(ss.cellAt(row, c).char);
        }
        final rowMatch = _urlRegex.firstMatch(buf.toString());
        if (rowMatch != null) return rowMatch.group(0);
      }
    }
    return null;
  }

  Future<void> _showContextMenu(Offset globalPosition) async {
    final text = _getSelectedText();
    if (text.isEmpty) {
      _clearSelection();
      return;
    }

    final url = _findUrl(text);

    final items = <PopupMenuEntry<String>>[
      const PopupMenuItem(value: 'copy', child: Text('Copy')),
      if (url != null)
        PopupMenuItem(
          value: 'open_url',
          child: Text(
            'Open URL',
            style: TextStyle(color: Theme.of(context).colorScheme.primary),
          ),
        ),
    ];

    final result = await showMenu<String>(
      context: context,
      position: RelativeRect.fromLTRB(
        globalPosition.dx,
        globalPosition.dy - 48,
        globalPosition.dx + 1,
        globalPosition.dy,
      ),
      items: items,
    );

    switch (result) {
      case 'copy':
        await Clipboard.setData(ClipboardData(text: text));
      case 'open_url':
        if (url != null) {
          final uri = Uri.tryParse(url);
          if (uri != null) await launchUrl(uri);
        }
    }

    _clearSelection();
  }

  void _onHandleDrag(bool isStart, Offset localPosition) {
    final pos = _posFromOffset(localPosition);
    setState(() {
      if (isStart) {
        _selectionStart = pos;
      } else {
        _selectionEnd = pos;
      }
    });
  }

  @override
  Widget build(BuildContext context) {
    return LayoutBuilder(
      builder: (context, constraints) {
        if (_cellWidth <= 0 || _cellHeight <= 0) {
          return Container(color: widget.theme.background);
        }

        final innerWidth = constraints.maxWidth - widget.padding.horizontal;
        final innerHeight = constraints.maxHeight - widget.padding.vertical;
        final cols = (innerWidth / _cellWidth).floor();
        final rows = (innerHeight / _cellHeight).floor();

        if (cols > 0 && rows > 0 && (cols != _lastCols || rows != _lastRows)) {
          _lastCols = cols;
          _lastRows = rows;
          WidgetsBinding.instance.addPostFrameCallback((_) {
            widget.onSizeCalculated?.call(rows, cols);
          });
        }

        if (widget.screenState == null) {
          return Container(color: widget.theme.background);
        }

        return Stack(
          children: [
            // Terminal + gestures
            GestureDetector(
              onVerticalDragUpdate: (details) {
                _scrollAccumulator += details.delta.dy;
                final lineDelta = (_scrollAccumulator / _cellHeight).truncate();
                if (lineDelta != 0) {
                  _scrollAccumulator -= lineDelta * _cellHeight;
                  final newOffset = (widget.scrollOffset + lineDelta).clamp(
                    0,
                    widget.scrollbackLength,
                  );
                  widget.onScrollOffsetChanged?.call(newOffset);
                }
              },
              onVerticalDragEnd: (_) => _scrollAccumulator = 0,
              onLongPressStart: (details) {
                final pos = _posFromOffset(details.localPosition);
                setState(() {
                  _selectionStart = pos;
                  _selectionEnd = pos;
                  _selecting = true;
                  _showHandles = false;
                });
                _lastLongPressGlobal = details.globalPosition;
              },
              onLongPressMoveUpdate: (details) {
                if (_selecting) {
                  final pos = _posFromOffset(details.localPosition);
                  setState(() => _selectionEnd = pos);
                  _lastLongPressGlobal = details.globalPosition;
                }
              },
              onLongPressEnd: (_) {
                if (_selecting) {
                  setState(() {
                    _selecting = false;
                    _showHandles = true;
                  });
                  if (_lastLongPressGlobal != null) {
                    _showContextMenu(_lastLongPressGlobal!);
                  }
                }
              },
              onTap: _clearSelection,
              child: Container(
                color: widget.theme.background,
                padding: widget.padding,
                child: ClipRect(
                  child: CustomPaint(
                    size: Size(innerWidth, innerHeight),
                    painter: TerminalPainter(
                      screenState: widget.screenState!,
                      theme: widget.theme,
                      cellWidth: _cellWidth,
                      cellHeight: _cellHeight,
                      fontSize: widget.fontSize,
                      fontFamily: widget.fontFamily,
                      selectionStart: _selectionStart,
                      selectionEnd: _selectionEnd,
                    ),
                  ),
                ),
              ),
            ),

            // Selection handles
            if (_showHandles && _normalizedSelection != null)
              ..._buildHandles(),
          ],
        );
      },
    );
  }

  List<Widget> _buildHandles() {
    final (start, end) = _normalizedSelection!;
    const handleSize = 20.0;

    // Left handle: bottom-left of start cell
    final startOffset = _offsetFromPos(start);
    // Right handle: bottom-right of end cell
    final endOffset = Offset(
      (end.col + 1) * _cellWidth + widget.padding.left,
      end.row * _cellHeight + widget.padding.top,
    );

    return [
      // Start handle (left)
      Positioned(
        left: startOffset.dx - handleSize / 2,
        top: startOffset.dy + _cellHeight,
        child: GestureDetector(
          onPanUpdate: (d) {
            final box = context.findRenderObject() as RenderBox;
            final local = box.globalToLocal(d.globalPosition);
            _onHandleDrag(true, local);
          },
          onPanEnd: (_) {
            if (_lastLongPressGlobal != null) {
              // Refresh menu position near end handle
              final box = context.findRenderObject() as RenderBox;
              final endPos = _offsetFromPos(_normalizedSelection!.$2);
              _lastLongPressGlobal = box.localToGlobal(
                Offset(endPos.dx, endPos.dy),
              );
            }
          },
          child: _SelectionHandle(
            color: Theme.of(context).colorScheme.primary,
            size: handleSize,
            isLeft: true,
          ),
        ),
      ),
      // End handle (right)
      Positioned(
        left: endOffset.dx - handleSize / 2,
        top: endOffset.dy + _cellHeight,
        child: GestureDetector(
          onPanUpdate: (d) {
            final box = context.findRenderObject() as RenderBox;
            final local = box.globalToLocal(d.globalPosition);
            _onHandleDrag(false, local);
          },
          onPanEnd: (_) {
            if (_lastLongPressGlobal != null) {
              final box = context.findRenderObject() as RenderBox;
              final endPos = _offsetFromPos(_normalizedSelection!.$2);
              _lastLongPressGlobal = box.localToGlobal(
                Offset(endPos.dx, endPos.dy),
              );
            }
          },
          child: _SelectionHandle(
            color: Theme.of(context).colorScheme.primary,
            size: handleSize,
            isLeft: false,
          ),
        ),
      ),
    ];
  }
}

/// Teardrop-shaped selection handle.
class _SelectionHandle extends StatelessWidget {
  const _SelectionHandle({
    required this.color,
    required this.size,
    required this.isLeft,
  });

  final Color color;
  final double size;
  final bool isLeft;

  @override
  Widget build(BuildContext context) {
    return SizedBox(
      width: size,
      height: size + 6,
      child: CustomPaint(
        painter: _HandlePainter(color: color, isLeft: isLeft),
      ),
    );
  }
}

class _HandlePainter extends CustomPainter {
  _HandlePainter({required this.color, required this.isLeft});

  final Color color;
  final bool isLeft;

  @override
  void paint(Canvas canvas, Size size) {
    final paint = Paint()
      ..color = color
      ..style = PaintingStyle.fill;

    final cx = size.width / 2;
    final r = size.width / 2 - 1;

    // Vertical line from top
    canvas.drawRect(Rect.fromLTWH(cx - 1, 0, 2, r), paint);

    // Circle at bottom
    canvas.drawCircle(Offset(cx, r + r), r, paint);
  }

  @override
  bool shouldRepaint(_HandlePainter oldDelegate) =>
      color != oldDelegate.color || isLeft != oldDelegate.isLeft;
}
