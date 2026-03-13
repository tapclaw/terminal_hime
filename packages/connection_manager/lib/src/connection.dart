import 'dart:typed_data';

import 'connection_config.dart';

enum ConnectionState { disconnected, connecting, connected, error }

/// Abstract interface for a remote connection (SSH or Mosh).
abstract class Connection {
  ConnectionConfig get config;
  ConnectionState get state;

  /// Connect to the remote host. Returns when shell is ready.
  Future<void> connect();

  /// Send data to the remote shell.
  void send(Uint8List data);

  /// Stream of data received from the remote shell.
  Stream<Uint8List> get output;

  /// Disconnect and release resources.
  Future<void> disconnect();

  /// Resize the remote PTY.
  void resize(int rows, int cols);
}
