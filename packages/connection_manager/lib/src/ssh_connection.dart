import 'dart:async';
import 'dart:typed_data';

import 'package:dartssh2/dartssh2.dart';
import 'package:logging/logging.dart';

import 'connection.dart';
import 'connection_config.dart';

final _log = Logger('SshConnection');

/// SSH connection implementation using dartssh2.
class SshConnection implements Connection {
  SshConnection(this.config);

  @override
  final ConnectionConfig config;

  SSHClient? _client;
  SSHSession? _session;
  final _outputController = StreamController<Uint8List>.broadcast();
  bool _outputClosed = false;
  ConnectionState _state = ConnectionState.disconnected;

  @override
  ConnectionState get state => _state;

  @override
  Stream<Uint8List> get output => _outputController.stream;

  @override
  Future<void> connect() async {
    _state = ConnectionState.connecting;

    // ignore: avoid_print
    print('[SSH] >>> connect start host=${config.host} port=${config.port} '
        'user=${config.username} hasPassword=${config.password != null} '
        'hasPrivateKey=${config.privateKey != null}');

    try {
      // ignore: avoid_print
      print('[SSH] step1: SSHSocket.connect...');
      final socket = await SSHSocket.connect(config.host, config.port);
      // ignore: avoid_print
      print('[SSH] step1: socket OK');

      // ignore: avoid_print
      print('[SSH] step2: SSHClient handshake...');
      _client = SSHClient(
        socket,
        username: config.username,
        // Provide password callback for SSH "password" auth method
        onPasswordRequest: config.password != null
            ? () => config.password!
            : null,
        // Provide keyboard-interactive callback — most OpenSSH servers
        // use this instead of plain "password" auth
        onUserInfoRequest: config.password != null
            ? (request) => request.prompts.map((_) => config.password!).toList()
            : null,
        identities: config.privateKey != null
            ? [...SSHKeyPair.fromPem(config.privateKey!, config.passphrase)]
            : null,
      );
      // ignore: avoid_print
      print('[SSH] step2: SSHClient constructed');

      // ignore: avoid_print
      print('[SSH] step3: opening shell...');
      _session = await _client!.shell(
        pty: SSHPtyConfig(type: 'xterm-256color'),
        environment: config.environment,
      );
      // ignore: avoid_print
      print('[SSH] step3: shell OK');

      _session!.stdout.listen(
        (data) => _outputController.add(data),
        onError: (Object error) {
          _log.warning('SSH stdout error: $error');
          _state = ConnectionState.error;
        },
        onDone: () {
          _state = ConnectionState.disconnected;
          if (!_outputClosed) {
            _outputClosed = true;
            _outputController.close();
          }
        },
      );

      _session!.stderr.listen((data) => _outputController.add(data));

      _state = ConnectionState.connected;
      _log.info('Connected to ${config.host}:${config.port}');
      // ignore: avoid_print
      print('[SSH] <<< connect SUCCESS');
    } catch (e, st) {
      _state = ConnectionState.error;
      _log.severe('SSH connection failed: $e');
      // ignore: avoid_print
      print('[SSH] <<< connect FAILED: ${e.runtimeType}: $e');
      // ignore: avoid_print
      print('[SSH] stacktrace:\n$st');
      rethrow;
    }
  }

  @override
  void send(Uint8List data) {
    _session?.write(data);
  }

  @override
  void resize(int rows, int cols) {
    _session?.resizeTerminal(cols, rows);
  }

  @override
  Future<void> disconnect() async {
    _session?.close();
    _client?.close();
    if (!_outputClosed) {
      _outputClosed = true;
      await _outputController.close();
    }
    _state = ConnectionState.disconnected;
    _log.info('Disconnected from ${config.host}');
  }
}
