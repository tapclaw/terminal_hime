import 'dart:ui';

/// A color palette for terminal rendering.
class TerminalTheme {
  const TerminalTheme({
    required this.name,
    required this.foreground,
    required this.background,
    required this.cursor,
    required this.selectionBackground,
    required this.ansiColors,
  });

  final String name;
  final Color foreground;
  final Color background;
  final Color cursor;
  final Color selectionBackground;

  /// Standard 16 ANSI colors: 8 normal + 8 bright.
  final List<Color> ansiColors;

  static const solarizedDark = TerminalTheme(
    name: 'Solarized Dark',
    foreground: Color(0xFF839496),
    background: Color(0xFF002B36),
    cursor: Color(0xFF839496),
    selectionBackground: Color(0xFF073642),
    ansiColors: [
      Color(0xFF073642), // black
      Color(0xFFDC322F), // red
      Color(0xFF859900), // green
      Color(0xFFB58900), // yellow
      Color(0xFF268BD2), // blue
      Color(0xFFD33682), // magenta
      Color(0xFF2AA198), // cyan
      Color(0xFFEEE8D5), // white
      Color(0xFF002B36), // bright black
      Color(0xFFCB4B16), // bright red
      Color(0xFF586E75), // bright green
      Color(0xFF657B83), // bright yellow
      Color(0xFF839496), // bright blue
      Color(0xFF6C71C4), // bright magenta
      Color(0xFF93A1A1), // bright cyan
      Color(0xFFFDF6E3), // bright white
    ],
  );

  static const tokyoNight = TerminalTheme(
    name: 'Tokyo Night',
    foreground: Color(0xFFC0CAF5),
    background: Color(0xFF1A1B26),
    cursor: Color(0xFFC0CAF5),
    selectionBackground: Color(0xFF283457),
    ansiColors: [
      Color(0xFF15161E), // black
      Color(0xFFF7768E), // red
      Color(0xFF9ECE6A), // green
      Color(0xFFE0AF68), // yellow
      Color(0xFF7AA2F7), // blue
      Color(0xFFBB9AF7), // magenta
      Color(0xFF7DCFFF), // cyan
      Color(0xFFA9B1D6), // white
      Color(0xFF414868), // bright black
      Color(0xFFF7768E), // bright red
      Color(0xFF9ECE6A), // bright green
      Color(0xFFE0AF68), // bright yellow
      Color(0xFF7AA2F7), // bright blue
      Color(0xFFBB9AF7), // bright magenta
      Color(0xFF7DCFFF), // bright cyan
      Color(0xFFC0CAF5), // bright white
    ],
  );
}
