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
import '../widgets/usage_badge.dart';

class RelayChatScreen extends ConsumerWidget {
  const RelayChatScreen({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final status = ref.watch(relaySessionNotifierProvider);
    final messages = ref.watch(relayMessagesProvider);
    final notifier = ref.read(relaySessionNotifierProvider.notifier);
    final msgNotifier = ref.read(relayMessagesProvider.notifier);
    final isDark = Theme.of(context).brightness == Brightness.dark;

    // Find pending permission (first one)
    final pendingPerms = msgNotifier.pendingPermissions;
    final pendingPerm = pendingPerms.isNotEmpty ? pendingPerms.first : null;

    // Filter out permission-request from chat list (shown in bar instead)
    final chatMessages = messages.where((m) => m.eventType != 'permission-request').toList();
    debugPrint('[ChatScreen] build: status=$status, messages=${messages.length}, chatMessages=${chatMessages.length}');

    return Scaffold(
      appBar: AppBar(
        title: const Text('Claude Session'),
        actions: [
          // Connection status dot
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
          // Message list
          Expanded(
            child: chatMessages.isEmpty
                ? Center(child: Text('Waiting for messages...', style: TextStyle(
                    color: isDark ? AppTokens.textSecondaryDark : AppTokens.textSecondary)))
                : ListView.builder(
                    reverse: true,
                    padding: const EdgeInsets.only(top: AppTokens.spaceM, bottom: AppTokens.spaceM),
                    itemCount: chatMessages.length,
                    itemBuilder: (context, index) {
                      // Reversed list: newest first
                      final msg = chatMessages[chatMessages.length - 1 - index];
                      return _buildMessage(msg);
                    },
                  ),
          ),

          // Permission bar
          if (pendingPerm != null)
            PermissionBar(
              toolName: pendingPerm.event['toolName'] as String? ?? '',
              input: pendingPerm.event['input'],
              cwd: pendingPerm.event['cwd'] as String?,
              onAllow: () {
                notifier.sendPermission(pendingPerm.event['requestId'] as String, 'allow');
                msgNotifier.removePermission(pendingPerm.event['requestId'] as String);
              },
              onDeny: () {
                notifier.sendPermission(pendingPerm.event['requestId'] as String, 'deny');
                msgNotifier.removePermission(pendingPerm.event['requestId'] as String);
              },
              onAllowForSession: () {
                notifier.sendPermission(pendingPerm.event['requestId'] as String, 'allow-for-session',
                  allowTools: [pendingPerm.event['toolName'] as String? ?? '']);
                msgNotifier.removePermission(pendingPerm.event['requestId'] as String);
              },
              onAllowAllEdits: () {
                notifier.sendPermission(pendingPerm.event['requestId'] as String, 'allow-all-edits');
                msgNotifier.removePermission(pendingPerm.event['requestId'] as String);
              },
            ),

          // Chat input
          ChatInput(
            enabled: status == RelaySessionStatus.connected,
            onSend: (text) => notifier.sendPrompt(text),
          ),
        ],
      ),
    );
  }

  Widget _buildMessage(RelayMessage msg) {
    final event = msg.event;
    return switch (msg.eventType) {
      'text' => MessageBubble(text: event['text'] as String? ?? '', isUser: msg.role == 'user'),
      'thinking' => ThinkingBlock(text: event['text'] as String? ?? ''),
      'tool-call' => ToolCard(name: event['name'] as String? ?? '', callId: event['callId'] as String?, input: event['input']),
      'tool-result' => ToolCard(name: event['name'] as String? ?? '', callId: event['callId'] as String?, output: event['output'] as String?),
      'usage' => UsageBadge(inputTokens: event['inputTokens'] as int? ?? 0, outputTokens: event['outputTokens'] as int? ?? 0, model: event['model'] as String?),
      'session-start' => _systemDivider('Session started'),
      'session-end' => _systemDivider('Session ended${event['reason'] != null ? ': ${event['reason']}' : ''}'),
      'summary' => _systemDivider('Summary: ${event['text'] ?? ''}'),
      _ => const SizedBox.shrink(),
    };
  }

  Widget _systemDivider(String text) {
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: AppTokens.spaceS, horizontal: AppTokens.spaceXL),
      child: Center(
        child: Text(text, style: const TextStyle(fontSize: AppTokens.bodyS, color: AppTokens.textSecondary)),
      ),
    );
  }
}
