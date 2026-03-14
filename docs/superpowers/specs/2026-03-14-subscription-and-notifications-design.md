# Subscription System, Claude Code Notification & Router Cleanup

## Overview

Four changes:

1. **Subscription system** — iOS/Android IAP with RevenueCat, gating premium features
2. **Claude Code task completion notification** — OSC escape sequence + local notification
3. **Mosh & Tmux integration** — premium features for persistent sessions
4. **Remove go_router** — replace with plain Navigator

---

## 1. Subscription System

### Product Definition

| Product ID | Period | Free Trial | Discount |
|---|---|---|---|
| `terminal_hime_monthly` | Monthly | 7 days | — |
| `terminal_hime_yearly` | Yearly | 7 days | ~20% vs monthly |

### Free vs Premium

| Feature | Free | Premium |
|---|---|---|
| Terminal / SSH | Yes | Yes |
| Saved connections | Max 2 | Unlimited |
| Concurrent sessions | Yes | Yes |
| Voice input (Whisper / system STT) | No | Yes |
| Claude Code notifications | No | Yes |
| Mosh protocol | No | Yes |
| Tmux integration | No | Yes |

### Architecture

**SDK:** `purchases_flutter` (RevenueCat). Handles both StoreKit (iOS) and Google Play Billing (Android). No custom server needed — receipt validation happens on RevenueCat's servers.

**Why RevenueCat over raw StoreKit/Billing:**
- Single API for both platforms
- Handles receipt validation, renewals, refunds, restore purchases
- No server-side code to maintain
- Webhook support if we need server-side logic later

### State Management

New provider: `subscription_provider.dart`

```dart
@Riverpod(keepAlive: true)
class SubscriptionNotifier extends _$SubscriptionNotifier {
  // State: SubscriptionState (freezed model)
  // Fields: isActive, expiresAt, productId

  // build(): initialize RevenueCat, check current entitlement,
  //          register Purchases.addCustomerInfoUpdateListener
  //          to keep state in sync with external changes
  //          (renewal, revocation, family sharing)
  // purchase(productId): trigger purchase flow
  // restore(): restore previous purchases
}
```

Model: `subscription_state.dart`

```dart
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

Convenience provider:

```dart
@riverpod
bool isPremium(Ref ref) {
  return ref.watch(subscriptionNotifierProvider).isActive;
}
```

### Feature Gating

**Connections limit:**
- `SavedConnections.add()` calls `ref.read(isPremiumProvider)` and counts existing connections via repo before allowing the add
- If not premium and count >= 2: throws or returns error
- UI: `ConnectionsListScreen` FAB shows subscription screen when limit reached
- **Downgrade handling:** users who had >2 connections keep them (read-only access), but cannot add new ones until count drops below 2 or they re-subscribe

**Voice input:**
- `TerminalToolbar` mic button checks `isPremiumProvider`
- If not premium: tap shows subscription screen instead of voice input

**Claude Code notifications:**
- `TerminalSession` checks `isPremiumProvider` before firing local notification
- Hook OSC parsing always works (no gating at parser level), gating is at notification dispatch

**Mosh / Tmux:**
- Connection form: Mosh protocol option and Tmux toggle disabled for free users, shows lock icon + "Premium" badge
- Tapping locked options opens subscription screen

### Subscription UI

New screen: `features/subscription/presentation/screens/subscription_screen.dart`

- Shown when user hits a premium feature gate, or from Settings
- Displays: feature list, monthly/yearly options with prices
- CTA: dynamically shows "Start 7-day free trial" or "Subscribe" based on `trialAvailable` from RevenueCat offerings
- Restore purchases button
- Terms of Use / Privacy Policy links (Apple requirement)
- Error handling: cancelled purchase silently dismissed, deferred (ask-to-buy) shows "Waiting for approval", failures show retry

Route: pushed via Navigator from settings or feature gates.

### RevenueCat Setup

- iOS: Create products in App Store Connect, configure in RevenueCat dashboard
- Android: Create products in Google Play Console, configure in RevenueCat dashboard
- App: Initialize `Purchases.configure()` in `main.dart` with platform-specific API keys

---

## 2. Claude Code Task Completion Notification

### Known Limitations

**iOS background execution:** iOS suspends apps ~30 seconds after entering background and will kill the SSH connection. This means:
- Notifications work reliably when the app is in the foreground or briefly backgrounded
- For long-running Claude Code tasks, the SSH connection may drop before the OSC sequence arrives
- On reconnect, the user will see the terminal output (Claude's work is preserved on the server) but the notification is lost
- This is the same limitation Blink Shell and Termius face — it's an iOS platform constraint

Mosh protocol (premium feature) partially mitigates this since Mosh handles connection roaming, but iOS will still eventually kill the process.

### Hook Configuration (Remote Server)

User adds a Claude Code stop hook on their server. The hook echoes a custom OSC sequence when Claude Code finishes a task.

Example hook setup command (shown to user in app Settings, uses `jq` for safe JSON escaping):

```bash
# Add to ~/.claude/settings.json under "hooks.stop"
echo -ne "\033]9998;$(jq -cn --arg s "$(echo "$CLAUDE_SUMMARY" | head -c 200)" '{"event":"task-done","summary":$s}')\007"
```

Fallback for servers without `jq`:

```bash
echo -ne "\033]9998;{\"event\":\"task-done\"}\007"
```

OSC format: `\033]9998;{json}\007`
- Code `9998`: terminal_hime custom namespace (avoids collision with standard OSC codes)
- JSON payload: `{"event": "task-done", "summary": "..."}`

### VT Parser Changes

In `DartTerminalEmulator._processOsc()`:

Currently handles OSC 0 and 2 (title changes). Add handling for OSC 9998:

```dart
if (cmd == '9998') {
  try {
    final json = jsonDecode(param) as Map<String, dynamic>;
    _eventController.add(TerminalNotificationEvent(
      eventType: json['event'] as String? ?? 'unknown',
      summary: json['summary'] as String?,
    ));
  } catch (_) {
    // Malformed JSON — silently ignore, do not break VT parser
  }
}
```

**Safety measures:**
- Add max OSC string length (4096 bytes). If `_oscString.length > 4096`, abort and reset to ground state
- `jsonDecode` wrapped in try-catch — parse failure must never corrupt the VT state machine
- Summary truncated to 200 chars at the hook side, parser side also clamps

New event type in `terminal_event.dart`:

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

Existing `switch` over `TerminalEvent` in `terminal_session_provider.dart` already has `default: break;`, so the new event subclass is safe without exhaustiveness issues.

### Notification Flow

```
DartTerminalEmulator (OSC 9998)
  → TerminalNotificationEvent via events stream
  → TerminalSession listens for it
  → Checks: isPremium? && session not currently visible?
  → Calls NotificationService.show()
  → iOS local notification with:
      - Title: session label (e.g. "my-server")
      - Body: summary text or "Claude Code task completed"
      - Payload: sessionId
  → User taps notification
  → App foregrounds
  → Navigator pushes TerminalScreen(sessionId)
```

**Foreground suppression:** If the user is currently viewing the terminal session that emits the event, do not show a system notification. Check by comparing the sessionId against the currently visible route/session.

### NotificationService

New file: `core/services/notification_service.dart`

```dart
class NotificationService {
  // init(): request permissions, configure flutter_local_notifications
  // show(title, body, payload): show local notification
  // onTap callback: navigate to terminal session via global navigator key
}
```

Initialized in `main.dart`. Singleton via Riverpod provider.

### Notification Tap Handling

When user taps a notification:
1. `flutter_local_notifications` fires `onDidReceiveNotificationResponse`
2. Callback receives payload (sessionId)
3. Uses global navigator key to push `TerminalScreen(sessionId: sessionId)`

No URL scheme registration needed — this is internal app navigation only.

### Settings UI

In Settings screen, add a section under premium features:

**"Claude Code Notifications"**
- Toggle switch (only enabled for premium users)
- "Setup Guide" button → shows modal with the hook command to copy
- Explanation text: "Get notified when Claude Code finishes a task in your terminal"

---

## 3. Mosh & Tmux Integration (Premium)

### Mosh Protocol Support

The project already has `packages/mosh_client/` skeleton and `packages/connection_manager/lib/src/mosh_connection.dart`.

**Implementation:**
- Build native mosh-client library (follow Blink Shell's approach, as noted in CLAUDE.md)
- `MoshConnection` implements existing `Connection` interface
- Connection form adds Mosh as protocol option (premium-gated)
- Mosh naturally handles reconnection after network changes / brief backgrounding

### Tmux Integration

**Auto-attach behavior (default):**
When connecting to a server, if tmux is available:
1. Check if a tmux session named `terminal_hime` (or user-configured name) exists
2. If yes: attach to it (`tmux attach -t terminal_hime`)
3. If no: create one (`tmux new -s terminal_hime`)
4. On reconnect after disconnect: automatically reattach

This is implemented at the `TerminalSession` level — after SSH/Mosh connection is established, send the tmux attach/create command before handing control to the user.

**Session picker:**
- New widget: `TmuxSessionPicker` — shown as a sheet when user long-presses the connect button or via a menu option
- Lists remote tmux sessions by running `tmux list-sessions -F "#{session_name}:#{session_windows}:#{session_attached}"` over the SSH connection
- User selects a session to attach to, or creates a new one

**Per-connection setting:**
Add to `SavedConnection` model:
```dart
@Default(false) bool tmuxEnabled,
@Default('terminal_hime') String tmuxSessionName,
```

Add to `Connections` database table (migration v3):
```dart
BoolColumn get tmuxEnabled => boolean().withDefault(const Constant(false))();
TextColumn get tmuxSessionName => text().withDefault(const Constant('terminal_hime'))();
```

### Data Flow with Tmux

```
SSH/Mosh connect
  → if tmuxEnabled: send "tmux new -As {sessionName}\n"
  → terminal output flows normally (tmux is transparent to VT parser)
  → on reconnect: send "tmux attach -t {sessionName}\n"
  → user sees their previous session state preserved
```

---

## 4. Remove go_router

### Current Usage

- `app_router.dart`: Route definitions with `GoRouter` + `@riverpod`
- 5 files use `context.push()` / `context.pop()` from go_router

### Replacement

Replace with plain `Navigator` + `MaterialPageRoute` (and custom transition for terminal screen).

**Delete:**
- `app_router.dart` + `app_router.g.dart`
- `go_router` from `pubspec.yaml`

**Modify `app.dart`:**
```dart
MaterialApp(
  navigatorKey: navigatorKey,  // global key for notification tap nav
  home: const ConnectionsListScreen(),
)
```

**CardExpansionPage conversion:**
The existing `CardExpansionPage` is a `Page<T>` subclass (designed for GoRouter). Convert it to a `PageRoute<T>` subclass (`CardExpansionRoute`) so it works with `Navigator.push()`.

**Navigation calls replacement:**

| Before (go_router) | After (Navigator) |
|---|---|
| `context.push('/settings')` | `Navigator.of(context).push(MaterialPageRoute(builder: (_) => const SettingsScreen()))` |
| `context.push('/terminal/$id', extra: rect)` | `Navigator.of(context).push(CardExpansionRoute(sourceRect: rect, child: TerminalScreen(sessionId: id)))` |
| `context.push('/settings/keys')` | `Navigator.of(context).push(MaterialPageRoute(builder: (_) => const SshKeysScreen()))` |
| `context.pop()` | `Navigator.of(context).pop()` |

**Global navigator key** (needed for notification tap):
```dart
final navigatorKey = GlobalKey<NavigatorState>();
```
Defined in `core/navigation/navigator_key.dart`, used by `NotificationService`.

**Trade-off — no state restoration:**
GoRouter handles URL-based navigation state restoration (if OS kills app, router recreates the stack). Plain Navigator does not. For a terminal app this is acceptable — SSH connections die with the process, so there's nothing to restore to.

---

## Implementation Order

1. **Remove go_router** (Part 4) — do first since Parts 1-2 depend on Navigator
2. **Subscription system** (Part 1) — foundation for feature gating
3. **Claude Code notifications** (Part 2) — depends on subscription + navigator
4. **Mosh & Tmux** (Part 3) — independent, can be done in parallel with Part 2

---

## New Dependencies

| Package | Purpose | Platform |
|---|---|---|
| `purchases_flutter` | RevenueCat IAP SDK | iOS + Android |
| `flutter_local_notifications` | Local push notifications | iOS + Android |

**Removed:**

| Package | Reason |
|---|---|
| `go_router` | Replaced with plain Navigator |

---

## New Files

```
apps/terminal_hime/lib/
├── core/
│   ├── services/
│   │   └── notification_service.dart          # Local notification wrapper
│   └── navigation/
│       └── navigator_key.dart                 # Global NavigatorState key
├── features/
│   ├── subscription/
│   │   ├── models/
│   │   │   └── subscription_state.dart        # Freezed model (+.freezed.dart)
│   │   ├── providers/
│   │   │   └── subscription_provider.dart     # RevenueCat state (+.g.dart)
│   │   └── presentation/
│   │       └── screens/
│   │           └── subscription_screen.dart   # Paywall UI
│   └── terminal/
│       └── presentation/
│           └── widgets/
│               └── tmux_session_picker.dart   # Tmux session list sheet
```

## Modified Files

```
packages/ghostty_platform_interface/lib/src/
├── types/terminal_event.dart                  # Add TerminalNotificationEvent
├── dart_terminal_emulator.dart                # OSC 9998 handling + max length guard

apps/terminal_hime/lib/
├── main.dart                                  # Init RevenueCat + NotificationService
├── app.dart                                   # Remove routerConfig → MaterialApp + navigatorKey
├── routing/card_expansion_page.dart           # Convert Page → PageRoute
├── data/local/database.dart                   # Migration v3: tmux columns
├── features/
│   ├── connections/
│   │   ├── models/saved_connection.dart       # Add tmuxEnabled, tmuxSessionName
│   │   ├── providers/connections_provider.dart # Connection limit check
│   │   └── presentation/
│   │       ├── screens/connections_list_screen.dart  # Navigator + limit UI
│   │       ├── widgets/connection_card.dart          # Navigator
│   │       └── widgets/connection_form_sheet.dart    # Mosh/Tmux options (premium-gated)
│   ├── terminal/
│   │   ├── providers/
│   │   │   └── terminal_session_provider.dart # Notification events + tmux auto-attach
│   │   └── presentation/
│   │       ├── screens/terminal_screen.dart   # Navigator
│   │       └── widgets/
│   │           ├── terminal_toolbar.dart      # Voice input gate
│   │           └── active_sessions_list.dart  # Navigator
│   └── settings/
│       └── presentation/
│           └── screens/settings_screen.dart   # Navigator + subscription + notification setup

apps/terminal_hime/pubspec.yaml               # +purchases_flutter, +flutter_local_notifications, -go_router
```

---

## Out of Scope

- Server-side receipt validation (RevenueCat handles this)
- Push notifications via APNs/FCM (local notifications only — iOS background limitation accepted)
- Promotional offers / coupon codes
- Analytics / conversion tracking
- Claude Code hook auto-deployment to remote servers
- Mosh native library compilation (covered by existing Makefile targets, separate build task)
