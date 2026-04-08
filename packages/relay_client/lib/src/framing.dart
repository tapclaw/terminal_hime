import 'dart:convert';
import 'dart:typed_data';
import 'crypto.dart';
import 'types.dart';

String buildAad(int v, String type, String from, int seq) =>
    jsonEncode([v, type, from, seq]);

Future<RelayEnvelope> encodeFrame({
  required Map<String, dynamic> inner,
  required Uint8List? key,
  required String from,
  required int seq,
}) async {
  final plaintext = jsonEncode(inner);
  final isCtrlHello = inner['ch'] == 'ctrl' && inner['op'] == 'hello';
  final isUnencrypted = key == null || isCtrlHello;

  if (isUnencrypted) {
    return RelayEnvelope(
      v: 1,
      type: 'ctrl',
      from: from,
      seq: seq,
      nonce: '',
      ct: base64Encode(utf8.encode(plaintext)),
    );
  }

  final type = inner['ch'] == 'ctrl' ? 'ctrl' : 'data';
  final aad = buildAad(1, type, from, seq);
  final result = await xchacha20Encrypt(
    key: key,
    plaintext: Uint8List.fromList(utf8.encode(plaintext)),
    aad: Uint8List.fromList(utf8.encode(aad)),
  );
  return RelayEnvelope(
    v: 1,
    type: type,
    from: from,
    seq: seq,
    nonce: base64Encode(result.nonce),
    ct: base64Encode(result.ciphertext),
  );
}

Future<Map<String, dynamic>> decodeFrame({
  required RelayEnvelope envelope,
  required Uint8List? key,
}) async {
  if (envelope.nonce.isEmpty) {
    return jsonDecode(utf8.decode(base64Decode(envelope.ct)))
        as Map<String, dynamic>;
  }
  if (key == null) throw StateError('Cannot decrypt without key');
  final aad =
      buildAad(envelope.v, envelope.type, envelope.from, envelope.seq);
  final plaintext = await xchacha20Decrypt(
    key: key,
    ciphertext: base64Decode(envelope.ct),
    nonce: base64Decode(envelope.nonce),
    aad: Uint8List.fromList(utf8.encode(aad)),
  );
  return jsonDecode(utf8.decode(plaintext)) as Map<String, dynamic>;
}
