import 'dart:io' show Platform;
import 'dart:typed_data';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../subscription/presentation/screens/subscription_screen.dart';
import '../../../subscription/providers/subscription_provider.dart';
import '../../../voice_input/presentation/widgets/voice_input_sheet.dart';
import '../../providers/toolbar_actions_provider.dart';

typedef SendInputCallback = void Function(String text);
typedef SendBytesCallback = void Function(Uint8List data);

final String _monoFont = Platform.isIOS || Platform.isMacOS
    ? 'Menlo'
    : 'monospace';

class TerminalToolbar extends ConsumerStatefulWidget {
  const TerminalToolbar({
    super.key,
    required this.onSendInput,
    required this.onSendBytes,
    this.enabled = true,
  });

  final SendInputCallback onSendInput;
  final SendBytesCallback onSendBytes;
  final bool enabled;

  @override
  ConsumerState<TerminalToolbar> createState() => _TerminalToolbarState();
}

class _TerminalToolbarState extends ConsumerState<TerminalToolbar> {
  static const _sentinel = '\u200B'; // zero-width space
  final _controller = TextEditingController();
  final _focusNode = FocusNode();
  bool _ctrlActive = false;

  @override
  void initState() {
    super.initState();
    _resetTextField();
  }

  @override
  void dispose() {
    _controller.dispose();
    _focusNode.dispose();
    super.dispose();
  }

  void _resetTextField() {
    _controller.text = _sentinel;
    _controller.selection = const TextSelection.collapsed(offset: 1);
  }

  Future<void> _openVoiceInput() async {
    final isPremium = ref.read(isPremiumProvider);
    if (!isPremium) {
      Navigator.of(
        context,
      ).push(MaterialPageRoute(builder: (_) => const SubscriptionScreen()));
      return;
    }
    final text = await showVoiceInputSheet(context);
    if (text != null && text.isNotEmpty) {
      widget.onSendInput(text);
      widget.onSendBytes(Uint8List.fromList([0x0D])); // Enter
    }
  }

  @override
  Widget build(BuildContext context) {
    final customActions = ref.watch(toolbarActionsProvider);
    final cs = Theme.of(context).colorScheme;

    return Container(
      color: cs.surface,
      child: SafeArea(
        top: false,
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            // Special key buttons + custom action buttons
            SingleChildScrollView(
              scrollDirection: Axis.horizontal,
              padding: const EdgeInsets.symmetric(horizontal: 4),
              child: Row(
                children: [
                  // --- Fixed special keys ---
                  _SpecialKeyButton(
                    label: 'Ctrl',
                    isToggle: true,
                    isActive: _ctrlActive,
                    onTap: () => setState(() => _ctrlActive = !_ctrlActive),
                  ),
                  _SpecialKeyButton(
                    label: 'Esc',
                    onTap: () => widget.onSendBytes(Uint8List.fromList([0x1B])),
                  ),
                  _SpecialKeyButton(
                    label: 'Tab',
                    onTap: () => widget.onSendBytes(Uint8List.fromList([0x09])),
                  ),
                  _SpecialKeyButton(
                    label: '\u232B',
                    onTap: () => widget.onSendBytes(Uint8List.fromList([0x7F])),
                  ),
                  _SpecialKeyButton(
                    label: '\u2191',
                    onTap: () => widget.onSendBytes(
                      Uint8List.fromList([0x1B, 0x5B, 0x41]),
                    ),
                  ),
                  _SpecialKeyButton(
                    label: '\u2193',
                    onTap: () => widget.onSendBytes(
                      Uint8List.fromList([0x1B, 0x5B, 0x42]),
                    ),
                  ),
                  _SpecialKeyButton(
                    label: '\u2190',
                    onTap: () => widget.onSendBytes(
                      Uint8List.fromList([0x1B, 0x5B, 0x44]),
                    ),
                  ),
                  _SpecialKeyButton(
                    label: '\u2192',
                    onTap: () => widget.onSendBytes(
                      Uint8List.fromList([0x1B, 0x5B, 0x43]),
                    ),
                  ),
                  _SpecialKeyButton(
                    label: '|',
                    onTap: () => widget.onSendInput('|'),
                  ),
                  _SpecialKeyButton(
                    label: '~',
                    onTap: () => widget.onSendInput('~'),
                  ),
                  _SpecialKeyButton(
                    label: '/',
                    onTap: () => widget.onSendInput('/'),
                  ),
                  _SpecialKeyButton(
                    label: '-',
                    onTap: () => widget.onSendInput('-'),
                  ),

                  // --- User custom action buttons ---
                  for (final action in customActions)
                    Padding(
                      padding: const EdgeInsets.symmetric(
                        horizontal: 2,
                        vertical: 4,
                      ),
                      child: Material(
                        color: cs.primaryContainer,
                        borderRadius: BorderRadius.circular(6),
                        child: InkWell(
                          onTap: () {
                            widget.onSendInput(action.command);
                            if (action.sendEnter) {
                              widget.onSendBytes(Uint8List.fromList([0x0D]));
                            }
                          },
                          borderRadius: BorderRadius.circular(6),
                          child: Padding(
                            padding: const EdgeInsets.symmetric(
                              horizontal: 10,
                              vertical: 8,
                            ),
                            child: Text(
                              action.label,
                              style: TextStyle(
                                fontSize: 13,
                                fontFamily: _monoFont,
                                color: cs.onPrimaryContainer,
                              ),
                            ),
                          ),
                        ),
                      ),
                    ),

                  // --- Microphone ---
                  Padding(
                    padding: const EdgeInsets.symmetric(
                      horizontal: 2,
                      vertical: 4,
                    ),
                    child: Material(
                      color: cs.surfaceContainerHighest,
                      borderRadius: BorderRadius.circular(6),
                      child: InkWell(
                        onTap: _openVoiceInput,
                        borderRadius: BorderRadius.circular(6),
                        child: Padding(
                          padding: const EdgeInsets.symmetric(
                            horizontal: 10,
                            vertical: 8,
                          ),
                          child: Icon(Icons.mic, size: 16, color: cs.onSurface),
                        ),
                      ),
                    ),
                  ),
                ],
              ),
            ),
            // Text input
            Padding(
              padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
              child: TextField(
                controller: _controller,
                focusNode: _focusNode,
                enabled: widget.enabled,
                autocorrect: false,
                enableSuggestions: false,
                textInputAction: TextInputAction.send,
                style: TextStyle(fontFamily: _monoFont, fontSize: 14),
                decoration: const InputDecoration(
                  hintText: 'Type command...',
                  isDense: true,
                  border: OutlineInputBorder(),
                  contentPadding: EdgeInsets.symmetric(
                    horizontal: 12,
                    vertical: 8,
                  ),
                ),
                onChanged: (text) {
                  if (text.isEmpty) {
                    // Sentinel was deleted → backspace pressed
                    widget.onSendBytes(Uint8List.fromList([0x7F]));
                    _resetTextField();
                  } else if (text != _sentinel &&
                      text.length > _sentinel.length) {
                    final input = text.replaceAll(_sentinel, '');
                    if (input.isNotEmpty) {
                      if (input.length > 1) {
                        // Paste: send entire string at once
                        widget.onSendInput(input);
                      } else if (_ctrlActive) {
                        // Single char with Ctrl
                        final code = input.toUpperCase().codeUnitAt(0) - 0x40;
                        if (code >= 1 && code <= 26) {
                          widget.onSendBytes(Uint8List.fromList([code]));
                        }
                        setState(() => _ctrlActive = false);
                      } else {
                        // Single char typed
                        widget.onSendInput(input);
                      }
                    }
                    _resetTextField();
                  }
                },
                onSubmitted: (_) {
                  widget.onSendBytes(Uint8List.fromList([0x0D]));
                  _resetTextField();
                  _focusNode.requestFocus();
                },
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class _SpecialKeyButton extends StatelessWidget {
  const _SpecialKeyButton({
    required this.label,
    required this.onTap,
    this.isToggle = false,
    this.isActive = false,
  });

  final String label;
  final VoidCallback onTap;
  final bool isToggle;
  final bool isActive;

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: 2, vertical: 4),
      child: Material(
        color: isActive
            ? Theme.of(context).colorScheme.primary
            : Theme.of(context).colorScheme.surfaceContainerHighest,
        borderRadius: BorderRadius.circular(6),
        child: InkWell(
          onTap: onTap,
          borderRadius: BorderRadius.circular(6),
          child: Padding(
            padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
            child: Text(
              label,
              style: TextStyle(
                fontSize: 13,
                fontFamily: _monoFont,
                color: isActive
                    ? Theme.of(context).colorScheme.onPrimary
                    : Theme.of(context).colorScheme.onSurface,
              ),
            ),
          ),
        ),
      ),
    );
  }
}
