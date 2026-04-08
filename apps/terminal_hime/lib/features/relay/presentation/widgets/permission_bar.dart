import 'package:flutter/material.dart';
import '../../../../core/theme/app_tokens.dart';

class PermissionBar extends StatelessWidget {
  const PermissionBar({
    super.key,
    required this.toolName,
    required this.input,
    this.cwd,
    required this.onAllow,
    required this.onDeny,
    required this.onAllowForSession,
    required this.onAllowAllEdits,
  });

  final String toolName;
  final dynamic input;
  final String? cwd;
  final VoidCallback onAllow;
  final VoidCallback onDeny;
  final VoidCallback onAllowForSession;
  final VoidCallback onAllowAllEdits;

  String get _inputPreview {
    if (input == null) return '';
    final m = input is Map ? input as Map : {};
    return (m['command'] ?? m['file_path'] ?? m['pattern'] ?? '').toString();
  }

  @override
  Widget build(BuildContext context) {
    final isDark = Theme.of(context).brightness == Brightness.dark;

    return Container(
      padding: const EdgeInsets.fromLTRB(AppTokens.spaceL, AppTokens.spaceM, AppTokens.spaceL, AppTokens.spaceM),
      decoration: BoxDecoration(
        color: isDark ? AppTokens.surfaceDark : AppTokens.surface,
        border: Border(top: BorderSide(color: isDark ? AppTokens.borderDark : AppTokens.border, width: 0.5)),
      ),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text('Claude wants to use: $toolName', style: TextStyle(
            fontSize: AppTokens.bodyM, fontWeight: FontWeight.w600,
            color: isDark ? AppTokens.textPrimaryDark : AppTokens.textPrimary,
          )),
          if (_inputPreview.isNotEmpty)
            Padding(
              padding: const EdgeInsets.only(top: AppTokens.spaceXS),
              child: Text(_inputPreview, style: TextStyle(
                fontSize: AppTokens.bodyS, fontFamily: AppTokens.monoFont,
                color: isDark ? AppTokens.textSecondaryDark : AppTokens.textSecondary,
              ), maxLines: 2, overflow: TextOverflow.ellipsis),
            ),
          const SizedBox(height: AppTokens.spaceM),
          Row(
            children: [
              _Button(label: 'Deny', color: AppTokens.danger, filled: false, onTap: onDeny),
              const SizedBox(width: AppTokens.spaceS),
              _Button(label: 'Allow', color: AppTokens.accent, filled: true, onTap: onAllow),
              const SizedBox(width: AppTokens.spaceS),
              _Button(label: 'Session', color: AppTokens.accent, filled: false, onTap: onAllowForSession),
              const SizedBox(width: AppTokens.spaceS),
              _Button(label: 'All Edits', color: AppTokens.accent, filled: false, onTap: onAllowAllEdits),
            ],
          ),
        ],
      ),
    );
  }
}

class _Button extends StatelessWidget {
  const _Button({required this.label, required this.color, required this.filled, required this.onTap});
  final String label;
  final Color color;
  final bool filled;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    return Expanded(
      child: GestureDetector(
        onTap: onTap,
        child: Container(
          padding: const EdgeInsets.symmetric(vertical: AppTokens.spaceS),
          decoration: BoxDecoration(
            color: filled ? color : Colors.transparent,
            borderRadius: BorderRadius.circular(AppTokens.radiusS),
            border: Border.all(color: color, width: 1),
          ),
          child: Text(label, textAlign: TextAlign.center, style: TextStyle(
            fontSize: AppTokens.bodyS, fontWeight: FontWeight.w600,
            color: filled ? Colors.white : color,
          )),
        ),
      ),
    );
  }
}
