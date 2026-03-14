import 'dart:convert';
import 'dart:typed_data';

import 'package:ghostty_platform_interface/ghostty_platform_interface.dart';

import 'package:test/test.dart';

void main() {
  late DartTerminalEmulator emulator;
  late int handle;

  setUp(() {
    emulator = DartTerminalEmulator();
    handle = emulator.createTerminal(
      const GhosttyTerminalConfig(
        rows: 24,
        cols: 80,
        defaultFg: 0xFFFFFFFF,
        defaultBg: 0xFF000000,
      ),
    );
  });

  tearDown(() {
    emulator.destroyTerminal(handle);
  });

  Uint8List encode(String s) => Uint8List.fromList(utf8.encode(s));

  TerminalScreenState getState() => emulator.getScreenState(handle);

  String rowText(TerminalScreenState ss, int row) {
    final buf = StringBuffer();
    for (var c = 0; c < ss.cols; c++) {
      buf.write(ss.cellAt(row, c).char);
    }
    return buf.toString().trimRight();
  }

  group('text output', () {
    test('simple text', () {
      emulator.writeToTerminal(handle, encode('Hello'));
      final ss = getState();
      expect(rowText(ss, 0), 'Hello');
    });

    test('newline moves to next row', () {
      emulator.writeToTerminal(handle, encode('Line1\r\nLine2'));
      final ss = getState();
      expect(rowText(ss, 0), 'Line1');
      expect(rowText(ss, 1), 'Line2');
    });

    test('carriage return returns to column 0', () {
      emulator.writeToTerminal(handle, encode('ABCD\rXY'));
      final ss = getState();
      expect(rowText(ss, 0), 'XYCD');
    });

    test('wraps at right edge', () {
      final longLine = 'A' * 80 + 'B';
      emulator.writeToTerminal(handle, encode(longLine));
      final ss = getState();
      expect(rowText(ss, 0), 'A' * 80);
      expect(rowText(ss, 1).startsWith('B'), true);
    });
  });

  group('cursor movement', () {
    test('CUP sets cursor position', () {
      // ESC[5;10H = move to row 5, col 10
      emulator.writeToTerminal(handle, encode('\x1B[5;10HX'));
      final ss = getState();
      expect(ss.cellAt(4, 9).char, 'X');
    });

    test('CUU moves cursor up', () {
      emulator.writeToTerminal(handle, encode('\x1B[5;1H'));
      emulator.writeToTerminal(handle, encode('\x1B[2A')); // up 2
      emulator.writeToTerminal(handle, encode('X'));
      final ss = getState();
      expect(ss.cellAt(2, 0).char, 'X');
    });

    test('CUD moves cursor down', () {
      emulator.writeToTerminal(handle, encode('\x1B[1;1H'));
      emulator.writeToTerminal(handle, encode('\x1B[3B')); // down 3
      emulator.writeToTerminal(handle, encode('X'));
      final ss = getState();
      expect(ss.cellAt(3, 0).char, 'X');
    });

    test('CUF moves cursor forward', () {
      emulator.writeToTerminal(handle, encode('\x1B[1;1H'));
      emulator.writeToTerminal(handle, encode('\x1B[5C')); // right 5
      emulator.writeToTerminal(handle, encode('X'));
      final ss = getState();
      expect(ss.cellAt(0, 5).char, 'X');
    });

    test('CUB moves cursor back', () {
      emulator.writeToTerminal(handle, encode('\x1B[1;10H'));
      emulator.writeToTerminal(handle, encode('\x1B[3D')); // left 3
      emulator.writeToTerminal(handle, encode('X'));
      final ss = getState();
      expect(ss.cellAt(0, 6).char, 'X');
    });

    test('save and restore cursor', () {
      emulator.writeToTerminal(handle, encode('\x1B[3;5H')); // move to 3,5
      emulator.writeToTerminal(handle, encode('\x1B7')); // save
      emulator.writeToTerminal(handle, encode('\x1B[10;10H')); // move away
      emulator.writeToTerminal(handle, encode('\x1B8')); // restore
      emulator.writeToTerminal(handle, encode('X'));
      final ss = getState();
      expect(ss.cellAt(2, 4).char, 'X');
    });
  });

  group('SGR colors', () {
    test('standard foreground color', () {
      // ESC[31m = red foreground
      emulator.writeToTerminal(handle, encode('\x1B[31mR'));
      final ss = getState();
      final cell = ss.cellAt(0, 0);
      expect(cell.char, 'R');
      // Should be ANSI red (index 1) — not white default
      expect(cell.fg, isNot(0xFFFFFFFF));
    });

    test('reset attributes', () {
      emulator.writeToTerminal(handle, encode('\x1B[31mR\x1B[0mN'));
      final ss = getState();
      expect(ss.cellAt(0, 1).fg, 0xFFFFFFFF); // back to default
    });

    test('bold attribute', () {
      emulator.writeToTerminal(handle, encode('\x1B[1mB'));
      final ss = getState();
      expect(ss.cellAt(0, 0).bold, true);
    });

    test('italic attribute', () {
      emulator.writeToTerminal(handle, encode('\x1B[3mI'));
      final ss = getState();
      expect(ss.cellAt(0, 0).italic, true);
    });

    test('underline attribute', () {
      emulator.writeToTerminal(handle, encode('\x1B[4mU'));
      final ss = getState();
      expect(ss.cellAt(0, 0).underline, true);
    });

    test('256-color foreground', () {
      // ESC[38;5;196m = 256-color index 196 (bright red)
      emulator.writeToTerminal(handle, encode('\x1B[38;5;196mX'));
      final ss = getState();
      expect(ss.cellAt(0, 0).fg, isNot(0xFFFFFFFF));
    });

    test('true color foreground', () {
      // ESC[38;2;255;128;0m = true color orange
      emulator.writeToTerminal(handle, encode('\x1B[38;2;255;128;0mX'));
      final ss = getState();
      expect(ss.cellAt(0, 0).fg, 0xFFFF8000);
    });
  });

  group('erase operations', () {
    test('ED 2 clears entire screen', () {
      emulator.writeToTerminal(handle, encode('Hello'));
      emulator.writeToTerminal(handle, encode('\x1B[2J'));
      final ss = getState();
      expect(rowText(ss, 0), '');
    });

    test('ED 0 clears below cursor', () {
      emulator.writeToTerminal(handle, encode('AAAA\r\nBBBB'));
      emulator.writeToTerminal(handle, encode('\x1B[1;3H')); // row 1, col 3
      emulator.writeToTerminal(handle, encode('\x1B[0J')); // erase below
      final ss = getState();
      expect(rowText(ss, 0), 'AA'); // first 2 chars preserved
      expect(rowText(ss, 1), ''); // second row cleared
    });

    test('EL 0 clears to end of line', () {
      emulator.writeToTerminal(handle, encode('ABCDE'));
      emulator.writeToTerminal(handle, encode('\x1B[1;3H')); // col 3
      emulator.writeToTerminal(handle, encode('\x1B[0K')); // erase right
      final ss = getState();
      expect(rowText(ss, 0), 'AB');
    });

    test('EL 2 clears entire line', () {
      emulator.writeToTerminal(handle, encode('ABCDE'));
      emulator.writeToTerminal(handle, encode('\x1B[1;3H'));
      emulator.writeToTerminal(handle, encode('\x1B[2K'));
      final ss = getState();
      expect(rowText(ss, 0), '');
    });
  });

  group('scroll', () {
    test('scroll up pushes content into scrollback', () {
      // Fill first 24 rows then add one more line
      for (var i = 0; i < 25; i++) {
        emulator.writeToTerminal(
          handle,
          encode('Line${i.toString().padLeft(2, '0')}\r\n'),
        );
      }
      // The first line should now be in scrollback
      expect(emulator.getScrollbackLength(handle), greaterThan(0));
    });

    test('scroll region respects DECSTBM', () {
      // Set scroll region rows 5-10
      emulator.writeToTerminal(handle, encode('\x1B[5;10r'));
      // Move to row 10 (bottom of scroll region)
      emulator.writeToTerminal(handle, encode('\x1B[10;1H'));
      // Write text that causes scroll within region
      emulator.writeToTerminal(handle, encode('InRegion\r\n'));
      // Row 1 should be unaffected
      final ss = getState();
      // Row 0 (outside region) should still be blank
      expect(rowText(ss, 0), '');
    });
  });

  group('scrollback', () {
    test('getScreenStateWithScrollback returns history', () {
      // Write enough lines to fill the screen and push some into scrollback
      for (var i = 0; i < 30; i++) {
        emulator.writeToTerminal(
          handle,
          encode('Line${i.toString().padLeft(2, '0')}\r\n'),
        );
      }
      final sbLen = emulator.getScrollbackLength(handle);
      expect(sbLen, greaterThan(0));

      // Get scrollback view
      final sbState = emulator.getScreenStateWithScrollback(handle, sbLen);
      // First row should be from scrollback (first line ever written)
      expect(rowText(sbState, 0), startsWith('Line'));
      // Cursor should be hidden when scrolled
      expect(sbState.cursorVisible, false);
    });

    test('scrollback offset 0 returns live screen', () {
      emulator.writeToTerminal(handle, encode('Hello'));
      final live = getState();
      final scrolled = emulator.getScreenStateWithScrollback(handle, 0);
      expect(rowText(live, 0), rowText(scrolled, 0));
    });
  });

  group('alternate screen buffer', () {
    test('entering alt screen preserves main buffer', () {
      emulator.writeToTerminal(handle, encode('Main'));
      emulator.writeToTerminal(handle, encode('\x1B[?1049h')); // enter alt
      final ss = getState();
      // Alt screen should be clear
      expect(rowText(ss, 0), '');
    });

    test('leaving alt screen restores main buffer', () {
      emulator.writeToTerminal(handle, encode('Main'));
      emulator.writeToTerminal(handle, encode('\x1B[?1049h')); // enter alt
      emulator.writeToTerminal(handle, encode('Alt'));
      emulator.writeToTerminal(handle, encode('\x1B[?1049l')); // leave alt
      final ss = getState();
      expect(rowText(ss, 0), 'Main');
    });

    test('alt screen scroll does not add to scrollback', () {
      emulator.writeToTerminal(handle, encode('\x1B[?1049h')); // enter alt
      for (var i = 0; i < 30; i++) {
        emulator.writeToTerminal(handle, encode('Alt$i\r\n'));
      }
      expect(emulator.getScrollbackLength(handle), 0);
      emulator.writeToTerminal(handle, encode('\x1B[?1049l')); // leave alt
    });
  });

  group('resize', () {
    test('resize preserves existing content', () {
      emulator.writeToTerminal(handle, encode('Hello'));
      emulator.resizeTerminal(handle, 30, 100);
      final ss = getState();
      expect(ss.rows, 30);
      expect(ss.cols, 100);
      expect(rowText(ss, 0), 'Hello');
    });

    test('resize clamps cursor', () {
      emulator.writeToTerminal(handle, encode('\x1B[24;80H')); // bottom-right
      emulator.resizeTerminal(handle, 10, 40);
      final ss = getState();
      expect(ss.cursorRow, lessThan(10));
      expect(ss.cursorCol, lessThan(40));
    });
  });

  group('events', () {
    test('title change event from OSC', () async {
      final events = <TerminalEvent>[];
      emulator.terminalEvents(handle).listen(events.add);
      emulator.writeToTerminal(handle, encode('\x1B]0;My Terminal\x07'));
      await Future.delayed(Duration.zero);
      expect(events, hasLength(1));
      expect(events.first, isA<TerminalTitleChangeEvent>());
      expect((events.first as TerminalTitleChangeEvent).title, 'My Terminal');
    });

    test('bell event', () async {
      final events = <TerminalEvent>[];
      emulator.terminalEvents(handle).listen(events.add);
      emulator.writeToTerminal(handle, encode('\x07'));
      await Future.delayed(Duration.zero);
      expect(events, hasLength(1));
      expect(events.first, isA<TerminalBellEvent>());
    });
  });

  group('cursor visibility', () {
    test('hide cursor', () {
      emulator.writeToTerminal(handle, encode('\x1B[?25l'));
      expect(getState().cursorVisible, false);
    });

    test('show cursor', () {
      emulator.writeToTerminal(handle, encode('\x1B[?25l'));
      emulator.writeToTerminal(handle, encode('\x1B[?25h'));
      expect(getState().cursorVisible, true);
    });
  });

  group('OSC 9998 notification', () {
    test('parses valid task-done event', () async {
      final events = <TerminalEvent>[];
      emulator.terminalEvents(handle).listen(events.add);

      final osc = '\x1b]9998;{"event":"task-done","summary":"test"}\x07';
      emulator.writeToTerminal(handle, Uint8List.fromList(osc.codeUnits));

      await Future<void>.delayed(Duration.zero);
      expect(events, hasLength(1));
      final e = events.first as TerminalNotificationEvent;
      expect(e.eventType, 'task-done');
      expect(e.summary, 'test');
    });

    test('ignores malformed JSON without crashing', () async {
      final events = <TerminalEvent>[];
      emulator.terminalEvents(handle).listen(events.add);

      final osc = '\x1b]9998;not-json\x07';
      emulator.writeToTerminal(handle, Uint8List.fromList(osc.codeUnits));

      await Future<void>.delayed(Duration.zero);
      expect(events, isEmpty);
    });

    test('truncates summary to 200 chars', () async {
      final events = <TerminalEvent>[];
      emulator.terminalEvents(handle).listen(events.add);

      final longSummary = 'x' * 300;
      final osc = '\x1b]9998;{"event":"task-done","summary":"$longSummary"}\x07';
      emulator.writeToTerminal(handle, Uint8List.fromList(osc.codeUnits));

      await Future<void>.delayed(Duration.zero);
      expect(events, hasLength(1));
      final e = events.first as TerminalNotificationEvent;
      expect(e.summary!.length, 200);
    });

    test('rejects oversized OSC string (>4096 bytes)', () async {
      final events = <TerminalEvent>[];
      emulator.terminalEvents(handle).listen(events.add);

      final bigPayload = 'a' * 5000;
      final osc = '\x1b]9998;$bigPayload\x07';
      emulator.writeToTerminal(handle, Uint8List.fromList(osc.codeUnits));

      await Future<void>.delayed(Duration.zero);
      // No TerminalNotificationEvent should be emitted (parser resets on overflow;
      // the trailing BEL may fire as a TerminalBellEvent in ground state — that's OK)
      expect(
        events.whereType<TerminalNotificationEvent>(),
        isEmpty,
      );
    });
  });
}
