# CLAUDE.md

This file provides guidance to Claude Code (claude.ai/code) when working with code in this repository.

## Project Overview

**terminal_hime** is a mobile terminal emulator app using Ghostty (Zig) for terminal emulation, Flutter for the UI, and Riverpod for state management. Supports SSH (via dartssh2) and Mosh protocols. iOS-first, with Android support planned.

## Monorepo Structure

```
terminal_hime/
├── apps/terminal_hime/          # Flutter app (iOS & Android)
├── packages/
│   ├── ghostty/                 # App-facing Ghostty API (federated plugin)
│   ├── ghostty_platform_interface/  # Abstract platform contract
│   ├── ghostty_ios/             # iOS FFI implementation (dart:ffi → libghostty)
│   ├── ghostty_android/         # Android FFI implementation (skeleton)
│   ├── terminal_core/           # Terminal rendering (CustomPainter) & themes
│   ├── connection_manager/      # SSH/Mosh connection lifecycle (dartssh2)
│   └── mosh_client/             # Mosh FFI bindings (skeleton)
├── native/
│   ├── ghostty/                 # Build scripts for libghostty (.a/.so)
│   └── mosh/                    # Build scripts for mosh-client
├── third_party/                 # Git submodules (ghostty, mosh sources)
├── melos.yaml                   # Monorepo package management
├── pubspec.yaml                 # Dart pub workspace root
└── Makefile                     # Top-level build orchestration
```

## Build Commands

```bash
# Install dependencies (Dart workspace resolution)
dart pub get

# Run code generation (riverpod, freezed, drift, json_serializable)
cd apps/terminal_hime && dart run build_runner build --delete-conflicting-outputs

# Analyze all packages
dart analyze

# Format code
dart format .

# Run app on iOS simulator
cd apps/terminal_hime && flutter run -d iPhone

# Build native libraries (requires Ghostty/Mosh sources in third_party/)
make native-ios        # Builds libghostty.a + libmosh.a for iOS
make native-android    # Builds .so files for Android
```

### With Melos (optional, for per-package operations)

```bash
melos bootstrap        # Bootstrap all packages
melos run generate     # Run build_runner in all packages that need it
melos run analyze      # Analyze all packages
melos run test         # Run tests in all packages
```

## Architecture

### Ghostty Integration (Federated Plugin Pattern)

The Ghostty terminal engine is integrated as a Flutter federated plugin with 3 packages:

1. **ghostty** — App-facing API. Provides `GhosttyTerminal` class (create, write, resize, dispose, get screen state).
2. **ghostty_platform_interface** — Abstract `GhosttyPlatform` contract. Defines types: `TerminalCell`, `TerminalScreenState`, `GhosttyTerminalConfig`, `TerminalEvent`.
3. **ghostty_ios** / **ghostty_android** — Platform-specific FFI implementations. iOS uses `DynamicLibrary.process()` (static linking), Android uses `DynamicLibrary.open()`.

FFI bindings are generated with `ffigen` from C headers in `native/ghostty/include/`.

### Data Flow

```
SSH/Mosh → Connection.output (Stream<Uint8List>) → GhosttyTerminal.write()
    → libghostty-vt (VT parsing) → TerminalScreenState
    → TerminalPainter (CustomPainter) → Flutter Canvas
```

User input flows in reverse: keyboard → `Connection.send()` → remote shell.

### State Management (Riverpod + Code Generation)

All providers use `@riverpod` annotations with `build_runner`. Models use `@freezed`.

Key providers in `apps/terminal_hime/lib/features/`:
- `terminal/providers/` — Terminal session lifecycle, active tab
- `connections/providers/` — Saved connection CRUD
- `settings/providers/` — App preferences (font, theme, behavior)
- `keys/providers/` — SSH key management

### Feature-Based App Organization

Each feature under `apps/terminal_hime/lib/features/{name}/` has:
- `presentation/screens/` — Full-page route destinations
- `presentation/widgets/` — Reusable composable widgets
- `providers/` — Riverpod providers (with `.g.dart` generated files)
- `models/` — Freezed data models (with `.freezed.dart` and `.g.dart`)

Cross-cutting code lives in `lib/core/` (theme, constants, extensions) and `lib/data/` (repositories, Drift database).

### Routing

GoRouter configured in `apps/terminal_hime/lib/routing/app_router.dart`. Routes:
- `/connections` — Server list (home)
- `/terminal/:sessionId` — Active terminal session
- `/settings` — App preferences

## Key Technical Decisions

- **SSH**: dartssh2 (pure Dart) — no native compilation needed
- **Terminal parsing**: libghostty-vt via FFI — Ghostty's VT engine
- **Terminal rendering**: Flutter CustomPainter in `packages/terminal_core/`
- **Persistence**: Drift (SQLite) for connections, flutter_secure_storage for credentials
- **Mosh**: Cross-compiled native mosh-client library (follow Blink Shell's approach)
