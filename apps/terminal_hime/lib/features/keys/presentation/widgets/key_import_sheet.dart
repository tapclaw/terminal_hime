import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../providers/keys_provider.dart';

class KeyImportSheet extends ConsumerStatefulWidget {
  const KeyImportSheet({super.key});

  @override
  ConsumerState<KeyImportSheet> createState() => _KeyImportSheetState();
}

class _KeyImportSheetState extends ConsumerState<KeyImportSheet> {
  final _labelController = TextEditingController();
  final _pemController = TextEditingController();
  final _passphraseController = TextEditingController();
  bool _importing = false;

  @override
  void dispose() {
    _labelController.dispose();
    _pemController.dispose();
    _passphraseController.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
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
                    'Import SSH Key',
                    style: Theme.of(context).textTheme.titleLarge,
                  ),
                  const SizedBox(height: 16),
                  TextField(
                    controller: _labelController,
                    decoration: const InputDecoration(
                      labelText: 'Label',
                      hintText: 'My Imported Key',
                      border: OutlineInputBorder(),
                    ),
                  ),
                  const SizedBox(height: 12),
                  Row(
                    children: [
                      const Text('Private Key (PEM)'),
                      const Spacer(),
                      TextButton.icon(
                        onPressed: _pasteFromClipboard,
                        icon: const Icon(Icons.content_paste, size: 16),
                        label: const Text('Paste'),
                      ),
                    ],
                  ),
                  const SizedBox(height: 4),
                  TextField(
                    controller: _pemController,
                    decoration: const InputDecoration(
                      hintText: '-----BEGIN OPENSSH PRIVATE KEY-----\n...',
                      border: OutlineInputBorder(),
                    ),
                    style: const TextStyle(fontFamily: 'Menlo', fontSize: 11),
                    maxLines: 8,
                    minLines: 4,
                  ),
                  const SizedBox(height: 12),
                  TextField(
                    controller: _passphraseController,
                    decoration: const InputDecoration(
                      labelText: 'Passphrase (optional)',
                      border: OutlineInputBorder(),
                    ),
                    obscureText: true,
                  ),
                  const SizedBox(height: 24),
                  FilledButton(
                    onPressed: _importing ? null : _import,
                    child: _importing
                        ? const SizedBox(
                            width: 20,
                            height: 20,
                            child: CircularProgressIndicator(strokeWidth: 2),
                          )
                        : const Text('Import'),
                  ),
                ],
              ),
            ),
          );
        },
      ),
    );
  }

  Future<void> _pasteFromClipboard() async {
    final data = await Clipboard.getData(Clipboard.kTextPlain);
    if (data?.text != null) {
      _pemController.text = data!.text!;
    }
  }

  Future<void> _import() async {
    final label = _labelController.text.trim();
    final pem = _pemController.text.trim();
    if (label.isEmpty || pem.isEmpty) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('Label and PEM are required')),
      );
      return;
    }

    setState(() => _importing = true);
    try {
      final passphrase = _passphraseController.text.isEmpty
          ? null
          : _passphraseController.text;
      await ref.read(sshKeysNotifierProvider.notifier).importFromPem(
            label: label,
            pem: pem,
            passphrase: passphrase,
          );
      if (mounted) Navigator.pop(context);
    } catch (e) {
      setState(() => _importing = false);
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text('Import failed: $e')),
        );
      }
    }
  }
}
