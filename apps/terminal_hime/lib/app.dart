import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import 'core/navigation/navigator_key.dart';
import 'core/theme/app_theme.dart';
import 'features/connections/presentation/screens/connections_list_screen.dart';

class TerminalHimeApp extends ConsumerWidget {
  const TerminalHimeApp({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    return MaterialApp(
      title: 'Terminal Hime',
      navigatorKey: navigatorKey,
      theme: AppTheme.light(),
      darkTheme: AppTheme.dark(),
      themeMode: ThemeMode.dark,
      home: const ConnectionsListScreen(),
    );
  }
}
