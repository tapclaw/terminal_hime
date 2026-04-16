import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../../core/theme/app_tokens.dart';
import '../../models/relay_message.dart';
import '../../providers/relay_messages_provider.dart';
import '../../providers/relay_provider.dart';
import '../widgets/chat_input.dart';
import '../widgets/message_bubble.dart';
import '../widgets/permission_bar.dart';
import '../widgets/thinking_block.dart';
import '../widgets/tool_card.dart';
import '../widgets/typing_indicator.dart';
import '../widgets/usage_badge.dart';

class RelayChatScreen extends ConsumerWidget {
  const RelayChatScreen({super.key, required this.sessionId});
  final String sessionId;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final status = ref.watch(relaySessionProvider);
    final allMessages = ref.watch(relayMessagesProvider);
    final waitingSessions = ref.watch(waitingSessionsProvider);
    final isWaiting = waitingSessions.contains(sessionId);
    final notifier = ref.read(relaySessionProvider.notifier);
    final msgNotifier = ref.read(relayMessagesProvider.notifier);
    final isDark = Theme.of(context).brightness == Brightness.dark;

    // Filter to this session
    final sessionMessages = allMessages.where((m) => m.sessionId == sessionId).toList();

    // Build tool result lookup (callId → output) so we can merge into tool-call cards
    final toolResults = <String, RelayMessage>{};
    for (final m in sessionMessages) {
      if (m.eventType == 'tool-result') {
        final callId = m.event['callId'] as String? ?? '';
        if (callId.isNotEmpty) toolResults[callId] = m;
      }
    }

    // Filter: skip tool-result (merged into tool-call), skip permission-request (shown in bar)
    final chatMessages = sessionMessages
        .where((m) => m.eventType != 'permission-request' && m.eventType != 'tool-result')
        .toList();

    // Pending permissions for this session
    final pendingPerms = msgNotifier.pendingPermissions.where((m) => m.sessionId == sessionId).toList();
    final pendingPerm = pendingPerms.isNotEmpty ? pendingPerms.first : null;

    return Scaffold(
      appBar: AppBar(
        title: Text(_sessionLabel(sessionMessages)),
        actions: [
          IconButton(
            tooltip: 'Stop session',
            icon: const Icon(Icons.stop_circle_outlined),
            onPressed: status == RelaySessionStatus.connected
                ? () => _confirmAndStop(context, notifier, sessionId)
                : null,
          ),
          Padding(
            padding: const EdgeInsets.only(right: AppTokens.spaceL),
            child: Center(child: Container(
              width: 8, height: 8,
              decoration: BoxDecoration(
                shape: BoxShape.circle,
                color: status == RelaySessionStatus.connected ? AppTokens.success : AppTokens.danger,
              ),
            )),
          ),
        ],
      ),
      body: Column(
        children: [
          Expanded(
            // Tap anywhere in the message area or drag the list → dismiss the keyboard.
            child: GestureDetector(
              behavior: HitTestBehavior.opaque,
              onTap: () => FocusScope.of(context).unfocus(),
              child: chatMessages.isEmpty
                  ? Center(child: Text('Waiting for messages...', style: TextStyle(
                      color: isDark ? AppTokens.textSecondaryDark : AppTokens.textSecondary)))
                  : ListView.builder(
                      reverse: true,
                      keyboardDismissBehavior: ScrollViewKeyboardDismissBehavior.onDrag,
                      padding: const EdgeInsets.only(top: AppTokens.spaceM, bottom: AppTokens.spaceM),
                      // +1 for typing indicator at bottom (index 0 in reversed list)
                      itemCount: chatMessages.length + (isWaiting ? 1 : 0),
                      itemBuilder: (context, index) {
                        // In reversed list, index 0 = newest item
                        if (index == 0 && isWaiting) {
                          return const TypingIndicator();
                        }
                        final adjustedIndex = isWaiting ? index - 1 : index;
                        final msg = chatMessages[chatMessages.length - 1 - adjustedIndex];
                        return _buildMessage(msg, toolResults, isDark);
                      },
                    ),
            ),
          ),
          if (pendingPerm != null)
            PermissionBar(
              toolName: pendingPerm.event['toolName'] as String? ?? '',
              input: pendingPerm.event['toolInput'] ?? pendingPerm.event['input'],
              cwd: pendingPerm.event['cwd'] as String?,
              onAllow: () {
                notifier.sendPermission(pendingPerm.event['requestId'] as String, 'allow');
              },
              onDeny: () {
                notifier.sendPermission(pendingPerm.event['requestId'] as String, 'deny');
              },
              onAlwaysAllow: () {
                final toolName = pendingPerm.event['toolName'] as String? ?? '';
                notifier.sendPermission(
                  pendingPerm.event['requestId'] as String,
                  'allow',
                  permissionUpdates: [
                    {
                      'type': 'addRules',
                      'rules': [{'toolName': toolName, 'ruleContent': '*'}],
                      'behavior': 'allow',
                      'destination': 'session',
                    }
                  ],
                );
              },
            ),
          ChatInput(
            enabled: status == RelaySessionStatus.connected,
            onSend: (text) => notifier.sendPrompt(sessionId: sessionId, text: text),
          ),
        ],
      ),
    );
  }

  Future<void> _confirmAndStop(
    BuildContext context,
    RelaySessionNotifier notifier,
    String sessionId,
  ) async {
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Text('Stop this session?'),
        content: const Text('Any in-progress turn will be cancelled.'),
        actions: [
          TextButton(onPressed: () => Navigator.pop(ctx, false), child: const Text('Cancel')),
          TextButton(
            onPressed: () => Navigator.pop(ctx, true),
            style: TextButton.styleFrom(foregroundColor: AppTokens.danger),
            child: const Text('Stop'),
          ),
        ],
      ),
    );
    if (confirmed != true) return;
    try {
      await notifier.stopSession(sessionId);
      if (context.mounted) Navigator.of(context).pop();
    } catch (e) {
      if (!context.mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text('Failed to stop session: $e')),
      );
    }
  }

  String _sessionLabel(List<RelayMessage> messages) {
    final starts = messages.where((m) => m.eventType == 'session-start').toList();
    if (starts.isNotEmpty) {
      final cwd = starts.last.event['cwd'] as String?;
      if (cwd != null) return cwd.split('/').last;
    }
    return 'Claude Session';
  }

  Widget _buildMessage(RelayMessage msg, Map<String, RelayMessage> toolResults, bool isDark) {
    final event = msg.event;
    final timestamp = _formatTime(msg.time);

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        // The actual content
        switch (msg.eventType) {
          'text' when msg.role == 'user' => MessageBubble(text: event['text'] as String? ?? '', isUser: true),
          'text' => MessageBubble(text: event['text'] as String? ?? '', isUser: false),
          'thinking' => ThinkingBlock(text: event['text'] as String? ?? ''),
          'tool-call' => _buildToolCall(event, toolResults, isDark),
          'usage' => UsageBadge(
            inputTokens: event['inputTokens'] as int? ?? 0,
            outputTokens: event['outputTokens'] as int? ?? 0,
            model: event['model'] as String?,
          ),
          'session-start' => _systemDivider('Session started', isDark),
          'session-end' => _systemDivider('Session ended${event['reason'] != null ? ': ${event['reason']}' : ''}', isDark),
          'summary' => _systemDivider('📋 ${event['text'] ?? 'Summary'}', isDark),
          'system-context' => const SizedBox.shrink(),
          _ => const SizedBox.shrink(),
        },
        // Timestamp (for content messages only)
        if (msg.eventType == 'text' || msg.eventType == 'tool-call')
          Padding(
            padding: EdgeInsets.only(
              left: msg.role == 'user' ? 0 : AppTokens.spaceL,
              right: msg.role == 'user' ? AppTokens.spaceL : 0,
              bottom: AppTokens.spaceXS,
            ),
            child: Align(
              alignment: msg.role == 'user' ? Alignment.centerRight : Alignment.centerLeft,
              child: Text(timestamp, style: TextStyle(
                fontSize: 10,
                color: isDark ? AppTokens.textSecondaryDark.withOpacity(0.5) : AppTokens.textSecondary.withOpacity(0.5),
              )),
            ),
          ),
      ],
    );
  }

  Widget _buildToolCall(Map<String, dynamic> event, Map<String, RelayMessage> toolResults, bool isDark) {
    final callId = event['callId'] as String? ?? '';
    final result = toolResults[callId];
    return ToolCard(
      name: event['name'] as String? ?? 'Tool',
      callId: callId,
      input: event['input'],
      output: result?.event['output'] as String?,
      error: result?.event['error'] as String?,
    );
  }

  String _formatTime(int epochMs) {
    if (epochMs == 0) return '';
    final dt = DateTime.fromMillisecondsSinceEpoch(epochMs);
    return '${dt.hour.toString().padLeft(2, '0')}:${dt.minute.toString().padLeft(2, '0')}';
  }

  Widget _systemDivider(String text, bool isDark) {
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: AppTokens.spaceS, horizontal: AppTokens.spaceXL),
      child: Center(
        child: Text(text, style: TextStyle(
          fontSize: AppTokens.bodyS,
          color: isDark ? AppTokens.textSecondaryDark : AppTokens.textSecondary,
        )),
      ),
    );
  }
}
