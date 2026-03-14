import 'package:drift/native.dart';
import 'package:flutter_secure_storage/flutter_secure_storage.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:mocktail/mocktail.dart';
import 'package:terminal_hime/data/local/database.dart';
import 'package:terminal_hime/data/repositories/keys_repository.dart';
import 'package:terminal_hime/features/keys/models/ssh_key.dart';

class MockSecureStorage extends Mock implements FlutterSecureStorage {}

void main() {
  late AppDatabase db;
  late MockSecureStorage secureStorage;
  late KeysRepository repo;

  setUp(() {
    db = AppDatabase.forTesting(NativeDatabase.memory());
    secureStorage = MockSecureStorage();
    repo = KeysRepository(db: db, secureStorage: secureStorage);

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

  SshKey makeKey({String id = 'key-1'}) {
    return SshKey(
      id: id,
      label: 'Test Key',
      type: 'ed25519',
      fingerprint: 'SHA256:abc123',
      publicKey: 'ssh-ed25519 AAAA...',
      createdAt: DateTime(2024, 1, 1),
    );
  }

  group('CRUD', () {
    test('insert and getAll', () async {
      final key = makeKey();
      await repo.insert(key, '-----BEGIN OPENSSH PRIVATE KEY-----');
      final all = await repo.getAll();
      expect(all, hasLength(1));
      expect(all.first.label, 'Test Key');
      expect(all.first.type, 'ed25519');
    });

    test('getById returns key', () async {
      await repo.insert(makeKey(), 'pem-data');
      final found = await repo.getById('key-1');
      expect(found, isNotNull);
      expect(found!.fingerprint, 'SHA256:abc123');
    });

    test('getById returns null for missing id', () async {
      final found = await repo.getById('nonexistent');
      expect(found, isNull);
    });

    test('delete removes key and secure storage', () async {
      await repo.insert(makeKey(), 'pem-data');
      await repo.delete('key-1');
      final all = await repo.getAll();
      expect(all, isEmpty);
      verify(() => secureStorage.delete(key: 'sshkey_private_key-1')).called(1);
    });

    test('insert stores PEM in secure storage', () async {
      await repo.insert(makeKey(), '-----BEGIN KEY-----');
      verify(
        () => secureStorage.write(
          key: 'sshkey_private_key-1',
          value: '-----BEGIN KEY-----',
        ),
      ).called(1);
    });
  });

  group('PEM retrieval', () {
    test('getPrivateKeyPem reads from secure storage', () async {
      when(
        () => secureStorage.read(key: 'sshkey_private_key-1'),
      ).thenAnswer((_) async => '-----BEGIN KEY-----');

      final pem = await repo.getPrivateKeyPem('key-1');
      expect(pem, '-----BEGIN KEY-----');
    });

    test('getPrivateKeyPem returns null when not found', () async {
      final pem = await repo.getPrivateKeyPem('nonexistent');
      expect(pem, isNull);
    });
  });

  group('multiple keys', () {
    test('getAll returns keys ordered by createdAt desc', () async {
      await repo.insert(
        makeKey(
          id: 'key-1',
        ).copyWith(label: 'Older', createdAt: DateTime(2024, 1, 1)),
        'pem1',
      );
      await repo.insert(
        makeKey(
          id: 'key-2',
        ).copyWith(label: 'Newer', createdAt: DateTime(2024, 6, 1)),
        'pem2',
      );
      final all = await repo.getAll();
      expect(all, hasLength(2));
      expect(all.first.label, 'Newer');
      expect(all.last.label, 'Older');
    });
  });
}
