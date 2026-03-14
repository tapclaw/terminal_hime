import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:ghostty_platform_interface/ghostty_platform_interface.dart';

import 'app.dart';
import 'core/services/notification_service.dart';
import 'features/subscription/providers/subscription_provider.dart';

Future<void> main() async {
  WidgetsFlutterBinding.ensureInitialized();

  await NotificationService.instance.init();

  // Register pure-Dart VT emulator as the platform implementation.
  // This bypasses the native Ghostty FFI which isn't compiled yet.
  GhosttyPlatform.instance = DartTerminalEmulator();

  runApp(
    ProviderScope(
      child: Consumer(
        builder: (context, ref, child) {
          ref.watch(subscriptionNotifierProvider);
          return const TerminalHimeApp();
        },
      ),
    ),
  );
}
