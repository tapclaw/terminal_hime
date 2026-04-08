import 'package:relay_client/src/crypto.dart';
import 'package:relay_client/src/framing.dart';
import 'package:test/test.dart';

void main() {
  test('encrypted message frame roundtrip', () async {
    final a = await generateX25519KeyPair();
    final b = await generateX25519KeyPair();
    final shared = await computeSharedSecret(a, b.publicKey);
    final keys = await deriveDirectionalKeys(shared);

    final inner = {
      'ch': 'message',
      'envelope': {
        'type': 'session_message',
        'event': {'type': 'text', 'text': 'hello'},
      },
    };
    final env =
        await encodeFrame(inner: inner, key: keys.d2p, from: 'daemon', seq: 1);
    expect(env.nonce, isNot(''));

    final decoded = await decodeFrame(envelope: env, key: keys.d2p);
    expect(decoded['ch'], 'message');
  });

  test('unencrypted hello frame', () async {
    final inner = {
      'ch': 'ctrl',
      'op': 'hello',
      'phonePk': 'test',
      'deviceName': 'Phone',
    };
    final env =
        await encodeFrame(inner: inner, key: null, from: 'phone', seq: 0);
    expect(env.nonce, '');

    final decoded = await decodeFrame(envelope: env, key: null);
    expect(decoded['op'], 'hello');
  });
}
