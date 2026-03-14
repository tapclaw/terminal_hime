import 'dart:async';
import 'dart:convert';
import 'dart:math';
import 'dart:typed_data';

import 'package:flutter/widgets.dart' hide ConnectionState;
import 'package:connection_manager/connection_manager.dart';
import 'package:ghostty_platform_interface/ghostty_platform_interface.dart';
import 'package:riverpod_annotation/riverpod_annotation.dart';

import '../../../core/services/notification_service.dart';
import '../../../features/connections/providers/connections_provider.dart';
import '../../../features/keys/providers/keys_provider.dart';
import '../../../features/settings/providers/settings_provider.dart';
import '../../subscription/providers/subscription_provider.dart';
import '../models/terminal_session_state.dart';
import 'active_sessions_provider.dart';
import 'terminal_provider.dart';
import 'visible_session_provider.dart';

part 'terminal_session_provider.g.dart';

/// Maximum number of automatic reconnect attempts before giving up.
const _maxReconnectAttempts = 10;

/// Maximum backoff delay in seconds.
const _maxBackoffSeconds = 30;

@Riverpod(keepAlive: true)
class TerminalSession extends _$TerminalSession {
  SshConnection? _sshConnection;
  StreamSubscription<Uint8List>? _outputSubscription;
  StreamSubscription<TerminalEvent>? _eventSubscription;
  bool _terminalCreated = false;
  late String _sessionId;
  String? _connectionId;

  // Reconnection state
  ConnectionConfig? _cachedConfig;
  Timer? _reconnectTimer;
  int _reconnectAttempt = 0;
  bool _userDisconnected = false;

  // Tmux state (cached from saved connection)
  bool _tmuxEnabled = false;
  String _tmuxSessionName = 'terminal_hime';

  @override
  TerminalSessionState build(String sessionId) {
    _sessionId = sessionId;
    ref.onDispose(_cleanup);
    Future.microtask(_connect);
    return const TerminalSessionState(status: SessionStatus.initializing);
  }

  Future<void> _connect() async {
    try {
      state = state.copyWith(
        status: SessionStatus.connecting,
        errorMessage: null,
      );

      // 1. Resolve connectionId from active sessions
      _connectionId ??=
          ref
              .read(activeSessionsProvider.notifier)
              .connectionIdForSession(_sessionId) ??
          _sessionId;

      // 2. Load saved connection
      final repo = ref.read(connectionsRepositoryProvider);
      final saved = await repo.getById(_connectionId!);
      if (saved == null) {
        state = state.copyWith(
          status: SessionStatus.error,
          errorMessage: 'Connection not found',
        );
        return;
      }

      // 2. Build and cache ConnectionConfig; cache tmux settings
      final keysRepo = ref.read(keysRepositoryProvider);
      _cachedConfig = await repo.toConnectionConfig(
        saved,
        privateKeyPemResolver: keysRepo.getPrivateKeyPem,
      );
      _tmuxEnabled = saved.tmuxEnabled;
      _tmuxSessionName =
          saved.tmuxSessionName.isNotEmpty
              ? saved.tmuxSessionName
              : 'terminal_hime';

      // 3. Create terminal emulator (only on first connect)
      final terminalNotifier = ref.read(
        terminalNotifierProvider(_sessionId).notifier,
      );
      if (!_terminalCreated) {
        final theme = ref.read(terminalThemeProvider);
        final terminal = terminalNotifier.createTerminal(
          defaultFg: theme.foreground.toARGB32(),
          defaultBg: theme.background.toARGB32(),
        );
        _terminalCreated = true;

        // Listen for terminal events (title changes, notifications, etc.)
        _eventSubscription = terminal.events.listen((event) {
          switch (event) {
            case TerminalTitleChangeEvent(:final title):
              state = state.copyWith(title: title);
            case TerminalBellEvent():
              break;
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
            default:
              break;
          }
        });
      }

      // 4. Establish SSH connection
      await _connectSsh(terminalNotifier);

      // 4a. Auto-attach tmux if enabled
      if (_tmuxEnabled) {
        // tmux new -As creates a new session or attaches to existing
        sendInput('tmux new -As $_tmuxSessionName\n');
      }

      // 5. Update last connected timestamp
      await repo.updateLastConnected(_connectionId!);

      _reconnectAttempt = 0;
      state = state.copyWith(
        status: SessionStatus.connected,
        reconnectAttempt: 0,
        errorMessage: null,
      );
    } catch (e) {
      state = state.copyWith(
        status: SessionStatus.error,
        errorMessage: e.toString(),
      );
    }
  }

  /// Create SSH connection and pipe output to terminal.
  Future<void> _connectSsh(TerminalNotifier terminalNotifier) async {
    _sshConnection = SshConnection(_cachedConfig!);
    await _sshConnection!.connect();

    _outputSubscription = _sshConnection!.output.listen(
      (data) {
        terminalNotifier.writeAndUpdate(data);
      },
      onError: (Object error) {
        state = state.copyWith(
          status: SessionStatus.error,
          errorMessage: error.toString(),
        );
      },
      onDone: () {
        // Connection dropped — auto-reconnect unless user disconnected.
        if (!_userDisconnected) {
          _scheduleReconnect();
        }
      },
    );
  }

  /// Schedule a reconnect attempt with exponential backoff.
  void _scheduleReconnect() {
    if (_userDisconnected || _cachedConfig == null) return;

    _reconnectAttempt++;
    if (_reconnectAttempt > _maxReconnectAttempts) {
      state = state.copyWith(
        status: SessionStatus.error,
        errorMessage: 'Connection lost after $_maxReconnectAttempts attempts',
        reconnectAttempt: _reconnectAttempt,
      );
      return;
    }

    final delaySec = min(
      pow(2, _reconnectAttempt - 1).toInt(),
      _maxBackoffSeconds,
    );

    state = state.copyWith(
      status: SessionStatus.reconnecting,
      reconnectAttempt: _reconnectAttempt,
      errorMessage: 'Reconnecting in ${delaySec}s...',
    );

    _reconnectTimer?.cancel();
    _reconnectTimer = Timer(Duration(seconds: delaySec), _attemptReconnect);
  }

  /// Attempt to reconnect to the SSH server.
  Future<void> _attemptReconnect() async {
    if (_userDisconnected || _cachedConfig == null) return;

    try {
      state = state.copyWith(
        status: SessionStatus.connecting,
        errorMessage: null,
      );

      // Cleanup old SSH connection (keep terminal + event subscription)
      await _outputSubscription?.cancel();
      _outputSubscription = null;
      await _sshConnection?.disconnect();
      _sshConnection = null;

      // Reconnect
      final terminalNotifier = ref.read(
        terminalNotifierProvider(_sessionId).notifier,
      );
      await _connectSsh(terminalNotifier);

      // Reattach tmux on reconnect
      if (_tmuxEnabled) {
        sendInput('tmux attach -t $_tmuxSessionName\n');
      }

      _reconnectAttempt = 0;
      state = state.copyWith(
        status: SessionStatus.connected,
        reconnectAttempt: 0,
        errorMessage: null,
      );
    } catch (e) {
      // Failed — schedule another attempt
      _scheduleReconnect();
    }
  }

  /// Called from UI when app resumes from background.
  /// Checks connection health and triggers reconnect if needed.
  void checkAndReconnect() {
    if (_userDisconnected) return;
    if (_sshConnection?.state == ConnectionState.connected) return;

    // Connection is dead — reset attempts and try immediately
    _reconnectAttempt = 0;
    _scheduleReconnect();
  }

  /// Manual retry — called from UI after auto-reconnect gives up.
  void retry() {
    _userDisconnected = false;
    _reconnectAttempt = 0;
    _reconnectTimer?.cancel();
    if (_cachedConfig != null) {
      _scheduleReconnect();
    } else {
      // No cached config — do full connect from scratch
      Future.microtask(_connect);
    }
  }

  void sendInput(String text) {
    final bytes = utf8.encode(text);
    _sshConnection?.send(Uint8List.fromList(bytes));
  }

  void sendBytes(Uint8List data) {
    _sshConnection?.send(data);
  }

  void resize(int rows, int cols) {
    ref.read(terminalNotifierProvider(_sessionId).notifier).resize(rows, cols);
    _sshConnection?.resize(rows, cols);
  }

  Future<void> disconnect() async {
    _userDisconnected = true;
    _reconnectTimer?.cancel();
    _reconnectTimer = null;
    await _cleanupSsh();
    state = state.copyWith(status: SessionStatus.disconnected);
  }

  /// Permanently destroy this session (called from active sessions manager).
  Future<void> closeSession() async {
    _userDisconnected = true;
    _reconnectTimer?.cancel();
    _reconnectTimer = null;
    await _outputSubscription?.cancel();
    _outputSubscription = null;
    await _eventSubscription?.cancel();
    _eventSubscription = null;
    await _sshConnection?.disconnect();
    _sshConnection = null;
    state = state.copyWith(status: SessionStatus.disconnected);
    ref.invalidateSelf();
  }

  /// Full cleanup: SSH + terminal + timers.
  Future<void> _cleanup() async {
    _reconnectTimer?.cancel();
    _reconnectTimer = null;
    await _outputSubscription?.cancel();
    _outputSubscription = null;
    await _eventSubscription?.cancel();
    _eventSubscription = null;
    await _sshConnection?.disconnect();
    _sshConnection = null;
  }

  /// Cleanup SSH only — keep terminal alive for reconnect.
  Future<void> _cleanupSsh() async {
    await _outputSubscription?.cancel();
    _outputSubscription = null;
    await _sshConnection?.disconnect();
    _sshConnection = null;
  }
}
