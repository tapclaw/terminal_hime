import 'dart:convert';
import 'dart:typed_data';
import 'package:relay_client/src/crypto.dart';
import 'package:test/test.dart';

void main() {
  test('generates 32-byte keypair', () async {
    final kp = await generateX25519KeyPair();
    expect(kp.publicKey.length, 32);
    expect(kp.secretKey.length, 32);
  });

  test('ECDH shared secret matches both sides', () async {
    final a = await generateX25519KeyPair();
    final b = await generateX25519KeyPair();
    final s1 = await computeSharedSecret(a, b.publicKey);
    final s2 = await computeSharedSecret(b, a.publicKey);
    expect(s1, equals(s2));
  });

  test('directional keys are different', () async {
    final a = await generateX25519KeyPair();
    final b = await generateX25519KeyPair();
    final shared = await computeSharedSecret(a, b.publicKey);
    final keys = await deriveDirectionalKeys(shared);
    expect(keys.d2p, isNot(equals(keys.p2d)));
  });

  test('encrypt/decrypt roundtrip', () async {
    final a = await generateX25519KeyPair();
    final b = await generateX25519KeyPair();
    final shared = await computeSharedSecret(a, b.publicKey);
    final keys = await deriveDirectionalKeys(shared);
    final pt = Uint8List.fromList(utf8.encode('hello'));
    final aad = Uint8List.fromList(utf8.encode('test'));
    final enc = await xchacha20Encrypt(key: keys.d2p, plaintext: pt, aad: aad);
    final dec = await xchacha20Decrypt(
        key: keys.d2p,
        ciphertext: enc.ciphertext,
        nonce: enc.nonce,
        aad: aad);
    expect(utf8.decode(dec), 'hello');
  });

  test('fingerprints match', () async {
    final a = await generateX25519KeyPair();
    final b = await generateX25519KeyPair();
    final s1 = await computeSharedSecret(a, b.publicKey);
    final s2 = await computeSharedSecret(b, a.publicKey);
    final f1 = await computeFingerprint(s1);
    final f2 = await computeFingerprint(s2);
    expect(f1, equals(f2));
    expect(f1, matches(RegExp(r'^[0-9A-F]{2}(:[0-9A-F]{2}){3}$')));
  });
}
