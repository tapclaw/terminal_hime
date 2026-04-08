import 'dart:async';
import 'dart:convert';
import 'dart:math';
import 'package:web_socket_channel/io.dart';
import 'package:web_socket_channel/web_socket_channel.dart';
import 'crypto.dart';
import 'framing.dart';
import 'pairing.dart';
import 'types.dart';

enum RelayConnectionState {
  disconnected,
  connecting,
  pairing,
  paired,
  connected,
  error,
}

typedef RelayLogger = void Function(String message);

class RelayConnection {
  RelayConnection({this.logger});
  final RelayLogger? logger;

  WebSocketChannel? _channel;
  DerivedKeys? _keys;
  String? _sessionId;
  String? _relayUrl;
  String? _pairToken;
  int _sendSeq = 0;
  bool _disposed = false;
  bool _userDisconnected = false;
  Completer<void>? _helloAckCompleter;

  final _stateController =
      StreamController<RelayConnectionState>.broadcast();
  final _messageController = StreamController<SessionEnvelope>.broadcast();

  RelayConnectionState _state = RelayConnectionState.disconnected;

  RelayConnectionState get state => _state;
  Stream<RelayConnectionState> get stateStream => _stateController.stream;
  Stream<SessionEnvelope> get messages => _messageController.stream;

  void _log(String msg) => logger?.call('[RelayConnection] $msg');

  Future<PairingResult> pair(
    QrData qrData, {
    String deviceName = 'terminal_hime',
  }) async {
    _userDisconnected = false;
    _setState(RelayConnectionState.pairing);
    try {
      final setup = await initiatePairing(
        qrData: qrData,
        connectWs: _defaultConnect,
        deviceName: deviceName,
      );
      _keys = setup.keys;
      _sessionId = setup.sessionId;
      _relayUrl = setup.relayUrl;
      _pairToken = setup.pairToken;
      _channel = setup.channel;

      _helloAckCompleter = Completer<void>();
      _setState(RelayConnectionState.paired);
      _listenToChannel();

      _log('Waiting for hello_ack...');
      await _helloAckCompleter!.future.timeout(const Duration(minutes: 5));
      _log('Paired. Fingerprint: ${setup.fingerprint}');
      _setState(RelayConnectionState.connected);
      _reconnectAttempt = 0;
      return setup;
    } catch (e) {
      _log('Pairing failed: $e');
      _setState(RelayConnectionState.error);
      rethrow;
    }
  }

  Future<void> connect(SavedPairingInfo info) async {
    _userDisconnected = false;
    _keys = info.keys;
    _sessionId = info.sessionId;
    _relayUrl = info.relayUrl;
    _pairToken = info.pairToken;
    await _connectToRelay();
  }

  void sendPermissionDecision(
    String requestId,
    String decision, {
    List<String>? allowTools,
  }) {
    _sendMessage({
      'type': 'session_message',
      'sessionId': _sessionId ?? '',
      'id': '',
      'time': DateTime.now().millisecondsSinceEpoch,
      'role': 'system',
      'event': {
        'type': 'permission-decision',
        'requestId': requestId,
        'decision': decision,
        if (allowTools != null) 'allowTools': allowTools,
      },
    });
  }

  void sendUserPrompt(String text) {
    _sendMessage({
      'type': 'session_message',
      'sessionId': _sessionId ?? '',
      'id': '',
      'time': DateTime.now().millisecondsSinceEpoch,
      'role': 'user',
      'event': {'type': 'user-prompt', 'text': text},
    });
  }

  Future<void> disconnect() async {
    _userDisconnected = true;
    _reconnectTimer?.cancel();
    try {
      await _channel?.sink.close();
    } catch (_) {}
    _channel = null;
    _setState(RelayConnectionState.disconnected);
  }

  void dispose() {
    _disposed = true;
    _reconnectTimer?.cancel();
    try {
      _channel?.sink.close();
    } catch (_) {}
    _stateController.close();
    _messageController.close();
  }

  // Private

  Future<void> _connectToRelay() async {
    _setState(RelayConnectionState.connecting);
    final uri = Uri.parse('$_relayUrl/ws/$_sessionId?role=phone');
    try {
      _channel = _defaultConnect(uri, {'x-pair-token': _pairToken!});
      await _channel!.ready;
      _setState(RelayConnectionState.connected);
      _reconnectAttempt = 0;
      _listenToChannel();
    } catch (e) {
      _log('Connect failed: $e');
      _channel = null;
      _setState(RelayConnectionState.error);
      _scheduleReconnect();
    }
  }

  void _listenToChannel() {
    _channel!.stream.listen(
      (raw) async {
        final message =
            raw is String ? raw : utf8.decode(raw as List<int>);
        await _handleMessage(message);
      },
      onDone: () {
        if (_state != RelayConnectionState.disconnected) {
          _setState(RelayConnectionState.disconnected);
          _scheduleReconnect();
        }
      },
      onError: (_) {
        _setState(RelayConnectionState.error);
        _scheduleReconnect();
      },
    );
  }

  Future<void> _handleMessage(String raw) async {
    try {
      final json = jsonDecode(raw) as Map<String, dynamic>;
      final envelope = RelayEnvelope.fromJson(json);

      // Check hello_ack during pairing
      if (_helloAckCompleter != null && !_helloAckCompleter!.isCompleted) {
        try {
          final inner =
              await decodeFrame(envelope: envelope, key: _keys!.d2p);
          if (inner['ch'] == 'ctrl' && inner['op'] == 'hello_ack') {
            _log('Got hello_ack!');
            _helloAckCompleter!.complete();
            return;
          }
        } catch (_) {}
      }

      // Normal message handling
      final inner = await decodeFrame(envelope: envelope, key: _keys!.d2p);
      if (inner['ch'] == 'message') {
        final envData = inner['envelope'] as Map<String, dynamic>;
        _messageController.add(SessionEnvelope.fromJson(envData));
      } else if (inner['ch'] == 'ctrl' && inner['op'] == 'ping') {
        await _sendCtrl({'ch': 'ctrl', 'op': 'pong'});
      }
    } catch (e) {
      _log('Frame error: $e');
    }
  }

  void _sendMessage(Map<String, dynamic> envelope) {
    _sendEncrypted({'ch': 'message', 'envelope': envelope});
  }

  Future<void> _sendCtrl(Map<String, dynamic> ctrl) async {
    await _sendEncrypted(ctrl);
  }

  Future<void> _sendEncrypted(Map<String, dynamic> inner) async {
    if (_channel == null || _keys == null) return;
    _sendSeq++;
    final frame = await encodeFrame(
      inner: inner,
      key: _keys!.p2d,
      from: 'phone',
      seq: _sendSeq,
    );
    _channel!.sink.add(jsonEncode(frame.toJson()));
  }

  Timer? _reconnectTimer;
  int _reconnectAttempt = 0;

  void _scheduleReconnect() {
    if (_userDisconnected || _disposed || _keys == null) return;
    if (_reconnectAttempt >= 10) {
      _setState(RelayConnectionState.error);
      return;
    }
    final delay = Duration(
      milliseconds: min(1000 * pow(2, _reconnectAttempt).toInt(), 60000),
    );
    _reconnectAttempt++;
    _reconnectTimer?.cancel();
    _reconnectTimer = Timer(delay, () async {
      if (_userDisconnected || _disposed) return;
      await _connectToRelay();
    });
  }

  void _setState(RelayConnectionState s) {
    _state = s;
    if (!_stateController.isClosed) _stateController.add(s);
  }

  static WebSocketChannel _defaultConnect(
    Uri uri,
    Map<String, String> headers,
  ) {
    return IOWebSocketChannel.connect(uri, headers: headers);
  }
}
