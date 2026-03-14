import 'dart:async';
import 'dart:convert';
import 'dart:typed_data';

import 'ghostty_platform.dart';
import 'types/terminal_cell.dart';
import 'types/terminal_config.dart';
import 'types/terminal_event.dart';

/// Pure Dart VT terminal emulator implementing [GhosttyPlatform].
///
/// This is a stopgap until libghostty-vt native library is compiled.
/// Supports basic VT100/VT220/xterm escape sequences sufficient for
/// interactive SSH sessions (bash, vim, top, etc.).
class DartTerminalEmulator extends GhosttyPlatform {
  int _nextHandle = 1;
  final Map<int, _TerminalInstance> _terminals = {};

  @override
  int createTerminal(GhosttyTerminalConfig config) {
    final handle = _nextHandle++;
    _terminals[handle] = _TerminalInstance(
      rows: config.rows,
      cols: config.cols,
      scrollbackLines: config.scrollbackLines,
      defaultFg: config.defaultFg,
      defaultBg: config.defaultBg,
    );
    return handle;
  }

  @override
  void destroyTerminal(int handle) {
    _terminals.remove(handle)?.dispose();
  }

  @override
  void writeToTerminal(int handle, Uint8List data) {
    _terminals[handle]?.write(data);
  }

  @override
  void resizeTerminal(int handle, int rows, int cols) {
    _terminals[handle]?.resize(rows, cols);
  }

  @override
  Stream<TerminalEvent> terminalEvents(int handle) {
    return _terminals[handle]?.events ?? const Stream.empty();
  }

  @override
  TerminalScreenState getScreenState(int handle) {
    final term = _terminals[handle];
    if (term == null) {
      throw StateError('Terminal handle $handle not found');
    }
    return term.getScreenState();
  }

  /// Returns screen state with scrollback offset (0 = live, positive = scrolled up).
  @override
  TerminalScreenState getScreenStateWithScrollback(
    int handle,
    int scrollOffset,
  ) {
    final term = _terminals[handle];
    if (term == null) {
      throw StateError('Terminal handle $handle not found');
    }
    return term.getScreenStateWithScrollback(scrollOffset);
  }

  /// Returns the number of scrollback lines for [handle].
  @override
  int getScrollbackLength(int handle) {
    return _terminals[handle]?.scrollbackLength ?? 0;
  }

  /// Stream that fires whenever the screen state changes for [handle].
  Stream<void> screenChanges(int handle) {
    return _terminals[handle]?.onScreenChange ?? const Stream.empty();
  }
}

enum _ParserState { ground, escape, csiEntry, csiParam, oscString }

class _TerminalInstance {
  _TerminalInstance({
    required this.rows,
    required this.cols,
    this.scrollbackLines = 10000,
    required this.defaultFg,
    required this.defaultBg,
  }) {
    _scrollBottom = rows - 1;
    _currentFg = defaultFg;
    _currentBg = defaultBg;
    _initBuffer();
  }

  int rows;
  int cols;
  final int scrollbackLines;
  final int defaultFg;
  final int defaultBg;

  late List<List<TerminalCell>> _buffer;

  // Scrollback buffer (most recent at end)
  final List<List<TerminalCell>> _scrollbackBuffer = [];

  int get scrollbackLength => _scrollbackBuffer.length;

  // Cursor
  int _cursorRow = 0;
  int _cursorCol = 0;
  bool _cursorVisible = true;

  // Saved cursor
  int _savedCursorRow = 0;
  int _savedCursorCol = 0;

  // Current text attributes
  late int _currentFg;
  late int _currentBg;
  bool _bold = false;
  bool _italic = false;
  bool _underline = false;
  bool _strikethrough = false;
  bool _inverse = false;

  // Parser state
  _ParserState _state = _ParserState.ground;
  final List<int> _params = [];
  int _currentParam = -1;
  bool _privateMarker = false;
  final StringBuffer _oscString = StringBuffer();

  // Scroll region
  int _scrollTop = 0;
  late int _scrollBottom;

  // UTF-8 decoder
  final _utf8Decoder = const Utf8Decoder(allowMalformed: true);

  // Events
  final _eventController = StreamController<TerminalEvent>.broadcast();
  Stream<TerminalEvent> get events => _eventController.stream;

  final _screenChangeController = StreamController<void>.broadcast();
  Stream<void> get onScreenChange => _screenChangeController.stream;

  // Alternate screen buffer
  List<List<TerminalCell>>? _altBuffer;
  int _altCursorRow = 0;
  int _altCursorCol = 0;
  bool _useAltBuffer = false;

  void _initBuffer() {
    _buffer = List.generate(
      rows,
      (_) => List.filled(
        cols,
        TerminalCell(char: ' ', fg: defaultFg, bg: defaultBg),
      ),
    );
  }

  void dispose() {
    _eventController.close();
    _screenChangeController.close();
  }

  void write(Uint8List data) {
    final text = _utf8Decoder.convert(data);
    for (final codeUnit in text.runes) {
      _processCodePoint(codeUnit);
    }
    _screenChangeController.add(null);
  }

  void resize(int newRows, int newCols) {
    if (newRows == rows && newCols == cols) return;
    if (newRows <= 0 || newCols <= 0) return;

    final newBuffer = List.generate(
      newRows,
      (r) => List.generate(newCols, (c) {
        if (r < rows && c < cols) return _buffer[r][c];
        return TerminalCell(char: ' ', fg: defaultFg, bg: defaultBg);
      }),
    );

    _buffer = newBuffer;
    rows = newRows;
    cols = newCols;
    _scrollBottom = rows - 1;

    if (_cursorRow >= rows) _cursorRow = rows - 1;
    if (_cursorCol >= cols) _cursorCol = cols - 1;
  }

  TerminalScreenState getScreenState() {
    final cells = <TerminalCell>[];
    for (var r = 0; r < rows; r++) {
      for (var c = 0; c < cols; c++) {
        cells.add(_buffer[r][c]);
      }
    }
    return TerminalScreenState(
      rows: rows,
      cols: cols,
      cells: cells,
      cursorRow: _cursorRow,
      cursorCol: _cursorCol,
      cursorVisible: _cursorVisible,
    );
  }

  /// Returns screen state with scrollback.
  /// [scrollOffset] 0 = live screen, positive = lines scrolled up.
  TerminalScreenState getScreenStateWithScrollback(int scrollOffset) {
    if (scrollOffset <= 0 || _useAltBuffer) return getScreenState();

    final offset = scrollOffset.clamp(0, _scrollbackBuffer.length);
    final cells = <TerminalCell>[];
    final blank = TerminalCell(char: ' ', fg: defaultFg, bg: defaultBg);

    // Combined view: scrollback tail + buffer top
    // scrollback starts at (_scrollbackBuffer.length - offset)
    final scrollbackStart = _scrollbackBuffer.length - offset;
    final scrollbackRowsToShow = offset.clamp(0, rows);
    final bufferRowsToShow = rows - scrollbackRowsToShow;

    for (var r = 0; r < scrollbackRowsToShow; r++) {
      final sbRow = scrollbackStart + r;
      if (sbRow >= 0 && sbRow < _scrollbackBuffer.length) {
        final line = _scrollbackBuffer[sbRow];
        for (var c = 0; c < cols; c++) {
          cells.add(c < line.length ? line[c] : blank);
        }
      } else {
        for (var c = 0; c < cols; c++) {
          cells.add(blank);
        }
      }
    }

    for (var r = 0; r < bufferRowsToShow; r++) {
      for (var c = 0; c < cols; c++) {
        cells.add(_buffer[r][c]);
      }
    }

    return TerminalScreenState(
      rows: rows,
      cols: cols,
      cells: cells,
      cursorRow: _cursorRow + scrollbackRowsToShow,
      cursorCol: _cursorCol,
      cursorVisible: false, // Hide cursor when scrolled up
    );
  }

  // --- VT Parser ---

  void _processCodePoint(int cp) {
    switch (_state) {
      case _ParserState.ground:
        _processGround(cp);
      case _ParserState.escape:
        _processEscape(cp);
      case _ParserState.csiEntry:
      case _ParserState.csiParam:
        _processCsi(cp);
      case _ParserState.oscString:
        _processOsc(cp);
    }
  }

  void _processGround(int cp) {
    switch (cp) {
      case 0x00: // NUL — ignore
        break;
      case 0x07: // BEL
        _eventController.add(const TerminalBellEvent());
      case 0x08: // BS
        if (_cursorCol > 0) _cursorCol--;
      case 0x09: // HT
        _cursorCol = ((_cursorCol ~/ 8) + 1) * 8;
        if (_cursorCol >= cols) _cursorCol = cols - 1;
      case 0x0A || 0x0B || 0x0C: // LF, VT, FF
        _lineFeed();
      case 0x0D: // CR
        _cursorCol = 0;
      case 0x1B: // ESC
        _state = _ParserState.escape;
        _params.clear();
        _currentParam = -1;
        _privateMarker = false;
      default:
        if (cp >= 0x20) {
          _putChar(String.fromCharCode(cp));
        }
    }
  }

  void _processEscape(int cp) {
    switch (cp) {
      case 0x5B: // [  → CSI
        _state = _ParserState.csiEntry;
      case 0x5D: // ]  → OSC
        _state = _ParserState.oscString;
        _oscString.clear();
      case 0x44: // D  → IND (Index)
        _lineFeed();
        _state = _ParserState.ground;
      case 0x4D: // M  → RI (Reverse Index)
        _reverseIndex();
        _state = _ParserState.ground;
      case 0x45: // E  → NEL (Next Line)
        _cursorCol = 0;
        _lineFeed();
        _state = _ParserState.ground;
      case 0x63: // c  → RIS (Full Reset)
        _fullReset();
        _state = _ParserState.ground;
      case 0x37: // 7  → DECSC (Save Cursor)
        _savedCursorRow = _cursorRow;
        _savedCursorCol = _cursorCol;
        _state = _ParserState.ground;
      case 0x38: // 8  → DECRC (Restore Cursor)
        _cursorRow = _savedCursorRow;
        _cursorCol = _savedCursorCol;
        _state = _ParserState.ground;
      case 0x28: // (  → Designate G0 Character Set — consume next byte
        _state = _ParserState.ground; // simplified: ignore charset designation
      default:
        _state = _ParserState.ground;
    }
  }

  void _processCsi(int cp) {
    if (cp >= 0x30 && cp <= 0x39) {
      // Digit — accumulate parameter
      if (_currentParam < 0) _currentParam = 0;
      _currentParam = _currentParam * 10 + (cp - 0x30);
      _state = _ParserState.csiParam;
      return;
    }
    if (cp == 0x3B) {
      // ;  → separator
      _params.add(_currentParam < 0 ? 0 : _currentParam);
      _currentParam = -1;
      _state = _ParserState.csiParam;
      return;
    }
    if (cp == 0x3F) {
      // ?  → private marker
      _privateMarker = true;
      return;
    }

    // Final byte — execute CSI sequence
    if (_currentParam >= 0) _params.add(_currentParam);

    _executeCsi(cp);
    _state = _ParserState.ground;
  }

  void _executeCsi(int finalByte) {
    final p0 = _params.isNotEmpty ? _params[0] : 0;

    if (_privateMarker) {
      _executeCsiPrivate(finalByte, p0);
      return;
    }

    switch (finalByte) {
      case 0x41: // A → CUU (Cursor Up)
        _cursorRow -= (p0 == 0 ? 1 : p0);
        if (_cursorRow < 0) _cursorRow = 0;
      case 0x42: // B → CUD (Cursor Down)
        _cursorRow += (p0 == 0 ? 1 : p0);
        if (_cursorRow >= rows) _cursorRow = rows - 1;
      case 0x43: // C → CUF (Cursor Forward)
        _cursorCol += (p0 == 0 ? 1 : p0);
        if (_cursorCol >= cols) _cursorCol = cols - 1;
      case 0x44: // D → CUB (Cursor Back)
        _cursorCol -= (p0 == 0 ? 1 : p0);
        if (_cursorCol < 0) _cursorCol = 0;
      case 0x45: // E → CNL (Cursor Next Line)
        _cursorCol = 0;
        _cursorRow += (p0 == 0 ? 1 : p0);
        if (_cursorRow >= rows) _cursorRow = rows - 1;
      case 0x46: // F → CPL (Cursor Previous Line)
        _cursorCol = 0;
        _cursorRow -= (p0 == 0 ? 1 : p0);
        if (_cursorRow < 0) _cursorRow = 0;
      case 0x47: // G → CHA (Cursor Character Absolute)
        _cursorCol = (p0 == 0 ? 1 : p0) - 1;
        _clampCursor();
      case 0x48 || 0x66: // H, f → CUP (Cursor Position)
        _cursorRow = (p0 == 0 ? 1 : p0) - 1;
        _cursorCol =
            (_params.length > 1 ? (_params[1] == 0 ? 1 : _params[1]) : 1) - 1;
        _clampCursor();
      case 0x4A: // J → ED (Erase in Display)
        _eraseDisplay(p0);
      case 0x4B: // K → EL (Erase in Line)
        _eraseLine(p0);
      case 0x4C: // L → IL (Insert Lines)
        _insertLines(p0 == 0 ? 1 : p0);
      case 0x4D: // M → DL (Delete Lines)
        _deleteLines(p0 == 0 ? 1 : p0);
      case 0x50: // P → DCH (Delete Characters)
        _deleteChars(p0 == 0 ? 1 : p0);
      case 0x53: // S → SU (Scroll Up)
        _scrollUp(p0 == 0 ? 1 : p0);
      case 0x54: // T → SD (Scroll Down)
        _scrollDown(p0 == 0 ? 1 : p0);
      case 0x58: // X → ECH (Erase Characters)
        _eraseChars(p0 == 0 ? 1 : p0);
      case 0x40: // @ → ICH (Insert Characters)
        _insertChars(p0 == 0 ? 1 : p0);
      case 0x64: // d → VPA (Vertical Position Absolute)
        _cursorRow = (p0 == 0 ? 1 : p0) - 1;
        _clampCursor();
      case 0x6D: // m → SGR (Select Graphic Rendition)
        _executeSgr(_params.isEmpty ? [0] : _params);
      case 0x72: // r → DECSTBM (Set Scrolling Region)
        _scrollTop = (p0 == 0 ? 1 : p0) - 1;
        _scrollBottom =
            (_params.length > 1 && _params[1] > 0 ? _params[1] : rows) - 1;
        _cursorRow = 0;
        _cursorCol = 0;
      case 0x6E: // n → DSR (Device Status Report) — ignore
        break;
      case 0x68: // h → SM (Set Mode) — ignore non-private
        break;
      case 0x6C: // l → RM (Reset Mode) — ignore non-private
        break;
    }
  }

  void _executeCsiPrivate(int finalByte, int p0) {
    switch (finalByte) {
      case 0x68: // h → DECSET
        switch (p0) {
          case 25: // DECTCEM — Show cursor
            _cursorVisible = true;
          case 1049: // Alternate screen buffer + save cursor
            _enterAltScreen();
          case 47 || 1047: // Alternate screen buffer
            _enterAltScreen();
        }
      case 0x6C: // l → DECRST
        switch (p0) {
          case 25: // DECTCEM — Hide cursor
            _cursorVisible = false;
          case 1049: // Restore main screen buffer + restore cursor
            _leaveAltScreen();
          case 47 || 1047: // Main screen buffer
            _leaveAltScreen();
        }
    }
  }

  void _processOsc(int cp) {
    if (cp == 0x07 || cp == 0x1B) {
      // BEL or ESC terminates OSC
      final content = _oscString.toString();
      final semicolonIdx = content.indexOf(';');
      if (semicolonIdx >= 0) {
        final cmd = content.substring(0, semicolonIdx);
        final param = content.substring(semicolonIdx + 1);
        if (cmd == '0' || cmd == '2') {
          _eventController.add(TerminalTitleChangeEvent(param));
        }
        if (cmd == '9998') {
          try {
            final json = jsonDecode(param) as Map<String, dynamic>;
            final summary = json['summary'] as String?;
            _eventController.add(
              TerminalNotificationEvent(
                eventType: json['event'] as String? ?? 'unknown',
                summary: summary != null && summary.length > 200
                    ? summary.substring(0, 200)
                    : summary,
              ),
            );
          } catch (_) {
            // Malformed JSON — silently ignore
          }
        }
      }
      _state = cp == 0x1B ? _ParserState.escape : _ParserState.ground;
      return;
    }
    if (cp == 0x9C) {
      // ST (String Terminator)
      _state = _ParserState.ground;
      return;
    }
    if (_oscString.length > 4096) {
      _oscString.clear();
      _state = _ParserState.ground;
      return;
    }
    _oscString.writeCharCode(cp);
  }

  // --- Text operations ---

  void _putChar(String ch) {
    if (_cursorCol >= cols) {
      _cursorCol = 0;
      _lineFeed();
    }
    _buffer[_cursorRow][_cursorCol] = TerminalCell(
      char: ch,
      fg: _currentFg,
      bg: _currentBg,
      bold: _bold,
      italic: _italic,
      underline: _underline,
      strikethrough: _strikethrough,
      inverse: _inverse,
    );
    _cursorCol++;
  }

  void _lineFeed() {
    if (_cursorRow == _scrollBottom) {
      _scrollUp(1);
    } else if (_cursorRow < rows - 1) {
      _cursorRow++;
    }
  }

  void _reverseIndex() {
    if (_cursorRow == _scrollTop) {
      _scrollDown(1);
    } else if (_cursorRow > 0) {
      _cursorRow--;
    }
  }

  void _scrollUp(int n) {
    for (var i = 0; i < n; i++) {
      final removedLine = _buffer.removeAt(_scrollTop);
      // Save to scrollback only for main buffer and when scrolling at top
      if (!_useAltBuffer && _scrollTop == 0) {
        _scrollbackBuffer.add(removedLine);
        if (_scrollbackBuffer.length > scrollbackLines) {
          _scrollbackBuffer.removeAt(0);
        }
      }
      _buffer.insert(
        _scrollBottom,
        List.filled(
          cols,
          TerminalCell(char: ' ', fg: defaultFg, bg: defaultBg),
        ),
      );
    }
  }

  void _scrollDown(int n) {
    for (var i = 0; i < n; i++) {
      _buffer.removeAt(_scrollBottom);
      _buffer.insert(
        _scrollTop,
        List.filled(
          cols,
          TerminalCell(char: ' ', fg: defaultFg, bg: defaultBg),
        ),
      );
    }
  }

  void _eraseDisplay(int mode) {
    final blank = TerminalCell(char: ' ', fg: defaultFg, bg: defaultBg);
    switch (mode) {
      case 0: // Below
        for (var c = _cursorCol; c < cols; c++) {
          _buffer[_cursorRow][c] = blank;
        }
        for (var r = _cursorRow + 1; r < rows; r++) {
          for (var c = 0; c < cols; c++) {
            _buffer[r][c] = blank;
          }
        }
      case 1: // Above
        for (var r = 0; r < _cursorRow; r++) {
          for (var c = 0; c < cols; c++) {
            _buffer[r][c] = blank;
          }
        }
        for (var c = 0; c <= _cursorCol; c++) {
          _buffer[_cursorRow][c] = blank;
        }
      case 2 || 3: // All
        for (var r = 0; r < rows; r++) {
          for (var c = 0; c < cols; c++) {
            _buffer[r][c] = blank;
          }
        }
    }
  }

  void _eraseLine(int mode) {
    final blank = TerminalCell(char: ' ', fg: defaultFg, bg: defaultBg);
    switch (mode) {
      case 0: // Right
        for (var c = _cursorCol; c < cols; c++) {
          _buffer[_cursorRow][c] = blank;
        }
      case 1: // Left
        for (var c = 0; c <= _cursorCol; c++) {
          _buffer[_cursorRow][c] = blank;
        }
      case 2: // All
        for (var c = 0; c < cols; c++) {
          _buffer[_cursorRow][c] = blank;
        }
    }
  }

  void _insertLines(int n) {
    for (var i = 0; i < n; i++) {
      if (_cursorRow <= _scrollBottom) {
        _buffer.removeAt(_scrollBottom);
        _buffer.insert(
          _cursorRow,
          List.filled(
            cols,
            TerminalCell(char: ' ', fg: defaultFg, bg: defaultBg),
          ),
        );
      }
    }
  }

  void _deleteLines(int n) {
    for (var i = 0; i < n; i++) {
      if (_cursorRow <= _scrollBottom) {
        _buffer.removeAt(_cursorRow);
        _buffer.insert(
          _scrollBottom,
          List.filled(
            cols,
            TerminalCell(char: ' ', fg: defaultFg, bg: defaultBg),
          ),
        );
      }
    }
  }

  void _deleteChars(int n) {
    final row = _buffer[_cursorRow];
    final blank = TerminalCell(char: ' ', fg: defaultFg, bg: defaultBg);
    for (var i = _cursorCol; i < cols; i++) {
      final src = i + n;
      row[i] = src < cols ? row[src] : blank;
    }
  }

  void _insertChars(int n) {
    final row = _buffer[_cursorRow];
    final blank = TerminalCell(char: ' ', fg: defaultFg, bg: defaultBg);
    for (var i = cols - 1; i >= _cursorCol + n; i--) {
      row[i] = row[i - n];
    }
    for (var i = _cursorCol; i < _cursorCol + n && i < cols; i++) {
      row[i] = blank;
    }
  }

  void _eraseChars(int n) {
    final blank = TerminalCell(char: ' ', fg: defaultFg, bg: defaultBg);
    for (var i = _cursorCol; i < _cursorCol + n && i < cols; i++) {
      _buffer[_cursorRow][i] = blank;
    }
  }

  // --- SGR ---

  void _executeSgr(List<int> params) {
    var i = 0;
    while (i < params.length) {
      final p = params[i];
      switch (p) {
        case 0:
          _resetAttributes();
        case 1:
          _bold = true;
        case 2: // Dim — treat as not bold
          _bold = false;
        case 3:
          _italic = true;
        case 4:
          _underline = true;
        case 7:
          _inverse = true;
        case 9:
          _strikethrough = true;
        case 22:
          _bold = false;
        case 23:
          _italic = false;
        case 24:
          _underline = false;
        case 27:
          _inverse = false;
        case 29:
          _strikethrough = false;
        case >= 30 && <= 37:
          _currentFg = _ansiColorToArgb(p - 30, _bold);
        case 38:
          i = _parseExtendedColor(params, i, isFg: true);
        case 39:
          _currentFg = defaultFg;
        case >= 40 && <= 47:
          _currentBg = _ansiColorToArgb(p - 40, false);
        case 48:
          i = _parseExtendedColor(params, i, isFg: false);
        case 49:
          _currentBg = defaultBg;
        case >= 90 && <= 97:
          _currentFg = _ansiColorToArgb(p - 90 + 8, false);
        case >= 100 && <= 107:
          _currentBg = _ansiColorToArgb(p - 100 + 8, false);
      }
      i++;
    }
  }

  void _resetAttributes() {
    _currentFg = defaultFg;
    _currentBg = defaultBg;
    _bold = false;
    _italic = false;
    _underline = false;
    _strikethrough = false;
    _inverse = false;
  }

  int _parseExtendedColor(List<int> params, int i, {required bool isFg}) {
    if (i + 1 >= params.length) return i;
    final mode = params[i + 1];
    if (mode == 5 && i + 2 < params.length) {
      // 256-color: 38;5;N
      final color = _color256ToArgb(params[i + 2]);
      if (isFg) {
        _currentFg = color;
      } else {
        _currentBg = color;
      }
      return i + 2;
    } else if (mode == 2 && i + 4 < params.length) {
      // True color: 38;2;R;G;B
      final r = params[i + 2];
      final g = params[i + 3];
      final b = params[i + 4];
      final color = 0xFF000000 | (r << 16) | (g << 8) | b;
      if (isFg) {
        _currentFg = color;
      } else {
        _currentBg = color;
      }
      return i + 4;
    }
    return i;
  }

  // Standard 16 ANSI colors (matching Tokyo Night theme)
  static const _ansiColors = [
    0xFF15161E, // 0: black
    0xFFF7768E, // 1: red
    0xFF9ECE6A, // 2: green
    0xFFE0AF68, // 3: yellow
    0xFF7AA2F7, // 4: blue
    0xFFBB9AF7, // 5: magenta
    0xFF7DCFFF, // 6: cyan
    0xFFA9B1D6, // 7: white
    0xFF414868, // 8: bright black
    0xFFF7768E, // 9: bright red
    0xFF9ECE6A, // 10: bright green
    0xFFE0AF68, // 11: bright yellow
    0xFF7AA2F7, // 12: bright blue
    0xFFBB9AF7, // 13: bright magenta
    0xFF7DCFFF, // 14: bright cyan
    0xFFC0CAF5, // 15: bright white
  ];

  int _ansiColorToArgb(int index, bool bright) {
    if (bright && index < 8) index += 8;
    if (index >= 0 && index < 16) return _ansiColors[index];
    return defaultFg;
  }

  int _color256ToArgb(int index) {
    if (index < 16) return _ansiColors[index];
    if (index < 232) {
      // 6x6x6 color cube
      final i = index - 16;
      final r = (i ~/ 36) * 51;
      final g = ((i % 36) ~/ 6) * 51;
      final b = (i % 6) * 51;
      return 0xFF000000 | (r << 16) | (g << 8) | b;
    }
    // Grayscale ramp
    final gray = 8 + (index - 232) * 10;
    return 0xFF000000 | (gray << 16) | (gray << 8) | gray;
  }

  // --- Alternate screen buffer ---

  void _enterAltScreen() {
    if (_useAltBuffer) return;
    _useAltBuffer = true;
    _altCursorRow = _cursorRow;
    _altCursorCol = _cursorCol;
    _altBuffer = _buffer;
    _buffer = List.generate(
      rows,
      (_) => List.filled(
        cols,
        TerminalCell(char: ' ', fg: defaultFg, bg: defaultBg),
      ),
    );
    _cursorRow = 0;
    _cursorCol = 0;
  }

  void _leaveAltScreen() {
    if (!_useAltBuffer) return;
    _useAltBuffer = false;
    _buffer = _altBuffer!;
    _altBuffer = null;
    _cursorRow = _altCursorRow;
    _cursorCol = _altCursorCol;
  }

  void _fullReset() {
    _resetAttributes();
    _cursorRow = 0;
    _cursorCol = 0;
    _cursorVisible = true;
    _scrollTop = 0;
    _scrollBottom = rows - 1;
    _initBuffer();
  }

  void _clampCursor() {
    if (_cursorRow < 0) _cursorRow = 0;
    if (_cursorRow >= rows) _cursorRow = rows - 1;
    if (_cursorCol < 0) _cursorCol = 0;
    if (_cursorCol >= cols) _cursorCol = cols - 1;
  }
}
