import 'dart:async';
import 'dart:typed_data';

import 'connection.dart';
import 'connection_config.dart';

/// Mosh connection implementation.
///
/// Requires native mosh-client library to be compiled and linked.
/// See native/mosh/ for build scripts.
class MoshConnection implements Connection {
  MoshConnection(this.config);

  @override
  final ConnectionConfig config;

  ConnectionState _state = ConnectionState.disconnected;

  @override
  ConnectionState get state => _state;

  @override
  Stream<Uint8List> get output =>
      throw UnimplementedError('Mosh connection not yet implemented');

  @override
  Future<void> connect() async {
    throw UnimplementedError(
      'Mosh connection requires native mosh-client library. '
      'Run: make mosh-ios',
    );
  }

  @override
  void send(Uint8List data) => throw UnimplementedError();

  @override
  void resize(int rows, int cols) => throw UnimplementedError();

  @override
  Future<void> disconnect() async {
    _state = ConnectionState.disconnected;
  }
}
