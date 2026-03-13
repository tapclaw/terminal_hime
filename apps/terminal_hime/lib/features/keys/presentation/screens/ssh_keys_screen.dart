import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../models/ssh_key.dart';
import '../../providers/keys_provider.dart';
import '../widgets/key_generate_sheet.dart';
import '../widgets/key_import_sheet.dart';

class SshKeysScreen extends ConsumerWidget {
  const SshKeysScreen({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final keysAsync = ref.watch(sshKeysNotifierProvider);

    return Scaffold(
      appBar: AppBar(title: const Text('SSH Keys')),
      body: keysAsync.when(
        data: (keys) {
          if (keys.isEmpty) {
            return const Center(
              child: Text('No SSH keys yet.\nTap + to add one.'),
            );
          }
          return ListView.builder(
            padding: const EdgeInsets.only(top: 8),
            itemCount: keys.length,
            itemBuilder: (context, index) => _KeyTile(sshKey: keys[index]),
          );
        },
        loading: () => const Center(child: CircularProgressIndicator()),
        error: (e, _) => Center(child: Text('Error: $e')),
      ),
      floatingActionButton: FloatingActionButton(
        onPressed: () => _showAddOptions(context),
        child: const Icon(Icons.add),
      ),
    );
  }

  void _showAddOptions(BuildContext context) {
    showModalBottomSheet(
      context: context,
      builder: (context) => SafeArea(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            ListTile(
              leading: const Icon(Icons.auto_awesome),
              title: const Text('Generate New Key'),
              onTap: () {
                Navigator.pop(context);
                showModalBottomSheet(
                  context: context,
                  isScrollControlled: true,
                  builder: (_) => const KeyGenerateSheet(),
                );
              },
            ),
            ListTile(
              leading: const Icon(Icons.content_paste),
              title: const Text('Import from PEM'),
              onTap: () {
                Navigator.pop(context);
                showModalBottomSheet(
                  context: context,
                  isScrollControlled: true,
                  builder: (_) => const KeyImportSheet(),
                );
              },
            ),
          ],
        ),
      ),
    );
  }
}

class _KeyTile extends ConsumerWidget {
  const _KeyTile({required this.sshKey});

  final SshKey sshKey;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    return ListTile(
      leading: Icon(
        sshKey.type == 'rsa' ? Icons.vpn_key : Icons.key,
        color: Theme.of(context).colorScheme.primary,
      ),
      title: Text(sshKey.label),
      subtitle: Text(
        '${sshKey.type.toUpperCase()}  ${sshKey.fingerprint}',
        maxLines: 1,
        overflow: TextOverflow.ellipsis,
        style: const TextStyle(fontFamily: 'Menlo', fontSize: 11),
      ),
      trailing: PopupMenuButton<String>(
        onSelected: (action) async {
          switch (action) {
            case 'copy':
              await Clipboard.setData(ClipboardData(text: sshKey.publicKey));
              if (context.mounted) {
                ScaffoldMessenger.of(context).showSnackBar(
                  const SnackBar(content: Text('Public key copied')),
                );
              }
            case 'delete':
              final confirmed = await showDialog<bool>(
                context: context,
                builder: (ctx) => AlertDialog(
                  title: const Text('Delete Key'),
                  content: Text('Delete "${sshKey.label}"?'),
                  actions: [
                    TextButton(
                      onPressed: () => Navigator.pop(ctx, false),
                      child: const Text('Cancel'),
                    ),
                    TextButton(
                      onPressed: () => Navigator.pop(ctx, true),
                      child: const Text('Delete'),
                    ),
                  ],
                ),
              );
              if (confirmed == true) {
                await ref
                    .read(sshKeysNotifierProvider.notifier)
                    .remove(sshKey.id);
              }
          }
        },
        itemBuilder: (context) => const [
          PopupMenuItem(value: 'copy', child: Text('Copy Public Key')),
          PopupMenuItem(value: 'delete', child: Text('Delete')),
        ],
      ),
    );
  }
}
