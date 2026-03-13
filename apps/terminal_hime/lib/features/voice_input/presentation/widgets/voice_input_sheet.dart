import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../models/voice_input_state.dart';
import '../../providers/voice_input_provider.dart';

/// Shows a bottom sheet for voice input. Returns the confirmed text, or null.
Future<String?> showVoiceInputSheet(BuildContext context) {
  return showModalBottomSheet<String>(
    context: context,
    isScrollControlled: true,
    builder: (_) => const _VoiceInputSheet(),
  );
}

class _VoiceInputSheet extends ConsumerStatefulWidget {
  const _VoiceInputSheet();

  @override
  ConsumerState<_VoiceInputSheet> createState() => _VoiceInputSheetState();
}

class _VoiceInputSheetState extends ConsumerState<_VoiceInputSheet>
    with SingleTickerProviderStateMixin {
  final _textController = TextEditingController();
  late final AnimationController _pulseController;
  late final Animation<double> _pulseAnimation;
  bool _hasStarted = false;

  @override
  void initState() {
    super.initState();
    _pulseController = AnimationController(
      vsync: this,
      duration: const Duration(milliseconds: 1000),
    );
    _pulseAnimation = Tween(begin: 0.8, end: 1.2).animate(
      CurvedAnimation(parent: _pulseController, curve: Curves.easeInOut),
    );
  }

  @override
  void dispose() {
    _textController.dispose();
    _pulseController.dispose();
    // Clean up voice state when sheet closes
    ref.read(voiceInputProvider.notifier).clear();
    super.dispose();
  }

  void _ensureStarted() {
    if (!_hasStarted) {
      _hasStarted = true;
      ref.read(voiceInputProvider.notifier).startListening();
    }
  }

  @override
  Widget build(BuildContext context) {
    final voiceState = ref.watch(voiceInputProvider);

    // Auto-start listening when sheet opens
    WidgetsBinding.instance.addPostFrameCallback((_) => _ensureStarted());

    // Sync transcribed text to the text field
    ref.listen(voiceInputProvider, (prev, next) {
      if (next.transcribedText != null &&
          next.transcribedText != prev?.transcribedText) {
        _textController.text = next.transcribedText!;
        _textController.selection = TextSelection.fromPosition(
          TextPosition(offset: _textController.text.length),
        );
      }
    });

    // Manage pulse animation
    if (voiceState.status == VoiceInputStatus.listening) {
      if (!_pulseController.isAnimating) {
        _pulseController.repeat(reverse: true);
      }
    } else {
      if (_pulseController.isAnimating) {
        _pulseController.stop();
        _pulseController.reset();
      }
    }

    final isDone = voiceState.status == VoiceInputStatus.done;
    final isError = voiceState.status == VoiceInputStatus.error;
    final isListening = voiceState.status == VoiceInputStatus.listening;
    final isProcessing = voiceState.status == VoiceInputStatus.processing;

    return Padding(
      padding: EdgeInsets.only(
        bottom: MediaQuery.of(context).viewInsets.bottom,
      ),
      child: SafeArea(
        child: Padding(
          padding: const EdgeInsets.all(16),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              // Drag handle
              Center(
                child: Container(
                  width: 40,
                  height: 4,
                  margin: const EdgeInsets.only(bottom: 20),
                  decoration: BoxDecoration(
                    color: Theme.of(context).colorScheme.outline,
                    borderRadius: BorderRadius.circular(2),
                  ),
                ),
              ),

              // Status area
              SizedBox(
                height: 80,
                child: _buildStatusArea(context, voiceState),
              ),

              const SizedBox(height: 16),

              // Text field (visible when we have text or are done)
              if (isDone || _textController.text.isNotEmpty || isError)
                TextField(
                  controller: _textController,
                  autofocus: isDone,
                  maxLines: 3,
                  minLines: 1,
                  style: const TextStyle(fontSize: 16),
                  decoration: InputDecoration(
                    hintText: isError
                        ? voiceState.errorMessage ?? 'Error'
                        : 'Transcribed text...',
                    border: const OutlineInputBorder(),
                    contentPadding: const EdgeInsets.symmetric(
                      horizontal: 12,
                      vertical: 10,
                    ),
                  ),
                ),

              const SizedBox(height: 16),

              // Action buttons
              Row(
                children: [
                  if (isListening)
                    // Listening → Stop button only
                    Expanded(
                      child: FilledButton.icon(
                        onPressed: () {
                          ref.read(voiceInputProvider.notifier).stopListening();
                        },
                        icon: const Icon(Icons.stop, size: 18),
                        label: const Text('Stop'),
                      ),
                    )
                  else ...[
                    // Done/Error/Processing → Retry + Send
                    Expanded(
                      child: OutlinedButton.icon(
                        onPressed: isProcessing
                            ? null
                            : () {
                                _textController.clear();
                                ref.read(voiceInputProvider.notifier).clear();
                                ref
                                    .read(voiceInputProvider.notifier)
                                    .startListening();
                              },
                        icon: const Icon(Icons.mic, size: 18),
                        label: const Text('Retry'),
                      ),
                    ),
                    const SizedBox(width: 12),
                    Expanded(
                      child: FilledButton.icon(
                        onPressed:
                            (isDone || _textController.text.isNotEmpty) &&
                                    !isProcessing
                                ? () {
                                    final text = _textController.text.trim();
                                    if (text.isNotEmpty) {
                                      Navigator.pop(context, text);
                                    }
                                  }
                                : null,
                        icon: const Icon(Icons.send, size: 18),
                        label: const Text('Send'),
                      ),
                    ),
                  ],
                ],
              ),
            ],
          ),
        ),
      ),
    );
  }

  Widget _buildStatusArea(BuildContext context, VoiceInputState voiceState) {
    switch (voiceState.status) {
      case VoiceInputStatus.idle:
        return const Center(
          child: Text('Preparing...', style: TextStyle(fontSize: 16)),
        );
      case VoiceInputStatus.listening:
        return Center(
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              AnimatedBuilder(
                animation: _pulseAnimation,
                builder: (context, child) {
                  return Transform.scale(
                    scale: _pulseAnimation.value,
                    child: child,
                  );
                },
                child: Icon(
                  Icons.mic,
                  size: 36,
                  color: Colors.red.shade400,
                ),
              ),
              const SizedBox(height: 8),
              Text(
                'Listening...',
                style: TextStyle(
                  fontSize: 14,
                  color: Theme.of(context).colorScheme.onSurfaceVariant,
                ),
              ),
            ],
          ),
        );
      case VoiceInputStatus.processing:
        return Center(
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              const SizedBox(
                width: 32,
                height: 32,
                child: CircularProgressIndicator(strokeWidth: 3),
              ),
              const SizedBox(height: 8),
              Text(
                'Processing...',
                style: TextStyle(
                  fontSize: 14,
                  color: Theme.of(context).colorScheme.onSurfaceVariant,
                ),
              ),
            ],
          ),
        );
      case VoiceInputStatus.done:
        return Center(
          child: Icon(
            Icons.check_circle_outline,
            size: 36,
            color: Theme.of(context).colorScheme.primary,
          ),
        );
      case VoiceInputStatus.error:
        return Center(
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              Icon(
                Icons.error_outline,
                size: 36,
                color: Theme.of(context).colorScheme.error,
              ),
              const SizedBox(height: 4),
              Text(
                voiceState.errorMessage ?? 'Error',
                style: TextStyle(
                  fontSize: 13,
                  color: Theme.of(context).colorScheme.error,
                ),
                textAlign: TextAlign.center,
                maxLines: 2,
                overflow: TextOverflow.ellipsis,
              ),
            ],
          ),
        );
    }
  }
}
