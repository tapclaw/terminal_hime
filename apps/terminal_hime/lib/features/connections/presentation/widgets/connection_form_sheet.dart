import 'package:connection_manager/connection_manager.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:uuid/uuid.dart';

import '../../../keys/models/ssh_key.dart';
import '../../../keys/providers/keys_provider.dart';
import '../../../subscription/presentation/screens/subscription_screen.dart';
import '../../../subscription/providers/subscription_provider.dart';
import '../../models/saved_connection.dart';

typedef ConnectionFormResult = ({
  SavedConnection connection,
  String? password,
  String? privateKeyId,
  String? passphrase,
});

class ConnectionFormSheet extends ConsumerStatefulWidget {
  const ConnectionFormSheet({super.key, this.existing});

  final SavedConnection? existing;

  @override
  ConsumerState<ConnectionFormSheet> createState() =>
      _ConnectionFormSheetState();
}

class _ConnectionFormSheetState extends ConsumerState<ConnectionFormSheet> {
  final _formKey = GlobalKey<FormState>();
  late final TextEditingController _labelController;
  late final TextEditingController _hostController;
  late final TextEditingController _portController;
  late final TextEditingController _usernameController;
  late final TextEditingController _passwordController;
  late final TextEditingController _passphraseController;
  late final TextEditingController _tmuxSessionNameController;
  AuthMethod _authMethod = AuthMethod.password;
  String? _selectedKeyId;
  bool _tmuxEnabled = false;

  bool get _isEditing => widget.existing != null;

  @override
  void initState() {
    super.initState();
    final e = widget.existing;
    _labelController = TextEditingController(text: e?.label ?? '');
    _hostController = TextEditingController(text: e?.host ?? '');
    _portController = TextEditingController(text: '${e?.port ?? 22}');
    _usernameController = TextEditingController(text: e?.username ?? '');
    _passwordController = TextEditingController();
    _passphraseController = TextEditingController();
    _tmuxSessionNameController = TextEditingController(
      text: e?.tmuxSessionName ?? 'terminal_hime',
    );
    if (e != null) {
      _authMethod = e.authMethod;
      _selectedKeyId = e.privateKeyId;
      _tmuxEnabled = e.tmuxEnabled;
    }
  }

  @override
  void dispose() {
    _labelController.dispose();
    _hostController.dispose();
    _portController.dispose();
    _usernameController.dispose();
    _passwordController.dispose();
    _passphraseController.dispose();
    _tmuxSessionNameController.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final keysAsync = ref.watch(sshKeysNotifierProvider);

    return Padding(
      padding: EdgeInsets.only(
        bottom: MediaQuery.of(context).viewInsets.bottom,
      ),
      child: DraggableScrollableSheet(
        initialChildSize: 0.85,
        minChildSize: 0.5,
        maxChildSize: 0.95,
        expand: false,
        builder: (context, scrollController) {
          return SingleChildScrollView(
            controller: scrollController,
            child: Padding(
              padding: const EdgeInsets.all(16),
              child: Form(
                key: _formKey,
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    Center(
                      child: Container(
                        width: 40,
                        height: 4,
                        margin: const EdgeInsets.only(bottom: 16),
                        decoration: BoxDecoration(
                          color: Theme.of(context).colorScheme.outline,
                          borderRadius: BorderRadius.circular(2),
                        ),
                      ),
                    ),
                    Text(
                      _isEditing ? 'Edit Connection' : 'New Connection',
                      style: Theme.of(context).textTheme.titleLarge,
                    ),
                    const SizedBox(height: 16),
                    TextFormField(
                      controller: _labelController,
                      decoration: const InputDecoration(
                        labelText: 'Label',
                        hintText: 'My Server',
                        border: OutlineInputBorder(),
                      ),
                      validator: (v) =>
                          v == null || v.isEmpty ? 'Required' : null,
                    ),
                    const SizedBox(height: 12),
                    TextFormField(
                      controller: _hostController,
                      decoration: const InputDecoration(
                        labelText: 'Host',
                        hintText: '192.168.1.100',
                        border: OutlineInputBorder(),
                      ),
                      keyboardType: TextInputType.url,
                      validator: (v) =>
                          v == null || v.isEmpty ? 'Required' : null,
                    ),
                    const SizedBox(height: 12),
                    TextFormField(
                      controller: _portController,
                      decoration: const InputDecoration(
                        labelText: 'Port',
                        border: OutlineInputBorder(),
                      ),
                      keyboardType: TextInputType.number,
                      validator: (v) {
                        if (v == null || v.isEmpty) return 'Required';
                        final port = int.tryParse(v);
                        if (port == null || port < 1 || port > 65535) {
                          return 'Invalid port';
                        }
                        return null;
                      },
                    ),
                    const SizedBox(height: 12),
                    TextFormField(
                      controller: _usernameController,
                      decoration: const InputDecoration(
                        labelText: 'Username',
                        hintText: 'root',
                        border: OutlineInputBorder(),
                      ),
                      validator: (v) =>
                          v == null || v.isEmpty ? 'Required' : null,
                    ),
                    const SizedBox(height: 12),
                    SegmentedButton<AuthMethod>(
                      segments: const [
                        ButtonSegment(
                          value: AuthMethod.password,
                          label: Text('Password'),
                        ),
                        ButtonSegment(
                          value: AuthMethod.publicKey,
                          label: Text('Key'),
                        ),
                      ],
                      selected: {_authMethod},
                      onSelectionChanged: (selected) {
                        setState(() => _authMethod = selected.first);
                      },
                    ),
                    const SizedBox(height: 12),
                    if (_authMethod == AuthMethod.password)
                      TextFormField(
                        controller: _passwordController,
                        decoration: InputDecoration(
                          labelText: 'Password',
                          hintText: _isEditing ? 'Leave empty to keep' : '',
                          border: const OutlineInputBorder(),
                        ),
                        obscureText: true,
                      ),
                    if (_authMethod == AuthMethod.publicKey) ...[
                      _buildKeyDropdown(keysAsync),
                      const SizedBox(height: 12),
                      TextFormField(
                        controller: _passphraseController,
                        decoration: InputDecoration(
                          labelText: 'Passphrase (optional)',
                          hintText: _isEditing ? 'Leave empty to keep' : '',
                          border: const OutlineInputBorder(),
                        ),
                        obscureText: true,
                      ),
                    ],
                    const SizedBox(height: 12),
                    SwitchListTile(
                      title: const Text('Tmux'),
                      subtitle: Text(
                        _tmuxEnabled
                            ? 'Auto-attach to tmux session'
                            : 'Disabled',
                      ),
                      value: _tmuxEnabled,
                      onChanged: (v) {
                        final isPremium = ref.read(isPremiumProvider);
                        if (!isPremium) {
                          Navigator.of(context).push(
                            MaterialPageRoute(
                              builder: (_) => const SubscriptionScreen(),
                            ),
                          );
                          return;
                        }
                        setState(() => _tmuxEnabled = v);
                      },
                    ),
                    if (_tmuxEnabled)
                      TextFormField(
                        controller: _tmuxSessionNameController,
                        decoration: const InputDecoration(
                          labelText: 'Tmux Session Name',
                          hintText: 'terminal_hime',
                          border: OutlineInputBorder(),
                        ),
                      ),
                    const SizedBox(height: 24),
                    FilledButton(
                      onPressed: _submit,
                      child: Text(_isEditing ? 'Save' : 'Add Connection'),
                    ),
                  ],
                ),
              ),
            ),
          );
        },
      ),
    );
  }

  Widget _buildKeyDropdown(AsyncValue<List<SshKey>> keysAsync) {
    return keysAsync.when(
      data: (keys) {
        if (keys.isEmpty) {
          return const Text(
            'No SSH keys. Go to Settings → SSH Keys to add one.',
            style: TextStyle(fontSize: 13),
          );
        }
        return DropdownButtonFormField<String>(
          initialValue: _selectedKeyId,
          decoration: const InputDecoration(
            labelText: 'SSH Key',
            border: OutlineInputBorder(),
          ),
          items: keys
              .map(
                (k) => DropdownMenuItem(
                  value: k.id,
                  child: Text(
                    '${k.label} (${k.type})',
                    overflow: TextOverflow.ellipsis,
                  ),
                ),
              )
              .toList(),
          onChanged: (v) => setState(() => _selectedKeyId = v),
          validator: (v) => v == null ? 'Select a key' : null,
        );
      },
      loading: () => const LinearProgressIndicator(),
      error: (e, _) => Text('Error loading keys: $e'),
    );
  }

  void _submit() {
    if (!_formKey.currentState!.validate()) return;
    final connection = SavedConnection(
      id: widget.existing?.id ?? const Uuid().v4(),
      label: _labelController.text.trim(),
      host: _hostController.text.trim(),
      port: int.parse(_portController.text.trim()),
      username: _usernameController.text.trim(),
      authMethod: _authMethod,
      privateKeyId: _authMethod == AuthMethod.publicKey ? _selectedKeyId : null,
      createdAt: widget.existing?.createdAt ?? DateTime.now(),
      lastConnected: widget.existing?.lastConnected,
      tmuxEnabled: _tmuxEnabled,
      tmuxSessionName: _tmuxSessionNameController.text.trim().isEmpty
          ? 'terminal_hime'
          : _tmuxSessionNameController.text.trim(),
    );
    Navigator.of(context).pop<ConnectionFormResult>((
      connection: connection,
      password: _passwordController.text.isEmpty
          ? null
          : _passwordController.text,
      privateKeyId: _authMethod == AuthMethod.publicKey ? _selectedKeyId : null,
      passphrase: _passphraseController.text.isEmpty
          ? null
          : _passphraseController.text,
    ));
  }
}
