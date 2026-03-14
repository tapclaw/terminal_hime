import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:riverpod_annotation/riverpod_annotation.dart';

import '../../../core/providers/database_provider.dart';
import '../../../core/providers/secure_storage_provider.dart';
import '../../../data/repositories/connections_repository.dart';
import '../../subscription/providers/subscription_provider.dart';
import '../models/saved_connection.dart';

part 'connections_provider.g.dart';

@Riverpod(keepAlive: true)
ConnectionsRepository connectionsRepository(Ref ref) {
  return ConnectionsRepository(
    db: ref.watch(appDatabaseProvider),
    secureStorage: ref.watch(secureStorageProvider),
  );
}

@riverpod
class SavedConnections extends _$SavedConnections {
  @override
  Future<List<SavedConnection>> build() async {
    final repo = ref.watch(connectionsRepositoryProvider);
    return repo.getAll();
  }

  Future<String?> add(
    SavedConnection connection, {
    String? password,
    String? privateKey,
    String? passphrase,
  }) async {
    final isPremium = ref.read(isPremiumProvider);
    if (!isPremium) {
      final repo = ref.read(connectionsRepositoryProvider);
      final existing = await repo.getAll();
      if (existing.length >= 2) {
        return 'Free plan allows up to 2 connections. Upgrade to Premium for unlimited.';
      }
    }

    final repo = ref.read(connectionsRepositoryProvider);
    await repo.insert(connection);
    if (password != null) {
      await repo.savePassword(connection.id, password);
    }
    if (privateKey != null) {
      await repo.savePrivateKey(connection.id, privateKey);
    }
    if (passphrase != null) {
      await repo.savePassphrase(connection.id, passphrase);
    }
    ref.invalidateSelf();
    return null; // success
  }

  Future<void> edit(
    SavedConnection connection, {
    String? password,
    String? privateKey,
    String? passphrase,
  }) async {
    final repo = ref.read(connectionsRepositoryProvider);
    await repo.update(connection);
    if (password != null) {
      await repo.savePassword(connection.id, password);
    }
    if (privateKey != null) {
      await repo.savePrivateKey(connection.id, privateKey);
    }
    if (passphrase != null) {
      await repo.savePassphrase(connection.id, passphrase);
    }
    ref.invalidateSelf();
  }

  Future<void> remove(String id) async {
    final repo = ref.read(connectionsRepositoryProvider);
    await repo.delete(id);
    await repo.deleteCredentials(id);
    ref.invalidateSelf();
  }
}
