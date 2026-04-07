# terminal_hime Relay Chat UI Implementation Plan

> **For agentic workers:** REQUIRED SUB-SKILL: Use superpowers:subagent-driven-development (recommended) or superpowers:executing-plans to implement this plan task-by-task. Steps use checkbox (`- [ ]`) syntax for tracking.

**Goal:** Add a chat-style mobile UI to terminal_hime that displays Claude Code's structured messages (text, tool calls, permissions) from tabclaw's encrypted relay, with voice input, autocomplete, message persistence, and multi-session management.

**Architecture:** A new `packages/relay_client/` pure Dart package handles encryption (X25519 + XChaCha20-Poly1305), WebSocket framing, QR pairing, and message streaming. The app gets a `features/relay/` feature with Riverpod providers, Drift persistence, and clean modern UI widgets (message bubbles, tool cards, permission bar). A design system (`app_tokens.dart`) centralizes all colors, typography, and spacing.

**Tech Stack:** Dart 3.9+, Flutter, Riverpod + codegen, Drift (SQLite), `cryptography` (X25519/HKDF/ChaCha20), `web_socket_channel` (WebSocket), `mobile_scanner` (QR), `flutter_markdown` (Markdown rendering), freezed (models).

**Spec:** `docs/superpowers/specs/2026-04-07-relay-chat-ui-design.md`

**Repo:** `/Users/shiro/tapClawAll/terminal_hime` on branch `hime`

---

## Task 0: Scaffold relay_client Package + Install App Dependencies (M1)

**Files:**
- Create: `packages/relay_client/pubspec.yaml`
- Create: `packages/relay_client/lib/relay_client.dart`
- Modify: `pubspec.yaml` (root workspace)
- Modify: `apps/terminal_hime/pubspec.yaml`

- [ ] **Step 1: Create relay_client package**

Create `packages/relay_client/pubspec.yaml`:
```yaml
name: relay_client
description: Dart client for tabclaw encrypted relay protocol
version: 0.1.0
publish_to: none

environment:
  sdk: ^3.9.2

resolution: workspace

dependencies:
  cryptography: ^2.7.0
  web_socket_channel: ^3.0.0

dev_dependencies:
  test: ^1.25.0
```

Create `packages/relay_client/lib/relay_client.dart`:
```dart
export 'src/types.dart';
export 'src/crypto.dart' show generateX25519KeyPair, computeSharedSecret, deriveDirectionalKeys, computeFingerprint, RelayKeyPair, DerivedKeys;
export 'src/framing.dart';
export 'src/connection.dart';
export 'src/pairing.dart';
```

- [ ] **Step 2: Add to root workspace and app deps**

Add `- packages/relay_client` to root `pubspec.yaml` workspace list.

Add to `apps/terminal_hime/pubspec.yaml` dependencies:
```yaml
  relay_client:
    path: ../../packages/relay_client
  mobile_scanner: ^6.0.0
  flutter_markdown: ^0.7.4
```

- [ ] **Step 3: Resolve**
```bash
cd /Users/shiro/tapClawAll/terminal_hime && dart pub get
```

- [ ] **Step 4: Commit**
```bash
git add packages/relay_client/pubspec.yaml packages/relay_client/lib/relay_client.dart pubspec.yaml apps/terminal_hime/pubspec.yaml
git commit -m "chore: scaffold relay_client package + add app deps"
```

---

## Task 1: relay_client — Types + Crypto + Framing (M1)

**Files:**
- Create: `packages/relay_client/lib/src/types.dart`
- Create: `packages/relay_client/lib/src/crypto.dart`
- Create: `packages/relay_client/lib/src/framing.dart`
- Test: `packages/relay_client/test/crypto_test.dart`
- Test: `packages/relay_client/test/framing_test.dart`

- [ ] **Step 1: Create types.dart**

The `SessionEnvelope` and `SessionEvent` types, matching tabclaw's `src/scanner/types.ts` exactly:

```dart
// packages/relay_client/lib/src/types.dart

class SessionEnvelope {
  const SessionEnvelope({required this.type, required this.sessionId, required this.id, required this.time, required this.role, required this.event});
  final String type; // always 'session_message'
  final String sessionId;
  final String id;
  final int time;
  final String role; // 'user' | 'agent' | 'system'
  final Map<String, dynamic> event; // { type: 'text', text: '...' } etc.

  String get eventType => event['type'] as String? ?? '';

  factory SessionEnvelope.fromJson(Map<String, dynamic> json) => SessionEnvelope(
    type: json['type'] as String? ?? 'session_message',
    sessionId: json['sessionId'] as String? ?? '',
    id: json['id'] as String? ?? '',
    time: json['time'] as int? ?? 0,
    role: json['role'] as String? ?? 'system',
    event: json['event'] as Map<String, dynamic>? ?? {},
  );

  Map<String, dynamic> toJson() => {'type': type, 'sessionId': sessionId, 'id': id, 'time': time, 'role': role, 'event': event};
}

class RelayEnvelope {
  const RelayEnvelope({required this.v, required this.type, required this.from, required this.seq, required this.nonce, required this.ct});
  final int v;
  final String type; // 'ctrl' | 'data'
  final String from; // 'daemon' | 'phone'
  final int seq;
  final String nonce; // base64, '' for unencrypted
  final String ct; // base64

  factory RelayEnvelope.fromJson(Map<String, dynamic> json) => RelayEnvelope(
    v: json['v'] as int? ?? 1, type: json['type'] as String? ?? 'data',
    from: json['from'] as String? ?? 'daemon', seq: json['seq'] as int? ?? 0,
    nonce: json['nonce'] as String? ?? '', ct: json['ct'] as String? ?? '',
  );

  Map<String, dynamic> toJson() => {'v': v, 'type': type, 'from': from, 'seq': seq, 'nonce': nonce, 'ct': ct};
}
```

- [ ] **Step 2: Create crypto.dart**

X25519 + HKDF + XChaCha20-Poly1305 using `cryptography` package. Same as the previous relay_client implementation — `generateX25519KeyPair`, `computeSharedSecret`, `deriveDirectionalKeys`, `computeFingerprint`, `xchacha20Encrypt`, `xchacha20Decrypt`. Include `HChaCha20` implementation (~40 lines) since `cryptography` doesn't have XChaCha20 natively.

- [ ] **Step 3: Create framing.dart**

Encode/decode with AEAD. Two channels: `message` (carries `SessionEnvelope`) and `ctrl` (hello/hello_ack/ping/pong).

```dart
// Key functions:
Future<RelayEnvelope> encodeFrame({required Map<String, dynamic> inner, required Uint8List? key, required String from, required int seq});
Future<Map<String, dynamic>> decodeFrame({required RelayEnvelope envelope, required Uint8List? key});
String buildAad(int v, String type, String from, int seq);
```

- [ ] **Step 4: Write tests + run**
```bash
cd /Users/shiro/tapClawAll/terminal_hime/packages/relay_client && dart test
```

- [ ] **Step 5: Commit**
```bash
git add packages/relay_client/ && git commit -m "feat(relay_client): add types, crypto, and framing"
```

---

## Task 2: relay_client — Connection + Pairing (M1)

**Files:**
- Create: `packages/relay_client/lib/src/connection.dart`
- Create: `packages/relay_client/lib/src/pairing.dart`
- Test: `packages/relay_client/test/pairing_test.dart`

- [ ] **Step 1: Create pairing.dart**

`QrData` class (parse from JSON string), `initiatePairing()` function that connects WS, sends hello, returns channel + keys.

- [ ] **Step 2: Create connection.dart**

`RelayConnection` class:
```dart
class RelayConnection {
  RelayConnection({RelayLogger? logger});

  RelayConnectionState get state;
  Stream<RelayConnectionState> get stateStream;
  Stream<SessionEnvelope> get messages;   // Decrypted structured messages

  Future<PairingResult> pair(QrData qrData);
  Future<void> connect(SavedPairingInfo info);

  void sendPermissionDecision(String requestId, String decision, {List<String>? allowTools});
  void sendUserPrompt(String text);

  Future<void> disconnect();
  void dispose();
}
```

Key: `messages` stream emits `SessionEnvelope` directly (decrypted + parsed from `message` channel frames). No PTY stream.

- [ ] **Step 3: Write pairing test + run**
- [ ] **Step 4: Update barrel export**
- [ ] **Step 5: Commit**
```bash
git add packages/relay_client/ && git commit -m "feat(relay_client): add RelayConnection and QR pairing"
```

---

## Task 3: Design System (M2)

**Files:**
- Create: `apps/terminal_hime/lib/core/theme/app_tokens.dart`
- Create: `apps/terminal_hime/lib/core/theme/app_theme.dart`
- Modify: `apps/terminal_hime/lib/app.dart`

- [ ] **Step 1: Create app_tokens.dart**

All design tokens as static constants (colors, typography sizes, spacing, radius, tool accent colors) for both light and dark modes. Exactly as defined in the spec § 2.

- [ ] **Step 2: Create app_theme.dart**

```dart
import 'package:flutter/material.dart';
import 'app_tokens.dart';

class AppTheme {
  static ThemeData light() => ThemeData(
    brightness: Brightness.light,
    scaffoldBackgroundColor: AppTokens.background,
    colorScheme: const ColorScheme.light(
      primary: AppTokens.accent,
      surface: AppTokens.surface,
      error: AppTokens.danger,
    ),
    appBarTheme: const AppBarTheme(
      backgroundColor: AppTokens.background,
      foregroundColor: AppTokens.textPrimary,
      elevation: 0,
      scrolledUnderElevation: 0.5,
    ),
    cardTheme: CardThemeData(
      color: AppTokens.surface,
      elevation: 0,
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(AppTokens.radiusM),
        side: const BorderSide(color: AppTokens.border, width: 0.5),
      ),
    ),
    dividerColor: AppTokens.border,
    useMaterial3: true,
  );

  static ThemeData dark() => ThemeData(
    brightness: Brightness.dark,
    scaffoldBackgroundColor: AppTokens.backgroundDark,
    colorScheme: const ColorScheme.dark(
      primary: AppTokens.accent,
      surface: AppTokens.surfaceDark,
      error: AppTokens.danger,
    ),
    appBarTheme: const AppBarTheme(
      backgroundColor: AppTokens.backgroundDark,
      foregroundColor: AppTokens.textPrimaryDark,
      elevation: 0,
      scrolledUnderElevation: 0.5,
    ),
    cardTheme: CardThemeData(
      color: AppTokens.surfaceDark,
      elevation: 0,
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(AppTokens.radiusM),
        side: const BorderSide(color: AppTokens.borderDark, width: 0.5),
      ),
    ),
    dividerColor: AppTokens.borderDark,
    useMaterial3: true,
  );
}
```

- [ ] **Step 3: Update app.dart to use AppTheme**

Replace the hardcoded `ThemeData(colorScheme: ColorScheme.fromSeed(...))` with `AppTheme.dark()`.

- [ ] **Step 4: Commit**
```bash
git add apps/terminal_hime/lib/core/theme/ apps/terminal_hime/lib/app.dart
git commit -m "feat: add design system tokens and theme"
```

---

## Task 4: Database Tables + Migration (M3)

**Files:**
- Modify: `apps/terminal_hime/lib/data/local/database.dart`

- [ ] **Step 1: Add RelayMessages + RelaySessions tables**

Add to `database.dart`:
```dart
class RelayMessages extends Table {
  TextColumn get id => text()();
  TextColumn get sessionId => text()();
  TextColumn get role => text()();
  TextColumn get eventType => text()();
  TextColumn get payload => text()();  // Full SessionEnvelope JSON
  IntColumn get time => integer()();

  @override
  Set<Column> get primaryKey => {id};
}

class RelaySessions extends Table {
  TextColumn get sessionId => text()();
  TextColumn get relayUrl => text()();
  TextColumn get label => text().withDefault(const Constant(''))();
  TextColumn get status => text().withDefault(const Constant('active'))();
  DateTimeColumn get lastActivity => dateTime().nullable()();
  DateTimeColumn get createdAt => dateTime().withDefault(currentDateAndTime)();

  @override
  Set<Column> get primaryKey => {sessionId};
}
```

Add both to `@DriftDatabase(tables: [...])`. Bump `schemaVersion` to 4. Add migration:
```dart
if (from < 4) {
  await m.createTable(relayMessages);
  await m.createTable(relaySessions);
}
```

- [ ] **Step 2: Run build_runner**
```bash
cd /Users/shiro/tapClawAll/terminal_hime/apps/terminal_hime && dart run build_runner build --delete-conflicting-outputs
```

- [ ] **Step 3: Commit**
```bash
git add apps/terminal_hime/lib/data/
git commit -m "feat(db): add RelayMessages + RelaySessions tables (migration v4)"
```

---

## Task 5: Relay Models + Providers (M4)

**Files:**
- Create: `apps/terminal_hime/lib/features/relay/models/relay_message.dart`
- Create: `apps/terminal_hime/lib/features/relay/providers/relay_provider.dart`
- Create: `apps/terminal_hime/lib/features/relay/providers/relay_messages_provider.dart`
- Create: `apps/terminal_hime/lib/features/relay/providers/relay_sessions_provider.dart`

- [ ] **Step 1: Create relay_message.dart**

```dart
import 'package:freezed_annotation/freezed_annotation.dart';

part 'relay_message.freezed.dart';
part 'relay_message.g.dart';

@freezed
abstract class RelayMessage with _$RelayMessage {
  const factory RelayMessage({
    required String id,
    required String sessionId,
    required String role,
    required String eventType,
    required Map<String, dynamic> event,
    required int time,
  }) = _RelayMessage;

  factory RelayMessage.fromJson(Map<String, dynamic> json) => _$RelayMessageFromJson(json);
}

enum RelaySessionStatus { scanning, pairing, connected, reconnecting, disconnected, error }
```

- [ ] **Step 2: Create relay_provider.dart**

Manages `RelayConnection` lifecycle. Key methods: `startPairing(qrJson)`, `sendPermission(...)`, `sendPrompt(text)`, `disconnect()`. Exposes `connectionState` stream.

- [ ] **Step 3: Create relay_messages_provider.dart**

Listens to `RelayConnection.messages` stream. For each `SessionEnvelope`:
- Convert to `RelayMessage`
- Insert into Drift DB (dedup by id)
- Add to in-memory list
- If `permission-request`, add to pending permissions list

Exposes: `List<RelayMessage>` for a given sessionId, and `List<RelayMessage>` for pending permissions.

- [ ] **Step 4: Create relay_sessions_provider.dart**

Tracks relay sessions in Drift. Exposes `List<RelaySessionData>` for the connection list.

- [ ] **Step 5: Run build_runner + commit**
```bash
cd /Users/shiro/tapClawAll/terminal_hime/apps/terminal_hime && dart run build_runner build --delete-conflicting-outputs
git add apps/terminal_hime/lib/features/relay/
git commit -m "feat(relay): add models and Riverpod providers"
```

---

## Task 6: RelayScanScreen (M5)

**Files:**
- Create: `apps/terminal_hime/lib/features/relay/presentation/screens/relay_scan_screen.dart`

- [ ] **Step 1: Create scan screen**

Camera QR scanner using `mobile_scanner`. On detect: parse QR JSON → call `relay_provider.startPairing()` → on success navigate to `RelayChatScreen`. Show spinner during pairing. Show error + retry on failure.

- [ ] **Step 2: Commit**
```bash
git add apps/terminal_hime/lib/features/relay/presentation/
git commit -m "feat(relay): add QR scan screen"
```

---

## Task 7: Chat UI Widgets (M6)

**Files:**
- Create: `apps/terminal_hime/lib/features/relay/presentation/widgets/message_bubble.dart`
- Create: `apps/terminal_hime/lib/features/relay/presentation/widgets/tool_card.dart`
- Create: `apps/terminal_hime/lib/features/relay/presentation/widgets/thinking_block.dart`
- Create: `apps/terminal_hime/lib/features/relay/presentation/widgets/usage_badge.dart`

- [ ] **Step 1: Create message_bubble.dart**

User messages: right-aligned, accent background, white text, `radiusL`.
Agent messages: left-aligned, surface background, primary text, `radiusL`.
Content rendered with `flutter_markdown`. Max width 85%.

- [ ] **Step 2: Create tool_card.dart**

Compact card with colored left bar (Read=blue, Edit=orange, Bash=green, Write=purple). Tool name bold, file/command as subtitle. Tap to expand showing input/output with code formatting. Match `tool-result` to `tool-call` by `callId`.

- [ ] **Step 3: Create thinking_block.dart**

Collapsed: "💭 Thinking..." one line. Tap to expand with full text in italic gray.

- [ ] **Step 4: Create usage_badge.dart**

Small inline badge: "1.2k in / 450 out" with model name.

- [ ] **Step 5: Commit**
```bash
git add apps/terminal_hime/lib/features/relay/presentation/widgets/
git commit -m "feat(relay): add chat widgets (bubble, tool card, thinking, usage)"
```

---

## Task 8: RelayChatScreen (M6)

**Files:**
- Create: `apps/terminal_hime/lib/features/relay/presentation/screens/relay_chat_screen.dart`

- [ ] **Step 1: Create chat screen**

`ListView.builder` with inverted scroll. Each item dispatched by `eventType`:
- `text` (user) → `MessageBubble` right
- `text` (agent) → `MessageBubble` left
- `thinking` → `ThinkingBlock`
- `tool-call` → `ToolCard`
- `tool-result` → merged into existing `ToolCard` by `callId`
- `permission-request` → handled by PermissionBar (Task 9)
- `usage` → `UsageBadge`
- `session-start/end` → system divider
- `summary` → collapsed system card

AppBar shows session info + connection status.

- [ ] **Step 2: Commit**
```bash
git add apps/terminal_hime/lib/features/relay/presentation/screens/relay_chat_screen.dart
git commit -m "feat(relay): add chat screen with message rendering"
```

---

## Task 9: PermissionBar (M7)

**Files:**
- Create: `apps/terminal_hime/lib/features/relay/presentation/widgets/permission_bar.dart`

- [ ] **Step 1: Create permission_bar.dart**

Bottom sticky bar. Shows tool name + input preview. Four buttons:
- `Deny` — red outline
- `Allow` — accent filled
- `Session` — accent outline ("Allow for Session")
- `All Edits` — accent outline ("Allow All Edits")

Slides in when permission-request arrives, slides out after tap. Multiple pending: show first, queue rest.

Calls `relay_provider.sendPermissionDecision(requestId, decision, allowTools)`.

- [ ] **Step 2: Wire into RelayChatScreen**

Add `PermissionBar` at bottom of chat screen, conditionally shown when pending permissions exist.

- [ ] **Step 3: Commit**
```bash
git add apps/terminal_hime/lib/features/relay/presentation/
git commit -m "feat(relay): add permission bar with Allow/Deny/Session/AllEdits"
```

---

## Task 10: ChatInput + Voice (M8)

**Files:**
- Create: `apps/terminal_hime/lib/features/relay/presentation/widgets/chat_input.dart`

- [ ] **Step 1: Create chat_input.dart**

Text field with rounded border (custom, not Material InputDecoration). Send button (arrow) on right. Mic button opens `showVoiceInputSheet()` from existing voice input feature. Transcribed text goes into field.

On send: calls `relay_provider.sendUserPrompt(text)`.

Placeholder: "Send a message to Claude..."

- [ ] **Step 2: Wire into RelayChatScreen**

Add `ChatInput` at very bottom of chat screen (below PermissionBar if present).

- [ ] **Step 3: Commit**
```bash
git add apps/terminal_hime/lib/features/relay/presentation/
git commit -m "feat(relay): add chat input with voice support"
```

---

## Task 11: Autocomplete (M9)

**Files:**
- Modify: `apps/terminal_hime/lib/features/relay/presentation/widgets/chat_input.dart`

- [ ] **Step 1: Add `/` command autocomplete**

Hardcoded list of Claude Code commands. When input starts with `/`, show popup above input with matching commands. Tap to complete.

```dart
const claudeCommands = [
  '/help', '/clear', '/compact', '/config', '/cost', '/doctor',
  '/init', '/login', '/logout', '/mcp', '/memory', '/model',
  '/review', '/terminal-setup', '/vim',
];
```

- [ ] **Step 2: Add `@` file autocomplete**

When input contains `@`, send `file-autocomplete` request via relay (debounced 300ms). Show popup with results. Tap to insert path.

`RelayConnection` needs a `sendFileAutocomplete(query)` method → sends a message frame with type `file-autocomplete-request`.

- [ ] **Step 3: Commit**
```bash
git add apps/terminal_hime/lib/features/relay/ packages/relay_client/
git commit -m "feat(relay): add / command and @ file autocomplete"
```

---

## Task 12: Session Management + Connection List (M10)

**Files:**
- Modify: `apps/terminal_hime/lib/features/connections/presentation/screens/connections_list_screen.dart`
- Modify: `apps/terminal_hime/lib/features/connections/presentation/widgets/connection_card.dart`
- Create: `apps/terminal_hime/lib/features/relay/presentation/widgets/session_badge.dart`

- [ ] **Step 1: Create session_badge.dart**

Small pill badge: "SSH" (gray) or "Relay" (accent blue). Used as overlay on connection cards.

```dart
class SessionBadge extends StatelessWidget {
  const SessionBadge({super.key, required this.label, required this.color});
  final String label;
  final Color color;
  // Renders: small pill with colored background + white text
}
```

- [ ] **Step 2: Add relay sessions to connection list**

Read `connections_list_screen.dart`. Add a section or intersperse relay sessions from `relay_sessions_provider`. Each relay entry shows: badge "📡 Relay", label (cwd), last message preview, last activity time. Tap → opens `RelayChatScreen` for that session.

- [ ] **Step 3: Update connection_card with badge**

Add `SessionBadge` overlay to existing connection cards (SSH shows "🔗 SSH" badge).

- [ ] **Step 4: Add relay scan entry button**

Add a button/FAB to navigate to `RelayScanScreen` for new relay connections (separate from SSH "+" button).

- [ ] **Step 5: Commit**
```bash
git add apps/terminal_hime/lib/features/
git commit -m "feat: unified session list with SSH/Relay badges"
```

---

## Task 13: Message Persistence (M11)

**Files:**
- Modify: `apps/terminal_hime/lib/features/relay/providers/relay_messages_provider.dart`

- [ ] **Step 1: Add Drift write path**

In `relay_messages_provider`, when a new `SessionEnvelope` arrives:
1. Check `id` not already in DB
2. Insert into `RelayMessages` table
3. Update `RelaySessions.lastActivity`

- [ ] **Step 2: Add Drift read path**

On session open: query `RelayMessages` by sessionId, ordered by time. Load into in-memory list. New messages from stream append.

- [ ] **Step 3: Add cleanup**

On app start: delete messages older than 30 days.

- [ ] **Step 4: Commit**
```bash
git add apps/terminal_hime/lib/features/relay/providers/
git commit -m "feat(relay): persist messages to Drift DB + 30-day cleanup"
```

---

## Task 14: Build + Verify (Final)

- [ ] **Step 1: Run code generation**
```bash
cd /Users/shiro/tapClawAll/terminal_hime/apps/terminal_hime && dart run build_runner build --delete-conflicting-outputs
```

- [ ] **Step 2: Analyze**
```bash
cd /Users/shiro/tapClawAll/terminal_hime && dart analyze
```

- [ ] **Step 3: Run relay_client tests**
```bash
cd /Users/shiro/tapClawAll/terminal_hime/packages/relay_client && dart test
```

- [ ] **Step 4: Build iOS**
```bash
cd /Users/shiro/tapClawAll/terminal_hime/apps/terminal_hime && flutter build ios --no-codesign
```

- [ ] **Step 5: Commit fixes**
```bash
git add -A && git commit -m "chore: fix build issues and run codegen"
```
