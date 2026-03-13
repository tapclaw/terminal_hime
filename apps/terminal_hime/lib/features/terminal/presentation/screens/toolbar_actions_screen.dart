import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../models/toolbar_action.dart';
import '../../providers/toolbar_actions_provider.dart';

class ToolbarActionsScreen extends ConsumerWidget {
  const ToolbarActionsScreen({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final actions = ref.watch(toolbarActionsProvider);
    final addedIds = actions.map((a) => a.id).toSet();

    return Scaffold(
      appBar: AppBar(title: const Text('Toolbar Shortcuts')),
      body: ListView(
        children: [
          // --- My Shortcuts ---
          _SectionHeader(
            title: 'My Shortcuts',
            trailing: actions.isEmpty ? 'No shortcuts added' : null,
          ),
          if (actions.isEmpty)
            const Padding(
              padding: EdgeInsets.symmetric(horizontal: 16, vertical: 24),
              child: Center(
                child: Text(
                  'Add shortcuts from presets below\nor create your own.',
                  textAlign: TextAlign.center,
                  style: TextStyle(color: Colors.grey),
                ),
              ),
            )
          else
            ...actions.map(
              (action) => ListTile(
                leading: Container(
                  width: 40,
                  height: 32,
                  alignment: Alignment.center,
                  decoration: BoxDecoration(
                    color: Theme.of(context).colorScheme.primaryContainer,
                    borderRadius: BorderRadius.circular(6),
                  ),
                  child: Text(
                    action.label,
                    style: TextStyle(
                      fontSize: 11,
                      fontFamily: 'Menlo',
                      color: Theme.of(context).colorScheme.onPrimaryContainer,
                    ),
                    overflow: TextOverflow.ellipsis,
                  ),
                ),
                title: Text(action.label),
                subtitle: Text(
                  '${action.command}${action.sendEnter ? ' ↵' : ''}',
                  style: const TextStyle(fontFamily: 'Menlo', fontSize: 13),
                ),
                trailing: IconButton(
                  icon: const Icon(Icons.remove_circle_outline),
                  onPressed: () => ref
                      .read(toolbarActionsProvider.notifier)
                      .removeAction(action.id),
                ),
              ),
            ),
          const Divider(),

          // --- Presets ---
          const _SectionHeader(title: 'Presets'),
          ...kPresetToolbarActions.map(
            (preset) {
              final added = addedIds.contains(preset.id);
              return ListTile(
                leading: Icon(
                  added ? Icons.check_circle : Icons.add_circle_outline,
                  color: added
                      ? Theme.of(context).colorScheme.primary
                      : Theme.of(context).colorScheme.onSurfaceVariant,
                ),
                title: Text(preset.label),
                subtitle: Text(
                  preset.command,
                  style: const TextStyle(fontFamily: 'Menlo', fontSize: 13),
                ),
                onTap: added
                    ? null
                    : () => ref
                        .read(toolbarActionsProvider.notifier)
                        .addAction(preset),
              );
            },
          ),
          const Divider(),

          // --- Add Custom ---
          Padding(
            padding: const EdgeInsets.all(16),
            child: FilledButton.icon(
              onPressed: () => _showAddCustomDialog(context, ref),
              icon: const Icon(Icons.add),
              label: const Text('Add Custom Shortcut'),
            ),
          ),
        ],
      ),
    );
  }

  void _showAddCustomDialog(BuildContext context, WidgetRef ref) {
    final labelController = TextEditingController();
    final commandController = TextEditingController();
    var sendEnter = true;

    showDialog(
      context: context,
      builder: (ctx) => StatefulBuilder(
        builder: (ctx, setDialogState) => AlertDialog(
          title: const Text('Add Shortcut'),
          content: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              TextField(
                controller: labelController,
                decoration: const InputDecoration(
                  labelText: 'Label',
                  hintText: 'e.g. deploy',
                  border: OutlineInputBorder(),
                ),
                autofocus: true,
              ),
              const SizedBox(height: 12),
              TextField(
                controller: commandController,
                decoration: const InputDecoration(
                  labelText: 'Command',
                  hintText: 'e.g. ./deploy.sh',
                  border: OutlineInputBorder(),
                ),
                style: const TextStyle(fontFamily: 'Menlo'),
              ),
              const SizedBox(height: 8),
              SwitchListTile(
                title: const Text('Send Enter'),
                subtitle: const Text('Auto press Enter after command'),
                value: sendEnter,
                onChanged: (v) => setDialogState(() => sendEnter = v),
                contentPadding: EdgeInsets.zero,
              ),
            ],
          ),
          actions: [
            TextButton(
              onPressed: () => Navigator.pop(ctx),
              child: const Text('Cancel'),
            ),
            FilledButton(
              onPressed: () {
                final label = labelController.text.trim();
                final command = commandController.text.trim();
                if (label.isEmpty || command.isEmpty) return;

                final id = 'custom_${DateTime.now().millisecondsSinceEpoch}';
                ref.read(toolbarActionsProvider.notifier).addAction(
                      ToolbarAction(
                        id: id,
                        label: label,
                        command: command,
                        sendEnter: sendEnter,
                      ),
                    );
                Navigator.pop(ctx);
              },
              child: const Text('Add'),
            ),
          ],
        ),
      ),
    );
  }
}

class _SectionHeader extends StatelessWidget {
  const _SectionHeader({required this.title, this.trailing});

  final String title;
  final String? trailing;

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.fromLTRB(16, 16, 16, 4),
      child: Row(
        children: [
          Text(
            title,
            style: Theme.of(context).textTheme.titleSmall?.copyWith(
                  color: Theme.of(context).colorScheme.primary,
                ),
          ),
          if (trailing != null) ...[
            const Spacer(),
            Text(
              trailing!,
              style: Theme.of(context).textTheme.bodySmall?.copyWith(
                    color: Theme.of(context).colorScheme.onSurfaceVariant,
                  ),
            ),
          ],
        ],
      ),
    );
  }
}
