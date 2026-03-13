import 'dart:ffi';
import 'dart:typed_data';

import 'package:ghostty_platform_interface/ghostty_platform_interface.dart';

/// Android implementation of [GhosttyPlatform] using dart:ffi.
///
/// Loads libghostty.so dynamically at runtime.
class GhosttyAndroidPlugin extends GhosttyPlatform {
  GhosttyAndroidPlugin() {
    _dylib = DynamicLibrary.open('libghostty.so');
  }

  // ignore: unused_field
  late final DynamicLibrary _dylib;

  static void registerWith() {
    GhosttyPlatform.instance = GhosttyAndroidPlugin();
  }

  @override
  int createTerminal(GhosttyTerminalConfig config) {
    throw UnimplementedError('Android Ghostty plugin not yet implemented');
  }

  @override
  void destroyTerminal(int handle) => throw UnimplementedError();

  @override
  void writeToTerminal(int handle, Uint8List data) =>
      throw UnimplementedError();

  @override
  void resizeTerminal(int handle, int rows, int cols) =>
      throw UnimplementedError();

  @override
  Stream<TerminalEvent> terminalEvents(int handle) =>
      throw UnimplementedError();

  @override
  TerminalScreenState getScreenState(int handle) =>
      throw UnimplementedError();
}
