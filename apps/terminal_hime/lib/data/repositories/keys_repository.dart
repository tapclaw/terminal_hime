import 'package:drift/drift.dart';
import 'package:flutter_secure_storage/flutter_secure_storage.dart';

import '../../features/keys/models/ssh_key.dart';
import '../local/database.dart';

class KeysRepository {
  KeysRepository({
    required AppDatabase db,
    required FlutterSecureStorage secureStorage,
  }) : _db = db,
       _secureStorage = secureStorage;

  final AppDatabase _db;
  final FlutterSecureStorage _secureStorage;

  Future<List<SshKey>> getAll() async {
    final rows = await (_db.select(
      _db.sshKeys,
    )..orderBy([(t) => OrderingTerm.desc(t.createdAt)])).get();
    return rows.map(_rowToModel).toList();
  }

  Future<SshKey?> getById(String id) async {
    final row = await (_db.select(
      _db.sshKeys,
    )..where((t) => t.id.equals(id))).getSingleOrNull();
    return row == null ? null : _rowToModel(row);
  }

  Future<void> insert(SshKey key, String privatePem) async {
    await _db
        .into(_db.sshKeys)
        .insert(
          SshKeysCompanion(
            id: Value(key.id),
            label: Value(key.label),
            type: Value(key.type),
            fingerprint: Value(key.fingerprint),
            publicKey: Value(key.publicKey),
            createdAt: Value(key.createdAt ?? DateTime.now()),
          ),
        );
    await _secureStorage.write(
      key: 'sshkey_private_${key.id}',
      value: privatePem,
    );
  }

  Future<void> delete(String id) async {
    await (_db.delete(_db.sshKeys)..where((t) => t.id.equals(id))).go();
    await _secureStorage.delete(key: 'sshkey_private_$id');
  }

  Future<String?> getPrivateKeyPem(String id) async {
    return _secureStorage.read(key: 'sshkey_private_$id');
  }

  SshKey _rowToModel(SshKeyRow row) {
    return SshKey(
      id: row.id,
      label: row.label,
      type: row.type,
      fingerprint: row.fingerprint,
      publicKey: row.publicKey,
      createdAt: row.createdAt,
    );
  }
}
