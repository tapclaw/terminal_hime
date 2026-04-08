import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../relay/presentation/screens/relay_scan_screen.dart';
import '../../../settings/presentation/screens/settings_screen.dart';
import '../../../terminal/presentation/screens/terminal_screen.dart';
import '../../../terminal/presentation/widgets/active_sessions_list.dart';
import '../../../terminal/providers/active_sessions_provider.dart';
import '../../../../routing/card_expansion_page.dart';
import '../../models/saved_connection.dart';
import '../../providers/connections_provider.dart';
import '../widgets/connection_card.dart';
import '../widgets/connection_form_sheet.dart';

class ConnectionsListScreen extends ConsumerWidget {
  const ConnectionsListScreen({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final connectionsAsync = ref.watch(savedConnectionsProvider);

    return Scaffold(
      appBar: AppBar(
        title: const Text('Terminal Hime'),
        actions: [
          IconButton(
            icon: const Icon(Icons.qr_code_scanner),
            tooltip: 'Connect via Relay',
            onPressed: () => Navigator.of(context).push(
              MaterialPageRoute(builder: (_) => const RelayScanScreen()),
            ),
          ),
          IconButton(
            icon: const Icon(Icons.settings),
            onPressed: () => Navigator.of(
              context,
            ).push(MaterialPageRoute(builder: (_) => const SettingsScreen())),
          ),
        ],
      ),
      body: connectionsAsync.when(
        data: (connections) {
          return CustomScrollView(
            slivers: [
              // Active sessions list
              const SliverToBoxAdapter(child: ActiveSessionsList()),
              // Saved connections
              if (connections.isEmpty)
                const SliverFillRemaining(
                  child: Center(
                    child: Text('No saved connections yet.\nTap + to add one.'),
                  ),
                )
              else
                SliverPadding(
                  padding: const EdgeInsets.only(top: 8),
                  sliver: SliverList(
                    delegate: SliverChildBuilderDelegate((context, index) {
                      final conn = connections[index];
                      return ConnectionCard(
                        connection: conn,
                        onConnect: (sourceRect) {
                          final sessionId = ref
                              .read(activeSessionsProvider.notifier)
                              .openSession(conn.id, conn.label);
                          Navigator.of(context).push(
                            CardExpansionRoute(
                              sourceRect: sourceRect,
                              child: TerminalScreen(sessionId: sessionId),
                            ),
                          );
                        },
                        onEdit: () => _showForm(context, ref, existing: conn),
                        onDelete: () => _confirmDelete(context, ref, conn),
                      );
                    }, childCount: connections.length),
                  ),
                ),
            ],
          );
        },
        loading: () => const Center(child: CircularProgressIndicator()),
        error: (error, stack) => Center(child: Text('Error: $error')),
      ),
      floatingActionButton: FloatingActionButton(
        onPressed: () => _showForm(context, ref),
        child: const Icon(Icons.add),
      ),
    );
  }

  Future<void> _showForm(
    BuildContext context,
    WidgetRef ref, {
    SavedConnection? existing,
  }) async {
    final result = await showModalBottomSheet<ConnectionFormResult>(
      context: context,
      isScrollControlled: true,
      builder: (_) => ConnectionFormSheet(existing: existing),
    );
    if (result == null) return;

    final notifier = ref.read(savedConnectionsProvider.notifier);
    if (existing != null) {
      await notifier.edit(
        result.connection,
        password: result.password,
        privateKey: result.privateKeyId,
        passphrase: result.passphrase,
      );
    } else {
      await notifier.add(
        result.connection,
        password: result.password,
        privateKey: result.privateKeyId,
        passphrase: result.passphrase,
      );
    }
  }

  Future<void> _confirmDelete(
    BuildContext context,
    WidgetRef ref,
    SavedConnection conn,
  ) async {
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (context) => AlertDialog(
        title: const Text('Delete Connection'),
        content: Text('Delete "${conn.label}"?'),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(context, false),
            child: const Text('Cancel'),
          ),
          TextButton(
            onPressed: () => Navigator.pop(context, true),
            child: const Text('Delete'),
          ),
        ],
      ),
    );
    if (confirmed == true) {
      await ref.read(savedConnectionsProvider.notifier).remove(conn.id);
    }
  }
}
