import 'dart:convert';
import 'dart:typed_data';
import 'package:cryptography/cryptography.dart';

class RelayKeyPair {
  const RelayKeyPair({required this.publicKey, required this.secretKey});
  final Uint8List publicKey;
  final Uint8List secretKey;
}

class DerivedKeys {
  const DerivedKeys({required this.d2p, required this.p2d});
  final Uint8List d2p;
  final Uint8List p2d;
}

class XChaCha20Result {
  const XChaCha20Result({required this.ciphertext, required this.nonce});
  final Uint8List ciphertext;
  final Uint8List nonce;
}

Future<RelayKeyPair> generateX25519KeyPair() async {
  final algorithm = X25519();
  final keyPair = await algorithm.newKeyPair();
  final extracted = await keyPair.extract();
  final pubKey = await extracted.extractPublicKey();
  return RelayKeyPair(
    publicKey: Uint8List.fromList(pubKey.bytes),
    secretKey: Uint8List.fromList(extracted.bytes),
  );
}

Future<Uint8List> computeSharedSecret(
    RelayKeyPair myKp, Uint8List theirPk) async {
  final algorithm = X25519();
  final myKeyPair = SimpleKeyPairData(
    myKp.secretKey,
    publicKey: SimplePublicKey(myKp.publicKey, type: KeyPairType.x25519),
    type: KeyPairType.x25519,
  );
  final theirPublicKey = SimplePublicKey(theirPk, type: KeyPairType.x25519);
  final sharedKey = await algorithm.sharedSecretKey(
    keyPair: myKeyPair,
    remotePublicKey: theirPublicKey,
  );
  final bytes = await sharedKey.extractBytes();
  return Uint8List.fromList(bytes);
}

Future<DerivedKeys> deriveDirectionalKeys(Uint8List shared) async {
  final secretKey = SecretKeyData(shared);

  final hkdfD2p = Hkdf(hmac: Hmac.sha256(), outputLength: 32);
  final d2pKey = await hkdfD2p.deriveKey(
    secretKey: secretKey,
    info: utf8.encode('tabclaw-hime-v1:d2p'),
  );

  final hkdfP2d = Hkdf(hmac: Hmac.sha256(), outputLength: 32);
  final p2dKey = await hkdfP2d.deriveKey(
    secretKey: secretKey,
    info: utf8.encode('tabclaw-hime-v1:p2d'),
  );

  return DerivedKeys(
    d2p: Uint8List.fromList(await d2pKey.extractBytes()),
    p2d: Uint8List.fromList(await p2dKey.extractBytes()),
  );
}

Future<String> computeFingerprint(Uint8List shared) async {
  final secretKey = SecretKeyData(shared);
  final hkdf = Hkdf(hmac: Hmac.sha256(), outputLength: 4);
  final fingerprintKey = await hkdf.deriveKey(
    secretKey: secretKey,
    info: utf8.encode('fingerprint'),
  );
  final bytes = await fingerprintKey.extractBytes();
  return bytes
      .map((b) => b.toRadixString(16).padLeft(2, '0').toUpperCase())
      .join(':');
}

Future<XChaCha20Result> xchacha20Encrypt({
  required Uint8List key,
  required Uint8List plaintext,
  required Uint8List aad,
}) async {
  final algorithm = Xchacha20.poly1305Aead();
  final secretKey = SecretKeyData(key);
  final nonce = algorithm.newNonce();

  final secretBox = await algorithm.encrypt(
    plaintext,
    secretKey: secretKey,
    nonce: nonce,
    aad: aad,
  );

  // Concatenate ciphertext + mac (16 bytes)
  final ct = Uint8List(secretBox.cipherText.length + secretBox.mac.bytes.length);
  ct.setAll(0, secretBox.cipherText);
  ct.setAll(secretBox.cipherText.length, secretBox.mac.bytes);

  return XChaCha20Result(
    ciphertext: ct,
    nonce: Uint8List.fromList(nonce),
  );
}

Future<Uint8List> xchacha20Decrypt({
  required Uint8List key,
  required Uint8List ciphertext,
  required Uint8List nonce,
  required Uint8List aad,
}) async {
  final algorithm = Xchacha20.poly1305Aead();
  final secretKey = SecretKeyData(key);

  // Split ciphertext and mac (last 16 bytes)
  const macLength = 16;
  final ctBytes = ciphertext.sublist(0, ciphertext.length - macLength);
  final macBytes = ciphertext.sublist(ciphertext.length - macLength);

  final secretBox = SecretBox(
    ctBytes,
    nonce: nonce,
    mac: Mac(macBytes),
  );

  final plaintext = await algorithm.decrypt(
    secretBox,
    secretKey: secretKey,
    aad: aad,
  );

  return Uint8List.fromList(plaintext);
}
