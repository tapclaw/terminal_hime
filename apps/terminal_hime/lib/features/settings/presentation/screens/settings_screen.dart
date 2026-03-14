import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../keys/presentation/screens/ssh_keys_screen.dart';
import '../../../subscription/presentation/screens/subscription_screen.dart';
import '../../../subscription/providers/subscription_provider.dart';
import '../../../terminal/presentation/screens/toolbar_actions_screen.dart';
import '../../../voice_input/presentation/screens/whisper_models_screen.dart';
import '../../../voice_input/providers/whisper_models_provider.dart';
import '../../providers/settings_provider.dart';

class SettingsScreen extends ConsumerWidget {
  const SettingsScreen({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final settings = ref.watch(settingsNotifierProvider);

    return Scaffold(
      appBar: AppBar(title: const Text('Settings')),
      body: ListView(
        children: [
          // Premium
          ListTile(
            leading: const Icon(Icons.star),
            title: const Text('Premium'),
            subtitle: Text(
              ref.watch(isPremiumProvider)
                  ? 'Active'
                  : 'Upgrade for all features',
            ),
            trailing: const Icon(Icons.chevron_right),
            onTap: () => Navigator.of(context).push(
              MaterialPageRoute(builder: (_) => const SubscriptionScreen()),
            ),
          ),
          const Divider(),
          ListTile(
            leading: const Icon(Icons.notifications_active),
            title: const Text('Claude Code Notifications'),
            subtitle: Text(
              ref.watch(isPremiumProvider)
                  ? 'Get notified when tasks finish'
                  : 'Premium feature',
            ),
            trailing: const Icon(Icons.chevron_right),
            onTap: () {
              if (!ref.read(isPremiumProvider)) {
                Navigator.of(context).push(
                  MaterialPageRoute(builder: (_) => const SubscriptionScreen()),
                );
                return;
              }
              _showNotificationSetup(context);
            },
          ),
          const Divider(),
          // Font Size
          ListTile(
            leading: const Icon(Icons.format_size),
            title: const Text('Font Size'),
            subtitle: Slider(
              value: settings.fontSize,
              min: 10,
              max: 24,
              divisions: 28,
              label: settings.fontSize.toStringAsFixed(1),
              onChanged: (value) {
                ref.read(settingsNotifierProvider.notifier).setFontSize(value);
              },
            ),
            trailing: Text(
              settings.fontSize.toStringAsFixed(0),
              style: Theme.of(context).textTheme.bodyLarge,
            ),
          ),
          const Divider(),
          // Theme
          ListTile(
            leading: const Icon(Icons.palette),
            title: const Text('Terminal Theme'),
            subtitle: Text(settings.themeName),
            trailing: const Icon(Icons.chevron_right),
            onTap: () => _showThemePicker(context, ref, settings.themeName),
          ),
          const Divider(),
          // SSH Keys
          ListTile(
            leading: const Icon(Icons.key),
            title: const Text('SSH Keys'),
            subtitle: const Text('Manage imported keys'),
            trailing: const Icon(Icons.chevron_right),
            onTap: () => Navigator.of(
              context,
            ).push(MaterialPageRoute(builder: (_) => const SshKeysScreen())),
          ),
          const Divider(),
          // Toolbar Shortcuts
          ListTile(
            leading: const Icon(Icons.terminal),
            title: const Text('Toolbar Shortcuts'),
            subtitle: const Text('Customize quick commands'),
            trailing: const Icon(Icons.chevron_right),
            onTap: () => Navigator.of(context).push(
              MaterialPageRoute(builder: (_) => const ToolbarActionsScreen()),
            ),
          ),
          const Divider(),
          // Voice Input
          ListTile(
            leading: const Icon(Icons.mic),
            title: const Text('Speech Engine'),
            subtitle: Text(
              settings.speechEngine == 'whisper'
                  ? 'Whisper (Local)'
                  : 'System (Apple Speech)',
            ),
            trailing: const Icon(Icons.chevron_right),
            onTap: () =>
                _showSpeechEnginePicker(context, ref, settings.speechEngine),
          ),
          if (settings.speechEngine == 'whisper')
            ListTile(
              leading: const SizedBox(width: 24),
              title: const Text('Manage Whisper Models'),
              subtitle: Text(
                'Active: ${ref.watch(activeWhisperModelProvider).valueOrNull ?? 'None'}',
              ),
              trailing: const Icon(Icons.chevron_right),
              onTap: () => Navigator.of(context).push(
                MaterialPageRoute(builder: (_) => const WhisperModelsScreen()),
              ),
            ),
        ],
      ),
    );
  }

  void _showNotificationSetup(BuildContext context) {
    const hookCommand =
        r'''echo -ne "\033]9998;$(jq -cn --arg s "$(echo "$CLAUDE_SUMMARY" | head -c 200)" '{"event":"task-done","summary":$s}')\007"''';

    showDialog(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Text('Setup Guide'),
        content: SingleChildScrollView(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            mainAxisSize: MainAxisSize.min,
            children: [
              const Text(
                'Add this to your Claude Code stop hook on your server:',
              ),
              const SizedBox(height: 12),
              SelectableText(
                hookCommand,
                style: const TextStyle(fontFamily: 'Menlo', fontSize: 12),
              ),
              const SizedBox(height: 12),
              const Text(
                'Note: notifications work while the app is in the foreground. '
                'Long-running tasks may not trigger if the app is backgrounded.',
                style: TextStyle(fontSize: 12, color: Colors.grey),
              ),
            ],
          ),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(ctx),
            child: const Text('Done'),
          ),
        ],
      ),
    );
  }

  void _showSpeechEnginePicker(
    BuildContext context,
    WidgetRef ref,
    String current,
  ) {
    const engines = {
      'system': 'System (Apple Speech)',
      'whisper': 'Whisper (Local)',
    };
    showDialog(
      context: context,
      builder: (ctx) => SimpleDialog(
        title: const Text('Speech Engine'),
        children: engines.entries
            .map(
              (e) => ListTile(
                title: Text(e.value),
                leading: Icon(
                  e.key == current
                      ? Icons.radio_button_checked
                      : Icons.radio_button_unchecked,
                ),
                onTap: () {
                  ref
                      .read(settingsNotifierProvider.notifier)
                      .setSpeechEngine(e.key);
                  Navigator.pop(ctx);
                },
              ),
            )
            .toList(),
      ),
    );
  }

  void _showThemePicker(BuildContext context, WidgetRef ref, String current) {
    const themes = ['Tokyo Night', 'Solarized Dark'];
    showDialog(
      context: context,
      builder: (ctx) => SimpleDialog(
        title: const Text('Terminal Theme'),
        children: themes
            .map(
              (name) => ListTile(
                title: Text(name),
                leading: Icon(
                  name == current
                      ? Icons.radio_button_checked
                      : Icons.radio_button_unchecked,
                ),
                onTap: () {
                  ref
                      .read(settingsNotifierProvider.notifier)
                      .setThemeName(name);
                  Navigator.pop(ctx);
                },
              ),
            )
            .toList(),
      ),
    );
  }
}
