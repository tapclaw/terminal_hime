# terminal_hime Relay Chat UI Design

> **Date**: 2026-04-07
> **Branch**: `hime`
> **Scope**: terminal_hime client-side. Chat UI for tabclaw structured message relay.
> **Server spec**: `tabclaw/docs/superpowers/specs/2026-04-07-tabclaw-structured-relay-design.md`
> **Reference**: Happy App (`/Users/shiro/tapClawAll/happy/packages/happy-app/`)

---

## 1. Problem Statement

tabclaw now relays Claude Code's structured session messages (text, tool calls, permissions, usage) via encrypted WebSocket. terminal_hime needs a client that:

1. Pairs with tabclaw via QR scan
2. Renders messages as a chat UI (not a terminal)
3. Handles permission approvals with granular options
4. Lets users send text prompts (with voice input, `@` file completion, `/` command completion)
5. Persists messages locally for offline viewing
6. Manages multiple sessions (SSH + Relay) in a unified list with visual distinction

---

## 2. Design System

### Theme Tokens (centralized, easy to change)

```dart
// lib/core/theme/app_tokens.dart

class AppTokens {
  // Colors — Light
  static const background = Color(0xFFFFFFFF);
  static const surface = Color(0xFFFAFAFA);
  static const border = Color(0xFFE5E5E5);
  static const textPrimary = Color(0xFF171717);
  static const textSecondary = Color(0xFF737373);
  static const accent = Color(0xFF2563EB);       // Blue — primary actions
  static const accentSoft = Color(0xFFEFF6FF);   // Blue tint — bubbles
  static const success = Color(0xFF16A34A);       // Allow
  static const danger = Color(0xFFDC2626);        // Deny
  static const warning = Color(0xFFF59E0B);       // Caution
  static const agentBubble = Color(0xFFF5F5F5);  // Claude messages
  static const userBubble = Color(0xFF2563EB);    // User messages

  // Colors — Dark
  static const backgroundDark = Color(0xFF0A0A0A);
  static const surfaceDark = Color(0xFF171717);
  static const borderDark = Color(0xFF2A2A2A);
  static const textPrimaryDark = Color(0xFFF5F5F5);
  static const textSecondaryDark = Color(0xFFA3A3A3);
  static const agentBubbleDark = Color(0xFF1C1C1E);
  static const userBubbleDark = Color(0xFF2563EB);

  // Typography
  static const fontFamily = '.SF Pro Text';       // iOS system
  static const monoFont = 'Menlo';
  static const headingXL = 28.0;                  // Screen titles
  static const headingL = 22.0;                   // Section headers
  static const headingM = 18.0;                   // Card titles
  static const bodyL = 16.0;                      // Primary text
  static const bodyM = 14.0;                      // Secondary text
  static const bodyS = 12.0;                      // Captions, badges
  static const codeSize = 13.0;                   // Code blocks

  // Spacing
  static const spaceXS = 4.0;
  static const spaceS = 8.0;
  static const spaceM = 12.0;
  static const spaceL = 16.0;
  static const spaceXL = 24.0;

  // Radius
  static const radiusS = 8.0;
  static const radiusM = 12.0;
  static const radiusL = 16.0;

  // Tool card accent colors
  static const toolRead = Color(0xFF3B82F6);      // Blue
  static const toolEdit = Color(0xFFF97316);       // Orange
  static const toolBash = Color(0xFF22C55E);       // Green
  static const toolWrite = Color(0xFF8B5CF6);      // Purple
  static const toolDefault = Color(0xFF6B7280);    // Gray
}
```

Both light and dark themes derive from these tokens. The app builds `ThemeData` from them (no `ColorScheme.fromSeed` — manual control).

---

## 3. Architecture

### Package Structure

```
packages/relay_client/              ← Pure Dart (rebuilt from previous, cleaned)
  lib/
    relay_client.dart               # Barrel export
    src/
      crypto.dart                   # X25519 + HKDF + XChaCha20 (reused)
      framing.dart                  # Encode/decode encrypted frames (message + ctrl channels)
      connection.dart               # RelayConnection (WS + state + reconnect)
      pairing.dart                  # QR parse + ECDH handshake
      types.dart                    # SessionEnvelope, SessionEvent (matches tabclaw)
  pubspec.yaml

apps/terminal_hime/lib/
  core/
    theme/
      app_tokens.dart               # Color/typography/spacing tokens
      app_theme.dart                # ThemeData builder from tokens

  features/relay/
    models/
      relay_message.dart            # @freezed message model for UI + DB
    providers/
      relay_provider.dart           # RelayConnection lifecycle
      relay_messages_provider.dart  # Message list + DB persistence
      relay_sessions_provider.dart  # Multi-session tracking
    presentation/
      screens/
        relay_scan_screen.dart      # QR camera scan
        relay_chat_screen.dart      # Chat main screen
      widgets/
        message_bubble.dart         # User/Claude text (Markdown)
        tool_card.dart              # Tool call + result card
        permission_bar.dart         # Bottom approval bar
        thinking_block.dart         # Collapsible thinking
        usage_badge.dart            # Token count
        chat_input.dart             # Text input + voice + autocomplete
        session_badge.dart          # SSH/Relay badge for connection list

  features/connections/             ← Modified
    presentation/
      screens/connections_list_screen.dart  # Add relay entries with badge
      widgets/connection_card.dart          # Badge overlay for type
```

### Database (Drift extension)

Add to existing `database.dart`:

```dart
class RelayMessages extends Table {
  TextColumn get id => text()();           // envelope.id (UUID)
  TextColumn get sessionId => text()();
  TextColumn get role => text()();         // user/agent/system
  TextColumn get eventType => text()();    // text/tool-call/etc
  TextColumn get payload => text()();      // JSON of full SessionEnvelope
  IntColumn get time => integer()();       // epoch ms
  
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

Schema migration: version 4 → 5.

---

## 4. relay_client Package (Rebuilt, Cleaned)

### What's kept from before
- `crypto.dart` — X25519 + HKDF + XChaCha20, unchanged
- QR pairing flow — ECDH handshake, hello/hello_ack
- WS connection + exponential backoff reconnect

### What's changed
- **No PTY anything** — no `ptyOutput` stream, no `sendPtyInput()`
- **`messages` stream** replaces `events` + `ptyOutput` — single `Stream<SessionEnvelope>`
- **`sendPermissionDecision()`** — expanded to support `allow-for-session`, `allow-all-edits`, `allowTools`
- **`sendUserPrompt(text)`** — new, sends a user prompt back to tabclaw
- **`sendFileAutocomplete(query)`** — new, requests file path completions

### RelayConnection API

```dart
class RelayConnection {
  // State
  Stream<RelayConnectionState> get stateStream;
  
  // Pairing
  Future<PairingResult> pair(QrData qrData);
  
  // Messages (inbound)
  Stream<SessionEnvelope> get messages;  // All structured messages
  
  // Actions (outbound)
  void sendPermissionDecision(String requestId, String decision, {List<String>? allowTools});
  void sendUserPrompt(String text);
  void sendFileAutocomplete(String query);
  
  // Lifecycle
  Future<void> disconnect();
  void dispose();
}
```

### types.dart

```dart
class SessionEnvelope {
  final String type;        // always 'session_message'
  final String sessionId;
  final String id;
  final int time;
  final String role;        // 'user' | 'agent' | 'system'
  final SessionEvent event;
}

sealed class SessionEvent {}
class TextEvent extends SessionEvent { final String text; }
class ThinkingEvent extends SessionEvent { final String text; }
class ToolCallEvent extends SessionEvent { final String callId, name; final dynamic input; }
class ToolResultEvent extends SessionEvent { final String callId, name, output; final String? error; }
class PermissionRequestEvent extends SessionEvent { final String requestId, toolName; final dynamic input; final String? cwd; }
class SessionStartEvent extends SessionEvent { final String agentType; final String? cwd, model; }
class SessionEndEvent extends SessionEvent { final String? reason; }
class SummaryEvent extends SessionEvent { final String text, leafUuid; }
class UsageEvent extends SessionEvent { final int inputTokens, outputTokens; final String? model; }
// etc.
```

---

## 5. UI Components

### RelayChatScreen

Full-screen chat. `ListView.builder` with inverted scroll (newest at bottom). Each item rendered by event type:

| Event Type | Widget | Description |
|---|---|---|
| `text` (role=user) | `MessageBubble` right-aligned, accent color | User's prompt |
| `text` (role=agent) | `MessageBubble` left-aligned, surface color | Claude's response (Markdown) |
| `thinking` | `ThinkingBlock` | Collapsed by default, tap to expand |
| `tool-call` | `ToolCard` | Tool name + input preview, colored left bar |
| `tool-result` | Merged into `ToolCard` | Expands the matching tool-call card with output |
| `permission-request` | `PermissionBar` (bottom sticky) | Slides up, stays until responded |
| `usage` | `UsageBadge` inline | Small "1.2k / 450 tokens" badge |
| `session-start` | System divider | "Session started" with timestamp |
| `session-end` | System divider | "Session ended" |
| `summary` | Collapsed system card | "Summary: ..." |

### MessageBubble

- User: right-aligned, `userBubble` color, white text, `radiusL`
- Agent: left-aligned, `agentBubble` color, primary text, `radiusL`
- Content: `flutter_markdown` with code syntax highlighting
- No avatar (clean, minimal)
- Max width: 85% of screen

### ToolCard

```
┌─ ── ── ── ── ── ── ── ── ── ──┐
│▎ Read  /src/auth/login.ts      │
│  ──────────────────────────     │
│  152 lines                  ▾  │
└─ ── ── ── ── ── ── ── ── ── ──┘
```

- Left colored bar (2px): Read=blue, Edit=orange, Bash=green, Write=purple
- Tool name bold, file path / command as subtitle
- Tap to expand: shows full input/output with code formatting
- `tool-result` updates the matching card (by `callId`) to show output section

### PermissionBar

Fixed at bottom (above ChatInput). Slides in when `permission-request` arrives:

```
┌────────────────────────────────────────┐
│ Claude wants to use: Bash              │
│ npm install express                    │
│                                        │
│ [Deny] [Allow] [Session] [All Edits]  │
└────────────────────────────────────────┘
```

- `Deny` — red outline
- `Allow` — accent filled
- `Session` — "Allow for Session" — accent outline
- `All Edits` — "Allow All Edits" — accent outline
- Dismissed after tap (slide out)
- Multiple pending: show first, queue rest

### ThinkingBlock

Collapsed: `"💭 Thinking..."` (one line, tap to expand)
Expanded: gray background, italic text, full content

### ChatInput

- Text field with rounded border (not Material `TextField` decoration)
- Send button (arrow icon) on right
- Mic button (voice input — reuse existing `VoiceInputSheet`)
- `@` triggers file path autocomplete popup
- `/` triggers command autocomplete popup (local, hardcoded list)
- Placeholder: "Send a message to Claude..."

### Autocomplete

**`@` File paths**: On typing `@`, send `file-autocomplete` request via relay. Show popup above input with file results. Debounced 300ms.

**`/` Commands**: Local list, no network. Show popup above input.

```
Commands: /help /clear /compact /config /cost /doctor /init
          /login /logout /mcp /memory /model /review /vim
```

---

## 6. Session Management

### Unified Connection List

The existing `ConnectionsListScreen` shows SSH connections. Now it also shows active relay sessions. Each entry has a **badge** indicating type:

- SSH entries: `🔗 SSH` badge (existing icon, no change)
- Relay entries: `📡 Relay` badge (new, distinct color)

Relay sessions come from `RelaySessions` Drift table. They appear in the same list, sorted by `lastActivity`.

### Multi-Session Support

- `relay_sessions_provider` tracks all relay sessions
- Each session has its own message stream from `RelayConnection`
- User can switch between sessions (tap in list → opens that session's chat)
- tabclaw sends messages tagged with `sessionId` — client routes to correct session

### Relay Entry in List

```
┌──────────────────────────────────────┐
│ 📡 Claude Session                    │
│    ~/projects/my-app  ·  2 min ago   │
│    "Fixed the login bug..."          │
└──────────────────────────────────────┘
```

- Badge: colored "Relay" pill
- Label: working directory path
- Subtitle: last message preview
- Tap: opens RelayChatScreen for that session

---

## 7. Voice Input

Reuse existing `VoiceInputSheet` from `features/voice_input/`. The chat input's mic button opens the same voice sheet. Transcribed text goes into the input field, user confirms and sends.

No changes to the voice input implementation.

---

## 8. Message Persistence

### Drift Tables

Two new tables: `RelayMessages` + `RelaySessions` (see § 3).

### Write Path

`relay_messages_provider` listens to `RelayConnection.messages` stream. For each `SessionEnvelope`:
1. Check if `id` already in local DB (dedup)
2. Insert into `RelayMessages` table
3. Update `RelaySessions.lastActivity`
4. Add to in-memory list (for UI)

### Read Path

On app start / session open:
1. Query `RelayMessages` by `sessionId`, ordered by `time`
2. Load into in-memory list
3. New messages from stream append to list

### Cleanup

Messages older than 30 days auto-deleted on app start.

---

## 9. Data Flow

### Inbound (tabclaw → phone)

```
Relay WS (encrypted) → RelayConnection.messages stream
  → relay_messages_provider
    → Insert into Drift DB
    → Update in-memory list
    → ListView rebuilds (Riverpod watch)
```

### Outbound (phone → tabclaw)

```
User types + sends → sendUserPrompt(text)
  → encodeFrame(message envelope, p2d key) → WS → relay → tabclaw

Permission tap → sendPermissionDecision(requestId, decision, allowTools)
  → encodeFrame → WS → relay → tabclaw → PermissionQueue.decide()

@ autocomplete → sendFileAutocomplete(query)
  → encodeFrame → WS → relay → tabclaw → fs.readdir → response
```

---

## 10. New Dependencies

### packages/relay_client/pubspec.yaml
```yaml
dependencies:
  cryptography: ^2.7.0
  web_socket_channel: ^3.0.0
```

### apps/terminal_hime/pubspec.yaml (additions)
```yaml
dependencies:
  relay_client:
    path: ../../packages/relay_client
  mobile_scanner: ^6.0.0         # QR scan
  flutter_markdown: ^0.7.0       # Markdown rendering
  flutter_highlight: ^0.7.0      # Code syntax highlighting (optional)
```

---

## 11. Modifications to Existing Code

| File | Change |
|---|---|
| `data/local/database.dart` | Add `RelayMessages` + `RelaySessions` tables, migration v5 |
| `features/connections/presentation/screens/connections_list_screen.dart` | Add relay entries to list, badge overlay |
| `features/connections/presentation/widgets/connection_card.dart` | Add session type badge |
| `main.dart` | No change needed |
| `pubspec.yaml` (root) | Add `relay_client` to workspace |

---

## 12. Milestones

| # | Milestone | Complexity |
|---|---|---|
| M1 | `relay_client` package: crypto + types + framing + connection + pairing | Medium |
| M2 | Design system: `app_tokens.dart` + `app_theme.dart` + apply to app | Low |
| M3 | DB: new tables + migration + repository | Low |
| M4 | Providers: relay connection + messages + sessions | Medium |
| M5 | RelayScanScreen (QR scan → pair) | Low |
| M6 | RelayChatScreen + MessageBubble + ToolCard + ThinkingBlock + UsageBadge | High |
| M7 | PermissionBar (bottom sticky, 4 buttons, slide animation) | Medium |
| M8 | ChatInput + voice input integration | Medium |
| M9 | `@` file autocomplete + `/` command autocomplete | Medium |
| M10 | Session management: list integration + badges + multi-session | Medium |
| M11 | Message persistence (write + read + cleanup) | Low |

---

## 13. Out of Scope

1. Local/Remote mode switching (both sides can operate simultaneously)
2. Remote session spawn (Phase 2, like Happy's daemon)
3. Push notifications (iOS background, Phase 2)
4. File diff viewer (show Edit diffs inline, Phase 2)
5. Image rendering in messages (Kitty graphics, Phase 2)
