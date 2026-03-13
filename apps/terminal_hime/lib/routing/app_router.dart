import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:riverpod_annotation/riverpod_annotation.dart';

import '../features/connections/presentation/screens/connections_list_screen.dart';
import '../features/keys/presentation/screens/ssh_keys_screen.dart';
import '../features/settings/presentation/screens/settings_screen.dart';
import '../features/voice_input/presentation/screens/whisper_models_screen.dart';
import '../features/terminal/presentation/screens/terminal_screen.dart';
import '../features/terminal/presentation/screens/toolbar_actions_screen.dart';
import 'card_expansion_page.dart';

part 'app_router.g.dart';

@riverpod
GoRouter router(Ref ref) {
  return GoRouter(
    initialLocation: '/connections',
    routes: [
      GoRoute(
        path: '/connections',
        builder: (context, state) => const ConnectionsListScreen(),
      ),
      GoRoute(
        path: '/terminal/:sessionId',
        pageBuilder: (context, state) {
          final sessionId = state.pathParameters['sessionId']!;
          final sourceRect = state.extra as Rect?;

          if (sourceRect != null) {
            return CardExpansionPage(
              key: state.pageKey,
              sourceRect: sourceRect,
              child: TerminalScreen(sessionId: sessionId),
            );
          }

          // Fallback for deep links or restored navigation
          return CustomTransitionPage(
            key: state.pageKey,
            child: TerminalScreen(sessionId: sessionId),
            transitionDuration: const Duration(milliseconds: 300),
            reverseTransitionDuration: const Duration(milliseconds: 300),
            transitionsBuilder:
                (context, animation, secondaryAnimation, child) {
              return FadeTransition(
                opacity: animation,
                child: child,
              );
            },
          );
        },
      ),
      GoRoute(
        path: '/settings',
        builder: (context, state) => const SettingsScreen(),
        routes: [
          GoRoute(
            path: 'keys',
            builder: (context, state) => const SshKeysScreen(),
          ),
          GoRoute(
            path: 'whisper-models',
            builder: (context, state) => const WhisperModelsScreen(),
          ),
          GoRoute(
            path: 'toolbar-actions',
            builder: (context, state) => const ToolbarActionsScreen(),
          ),
        ],
      ),
    ],
  );
}
