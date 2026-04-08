import 'package:flutter/material.dart';
import '../../../../core/theme/app_tokens.dart';
import '../../../voice_input/presentation/widgets/voice_input_sheet.dart';

class ChatInput extends StatefulWidget {
  const ChatInput({super.key, required this.onSend, this.enabled = true});

  final void Function(String text) onSend;
  final bool enabled;

  @override
  State<ChatInput> createState() => _ChatInputState();
}

class _ChatInputState extends State<ChatInput> {
  final _controller = TextEditingController();
  final _focusNode = FocusNode();

  bool get _hasText => _controller.text.trim().isNotEmpty;

  void _send() {
    if (!_hasText || !widget.enabled) return;
    widget.onSend(_controller.text.trim());
    _controller.clear();
  }

  Future<void> _mic() async {
    final text = await showVoiceInputSheet(context);
    if (text != null && text.isNotEmpty) {
      _controller.text = text;
      setState(() {});
    }
  }

  @override
  void dispose() {
    _controller.dispose();
    _focusNode.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final isDark = Theme.of(context).brightness == Brightness.dark;

    return Container(
      padding: const EdgeInsets.fromLTRB(AppTokens.spaceM, AppTokens.spaceS, AppTokens.spaceM, AppTokens.spaceS),
      decoration: BoxDecoration(
        color: isDark ? AppTokens.backgroundDark : AppTokens.background,
        border: Border(top: BorderSide(color: isDark ? AppTokens.borderDark : AppTokens.border, width: 0.5)),
      ),
      child: SafeArea(
        top: false,
        child: Row(
          children: [
            Expanded(
              child: Container(
                padding: const EdgeInsets.symmetric(horizontal: AppTokens.spaceM),
                decoration: BoxDecoration(
                  color: isDark ? AppTokens.surfaceDark : AppTokens.surface,
                  borderRadius: BorderRadius.circular(AppTokens.radiusL),
                  border: Border.all(color: isDark ? AppTokens.borderDark : AppTokens.border, width: 0.5),
                ),
                child: TextField(
                  controller: _controller,
                  focusNode: _focusNode,
                  enabled: widget.enabled,
                  onChanged: (_) => setState(() {}),
                  onSubmitted: (_) => _send(),
                  style: TextStyle(fontSize: AppTokens.bodyM, color: isDark ? AppTokens.textPrimaryDark : AppTokens.textPrimary),
                  decoration: InputDecoration(
                    hintText: 'Send a message to Claude...',
                    hintStyle: TextStyle(color: isDark ? AppTokens.textSecondaryDark : AppTokens.textSecondary),
                    border: InputBorder.none,
                    isDense: true,
                    contentPadding: const EdgeInsets.symmetric(vertical: AppTokens.spaceS),
                  ),
                  maxLines: 4,
                  minLines: 1,
                ),
              ),
            ),
            const SizedBox(width: AppTokens.spaceS),
            GestureDetector(
              onTap: _hasText ? _send : _mic,
              child: Container(
                width: 36, height: 36,
                decoration: BoxDecoration(
                  color: _hasText ? AppTokens.accent : Colors.transparent,
                  shape: BoxShape.circle,
                ),
                child: Icon(
                  _hasText ? Icons.arrow_upward : Icons.mic,
                  size: 18,
                  color: _hasText ? Colors.white : (isDark ? AppTokens.textSecondaryDark : AppTokens.textSecondary),
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }
}
