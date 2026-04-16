import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:relay_client/relay_client.dart';

import '../../../../core/theme/app_tokens.dart';
import '../../../voice_input/presentation/widgets/voice_input_sheet.dart';
import '../../providers/relay_provider.dart';

class ChatInput extends ConsumerStatefulWidget {
  const ChatInput({super.key, required this.onSend, this.enabled = true});

  final void Function(String text) onSend;
  final bool enabled;

  @override
  ConsumerState<ChatInput> createState() => _ChatInputState();
}

class _ChatInputState extends ConsumerState<ChatInput> {
  final _controller = TextEditingController();
  final _focusNode = FocusNode();

  /// Slash commands fetched from the gateway (~/.claude/commands + plugin commands).
  /// Loaded lazily on the first `/`.
  List<CommandInfo> _commands = [];
  bool _commandsLoaded = false;
  bool _commandsLoading = false;

  /// Filtered view of [_commands] that matches the current input.
  List<CommandInfo> _suggestions = [];

  bool get _hasText => _controller.text.trim().isNotEmpty;

  Future<void> _loadCommandsIfNeeded() async {
    if (_commandsLoaded || _commandsLoading) return;
    final client = ref.read(relaySessionProvider.notifier).clientOrNull;
    if (client == null) return;
    _commandsLoading = true;
    try {
      final list = await client.listCommands();
      if (!mounted) return;
      setState(() {
        _commands = list;
        _commandsLoaded = true;
      });
    } catch (_) {
      // Gateway predates commands.list — silently fall back to no suggestions.
      if (!mounted) return;
      setState(() => _commandsLoaded = true);
    } finally {
      _commandsLoading = false;
    }
  }

  void _onTextChanged(String text) {
    // Only treat the input as a slash query when the ENTIRE text starts with
    // `/` — slash in the middle of a sentence shouldn't open the panel.
    if (!text.startsWith('/')) {
      if (_suggestions.isNotEmpty) setState(() => _suggestions = []);
      return;
    }
    // Match on the token after `/` — e.g. "/brain foo bar" matches "brainstorm".
    final query = text.substring(1).split(RegExp(r'\s')).first.toLowerCase();
    _loadCommandsIfNeeded();
    setState(() {
      _suggestions = _commands
          .where((c) => query.isEmpty || c.id.toLowerCase().startsWith(query))
          .toList();
    });
  }

  void _selectCommand(CommandInfo cmd) {
    // Replace the `/xxx` token with the command's full body, preserving any
    // args the user typed after it (e.g. "/brain foo bar" → body + " foo bar").
    final text = _controller.text;
    final spaceIdx = text.indexOf(RegExp(r'\s'));
    final trailing = spaceIdx == -1 ? '' : text.substring(spaceIdx);
    final expanded = cmd.body + trailing;
    _controller.text = expanded;
    _controller.selection = TextSelection.collapsed(offset: expanded.length);
    setState(() => _suggestions = []);
  }

  void _send() {
    if (!_hasText || !widget.enabled) return;
    widget.onSend(_controller.text.trim());
    _controller.clear();
    setState(() => _suggestions = []);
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
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            if (_suggestions.isNotEmpty)
              _buildSuggestionPanel(isDark)
            else if (_controller.text.startsWith('/') && _commandsLoaded && _commands.isEmpty)
              _buildEmptyHint(isDark),
            Row(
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
                      onChanged: _onTextChanged,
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
          ],
        ),
      ),
    );
  }

  Widget _buildSuggestionPanel(bool isDark) {
    return Container(
      constraints: const BoxConstraints(maxHeight: 240),
      margin: const EdgeInsets.only(bottom: AppTokens.spaceXS),
      decoration: BoxDecoration(
        color: isDark ? AppTokens.surfaceDark : AppTokens.surface,
        borderRadius: BorderRadius.circular(AppTokens.radiusS),
        border: Border.all(color: isDark ? AppTokens.borderDark : AppTokens.border, width: 0.5),
      ),
      child: ListView.separated(
        shrinkWrap: true,
        padding: EdgeInsets.zero,
        itemCount: _suggestions.length,
        separatorBuilder: (_, __) => Divider(
          height: 0.5, thickness: 0.5,
          color: isDark ? AppTokens.borderDark : AppTokens.border,
        ),
        itemBuilder: (_, i) {
          final cmd = _suggestions[i];
          return InkWell(
            onTap: () => _selectCommand(cmd),
            child: Padding(
              padding: const EdgeInsets.symmetric(horizontal: AppTokens.spaceM, vertical: AppTokens.spaceS),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                mainAxisSize: MainAxisSize.min,
                children: [
                  Row(
                    mainAxisAlignment: MainAxisAlignment.spaceBetween,
                    children: [
                      Text('/${cmd.id}', style: TextStyle(
                        fontSize: AppTokens.bodyM,
                        fontFamily: AppTokens.monoFont,
                        fontWeight: FontWeight.w600,
                        color: isDark ? AppTokens.textPrimaryDark : AppTokens.textPrimary,
                      )),
                      Text(cmd.scope, style: TextStyle(
                        fontSize: AppTokens.bodyS,
                        color: isDark ? AppTokens.textSecondaryDark : AppTokens.textSecondary,
                      )),
                    ],
                  ),
                  if (cmd.description != null && cmd.description!.isNotEmpty)
                    Padding(
                      padding: const EdgeInsets.only(top: 2),
                      child: Text(cmd.description!, style: TextStyle(
                        fontSize: AppTokens.bodyS,
                        color: isDark ? AppTokens.textSecondaryDark : AppTokens.textSecondary,
                      ), maxLines: 2, overflow: TextOverflow.ellipsis),
                    ),
                ],
              ),
            ),
          );
        },
      ),
    );
  }

  Widget _buildEmptyHint(bool isDark) {
    return Container(
      margin: const EdgeInsets.only(bottom: AppTokens.spaceXS),
      padding: const EdgeInsets.symmetric(horizontal: AppTokens.spaceM, vertical: AppTokens.spaceS),
      decoration: BoxDecoration(
        color: isDark ? AppTokens.surfaceDark : AppTokens.surface,
        borderRadius: BorderRadius.circular(AppTokens.radiusS),
        border: Border.all(color: isDark ? AppTokens.borderDark : AppTokens.border, width: 0.5),
      ),
      child: Text(
        'No slash commands installed on gateway.',
        style: TextStyle(
          fontSize: AppTokens.bodyS,
          color: isDark ? AppTokens.textSecondaryDark : AppTokens.textSecondary,
        ),
      ),
    );
  }
}
