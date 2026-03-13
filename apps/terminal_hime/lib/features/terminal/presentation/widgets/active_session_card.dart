import 'package:flutter/material.dart';
import 'package:terminal_core/terminal_core.dart';

import '../../models/active_session_info.dart';
import '../../models/terminal_session_state.dart';

class ActiveSessionCard extends StatelessWidget {
  const ActiveSessionCard({
    super.key,
    required this.sessionInfo,
    required this.theme,
    required this.fontSize,
    required this.onTap,
    required this.onClose,
  });

  final ActiveSessionInfo sessionInfo;
  final TerminalTheme theme;
  final double fontSize;
  final void Function(Rect sourceRect) onTap;
  final VoidCallback onClose;

  @override
  Widget build(BuildContext context) {
    final colorScheme = Theme.of(context).colorScheme;

    return GestureDetector(
      onTap: () {
        final box = context.findRenderObject() as RenderBox?;
        if (box != null) {
          final position = box.localToGlobal(Offset.zero);
          onTap(position & box.size);
        }
      },
      child: SizedBox(
        width: 160,
        child: Card(
          clipBehavior: Clip.antiAlias,
          elevation: 2,
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              // Thumbnail
              Expanded(
                child: _buildThumbnail(),
              ),
              // Label row
              Container(
                color: colorScheme.surfaceContainerHighest,
                padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 6),
                child: Row(
                  children: [
                    _StatusDot(status: sessionInfo.status),
                    const SizedBox(width: 6),
                    Expanded(
                      child: Text(
                        sessionInfo.title ?? sessionInfo.label,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: TextStyle(
                          fontSize: 11,
                          color: colorScheme.onSurface,
                        ),
                      ),
                    ),
                    GestureDetector(
                      onTap: onClose,
                      behavior: HitTestBehavior.opaque,
                      child: Icon(
                        Icons.close,
                        size: 14,
                        color: colorScheme.onSurfaceVariant,
                      ),
                    ),
                  ],
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }

  Widget _buildThumbnail() {
    final ss = sessionInfo.lastScreenState;
    if (ss == null) {
      return Container(color: theme.background);
    }

    final tp = TextPainter(
      text: TextSpan(
        text: 'M',
        style: TextStyle(
          fontSize: fontSize,
          fontFamily: 'Menlo',
          height: 1.2,
        ),
      ),
      textDirection: TextDirection.ltr,
    )..layout();

    final cw = tp.width;
    final ch = tp.height;

    return FittedBox(
      fit: BoxFit.cover,
      alignment: Alignment.topLeft,
      child: SizedBox(
        width: ss.cols * cw,
        height: ss.rows * ch,
        child: CustomPaint(
          painter: TerminalPainter(
            screenState: ss,
            theme: theme,
            cellWidth: cw,
            cellHeight: ch,
            fontSize: fontSize,
          ),
        ),
      ),
    );
  }
}

class _StatusDot extends StatelessWidget {
  const _StatusDot({required this.status});

  final SessionStatus status;

  @override
  Widget build(BuildContext context) {
    return Container(
      width: 6,
      height: 6,
      decoration: BoxDecoration(
        shape: BoxShape.circle,
        color: switch (status) {
          SessionStatus.connected => Colors.green,
          SessionStatus.connecting ||
          SessionStatus.reconnecting =>
            Colors.orange,
          SessionStatus.error => Colors.red,
          _ => Colors.grey,
        },
      ),
    );
  }
}
