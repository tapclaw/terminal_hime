import 'package:connection_manager/connection_manager.dart' hide Connection;
import 'package:drift/drift.dart';
import 'package:flutter_secure_storage/flutter_secure_storage.dart';

import '../../features/connections/models/saved_connection.dart';
import '../local/database.dart';

class ConnectionsRepository {
  ConnectionsRepository({
    required AppDatabase db,
    required FlutterSecureStorage secureStorage,
  }) : _db = db,
       _secureStorage = secureStorage;

  final AppDatabase _db;
  final FlutterSecureStorage _secureStorage;

  Future<List<SavedConnection>> getAll() async {
    final rows =
        await (_db.select(_db.connections)..orderBy([
              (t) => OrderingTerm.desc(t.lastConnected),
              (t) => OrderingTerm.desc(t.createdAt),
            ]))
            .get();
    return rows.map(_rowToModel).toList();
  }

  Future<SavedConnection?> getById(String id) async {
    final row = await (_db.select(
      _db.connections,
    )..where((t) => t.id.equals(id))).getSingleOrNull();
    return row == null ? null : _rowToModel(row);
  }

  Future<void> insert(SavedConnection connection) async {
    await _db.into(_db.connections).insert(_modelToCompanion(connection));
  }

  Future<void> update(SavedConnection connection) async {
    await (_db.update(_db.connections)
          ..where((t) => t.id.equals(connection.id)))
        .write(_modelToCompanion(connection));
  }

  Future<void> delete(String id) async {
    await (_db.delete(_db.connections)..where((t) => t.id.equals(id))).go();
  }

  Future<void> updateLastConnected(String id) async {
    await (_db.update(_db.connections)..where((t) => t.id.equals(id))).write(
      ConnectionsCompanion(lastConnected: Value(DateTime.now())),
    );
  }

  // --- Credential storage ---

  Future<void> savePassword(String connectionId, String password) async {
    await _secureStorage.write(
      key: 'conn_password_$connectionId',
      value: password,
    );
  }

  Future<String?> getPassword(String connectionId) async {
    return _secureStorage.read(key: 'conn_password_$connectionId');
  }

  Future<void> savePrivateKey(String connectionId, String pem) async {
    await _secureStorage.write(
      key: 'conn_privatekey_$connectionId',
      value: pem,
    );
  }

  Future<String?> getPrivateKey(String connectionId) async {
    return _secureStorage.read(key: 'conn_privatekey_$connectionId');
  }

  Future<void> savePassphrase(String connectionId, String passphrase) async {
    await _secureStorage.write(
      key: 'conn_passphrase_$connectionId',
      value: passphrase,
    );
  }

  Future<String?> getPassphrase(String connectionId) async {
    return _secureStorage.read(key: 'conn_passphrase_$connectionId');
  }

  Future<void> deleteCredentials(String connectionId) async {
    await _secureStorage.delete(key: 'conn_password_$connectionId');
    await _secureStorage.delete(key: 'conn_privatekey_$connectionId');
    await _secureStorage.delete(key: 'conn_passphrase_$connectionId');
  }

  /// Build a [ConnectionConfig] from a [SavedConnection], fetching secrets.
  ///
  /// [privateKeyPemResolver] resolves a private key PEM from a key ID.
  /// Used when the connection references an SSH key from the key store.
  Future<ConnectionConfig> toConnectionConfig(
    SavedConnection saved, {
    Future<String?> Function(String keyId)? privateKeyPemResolver,
  }) async {
    final password = await getPassword(saved.id);
    final passphrase = await getPassphrase(saved.id);

    // Resolve private key: try key store first, then legacy per-connection storage
    String? privateKey;
    if (saved.privateKeyId != null && privateKeyPemResolver != null) {
      privateKey = await privateKeyPemResolver(saved.privateKeyId!);
    }
    privateKey ??= await getPrivateKey(saved.id);

    return ConnectionConfig(
      host: saved.host,
      port: saved.port,
      username: saved.username,
      protocol: saved.protocol,
      authMethod: saved.authMethod,
      password: password,
      privateKey: privateKey,
      passphrase: passphrase,
    );
  }

  // --- Conversion helpers ---

  SavedConnection _rowToModel(Connection row) {
    return SavedConnection(
      id: row.id,
      label: row.label,
      host: row.host,
      port: row.port,
      username: row.username,
      protocol: row.protocol == 'mosh'
          ? ConnectionProtocol.mosh
          : ConnectionProtocol.ssh,
      authMethod: switch (row.authMethod) {
        'publicKey' => AuthMethod.publicKey,
        'keyboardInteractive' => AuthMethod.keyboardInteractive,
        _ => AuthMethod.password,
      },
      privateKeyId: row.privateKeyId,
      lastConnected: row.lastConnected,
      createdAt: row.createdAt,
      tmuxEnabled: row.tmuxEnabled,
      tmuxSessionName: row.tmuxSessionName,
    );
  }

  ConnectionsCompanion _modelToCompanion(SavedConnection model) {
    return ConnectionsCompanion(
      id: Value(model.id),
      label: Value(model.label),
      host: Value(model.host),
      port: Value(model.port),
      username: Value(model.username),
      protocol: Value(model.protocol.name),
      authMethod: Value(model.authMethod.name),
      privateKeyId: Value(model.privateKeyId),
      lastConnected: Value(model.lastConnected),
      createdAt: Value(model.createdAt ?? DateTime.now()),
      tmuxEnabled: Value(model.tmuxEnabled),
      tmuxSessionName: Value(model.tmuxSessionName),
    );
  }
}
