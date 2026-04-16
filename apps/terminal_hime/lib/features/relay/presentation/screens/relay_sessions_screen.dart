import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../../core/theme/app_tokens.dart';
import '../../models/relay_message.dart';
import '../../providers/relay_messages_provider.dart';
import '../../providers/relay_provider.dart';
import 'relay_chat_screen.dart';

class RelaySessionsScreen extends ConsumerWidget {
  const RelaySessionsScreen({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final status = ref.watch(relaySessionProvider);
    final messages = ref.watch(relayMessagesProvider);
    final isDark = Theme.of(context).brightness == Brightness.dark;

    // Group messages by sessionId, extract session info
    final sessions = <String, _SessionInfo>{};
    for (final msg in messages) {
      sessions.putIfAbsent(msg.sessionId, () => _SessionInfo(sessionId: msg.sessionId));
      final info = sessions[msg.sessionId]!;
      info.messageCount++;
      if (msg.eventType == 'session-start') {
        info.cwd = msg.event['cwd'] as String?;
        info.agentType = msg.event['agentType'] as String?;
        // A session-start AFTER a session-end means the wrapper restarted
        // (local→remote mode switch). Clear the ended flag.
        info.ended = false;
      }
      if (msg.eventType == 'session-end') {
        info.ended = true;
      }
      if (msg.eventType == 'text' && msg.role == 'agent') {
        final text = msg.event['text'] as String?;
        if (text != null) {
          info.lastAgentText = text.substring(0, text.length.clamp(0, 80));
        }
      }
      if (msg.eventType == 'text' && msg.role == 'user') {
        final text = msg.event['text'] as String?;
        if (text != null) {
          info.lastUserText = text.substring(0, text.length.clamp(0, 80));
        }
      }
      if (msg.time > info.lastActivityTime) {
        info.lastActivityTime = msg.time;
      }
    }

    // Filter out dead/stale sessions:
    //   - explicitly ended (received session-end envelope), OR
    //   - no activity for over 1 hour (the wrapper might have been killed
    //     before it could emit SessionEnd, e.g. SIGKILL or crash).
    // Data stays in DB for history, just hidden from the live list to keep
    // accumulated phantom cards from past tabclaw claude runs out of view.
    final staleCutoff = DateTime.now()
        .subtract(const Duration(hours: 1))
        .millisecondsSinceEpoch;
    final sessionList = sessions.values
        .where((s) => !s.ended && s.lastActivityTime > staleCutoff)
        .toList()
      ..sort((a, b) => b.lastActivityTime.compareTo(a.lastActivityTime));

    return Scaffold(
      appBar: AppBar(
        title: const Text('Claude Sessions'),
        actions: [
          // Connection status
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
      body: sessionList.isEmpty
          ? Center(
              child: Padding(
                padding: const EdgeInsets.all(AppTokens.spaceXL),
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Icon(Icons.terminal, size: 48, color: isDark ? AppTokens.textSecondaryDark : AppTokens.textSecondary),
                    const SizedBox(height: AppTokens.spaceL),
                    Text(
                      'Waiting for Claude sessions...',
                      style: TextStyle(fontSize: AppTokens.headingM, fontWeight: FontWeight.w600,
                        color: isDark ? AppTokens.textPrimaryDark : AppTokens.textPrimary),
                    ),
                    const SizedBox(height: AppTokens.spaceS),
                    Text(
                      'Start Claude on your computer.\nMessages will appear here automatically.',
                      textAlign: TextAlign.center,
                      style: TextStyle(fontSize: AppTokens.bodyM,
                        color: isDark ? AppTokens.textSecondaryDark : AppTokens.textSecondary),
                    ),
                  ],
                ),
              ),
            )
          : ListView.builder(
              padding: const EdgeInsets.symmetric(vertical: AppTokens.spaceS),
              itemCount: sessionList.length,
              itemBuilder: (context, index) {
                final info = sessionList[index];
                return _SessionCard(
                  info: info,
                  onTap: () => Navigator.of(context).push(
                    MaterialPageRoute(builder: (_) => RelayChatScreen(sessionId: info.sessionId)),
                  ),
                  onStop: () => _confirmAndStop(context, ref, info.sessionId),
                );
              },
            ),
    );
  }
}

Future<void> _confirmAndStop(
  BuildContext context,
  WidgetRef ref,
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
    await ref.read(relaySessionProvider.notifier).stopSession(sessionId);
  } catch (e) {
    if (!context.mounted) return;
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(content: Text('Failed to stop session: $e')),
    );
  }
}

class _SessionInfo {
  _SessionInfo({required this.sessionId});
  final String sessionId;
  String? cwd;
  String? agentType;
  String? lastAgentText;
  String? lastUserText;
  int messageCount = 0;
  int lastActivityTime = 0;
  bool ended = false;
}

class _SessionCard extends StatelessWidget {
  const _SessionCard({required this.info, required this.onTap, required this.onStop});
  final _SessionInfo info;
  final VoidCallback onTap;
  final VoidCallback onStop;

  @override
  Widget build(BuildContext context) {
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final preview = info.lastAgentText ?? info.lastUserText ?? 'No messages yet';
    final label = info.cwd?.split('/').last ?? info.sessionId.substring(0, 8);

    return GestureDetector(
      onTap: onTap,
      child: Container(
        margin: const EdgeInsets.symmetric(horizontal: AppTokens.spaceL, vertical: AppTokens.spaceXS),
        padding: const EdgeInsets.all(AppTokens.spaceM),
        decoration: BoxDecoration(
          color: isDark ? AppTokens.surfaceDark : AppTokens.surface,
          borderRadius: BorderRadius.circular(AppTokens.radiusM),
          border: Border.all(color: isDark ? AppTokens.borderDark : AppTokens.border, width: 0.5),
        ),
        child: Row(
          children: [
            // Status dot
            Container(
              width: 8, height: 8,
              decoration: BoxDecoration(
                shape: BoxShape.circle,
                color: info.ended ? AppTokens.textSecondary : AppTokens.success,
              ),
            ),
            const SizedBox(width: AppTokens.spaceM),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(label, style: TextStyle(
                    fontSize: AppTokens.bodyL, fontWeight: FontWeight.w600,
                    color: isDark ? AppTokens.textPrimaryDark : AppTokens.textPrimary,
                  )),
                  if (info.cwd != null)
                    Text(info.cwd!, style: TextStyle(
                      fontSize: AppTokens.bodyS, fontFamily: AppTokens.monoFont,
                      color: isDark ? AppTokens.textSecondaryDark : AppTokens.textSecondary,
                    ), maxLines: 1, overflow: TextOverflow.ellipsis),
                  const SizedBox(height: AppTokens.spaceXS),
                  Text(preview, style: TextStyle(
                    fontSize: AppTokens.bodyM,
                    color: isDark ? AppTokens.textSecondaryDark : AppTokens.textSecondary,
                  ), maxLines: 1, overflow: TextOverflow.ellipsis),
                ],
              ),
            ),
            if (!info.ended)
              IconButton(
                tooltip: 'Stop session',
                icon: const Icon(Icons.stop_circle_outlined, size: 20),
                color: isDark ? AppTokens.textSecondaryDark : AppTokens.textSecondary,
                onPressed: onStop,
                visualDensity: VisualDensity.compact,
                padding: EdgeInsets.zero,
                constraints: const BoxConstraints(minWidth: 28, minHeight: 28),
              ),
            Icon(Icons.chevron_right, size: 20,
              color: isDark ? AppTokens.textSecondaryDark : AppTokens.textSecondary),
          ],
        ),
      ),
    );
  }
}
