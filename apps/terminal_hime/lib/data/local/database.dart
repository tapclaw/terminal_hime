import 'dart:io';

import 'package:drift/drift.dart';
import 'package:drift/native.dart';
import 'package:path/path.dart' as p;
import 'package:path_provider/path_provider.dart';

part 'database.g.dart';

class Connections extends Table {
  TextColumn get id => text()();
  TextColumn get label => text().withLength(min: 1, max: 100)();
  TextColumn get host => text().withLength(min: 1, max: 255)();
  IntColumn get port => integer().withDefault(const Constant(22))();
  TextColumn get username => text().withLength(min: 1, max: 100)();
  TextColumn get protocol => text().withDefault(const Constant('ssh'))();
  TextColumn get authMethod => text().withDefault(const Constant('password'))();
  TextColumn get privateKeyId => text().nullable()();
  DateTimeColumn get lastConnected => dateTime().nullable()();
  DateTimeColumn get createdAt => dateTime().withDefault(currentDateAndTime)();
  BoolColumn get tmuxEnabled => boolean().withDefault(const Constant(false))();
  TextColumn get tmuxSessionName =>
      text().withDefault(const Constant('terminal_hime'))();

  @override
  Set<Column> get primaryKey => {id};
}

@DataClassName('SshKeyRow')
class SshKeys extends Table {
  TextColumn get id => text()();
  TextColumn get label => text().withLength(min: 1, max: 100)();
  TextColumn get type => text()(); // ed25519, rsa, ecdsa
  TextColumn get fingerprint => text()();
  TextColumn get publicKey => text()();
  DateTimeColumn get createdAt => dateTime().withDefault(currentDateAndTime)();

  @override
  Set<Column> get primaryKey => {id};
}

@DriftDatabase(tables: [Connections, SshKeys])
class AppDatabase extends _$AppDatabase {
  AppDatabase() : super(_openConnection());

  AppDatabase.forTesting(super.e);

  @override
  int get schemaVersion => 3;

  @override
  MigrationStrategy get migration => MigrationStrategy(
    onCreate: (m) => m.createAll(),
    onUpgrade: (m, from, to) async {
      if (from < 2) {
        await m.createTable(sshKeys);
      }
      if (from < 3) {
        await m.addColumn(connections, connections.tmuxEnabled);
        await m.addColumn(connections, connections.tmuxSessionName);
      }
    },
  );
}

LazyDatabase _openConnection() {
  return LazyDatabase(() async {
    final dbFolder = await getApplicationDocumentsDirectory();
    final file = File(p.join(dbFolder.path, 'terminal_hime.sqlite'));
    return NativeDatabase.createInBackground(file);
  });
}
