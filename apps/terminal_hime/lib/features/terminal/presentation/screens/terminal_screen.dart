import 'dart:io' show Platform;

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../settings/providers/settings_provider.dart';
import '../../models/terminal_session_state.dart';
import '../../providers/active_sessions_provider.dart';
import '../../providers/terminal_provider.dart';
import '../../providers/terminal_session_provider.dart';
import '../../providers/visible_session_provider.dart';
import '../widgets/terminal_toolbar.dart';
import '../widgets/terminal_view.dart';

class TerminalScreen extends ConsumerStatefulWidget {
  const TerminalScreen({super.key, required this.sessionId});

  final String sessionId;

  @override
  ConsumerState<TerminalScreen> createState() => _TerminalScreenState();
}

class _TerminalScreenState extends ConsumerState<TerminalScreen>
    with WidgetsBindingObserver, SingleTickerProviderStateMixin {
  int _scrollOffset = 0;
  late final VisibleSessionId _visibleSessionNotifier;

  // Drag-to-dismiss state
  double _dragOffset = 0;
  late final AnimationController _snapBackController;
  late Animation<double> _snapBackAnimation;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    _visibleSessionNotifier = ref.read(visibleSessionIdProvider.notifier);
    WidgetsBinding.instance.addPostFrameCallback((_) {
      _visibleSessionNotifier.set(widget.sessionId);
    });
    _snapBackController =
        AnimationController(
          vsync: this,
          duration: const Duration(milliseconds: 200),
        )..addListener(() {
          setState(() {
            _dragOffset = _snapBackAnimation.value;
          });
        });
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    _snapBackController.dispose();
    Future.microtask(() => _visibleSessionNotifier.set(null));
    super.dispose();
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (state == AppLifecycleState.resumed) {
      ref
          .read(terminalSessionProvider(widget.sessionId).notifier)
          .checkAndReconnect();
    }
  }

  void _navigateBack() {
    ref.read(activeSessionsProvider.notifier).captureSnapshot(widget.sessionId);
    if (context.mounted) Navigator.of(context).pop();
  }

  void _onDragStart(DragStartDetails _) {
    _snapBackController.stop();
  }

  void _onDragUpdate(DragUpdateDetails details) {
    setState(() {
      _dragOffset = (_dragOffset + details.delta.dy).clamp(
        0.0,
        double.infinity,
      );
    });
  }

  void _onDragEnd(DragEndDetails details) {
    if (_dragOffset > 100 || details.velocity.pixelsPerSecond.dy > 500) {
      _navigateBack();
      setState(() => _dragOffset = 0);
    } else {
      // Snap back
      _snapBackAnimation = Tween<double>(begin: _dragOffset, end: 0).animate(
        CurvedAnimation(
          parent: _snapBackController,
          curve: Curves.easeOutCubic,
        ),
      );
      _snapBackController.forward(from: 0);
    }
  }

  @override
  Widget build(BuildContext context) {
    final sessionState = ref.watch(terminalSessionProvider(widget.sessionId));
    final screenState = ref.watch(terminalNotifierProvider(widget.sessionId));
    final settings = ref.watch(settingsNotifierProvider);
    final theme = ref.watch(terminalThemeProvider);

    final screenHeight = MediaQuery.of(context).size.height;
    final dismissProgress = (_dragOffset / screenHeight).clamp(0.0, 1.0);
    final scale = 1.0 - dismissProgress * 0.15;
    final borderRadius = dismissProgress * 20.0;

    return PopScope(
      canPop: false,
      onPopInvokedWithResult: (didPop, _) {
        if (didPop) return;
        _navigateBack();
      },
      child: Transform.translate(
        offset: Offset(0, _dragOffset),
        child: Transform.scale(
          scale: scale,
          alignment: Alignment.topCenter,
          child: ClipRRect(
            borderRadius: BorderRadius.circular(borderRadius),
            child: Scaffold(
              body: Column(
                children: [
                  // Drag handle + Status bar
                  GestureDetector(
                    onVerticalDragStart: _onDragStart,
                    onVerticalDragUpdate: _onDragUpdate,
                    onVerticalDragEnd: _onDragEnd,
                    child: _StatusBar(
                      sessionState: sessionState,
                      onBack: _navigateBack,
                      onDisconnect: () async {
                        await ref
                            .read(
                              terminalSessionProvider(
                                widget.sessionId,
                              ).notifier,
                            )
                            .disconnect();
                        ref
                            .read(activeSessionsProvider.notifier)
                            .captureSnapshot(widget.sessionId);
                        if (context.mounted) Navigator.of(context).pop();
                      },
                      onRetry: () {
                        ref
                            .read(
                              terminalSessionProvider(
                                widget.sessionId,
                              ).notifier,
                            )
                            .retry();
                      },
                    ),
                  ),
                  // Terminal view
                  Expanded(
                    child: Material(
                      type: MaterialType.transparency,
                      child: Builder(
                        builder: (context) {
                          final notifier = ref.read(
                            terminalNotifierProvider(widget.sessionId).notifier,
                          );
                          final displayState = _scrollOffset > 0
                              ? notifier.getScrollbackState(_scrollOffset) ??
                                    screenState
                              : screenState;
                          return TerminalView(
                            screenState: displayState,
                            theme: theme,
                            fontSize: settings.fontSize,
                            scrollbackLength: notifier.scrollbackLength,
                            scrollOffset: _scrollOffset,
                            onSizeCalculated: (rows, cols) {
                              ref
                                  .read(
                                    terminalSessionProvider(
                                      widget.sessionId,
                                    ).notifier,
                                  )
                                  .resize(rows, cols);
                            },
                            onScrollOffsetChanged: (offset) {
                              setState(() => _scrollOffset = offset);
                            },
                          );
                        },
                      ),
                    ),
                  ),
                  // Input toolbar
                  TerminalToolbar(
                    enabled: sessionState.status == SessionStatus.connected,
                    onSendInput: (text) {
                      ref
                          .read(
                            terminalSessionProvider(widget.sessionId).notifier,
                          )
                          .sendInput(text);
                    },
                    onSendBytes: (data) {
                      ref
                          .read(
                            terminalSessionProvider(widget.sessionId).notifier,
                          )
                          .sendBytes(data);
                    },
                  ),
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }
}

class _StatusBar extends StatelessWidget {
  const _StatusBar({
    required this.sessionState,
    required this.onBack,
    required this.onDisconnect,
    required this.onRetry,
  });

  final TerminalSessionState sessionState;
  final VoidCallback onBack;
  final VoidCallback onDisconnect;
  final VoidCallback onRetry;

  @override
  Widget build(BuildContext context) {
    final colorScheme = Theme.of(context).colorScheme;

    return Container(
      color: colorScheme.surface,
      child: SafeArea(
        bottom: false,
        child: Padding(
          padding: const EdgeInsets.symmetric(horizontal: 4, vertical: 4),
          child: Row(
            children: [
              // Back button
              IconButton(
                icon: const Icon(Icons.arrow_back_ios_new, size: 18),
                onPressed: onBack,
                tooltip: 'Back',
                padding: EdgeInsets.zero,
                constraints: const BoxConstraints(minWidth: 36, minHeight: 36),
              ),
              // Status indicator
              Container(
                width: 8,
                height: 8,
                decoration: BoxDecoration(
                  shape: BoxShape.circle,
                  color: _statusColor,
                ),
              ),
              const SizedBox(width: 8),
              // Title / status text
              Expanded(
                child: Text(
                  _displayText,
                  style: TextStyle(
                    fontSize: 13,
                    fontFamily: Platform.isIOS || Platform.isMacOS
                        ? 'Menlo'
                        : 'monospace',
                    color: colorScheme.onSurface,
                  ),
                  overflow: TextOverflow.ellipsis,
                ),
              ),
              // Retry button
              if (sessionState.status == SessionStatus.error ||
                  sessionState.status == SessionStatus.disconnected)
                IconButton(
                  icon: const Icon(Icons.refresh, size: 20),
                  onPressed: onRetry,
                  tooltip: 'Retry',
                  padding: EdgeInsets.zero,
                  constraints: const BoxConstraints(
                    minWidth: 36,
                    minHeight: 36,
                  ),
                ),
              // Disconnect button
              if (sessionState.status == SessionStatus.connected ||
                  sessionState.status == SessionStatus.connecting ||
                  sessionState.status == SessionStatus.reconnecting)
                IconButton(
                  icon: const Icon(Icons.close, size: 20),
                  onPressed: onDisconnect,
                  tooltip: 'Disconnect',
                  padding: EdgeInsets.zero,
                  constraints: const BoxConstraints(
                    minWidth: 36,
                    minHeight: 36,
                  ),
                ),
            ],
          ),
        ),
      ),
    );
  }

  Color get _statusColor {
    return switch (sessionState.status) {
      SessionStatus.initializing => Colors.grey,
      SessionStatus.connecting => Colors.orange,
      SessionStatus.connected => Colors.green,
      SessionStatus.reconnecting => Colors.orange,
      SessionStatus.disconnected => Colors.grey,
      SessionStatus.error => Colors.red,
    };
  }

  String get _displayText {
    if (sessionState.status == SessionStatus.reconnecting) {
      return 'Reconnecting (#${sessionState.reconnectAttempt})...';
    }
    if (sessionState.errorMessage != null) {
      return sessionState.errorMessage!;
    }
    if (sessionState.title != null && sessionState.title!.isNotEmpty) {
      return sessionState.title!;
    }
    return switch (sessionState.status) {
      SessionStatus.initializing => 'Initializing...',
      SessionStatus.connecting => 'Connecting...',
      SessionStatus.connected => 'Connected',
      SessionStatus.reconnecting => 'Reconnecting...',
      SessionStatus.disconnected => 'Disconnected',
      SessionStatus.error => 'Error',
    };
  }
}
