import 'dart:convert';
import 'dart:typed_data';
import 'package:web_socket_channel/web_socket_channel.dart';
import 'crypto.dart';
import 'framing.dart';
import 'types.dart';

class PairingResult {
  const PairingResult({
    required this.sessionId,
    required this.relayUrl,
    required this.fingerprint,
    required this.keys,
    required this.pairToken,
    required this.channel,
  });
  final String sessionId;
  final String relayUrl;
  final String fingerprint;
  final DerivedKeys keys;
  final String pairToken;
  final WebSocketChannel channel;
}

class SavedPairingInfo {
  const SavedPairingInfo({
    required this.relayUrl,
    required this.sessionId,
    required this.pairToken,
    required this.keys,
  });
  final String relayUrl;
  final String sessionId;
  final String pairToken;
  final DerivedKeys keys;
}

/// Connect to relay, do ECDH with daemon, send hello, return channel + keys.
/// Does NOT listen for hello_ack — caller handles that in their stream listener.
Future<PairingResult> initiatePairing({
  required QrData qrData,
  required WebSocketChannel Function(Uri uri, Map<String, String> headers)
      connectWs,
  String deviceName = 'terminal_hime',
}) async {
  final phoneKp = await generateX25519KeyPair();
  final daemonPk = base64Decode(qrData.daemonPk);
  final shared =
      await computeSharedSecret(phoneKp, Uint8List.fromList(daemonPk));
  final keys = await deriveDirectionalKeys(shared);
  final fingerprint = await computeFingerprint(shared);

  final wsUri = Uri.parse('${qrData.relay}/ws/${qrData.sessionId}?role=phone');
  final channel = connectWs(wsUri, {'x-pair-token': qrData.pairToken});
  await channel.ready;

  // Send hello (unencrypted)
  final hello = {
    'ch': 'ctrl',
    'op': 'hello',
    'phonePk': base64Encode(phoneKp.publicKey),
    'deviceName': deviceName,
  };
  final helloEnvelope =
      await encodeFrame(inner: hello, key: null, from: 'phone', seq: 0);
  channel.sink.add(jsonEncode(helloEnvelope.toJson()));

  return PairingResult(
    sessionId: qrData.sessionId,
    relayUrl: qrData.relay,
    fingerprint: fingerprint,
    keys: keys,
    pairToken: qrData.pairToken,
    channel: channel,
  );
}
