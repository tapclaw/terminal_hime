# Subscription, Notifications, Mosh/Tmux & Router Cleanup — Implementation Plan

> **For agentic workers:** REQUIRED: Use superpowers:subagent-driven-development (if subagents available) or superpowers:executing-plans to implement this plan. Steps use checkbox (`- [ ]`) syntax for tracking.

**Goal:** Add subscription-gated premium features (voice input, Claude Code notifications, Mosh, Tmux), replace go_router with plain Navigator.

**Architecture:** RevenueCat SDK for IAP on both platforms. Custom OSC 9998 escape sequence for Claude Code notifications parsed by the existing VT emulator. Tmux integration via SSH command injection after connection. Plain Navigator replaces go_router for all routing.

**Tech Stack:** Flutter, Riverpod (code-gen), freezed v3, purchases_flutter (RevenueCat), flutter_local_notifications, dartssh2, dart:ffi (Mosh)

**Spec:** `docs/superpowers/specs/2026-03-14-subscription-and-notifications-design.md`

---

## Chunk 1: Remove go_router

### Task 1: Create global navigator key

**Files:**
- Create: `apps/terminal_hime/lib/core/navigation/navigator_key.dart`

- [ ] **Step 1: Create navigator key file**

```dart
// apps/terminal_hime/lib/core/navigation/navigator_key.dart
import 'package:flutter/widgets.dart';

/// Global navigator key for programmatic navigation (e.g. notification taps).
final navigatorKey = GlobalKey<NavigatorState>();
```

- [ ] **Step 2: Commit**

```bash
git add apps/terminal_hime/lib/core/navigation/navigator_key.dart
git commit -m "feat: add global navigator key for programmatic navigation"
```

### Task 2: Convert CardExpansionPage from Page to PageRoute

The existing `CardExpansionPage` in `apps/terminal_hime/lib/routing/card_expansion_page.dart` is a `Page<T>` subclass (designed for GoRouter's declarative API). Convert it to a `PageRoute<T>` that works with `Navigator.push()`.

**Files:**
- Modify: `apps/terminal_hime/lib/routing/card_expansion_page.dart`

- [ ] **Step 1: Rewrite card_expansion_page.dart**

Keep `_CardExpansionTransition` widget unchanged. Replace `CardExpansionPage` (Page) with `CardExpansionRoute` (PageRoute). The private `_CardExpansionRoute` class already does most of the work — make it public and standalone:

```dart
// apps/terminal_hime/lib/routing/card_expansion_page.dart
import 'dart:ui';

import 'package:flutter/material.dart';

/// A [PageRoute] with a card-expansion animation.
///
/// The child widget expands from [sourceRect] to fullscreen with corner
/// radius animation and a dim overlay, similar to iOS App Store's Today tab.
class CardExpansionRoute<T> extends PageRoute<T> {
  CardExpansionRoute({
    required this.child,
    required this.sourceRect,
    super.settings,
  });

  final Widget child;
  final Rect sourceRect;

  @override
  bool get opaque => false;

  @override
  bool get maintainState => true;

  @override
  Color? get barrierColor => null;

  @override
  String? get barrierLabel => null;

  @override
  Duration get transitionDuration => const Duration(milliseconds: 500);

  @override
  Duration get reverseTransitionDuration => const Duration(milliseconds: 400);

  @override
  Widget buildPage(
    BuildContext context,
    Animation<double> animation,
    Animation<double> secondaryAnimation,
  ) {
    return child;
  }

  @override
  Widget buildTransitions(
    BuildContext context,
    Animation<double> animation,
    Animation<double> secondaryAnimation,
    Widget child,
  ) {
    return _CardExpansionTransition(
      animation: animation,
      sourceRect: sourceRect,
      child: child,
    );
  }
}

// _CardExpansionTransition stays exactly the same as current code (lines 74-157)
```

- [ ] **Step 2: Verify analyze passes**

Run: `dart analyze apps/terminal_hime/lib/routing/`
Expected: No issues

- [ ] **Step 3: Commit**

```bash
git add apps/terminal_hime/lib/routing/card_expansion_page.dart
git commit -m "refactor: convert CardExpansionPage from Page to PageRoute"
```

### Task 3: Update app.dart — remove routerConfig, use plain MaterialApp

**Files:**
- Modify: `apps/terminal_hime/lib/app.dart`

- [ ] **Step 1: Rewrite app.dart**

```dart
// apps/terminal_hime/lib/app.dart
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import 'core/navigation/navigator_key.dart';
import 'features/connections/presentation/screens/connections_list_screen.dart';

class TerminalHimeApp extends ConsumerWidget {
  const TerminalHimeApp({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    return MaterialApp(
      title: 'Terminal Hime',
      navigatorKey: navigatorKey,
      theme: ThemeData(
        colorScheme: ColorScheme.fromSeed(
          seedColor: const Color(0xFF7AA2F7),
          brightness: Brightness.dark,
        ),
        useMaterial3: true,
      ),
      themeMode: ThemeMode.dark,
      home: const ConnectionsListScreen(),
    );
  }
}
```

This removes the `routerProvider` dependency and the `go_router` import.

- [ ] **Step 2: Commit**

```bash
git add apps/terminal_hime/lib/app.dart
git commit -m "refactor: replace MaterialApp.router with plain MaterialApp"
```

### Task 4: Replace go_router navigation calls in all screens

**Files:**
- Modify: `apps/terminal_hime/lib/features/connections/presentation/screens/connections_list_screen.dart`
- Modify: `apps/terminal_hime/lib/features/terminal/presentation/screens/terminal_screen.dart`
- Modify: `apps/terminal_hime/lib/features/terminal/presentation/widgets/active_sessions_list.dart`
- Modify: `apps/terminal_hime/lib/features/settings/presentation/screens/settings_screen.dart`

- [ ] **Step 1: Update connections_list_screen.dart**

Replace `import 'package:go_router/go_router.dart'` with imports for the screens and route:

```dart
import '../../../settings/presentation/screens/settings_screen.dart';
import '../../../terminal/presentation/screens/terminal_screen.dart';
import '../../../../routing/card_expansion_page.dart';
```

Replace navigation calls:
- `context.push('/settings')` → `Navigator.of(context).push(MaterialPageRoute(builder: (_) => const SettingsScreen()))`
- `context.push('/terminal/$sessionId', extra: sourceRect)` → `Navigator.of(context).push(CardExpansionRoute(sourceRect: sourceRect, child: TerminalScreen(sessionId: sessionId)))`

- [ ] **Step 2: Update terminal_screen.dart**

Remove `import 'package:go_router/go_router.dart'`.

Replace:
- `context.pop()` → `Navigator.of(context).pop()`

- [ ] **Step 3: Update active_sessions_list.dart**

Replace `import 'package:go_router/go_router.dart'` with:

```dart
import '../../../../routing/card_expansion_page.dart';
import '../screens/terminal_screen.dart';
```

Replace:
- `context.push('/terminal/${session.sessionId}', extra: sourceRect)` → `Navigator.of(context).push(CardExpansionRoute(sourceRect: sourceRect, child: TerminalScreen(sessionId: session.sessionId)))`

- [ ] **Step 4: Update settings_screen.dart**

Replace `import 'package:go_router/go_router.dart'` with screen imports:

```dart
import '../../../keys/presentation/screens/ssh_keys_screen.dart';
import '../../../voice_input/presentation/screens/whisper_models_screen.dart';
import '../../../terminal/presentation/screens/toolbar_actions_screen.dart';
```

Replace:
- `context.push('/settings/keys')` → `Navigator.of(context).push(MaterialPageRoute(builder: (_) => const SshKeysScreen()))`
- `context.push('/settings/toolbar-actions')` → `Navigator.of(context).push(MaterialPageRoute(builder: (_) => const ToolbarActionsScreen()))`
- `context.push('/settings/whisper-models')` → `Navigator.of(context).push(MaterialPageRoute(builder: (_) => const WhisperModelsScreen()))`

- [ ] **Step 5: Verify analyze passes**

Run: `dart analyze apps/terminal_hime/`
Expected: No issues (there may be warnings about unused import of go_router in app_router.dart — that file is deleted next)

- [ ] **Step 6: Commit**

```bash
git add apps/terminal_hime/lib/features/
git commit -m "refactor: replace all go_router navigation with plain Navigator"
```

### Task 5: Delete go_router artifacts and remove dependency

**Files:**
- Delete: `apps/terminal_hime/lib/routing/app_router.dart`
- Delete: `apps/terminal_hime/lib/routing/app_router.g.dart`
- Modify: `apps/terminal_hime/pubspec.yaml` (remove `go_router: ^14.0.0`)

- [ ] **Step 1: Delete router files**

```bash
rm apps/terminal_hime/lib/routing/app_router.dart
rm apps/terminal_hime/lib/routing/app_router.g.dart
```

- [ ] **Step 2: Remove go_router from pubspec.yaml**

In `apps/terminal_hime/pubspec.yaml`, remove:
```yaml
  go_router: ^14.0.0
```

- [ ] **Step 3: Resolve dependencies and regenerate**

```bash
dart pub get
cd apps/terminal_hime && dart run build_runner build --delete-conflicting-outputs
```

- [ ] **Step 4: Verify full analyze passes**

```bash
dart analyze
```
Expected: No issues

- [ ] **Step 5: Commit**

```bash
git add -A
git commit -m "refactor: remove go_router dependency entirely"
```

---

## Chunk 2: Subscription System

### Task 6: Add purchases_flutter dependency

**Files:**
- Modify: `apps/terminal_hime/pubspec.yaml`

- [ ] **Step 1: Add dependency**

In `apps/terminal_hime/pubspec.yaml` under `dependencies:`, add:
```yaml
  purchases_flutter: ^8.0.0
```

- [ ] **Step 2: Resolve**

```bash
dart pub get
```

- [ ] **Step 3: Commit**

```bash
git add apps/terminal_hime/pubspec.yaml
git commit -m "deps: add purchases_flutter (RevenueCat)"
```

### Task 7: Create SubscriptionState model

**Files:**
- Create: `apps/terminal_hime/lib/features/subscription/models/subscription_state.dart`

- [ ] **Step 1: Create model**

```dart
// apps/terminal_hime/lib/features/subscription/models/subscription_state.dart
import 'package:freezed_annotation/freezed_annotation.dart';

part 'subscription_state.freezed.dart';

@freezed
abstract class SubscriptionState with _$SubscriptionState {
  const factory SubscriptionState({
    @Default(false) bool isLoading,
    @Default(false) bool isActive,
    @Default(false) bool trialAvailable,
    DateTime? expiresAt,
    String? activeProductId,
    String? errorMessage,
  }) = _SubscriptionState;
}
```

- [ ] **Step 2: Run code generation**

```bash
cd apps/terminal_hime && dart run build_runner build --delete-conflicting-outputs
```
Expected: `subscription_state.freezed.dart` generated

- [ ] **Step 3: Commit**

```bash
git add apps/terminal_hime/lib/features/subscription/
git commit -m "feat: add SubscriptionState freezed model"
```

### Task 8: Create SubscriptionNotifier provider

**Files:**
- Create: `apps/terminal_hime/lib/features/subscription/providers/subscription_provider.dart`

- [ ] **Step 1: Create provider**

```dart
// apps/terminal_hime/lib/features/subscription/providers/subscription_provider.dart
import 'dart:io' show Platform;

import 'package:flutter/foundation.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:purchases_flutter/purchases_flutter.dart';
import 'package:riverpod_annotation/riverpod_annotation.dart';

import '../models/subscription_state.dart';

part 'subscription_provider.g.dart';

/// RevenueCat API keys — replace with real keys from RevenueCat dashboard.
const _iosApiKey = 'appl_REPLACE_WITH_IOS_KEY';
const _androidApiKey = 'goog_REPLACE_WITH_ANDROID_KEY';

/// The entitlement identifier configured in RevenueCat dashboard.
const _entitlementId = 'premium';

@Riverpod(keepAlive: true)
class SubscriptionNotifier extends _$SubscriptionNotifier {
  @override
  SubscriptionState build() {
    Future.microtask(_initialize);
    return const SubscriptionState(isLoading: true);
  }

  Future<void> _initialize() async {
    try {
      final apiKey = Platform.isIOS ? _iosApiKey : _androidApiKey;
      await Purchases.configure(PurchasesConfiguration(apiKey));

      // Listen for external entitlement changes (renewal, revocation, etc.)
      Purchases.addCustomerInfoUpdateListener(_onCustomerInfoUpdate);
      ref.onDispose(() {
        Purchases.removeCustomerInfoUpdateListener(_onCustomerInfoUpdate);
      });

      // Check current status
      final customerInfo = await Purchases.getCustomerInfo();
      _updateFromCustomerInfo(customerInfo);
    } catch (e) {
      state = SubscriptionState(
        isLoading: false,
        errorMessage: e.toString(),
      );
    }
  }

  void _onCustomerInfoUpdate(CustomerInfo info) {
    _updateFromCustomerInfo(info);
  }

  void _updateFromCustomerInfo(CustomerInfo info) {
    final entitlement = info.entitlements.all[_entitlementId];
    final isActive = entitlement?.isActive ?? false;

    state = SubscriptionState(
      isLoading: false,
      isActive: isActive,
      expiresAt: entitlement?.expirationDate != null
          ? DateTime.tryParse(entitlement!.expirationDate!)
          : null,
      activeProductId: entitlement?.productIdentifier,
    );
  }

  /// Check if trial is available by inspecting offerings.
  Future<bool> checkTrialAvailable() async {
    try {
      final offerings = await Purchases.getOfferings();
      final packages = offerings.current?.availablePackages ?? [];
      return packages.any(
        (p) => p.storeProduct.introductoryPrice != null,
      );
    } catch (_) {
      return false;
    }
  }

  Future<void> purchase(Package package) async {
    state = state.copyWith(isLoading: true, errorMessage: null);
    try {
      final result = await Purchases.purchasePackage(package);
      _updateFromCustomerInfo(result.customerInfo);
    } on PurchasesError catch (e) {
      if (e.code == PurchasesErrorCode.purchaseCancelledError) {
        // User cancelled — silently dismiss
        state = state.copyWith(isLoading: false);
      } else {
        state = state.copyWith(
          isLoading: false,
          errorMessage: e.toString(),
        );
      }
    } catch (e) {
      state = state.copyWith(
        isLoading: false,
        errorMessage: e.toString(),
      );
    }
  }

  Future<void> restore() async {
    state = state.copyWith(isLoading: true, errorMessage: null);
    try {
      final info = await Purchases.restorePurchases();
      _updateFromCustomerInfo(info);
    } catch (e) {
      state = state.copyWith(
        isLoading: false,
        errorMessage: 'Restore failed: $e',
      );
    }
  }
}

/// Convenience provider — watch this to check premium status.
@riverpod
bool isPremium(Ref ref) {
  return ref.watch(subscriptionNotifierProvider).isActive;
}
```

- [ ] **Step 2: Run code generation**

```bash
cd apps/terminal_hime && dart run build_runner build --delete-conflicting-outputs
```

- [ ] **Step 3: Verify analyze**

```bash
dart analyze apps/terminal_hime/lib/features/subscription/
```

- [ ] **Step 4: Commit**

```bash
git add apps/terminal_hime/lib/features/subscription/
git commit -m "feat: add SubscriptionNotifier with RevenueCat integration"
```

### Task 9: Create subscription screen (paywall UI)

**Files:**
- Create: `apps/terminal_hime/lib/features/subscription/presentation/screens/subscription_screen.dart`

- [ ] **Step 1: Create paywall screen**

```dart
// apps/terminal_hime/lib/features/subscription/presentation/screens/subscription_screen.dart
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:purchases_flutter/purchases_flutter.dart';

import '../../providers/subscription_provider.dart';

class SubscriptionScreen extends ConsumerStatefulWidget {
  const SubscriptionScreen({super.key});

  @override
  ConsumerState<SubscriptionScreen> createState() => _SubscriptionScreenState();
}

class _SubscriptionScreenState extends ConsumerState<SubscriptionScreen> {
  Offerings? _offerings;
  bool _loadingOfferings = true;

  @override
  void initState() {
    super.initState();
    _loadOfferings();
  }

  Future<void> _loadOfferings() async {
    try {
      final offerings = await Purchases.getOfferings();
      setState(() {
        _offerings = offerings;
        _loadingOfferings = false;
      });
    } catch (e) {
      setState(() => _loadingOfferings = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final subState = ref.watch(subscriptionNotifierProvider);
    final cs = Theme.of(context).colorScheme;

    return Scaffold(
      appBar: AppBar(title: const Text('Premium')),
      body: _loadingOfferings || subState.isLoading
          ? const Center(child: CircularProgressIndicator())
          : ListView(
              padding: const EdgeInsets.all(16),
              children: [
                // Feature list
                _FeatureItem(icon: Icons.link_off, text: 'Unlimited connections'),
                _FeatureItem(icon: Icons.mic, text: 'Voice input (Whisper & System)'),
                _FeatureItem(icon: Icons.notifications_active, text: 'Claude Code notifications'),
                _FeatureItem(icon: Icons.wifi_tethering, text: 'Mosh protocol'),
                _FeatureItem(icon: Icons.terminal, text: 'Tmux integration'),
                const SizedBox(height: 24),

                // Error message
                if (subState.errorMessage != null)
                  Padding(
                    padding: const EdgeInsets.only(bottom: 16),
                    child: Text(
                      subState.errorMessage!,
                      style: TextStyle(color: cs.error),
                    ),
                  ),

                // Package options
                if (_offerings?.current != null)
                  for (final package in _offerings!.current!.availablePackages)
                    _PackageCard(
                      package: package,
                      onTap: () => ref
                          .read(subscriptionNotifierProvider.notifier)
                          .purchase(package),
                    ),

                const SizedBox(height: 16),

                // Restore purchases
                TextButton(
                  onPressed: () => ref
                      .read(subscriptionNotifierProvider.notifier)
                      .restore(),
                  child: const Text('Restore Purchases'),
                ),

                // Legal links
                const SizedBox(height: 8),
                const Text(
                  'Payment will be charged to your Apple ID / Google Play account. '
                  'Subscription automatically renews unless cancelled at least 24 hours before the end of the current period.',
                  style: TextStyle(fontSize: 11, color: Colors.grey),
                  textAlign: TextAlign.center,
                ),
              ],
            ),
    );
  }
}

class _FeatureItem extends StatelessWidget {
  const _FeatureItem({required this.icon, required this.text});
  final IconData icon;
  final String text;

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 6),
      child: Row(
        children: [
          Icon(icon, color: Theme.of(context).colorScheme.primary, size: 20),
          const SizedBox(width: 12),
          Text(text, style: const TextStyle(fontSize: 15)),
        ],
      ),
    );
  }
}

class _PackageCard extends StatelessWidget {
  const _PackageCard({required this.package, required this.onTap});
  final Package package;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final product = package.storeProduct;
    final hasIntroOffer = product.introductoryPrice != null;
    final buttonLabel = hasIntroOffer
        ? 'Start Free Trial'
        : product.priceString;

    return Card(
      margin: const EdgeInsets.symmetric(vertical: 4),
      child: ListTile(
        title: Text(product.title),
        subtitle: Text(hasIntroOffer
            ? '${product.priceString} after 7-day free trial'
            : product.description),
        trailing: FilledButton(
          onPressed: onTap,
          child: Text(buttonLabel),
        ),
      ),
    );
  }
}
```

- [ ] **Step 2: Commit**

```bash
git add apps/terminal_hime/lib/features/subscription/
git commit -m "feat: add subscription paywall screen"
```

### Task 10: Initialize RevenueCat in main.dart

**Files:**
- Modify: `apps/terminal_hime/lib/main.dart`

- [ ] **Step 1: Update main.dart**

No change needed for RevenueCat init — `SubscriptionNotifier.build()` handles it lazily. But ensure the provider is eagerly initialized by adding a read in `main()`:

```dart
void main() {
  WidgetsFlutterBinding.ensureInitialized();

  GhosttyPlatform.instance = DartTerminalEmulator();

  runApp(
    ProviderScope(
      child: Consumer(
        builder: (context, ref, child) {
          // Eagerly initialize subscription check
          ref.watch(subscriptionNotifierProvider);
          return const TerminalHimeApp();
        },
      ),
    ),
  );
}
```

Add import:
```dart
import 'features/subscription/providers/subscription_provider.dart';
```

- [ ] **Step 2: Commit**

```bash
git add apps/terminal_hime/lib/main.dart
git commit -m "feat: eagerly initialize subscription provider on startup"
```

### Task 11: Add connection limit gating

**Files:**
- Modify: `apps/terminal_hime/lib/features/connections/providers/connections_provider.dart`
- Modify: `apps/terminal_hime/lib/features/connections/presentation/screens/connections_list_screen.dart`

- [ ] **Step 1: Add limit check to SavedConnections.add()**

In `connections_provider.dart`, update the `add` method to check premium status and connection count:

```dart
// Add import at top:
import '../../subscription/providers/subscription_provider.dart';

// In SavedConnections class, update add():
Future<String?> add(
  SavedConnection connection, {
  String? password,
  String? privateKey,
  String? passphrase,
}) async {
  final isPremium = ref.read(isPremiumProvider);
  if (!isPremium) {
    final repo = ref.read(connectionsRepositoryProvider);
    final existing = await repo.getAll();
    if (existing.length >= 2) {
      return 'Free plan allows up to 2 connections. Upgrade to Premium for unlimited.';
    }
  }

  final repo = ref.read(connectionsRepositoryProvider);
  await repo.insert(connection);
  if (password != null) await repo.savePassword(connection.id, password);
  if (privateKey != null) await repo.savePrivateKey(connection.id, privateKey);
  if (passphrase != null) await repo.savePassphrase(connection.id, passphrase);
  ref.invalidateSelf();
  return null; // success
}
```

Note: return type changes from `Future<void>` to `Future<String?>` — null means success, non-null is the error message.

**Downgrade handling:** Users who had >2 connections keep full access (connect, edit, delete). They just cannot add new connections until count drops below 2 or they re-subscribe. No read-only mode — the list query is unfiltered.

- [ ] **Step 2: Update connections_list_screen.dart FAB**

Update the `_showForm` method to handle the error return and show the subscription screen:

```dart
// Add import:
import '../../../subscription/presentation/screens/subscription_screen.dart';

// In _showForm, update the add branch:
if (existing != null) {
  await notifier.edit(/* ... same as before ... */);
} else {
  final error = await notifier.add(
    result.connection,
    password: result.password,
    privateKey: result.privateKeyId,
    passphrase: result.passphrase,
  );
  if (error != null && context.mounted) {
    Navigator.of(context).push(
      MaterialPageRoute(builder: (_) => const SubscriptionScreen()),
    );
  }
}
```

- [ ] **Step 3: Verify analyze**

```bash
dart analyze apps/terminal_hime/lib/features/connections/
```

- [ ] **Step 4: Commit**

```bash
git add apps/terminal_hime/lib/features/connections/ apps/terminal_hime/lib/features/subscription/
git commit -m "feat: gate connection limit to 2 for free users"
```

### Task 12: Gate voice input behind premium

**Files:**
- Modify: `apps/terminal_hime/lib/features/terminal/presentation/widgets/terminal_toolbar.dart`

- [ ] **Step 1: Update mic button**

Add imports:
```dart
import '../../../subscription/providers/subscription_provider.dart';
import '../../../subscription/presentation/screens/subscription_screen.dart';
```

Update `_openVoiceInput`:

```dart
Future<void> _openVoiceInput() async {
  final isPremium = ref.read(isPremiumProvider);
  if (!isPremium) {
    Navigator.of(context).push(
      MaterialPageRoute(builder: (_) => const SubscriptionScreen()),
    );
    return;
  }
  final text = await showVoiceInputSheet(context);
  if (text != null && text.isNotEmpty) {
    widget.onSendInput(text);
    widget.onSendBytes(Uint8List.fromList([0x0D]));
  }
}
```

- [ ] **Step 2: Commit**

```bash
git add apps/terminal_hime/lib/features/terminal/presentation/widgets/terminal_toolbar.dart
git commit -m "feat: gate voice input behind premium subscription"
```

### Task 13: Add subscription section to settings screen

**Files:**
- Modify: `apps/terminal_hime/lib/features/settings/presentation/screens/settings_screen.dart`

- [ ] **Step 1: Add subscription tile**

Add imports:
```dart
import '../../../subscription/providers/subscription_provider.dart';
import '../../../subscription/presentation/screens/subscription_screen.dart';
```

Add to the `ListView.children` list, at the top before "Font Size":

```dart
// Subscription
ListTile(
  leading: const Icon(Icons.star),
  title: const Text('Premium'),
  subtitle: Text(
    ref.watch(isPremiumProvider)
        ? 'Active'
        : 'Upgrade for all features',
  ),
  trailing: const Icon(Icons.chevron_right),
  onTap: () => Navigator.of(context).push(
    MaterialPageRoute(builder: (_) => const SubscriptionScreen()),
  ),
),
const Divider(),
```

- [ ] **Step 2: Commit**

```bash
git add apps/terminal_hime/lib/features/settings/
git commit -m "feat: add premium subscription tile to settings"
```

---

## Chunk 3: Claude Code Notifications

### Task 14: Add flutter_local_notifications dependency

**Files:**
- Modify: `apps/terminal_hime/pubspec.yaml`

- [ ] **Step 1: Add dependency**

```yaml
  flutter_local_notifications: ^18.0.0
```

- [ ] **Step 2: Resolve**

```bash
dart pub get
```

- [ ] **Step 3: Commit**

```bash
git add apps/terminal_hime/pubspec.yaml
git commit -m "deps: add flutter_local_notifications"
```

### Task 15: Add TerminalNotificationEvent to terminal_event.dart

**Files:**
- Modify: `packages/ghostty_platform_interface/lib/src/types/terminal_event.dart`

- [ ] **Step 1: Add new event class**

Append to the file after `TerminalResizeRequestEvent`:

```dart
class TerminalNotificationEvent extends TerminalEvent {
  const TerminalNotificationEvent({
    required this.eventType,
    this.summary,
  });
  final String eventType;
  final String? summary;
}
```

- [ ] **Step 2: Commit**

```bash
git add packages/ghostty_platform_interface/lib/src/types/terminal_event.dart
git commit -m "feat: add TerminalNotificationEvent for OSC 9998"
```

### Task 16: Add OSC 9998 parsing to DartTerminalEmulator

**Files:**
- Modify: `packages/ghostty_platform_interface/lib/src/dart_terminal_emulator.dart`

- [ ] **Step 1: Add max OSC length guard**

In `_TerminalInstance._processOsc()`, add a length check at the end of the method (before `_oscString.writeCharCode(cp)`):

```dart
// At the very end of _processOsc, before writing:
if (_oscString.length > 4096) {
  // Abort: OSC string too long, likely malicious or buggy
  _oscString.clear();
  _state = _ParserState.ground;
  return;
}
_oscString.writeCharCode(cp);
```

- [ ] **Step 2: Add OSC 9998 handling**

In the same `_processOsc()` method, in the block where `cmd` is parsed (around line 472), add handling for code 9998. Add `import 'dart:convert';` at the top of the file if not already present.

After the `if (cmd == '0' || cmd == '2')` block:

```dart
if (cmd == '9998') {
  try {
    final json = jsonDecode(param) as Map<String, dynamic>;
    final summary = json['summary'] as String?;
    _eventController.add(TerminalNotificationEvent(
      eventType: json['event'] as String? ?? 'unknown',
      summary: summary != null && summary.length > 200
          ? summary.substring(0, 200)
          : summary,
    ));
  } catch (_) {
    // Malformed JSON — silently ignore
  }
}
```

- [ ] **Step 3: Run existing tests**

```bash
cd packages/ghostty_platform_interface && dart test
```

- [ ] **Step 4: Add tests for OSC 9998 parsing**

In `packages/ghostty_platform_interface/test/dart_terminal_emulator_test.dart`, add:

```dart
group('OSC 9998 notification', () {
  test('parses valid task-done event', () async {
    final events = <TerminalEvent>[];
    emulator.events.listen(events.add);

    // Send OSC 9998 with valid JSON: \x1b]9998;{"event":"task-done","summary":"test"}\x07
    final osc = '\x1b]9998;{"event":"task-done","summary":"test"}\x07';
    emulator.write(Uint8List.fromList(osc.codeUnits));

    await Future<void>.delayed(Duration.zero);
    expect(events, hasLength(1));
    final e = events.first as TerminalNotificationEvent;
    expect(e.eventType, 'task-done');
    expect(e.summary, 'test');
  });

  test('ignores malformed JSON without crashing', () async {
    final events = <TerminalEvent>[];
    emulator.events.listen(events.add);

    final osc = '\x1b]9998;not-json\x07';
    emulator.write(Uint8List.fromList(osc.codeUnits));

    await Future<void>.delayed(Duration.zero);
    expect(events, isEmpty);
  });

  test('truncates summary to 200 chars', () async {
    final events = <TerminalEvent>[];
    emulator.events.listen(events.add);

    final longSummary = 'x' * 300;
    final osc = '\x1b]9998;{"event":"task-done","summary":"$longSummary"}\x07';
    emulator.write(Uint8List.fromList(osc.codeUnits));

    await Future<void>.delayed(Duration.zero);
    expect(events, hasLength(1));
    final e = events.first as TerminalNotificationEvent;
    expect(e.summary!.length, 200);
  });

  test('rejects oversized OSC string (>4096 bytes)', () async {
    final events = <TerminalEvent>[];
    emulator.events.listen(events.add);

    // Build an OSC string > 4096 bytes
    final bigPayload = 'a' * 5000;
    final osc = '\x1b]9998;$bigPayload\x07';
    emulator.write(Uint8List.fromList(osc.codeUnits));

    await Future<void>.delayed(Duration.zero);
    expect(events, isEmpty);
  });
});
```

```bash
cd packages/ghostty_platform_interface && dart test
```

- [ ] **Step 5: Commit**

```bash
git add packages/ghostty_platform_interface/
git commit -m "feat: parse OSC 9998 for terminal notifications with safety guards"
```

### Task 17: Create NotificationService

**Files:**
- Create: `apps/terminal_hime/lib/core/services/notification_service.dart`

- [ ] **Step 1: Create service**

```dart
// apps/terminal_hime/lib/core/services/notification_service.dart
import 'package:flutter/material.dart';
import 'package:flutter_local_notifications/flutter_local_notifications.dart';

import '../../features/terminal/presentation/screens/terminal_screen.dart';
import '../navigation/navigator_key.dart';

class NotificationService {
  NotificationService._();
  static final instance = NotificationService._();

  final _plugin = FlutterLocalNotificationsPlugin();
  bool _initialized = false;

  Future<void> init() async {
    if (_initialized) return;

    const androidSettings = AndroidInitializationSettings('@mipmap/ic_launcher');
    const iosSettings = DarwinInitializationSettings(
      requestAlertPermission: true,
      requestBadgePermission: true,
      requestSoundPermission: true,
    );

    await _plugin.initialize(
      const InitializationSettings(
        android: androidSettings,
        iOS: iosSettings,
      ),
      onDidReceiveNotificationResponse: _onTap,
    );

    _initialized = true;
  }

  Future<void> show({
    required String title,
    required String body,
    String? payload,
  }) async {
    const androidDetails = AndroidNotificationDetails(
      'claude_code',
      'Claude Code Notifications',
      channelDescription: 'Task completion notifications from Claude Code',
      importance: Importance.high,
      priority: Priority.high,
    );
    const details = NotificationDetails(
      android: androidDetails,
      iOS: DarwinNotificationDetails(),
    );

    await _plugin.show(
      DateTime.now().millisecondsSinceEpoch ~/ 1000,
      title,
      body,
      details,
      payload: payload,
    );
  }

  void _onTap(NotificationResponse response) {
    final sessionId = response.payload;
    if (sessionId == null || sessionId.isEmpty) return;

    final nav = navigatorKey.currentState;
    if (nav == null) return;

    nav.push(MaterialPageRoute(
      builder: (_) => TerminalScreen(sessionId: sessionId),
    ));
  }
}
```

- [ ] **Step 2: Commit**

```bash
git add apps/terminal_hime/lib/core/services/notification_service.dart
git commit -m "feat: add NotificationService for local notifications"
```

### Task 18: Wire notification events in TerminalSession

**Files:**
- Create: `apps/terminal_hime/lib/features/terminal/providers/visible_session_provider.dart`
- Modify: `apps/terminal_hime/lib/features/terminal/providers/terminal_session_provider.dart`
- Modify: `apps/terminal_hime/lib/features/terminal/presentation/screens/terminal_screen.dart`

- [ ] **Step 1: Create visibleSessionIdProvider**

```dart
// apps/terminal_hime/lib/features/terminal/providers/visible_session_provider.dart
import 'package:riverpod_annotation/riverpod_annotation.dart';

part 'visible_session_provider.g.dart';

/// Tracks the session ID currently visible on screen.
/// Set by TerminalScreen on mount/unmount.
@Riverpod(keepAlive: true)
class VisibleSessionId extends _$VisibleSessionId {
  @override
  String? build() => null;

  void set(String? sessionId) => state = sessionId;
}
```

In `terminal_screen.dart`, update `initState` and `dispose` to set/clear the visible session:

```dart
import '../providers/visible_session_provider.dart';

// In initState:
ref.read(visibleSessionIdProvider.notifier).set(widget.sessionId);

// In dispose:
ref.read(visibleSessionIdProvider.notifier).set(null);
```

- [ ] **Step 2: Add notification handling to event listener**

Add imports at top:
```dart
import '../../../core/services/notification_service.dart';
import '../../subscription/providers/subscription_provider.dart';
import 'visible_session_provider.dart';
```

In the `_connect()` method, inside the event listener (the `switch (event)` block), add a case for `TerminalNotificationEvent`:

```dart
case TerminalNotificationEvent(:final eventType, :final summary):
  if (eventType == 'task-done') {
    final isPremium = ref.read(isPremiumProvider);
    if (isPremium) {
      // Foreground suppression: don't notify if this session is visible
      final visibleSessionId = ref.read(visibleSessionIdProvider);
      final appState = WidgetsBinding.instance.lifecycleState;
      final isForegroundAndVisible =
          appState == AppLifecycleState.resumed &&
          visibleSessionId == _sessionId;
      if (isForegroundAndVisible) break;

      // Get session label for notification title
      final sessions = ref.read(activeSessionsProvider);
      final sessionInfo = sessions
          .where((s) => s.sessionId == _sessionId)
          .firstOrNull;
      final title = sessionInfo?.label ?? 'Terminal';

      NotificationService.instance.show(
        title: title,
        body: summary ?? 'Claude Code task completed',
        payload: _sessionId,
      );
    }
  }
```

- [ ] **Step 2: Initialize NotificationService in main.dart**

In `main()`, after `WidgetsFlutterBinding.ensureInitialized()`:
```dart
await NotificationService.instance.init();
```

Add `async` to `main` if not already.

- [ ] **Step 3: Verify analyze**

```bash
dart analyze
```

- [ ] **Step 4: Commit**

```bash
git add apps/terminal_hime/lib/features/terminal/providers/ apps/terminal_hime/lib/features/terminal/presentation/screens/terminal_screen.dart apps/terminal_hime/lib/main.dart
git commit -m "feat: dispatch local notifications on Claude Code task completion"
```

### Task 19: Add notification setup guide to settings

**Files:**
- Modify: `apps/terminal_hime/lib/features/settings/presentation/screens/settings_screen.dart`

- [ ] **Step 1: Add notification setup tile**

Add after the "Speech Engine" section, before the closing `]` of `ListView.children`:

```dart
const Divider(),
// Claude Code Notifications
ListTile(
  leading: const Icon(Icons.notifications_active),
  title: const Text('Claude Code Notifications'),
  subtitle: Text(
    ref.watch(isPremiumProvider)
        ? 'Get notified when tasks finish'
        : 'Premium feature',
  ),
  trailing: const Icon(Icons.chevron_right),
  onTap: () {
    if (!ref.read(isPremiumProvider)) {
      Navigator.of(context).push(
        MaterialPageRoute(builder: (_) => const SubscriptionScreen()),
      );
      return;
    }
    _showNotificationSetup(context);
  },
),
```

Add the setup dialog method:

```dart
void _showNotificationSetup(BuildContext context) {
  final hookCommand =
      r'echo -ne "\033]9998;$(jq -cn --arg s "$(echo "$CLAUDE_SUMMARY" | head -c 200)" '"'"'{"event":"task-done","summary":$s}'"'"')\007"';

  showDialog(
    context: context,
    builder: (ctx) => AlertDialog(
      title: const Text('Setup Guide'),
      content: SingleChildScrollView(
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          mainAxisSize: MainAxisSize.min,
          children: [
            Text('Add this to your Claude Code stop hook on your server:'),
            SizedBox(height: 12),
            SelectableText(
              hookCommand,
              style: TextStyle(fontFamily: 'Menlo', fontSize: 12),
            ),
            SizedBox(height: 12),
            Text(
              'Note: notifications work while the app is in the foreground. '
              'Long-running tasks may not trigger if the app is backgrounded.',
              style: TextStyle(fontSize: 12, color: Colors.grey),
            ),
          ],
        ),
      ),
      actions: [
        TextButton(
          onPressed: () => Navigator.pop(ctx),
          child: const Text('Done'),
        ),
      ],
    ),
  );
}
```

- [ ] **Step 2: Commit**

```bash
git add apps/terminal_hime/lib/features/settings/
git commit -m "feat: add Claude Code notification setup guide in settings"
```

---

## Chunk 4: Tmux Integration

### Task 20: Add tmux fields to database and model

**Files:**
- Modify: `apps/terminal_hime/lib/data/local/database.dart`
- Modify: `apps/terminal_hime/lib/features/connections/models/saved_connection.dart`
- Modify: `apps/terminal_hime/lib/data/repositories/connections_repository.dart`

- [ ] **Step 1: Add columns to Connections table**

In `database.dart`, inside `class Connections extends Table`, add:

```dart
BoolColumn get tmuxEnabled => boolean().withDefault(const Constant(false))();
TextColumn get tmuxSessionName => text().withDefault(const Constant('terminal_hime'))();
```

- [ ] **Step 2: Update schema version and migration**

Change `schemaVersion` to `3`. Update `migration`:

```dart
@override
int get schemaVersion => 3;

@override
MigrationStrategy get migration => MigrationStrategy(
      onCreate: (m) => m.createAll(),
      onUpgrade: (m, from, to) async {
        if (from < 2) {
          await m.createTable(sshKeys);
        }
        if (from < 3) {
          await m.addColumn(connections, connections.tmuxEnabled);
          await m.addColumn(connections, connections.tmuxSessionName);
        }
      },
    );
```

- [ ] **Step 3: Add fields to SavedConnection model**

In `saved_connection.dart`, add to the factory constructor:

```dart
@Default(false) bool tmuxEnabled,
@Default('terminal_hime') String tmuxSessionName,
```

- [ ] **Step 4: Update repository conversion helpers**

In `connections_repository.dart`, update `_rowToModel`:
```dart
tmuxEnabled: row.tmuxEnabled,
tmuxSessionName: row.tmuxSessionName,
```

Update `_modelToCompanion`:
```dart
tmuxEnabled: Value(model.tmuxEnabled),
tmuxSessionName: Value(model.tmuxSessionName),
```

- [ ] **Step 5: Run code generation**

```bash
cd apps/terminal_hime && dart run build_runner build --delete-conflicting-outputs
```

- [ ] **Step 6: Verify analyze**

```bash
dart analyze
```

- [ ] **Step 7: Commit**

```bash
git add apps/terminal_hime/lib/data/ apps/terminal_hime/lib/features/connections/models/
git commit -m "feat: add tmux columns to database (migration v3) and SavedConnection model"
```

### Task 21: Add tmux options to connection form (premium-gated)

**Files:**
- Modify: `apps/terminal_hime/lib/features/connections/presentation/widgets/connection_form_sheet.dart`

- [ ] **Step 1: Add tmux fields to form state**

Add field to `_ConnectionFormSheetState`:
```dart
bool _tmuxEnabled = false;
late final TextEditingController _tmuxSessionNameController;
```

In `initState`, add:
```dart
_tmuxEnabled = e?.tmuxEnabled ?? false;
_tmuxSessionNameController = TextEditingController(text: e?.tmuxSessionName ?? 'terminal_hime');
```

In `dispose`, add:
```dart
_tmuxSessionNameController.dispose();
```

- [ ] **Step 2: Add tmux toggle to form UI**

Add imports:
```dart
import '../../../subscription/providers/subscription_provider.dart';
import '../../../subscription/presentation/screens/subscription_screen.dart';
```

After the passphrase field section, add:

```dart
const SizedBox(height: 12),
SwitchListTile(
  title: const Text('Tmux'),
  subtitle: Text(_tmuxEnabled ? 'Auto-attach to tmux session' : 'Disabled'),
  value: _tmuxEnabled,
  onChanged: (v) {
    final isPremium = ref.read(isPremiumProvider);
    if (!isPremium) {
      Navigator.of(context).push(
        MaterialPageRoute(builder: (_) => const SubscriptionScreen()),
      );
      return;
    }
    setState(() => _tmuxEnabled = v);
  },
),
if (_tmuxEnabled)
  TextFormField(
    controller: _tmuxSessionNameController,
    decoration: const InputDecoration(
      labelText: 'Tmux Session Name',
      hintText: 'terminal_hime',
      border: OutlineInputBorder(),
    ),
  ),
```

- [ ] **Step 3: Gate Mosh protocol option behind premium**

In the protocol dropdown (DropdownButtonFormField for protocol), wrap the `onChanged` to check premium when user selects Mosh:

```dart
onChanged: (value) {
  if (value == 'mosh') {
    final isPremium = ref.read(isPremiumProvider);
    if (!isPremium) {
      Navigator.of(context).push(
        MaterialPageRoute(builder: (_) => const SubscriptionScreen()),
      );
      return;
    }
  }
  setState(() => _protocol = value!);
},
```

- [ ] **Step 4: Update _submit to include tmux fields**

In `_submit()`, update the `SavedConnection` constructor:
```dart
tmuxEnabled: _tmuxEnabled,
tmuxSessionName: _tmuxSessionNameController.text.trim().isEmpty
    ? 'terminal_hime'
    : _tmuxSessionNameController.text.trim(),
```

- [ ] **Step 5: Verify analyze**

```bash
dart analyze apps/terminal_hime/lib/features/connections/
```

- [ ] **Step 6: Commit**

```bash
git add apps/terminal_hime/lib/features/connections/
git commit -m "feat: add tmux toggle and session name to connection form (premium-gated)"
```

### Task 22: Implement tmux auto-attach in TerminalSession

**Files:**
- Modify: `apps/terminal_hime/lib/features/terminal/providers/terminal_session_provider.dart`

- [ ] **Step 1: Add tmux command injection after SSH connect**

In `_connect()`, after `await _connectSsh(terminalNotifier);` and before `await repo.updateLastConnected(...)`, add:

```dart
// 4b. Auto-attach tmux if enabled
if (saved.tmuxEnabled) {
  final tmuxName = saved.tmuxSessionName.isNotEmpty
      ? saved.tmuxSessionName
      : 'terminal_hime';
  // tmux new -As creates or attaches
  sendInput('tmux new -As $tmuxName\n');
}
```

Also in `_attemptReconnect()`, after `await _connectSsh(terminalNotifier);` and before setting state to connected, add tmux reattach:

```dart
// Reattach tmux on reconnect
final repo = ref.read(connectionsRepositoryProvider);
final saved = await repo.getById(_connectionId!);
if (saved != null && saved.tmuxEnabled) {
  final tmuxName = saved.tmuxSessionName.isNotEmpty
      ? saved.tmuxSessionName
      : 'terminal_hime';
  sendInput('tmux attach -t $tmuxName\n');
}
```

- [ ] **Step 2: Verify analyze**

```bash
dart analyze
```

- [ ] **Step 3: Commit**

```bash
git add apps/terminal_hime/lib/features/terminal/providers/terminal_session_provider.dart
git commit -m "feat: auto-attach tmux session on connect and reconnect"
```

### Task 23: Create TmuxSessionPicker widget

**Files:**
- Create: `apps/terminal_hime/lib/features/terminal/presentation/widgets/tmux_session_picker.dart`

- [ ] **Step 1: Create picker widget**

```dart
// apps/terminal_hime/lib/features/terminal/presentation/widgets/tmux_session_picker.dart
import 'dart:convert';

import 'package:flutter/material.dart';

/// Parsed tmux session info.
class TmuxSessionInfo {
  const TmuxSessionInfo({
    required this.name,
    required this.windows,
    required this.attached,
  });
  final String name;
  final int windows;
  final bool attached;
}

/// Shows a bottom sheet listing remote tmux sessions.
///
/// [runCommand] executes a command over the SSH connection and returns stdout.
/// Returns the selected session name, or null if cancelled.
Future<String?> showTmuxSessionPicker(
  BuildContext context, {
  required Future<String> Function(String command) runCommand,
}) async {
  return showModalBottomSheet<String>(
    context: context,
    builder: (_) => _TmuxSessionPickerSheet(runCommand: runCommand),
  );
}

class _TmuxSessionPickerSheet extends StatefulWidget {
  const _TmuxSessionPickerSheet({required this.runCommand});
  final Future<String> Function(String command) runCommand;

  @override
  State<_TmuxSessionPickerSheet> createState() => _TmuxSessionPickerSheetState();
}

class _TmuxSessionPickerSheetState extends State<_TmuxSessionPickerSheet> {
  List<TmuxSessionInfo>? _sessions;
  bool _loading = true;
  String? _error;

  @override
  void initState() {
    super.initState();
    _loadSessions();
  }

  Future<void> _loadSessions() async {
    try {
      final output = await widget.runCommand(
        'tmux list-sessions -F "#{session_name}:#{session_windows}:#{session_attached}" 2>/dev/null || echo "__no_tmux__"',
      );
      if (output.contains('__no_tmux__')) {
        setState(() {
          _sessions = [];
          _loading = false;
        });
        return;
      }
      final sessions = LineSplitter.split(output.trim())
          .where((l) => l.isNotEmpty)
          .map((line) {
        final parts = line.split(':');
        return TmuxSessionInfo(
          name: parts[0],
          windows: parts.length > 1 ? int.tryParse(parts[1]) ?? 0 : 0,
          attached: parts.length > 2 && parts[2] == '1',
        );
      }).toList();
      setState(() {
        _sessions = sessions;
        _loading = false;
      });
    } catch (e) {
      setState(() {
        _error = e.toString();
        _loading = false;
      });
    }
  }

  @override
  Widget build(BuildContext context) {
    return Column(
      mainAxisSize: MainAxisSize.min,
      children: [
        const Padding(
          padding: EdgeInsets.all(16),
          child: Text('Tmux Sessions', style: TextStyle(fontSize: 18, fontWeight: FontWeight.bold)),
        ),
        if (_loading)
          const Padding(
            padding: EdgeInsets.all(32),
            child: CircularProgressIndicator(),
          )
        else if (_error != null)
          Padding(
            padding: const EdgeInsets.all(16),
            child: Text('Error: $_error'),
          )
        else if (_sessions != null && _sessions!.isEmpty)
          const Padding(
            padding: EdgeInsets.all(16),
            child: Text('No tmux sessions found. A new one will be created.'),
          )
        else if (_sessions != null)
          ...ListTile.divideTiles(
            context: context,
            tiles: _sessions!.map((s) => ListTile(
              title: Text(s.name),
              subtitle: Text('${s.windows} window(s)${s.attached ? ' (attached)' : ''}'),
              trailing: const Icon(Icons.chevron_right),
              onTap: () => Navigator.pop(context, s.name),
            )),
          ),
        const SizedBox(height: 16),
      ],
    );
  }
}
```

- [ ] **Step 2: Commit**

```bash
git add apps/terminal_hime/lib/features/terminal/presentation/widgets/tmux_session_picker.dart
git commit -m "feat: add TmuxSessionPicker widget for remote session selection"
```

### Task 24: Final verify and format

- [ ] **Step 1: Run full code generation**

```bash
cd apps/terminal_hime && dart run build_runner build --delete-conflicting-outputs
```

- [ ] **Step 2: Format**

```bash
dart format .
```

- [ ] **Step 3: Analyze**

```bash
dart analyze
```
Expected: No issues

- [ ] **Step 4: Run tests**

```bash
cd packages/ghostty_platform_interface && dart test
```

- [ ] **Step 5: Final commit if any formatting changes**

```bash
git add -A && git commit -m "chore: format and clean up after feature implementation"
```
