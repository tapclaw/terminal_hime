import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../../routing/card_expansion_page.dart';
import '../../../settings/providers/settings_provider.dart';
import '../../providers/active_sessions_provider.dart';
import '../screens/terminal_screen.dart';
import 'active_session_card.dart';

class ActiveSessionsList extends ConsumerWidget {
  const ActiveSessionsList({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final sessions = ref.watch(activeSessionsProvider);

    if (sessions.isEmpty) return const SizedBox.shrink();

    final theme = ref.watch(terminalThemeProvider);
    final settings = ref.watch(settingsNotifierProvider);

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Padding(
          padding: const EdgeInsets.fromLTRB(16, 8, 16, 4),
          child: Text(
            'Active Sessions',
            style: Theme.of(context).textTheme.titleSmall,
          ),
        ),
        SizedBox(
          height: 140,
          child: ListView.builder(
            scrollDirection: Axis.horizontal,
            padding: const EdgeInsets.symmetric(horizontal: 8),
            itemCount: sessions.length,
            itemBuilder: (context, index) {
              final session = sessions[index];
              return Dismissible(
                key: ValueKey(session.sessionId),
                direction: DismissDirection.up,
                onDismissed: (_) {
                  ref
                      .read(activeSessionsProvider.notifier)
                      .closeSession(session.sessionId);
                },
                child: ActiveSessionCard(
                  sessionInfo: session,
                  theme: theme,
                  fontSize: settings.fontSize,
                  onTap: (sourceRect) => Navigator.of(context).push(
                    CardExpansionRoute(
                      sourceRect: sourceRect,
                      child: TerminalScreen(sessionId: session.sessionId),
                    ),
                  ),
                  onClose: () {
                    ref
                        .read(activeSessionsProvider.notifier)
                        .closeSession(session.sessionId);
                  },
                ),
              );
            },
          ),
        ),
        const Divider(height: 1),
      ],
    );
  }
}
