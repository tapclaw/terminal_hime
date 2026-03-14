import 'package:connection_manager/connection_manager.dart' hide Connection;
import 'package:drift/native.dart';
import 'package:flutter_secure_storage/flutter_secure_storage.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:mocktail/mocktail.dart';
import 'package:terminal_hime/data/local/database.dart';
import 'package:terminal_hime/data/repositories/connections_repository.dart';
import 'package:terminal_hime/features/connections/models/saved_connection.dart';

class MockSecureStorage extends Mock implements FlutterSecureStorage {}

void main() {
  late AppDatabase db;
  late MockSecureStorage secureStorage;
  late ConnectionsRepository repo;

  setUp(() {
    db = AppDatabase.forTesting(NativeDatabase.memory());
    secureStorage = MockSecureStorage();
    repo = ConnectionsRepository(db: db, secureStorage: secureStorage);

    // Default mock responses
    when(
      () => secureStorage.write(
        key: any(named: 'key'),
        value: any(named: 'value'),
      ),
    ).thenAnswer((_) async {});
    when(
      () => secureStorage.read(key: any(named: 'key')),
    ).thenAnswer((_) async => null);
    when(
      () => secureStorage.delete(key: any(named: 'key')),
    ).thenAnswer((_) async {});
  });

  tearDown(() async {
    await db.close();
  });

  SavedConnection makeConnection({String id = 'test-1'}) {
    return SavedConnection(
      id: id,
      label: 'Test Server',
      host: '192.168.1.1',
      port: 22,
      username: 'root',
      authMethod: AuthMethod.password,
      createdAt: DateTime(2024, 1, 1),
    );
  }

  group('CRUD', () {
    test('insert and getAll', () async {
      final conn = makeConnection();
      await repo.insert(conn);
      final all = await repo.getAll();
      expect(all, hasLength(1));
      expect(all.first.label, 'Test Server');
      expect(all.first.host, '192.168.1.1');
    });

    test('getById returns connection', () async {
      final conn = makeConnection();
      await repo.insert(conn);
      final found = await repo.getById('test-1');
      expect(found, isNotNull);
      expect(found!.id, 'test-1');
    });

    test('getById returns null for missing id', () async {
      final found = await repo.getById('nonexistent');
      expect(found, isNull);
    });

    test('update modifies existing record', () async {
      final conn = makeConnection();
      await repo.insert(conn);
      final updated = conn.copyWith(label: 'Updated');
      await repo.update(updated);
      final found = await repo.getById('test-1');
      expect(found!.label, 'Updated');
    });

    test('delete removes record', () async {
      await repo.insert(makeConnection());
      await repo.delete('test-1');
      final all = await repo.getAll();
      expect(all, isEmpty);
    });

    test('updateLastConnected sets timestamp', () async {
      await repo.insert(makeConnection());
      await repo.updateLastConnected('test-1');
      final found = await repo.getById('test-1');
      expect(found!.lastConnected, isNotNull);
    });

    test('tmux fields round-trip', () async {
      final conn = makeConnection().copyWith(
        tmuxEnabled: true,
        tmuxSessionName: 'my-session',
      );
      await repo.insert(conn);
      final found = await repo.getById(conn.id);
      expect(found!.tmuxEnabled, isTrue);
      expect(found.tmuxSessionName, 'my-session');
    });

    test('tmux fields default values', () async {
      await repo.insert(makeConnection());
      final found = await repo.getById('test-1');
      expect(found!.tmuxEnabled, isFalse);
      expect(found.tmuxSessionName, 'terminal_hime');
    });
  });

  group('credentials', () {
    test('savePassword and getPassword', () async {
      when(
        () => secureStorage.read(key: 'conn_password_test-1'),
      ).thenAnswer((_) async => 'secret123');

      await repo.savePassword('test-1', 'secret123');
      final pw = await repo.getPassword('test-1');
      expect(pw, 'secret123');
    });

    test('savePassphrase and getPassphrase', () async {
      when(
        () => secureStorage.read(key: 'conn_passphrase_test-1'),
      ).thenAnswer((_) async => 'mypassphrase');

      await repo.savePassphrase('test-1', 'mypassphrase');
      final pp = await repo.getPassphrase('test-1');
      expect(pp, 'mypassphrase');
    });

    test('deleteCredentials removes all secrets', () async {
      await repo.deleteCredentials('test-1');
      verify(() => secureStorage.delete(key: 'conn_password_test-1')).called(1);
      verify(
        () => secureStorage.delete(key: 'conn_privatekey_test-1'),
      ).called(1);
      verify(
        () => secureStorage.delete(key: 'conn_passphrase_test-1'),
      ).called(1);
    });
  });

  group('toConnectionConfig', () {
    test('builds config with password', () async {
      final conn = makeConnection();
      await repo.insert(conn);

      when(
        () => secureStorage.read(key: 'conn_password_test-1'),
      ).thenAnswer((_) async => 'pw123');

      final config = await repo.toConnectionConfig(conn);
      expect(config.host, '192.168.1.1');
      expect(config.port, 22);
      expect(config.username, 'root');
      expect(config.password, 'pw123');
      expect(config.privateKey, isNull);
    });

    test('resolves private key from key store', () async {
      final conn = makeConnection().copyWith(
        authMethod: AuthMethod.publicKey,
        privateKeyId: 'key-abc',
      );
      await repo.insert(conn);

      when(
        () => secureStorage.read(key: 'conn_passphrase_test-1'),
      ).thenAnswer((_) async => 'keypass');

      final config = await repo.toConnectionConfig(
        conn,
        privateKeyPemResolver: (keyId) async =>
            keyId == 'key-abc' ? '-----BEGIN KEY-----' : null,
      );
      expect(config.privateKey, '-----BEGIN KEY-----');
      expect(config.passphrase, 'keypass');
    });
  });
}
