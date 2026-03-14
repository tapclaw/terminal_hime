import 'dart:convert';
import 'dart:typed_data';

import 'package:crypto/crypto.dart';
import 'package:dartssh2/dartssh2.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:pinenacl/ed25519.dart' as ed25519;
import 'package:riverpod_annotation/riverpod_annotation.dart';
import 'package:uuid/uuid.dart';

import '../../../core/providers/database_provider.dart';
import '../../../core/providers/secure_storage_provider.dart';
import '../../../data/repositories/keys_repository.dart';
import '../models/ssh_key.dart';

part 'keys_provider.g.dart';

@Riverpod(keepAlive: true)
KeysRepository keysRepository(Ref ref) {
  return KeysRepository(
    db: ref.watch(appDatabaseProvider),
    secureStorage: ref.watch(secureStorageProvider),
  );
}

@riverpod
class SshKeysNotifier extends _$SshKeysNotifier {
  @override
  Future<List<SshKey>> build() async {
    final repo = ref.watch(keysRepositoryProvider);
    return repo.getAll();
  }

  /// Generate a new Ed25519 SSH key pair.
  Future<SshKey> generateEd25519({required String label}) async {
    final signingKey = ed25519.SigningKey.generate();
    final publicKeyBytes = Uint8List.fromList(signingKey.verifyKey);
    final privateKeyBytes = Uint8List.fromList(signingKey);

    final keyPair = OpenSSHEd25519KeyPair(
      publicKeyBytes,
      privateKeyBytes,
      label,
    );
    return _saveKeyPair(keyPair, label: label, type: 'ed25519');
  }

  /// Import an SSH key from PEM text.
  Future<SshKey> importFromPem({
    required String label,
    required String pem,
    String? passphrase,
  }) async {
    // Validate PEM by parsing it
    final keyPairs = SSHKeyPair.fromPem(pem, passphrase);
    if (keyPairs.isEmpty) {
      throw ArgumentError('No valid key found in PEM');
    }
    final keyPair = keyPairs.first;
    return _saveKeyPair(
      keyPair,
      label: label,
      type: _keyType(keyPair),
      pem: pem,
    );
  }

  Future<void> remove(String id) async {
    final repo = ref.read(keysRepositoryProvider);
    await repo.delete(id);
    ref.invalidateSelf();
  }

  Future<SshKey> _saveKeyPair(
    SSHKeyPair keyPair, {
    required String label,
    required String type,
    String? pem,
  }) async {
    final repo = ref.read(keysRepositoryProvider);
    final id = const Uuid().v4();
    final pemStr = pem ?? keyPair.toPem();
    final publicKeyStr = _formatPublicKey(keyPair);
    final fingerprint = _computeFingerprint(keyPair);

    final key = SshKey(
      id: id,
      label: label,
      type: type,
      fingerprint: fingerprint,
      publicKey: publicKeyStr,
      createdAt: DateTime.now(),
    );

    await repo.insert(key, pemStr);
    ref.invalidateSelf();
    return key;
  }

  String _keyType(SSHKeyPair keyPair) {
    return switch (keyPair.name) {
      'ssh-ed25519' => 'ed25519',
      'ssh-rsa' => 'rsa',
      _ when keyPair.name.startsWith('ecdsa') => 'ecdsa',
      _ => keyPair.name,
    };
  }

  /// Format public key in OpenSSH authorized_keys format.
  String _formatPublicKey(SSHKeyPair keyPair) {
    final hostKey = keyPair.toPublicKey();
    final encoded = base64Encode(hostKey.encode());
    return '${keyPair.name} $encoded';
  }

  /// Compute SHA256 fingerprint of the public key.
  String _computeFingerprint(SSHKeyPair keyPair) {
    final hostKey = keyPair.toPublicKey();
    final hash = sha256.convert(hostKey.encode());
    return 'SHA256:${base64Encode(hash.bytes).replaceAll('=', '')}';
  }
}
