import 'package:flutter/material.dart';
import '../../../../core/theme/app_tokens.dart';

class ToolCard extends StatefulWidget {
  const ToolCard({super.key, required this.name, this.callId, this.input, this.output, this.error});

  final String name;
  final String? callId;
  final dynamic input;
  final String? output;
  final String? error;

  @override
  State<ToolCard> createState() => _ToolCardState();
}

class _ToolCardState extends State<ToolCard> {
  bool _expanded = false;

  Color get _accentColor => switch (widget.name) {
    'Read' || 'Glob' || 'Grep' => AppTokens.toolRead,
    'Edit' || 'Write' => AppTokens.toolEdit,
    'Bash' => AppTokens.toolBash,
    'WebSearch' || 'WebFetch' => AppTokens.toolWrite,
    _ => AppTokens.toolDefault,
  };

  String get _subtitle {
    if (widget.input == null) return '';
    final input = widget.input is Map ? widget.input as Map : {};
    return (input['file_path'] ?? input['command'] ?? input['pattern'] ?? input['url'] ?? '').toString();
  }

  @override
  Widget build(BuildContext context) {
    final isDark = Theme.of(context).brightness == Brightness.dark;

    return GestureDetector(
      onTap: () => setState(() => _expanded = !_expanded),
      child: Container(
        margin: const EdgeInsets.symmetric(vertical: AppTokens.spaceXS, horizontal: AppTokens.spaceL),
        decoration: BoxDecoration(
          color: isDark ? AppTokens.surfaceDark : AppTokens.surface,
          borderRadius: BorderRadius.circular(AppTokens.radiusM),
          border: Border.all(color: isDark ? AppTokens.borderDark : AppTokens.border, width: 0.5),
        ),
        child: IntrinsicHeight(
          child: Row(
            children: [
              Container(width: 3, decoration: BoxDecoration(
                color: _accentColor,
                borderRadius: const BorderRadius.only(
                  topLeft: Radius.circular(AppTokens.radiusM),
                  bottomLeft: Radius.circular(AppTokens.radiusM),
                ),
              )),
              Expanded(
                child: Padding(
                  padding: const EdgeInsets.all(AppTokens.spaceM),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Row(
                        children: [
                          Text(widget.name, style: TextStyle(
                            fontWeight: FontWeight.w600, fontSize: AppTokens.bodyM,
                            color: isDark ? AppTokens.textPrimaryDark : AppTokens.textPrimary,
                          )),
                          const Spacer(),
                          Icon(_expanded ? Icons.expand_less : Icons.expand_more,
                            size: 16, color: isDark ? AppTokens.textSecondaryDark : AppTokens.textSecondary),
                        ],
                      ),
                      if (_subtitle.isNotEmpty)
                        Text(_subtitle, style: TextStyle(
                          fontSize: AppTokens.bodyS, fontFamily: AppTokens.monoFont,
                          color: isDark ? AppTokens.textSecondaryDark : AppTokens.textSecondary,
                        ), maxLines: 1, overflow: TextOverflow.ellipsis),
                      if (_expanded && widget.output != null) ...[
                        const SizedBox(height: AppTokens.spaceS),
                        Container(
                          width: double.infinity,
                          padding: const EdgeInsets.all(AppTokens.spaceS),
                          decoration: BoxDecoration(
                            color: isDark ? Colors.black26 : Colors.black.withOpacity(0.03),
                            borderRadius: BorderRadius.circular(AppTokens.radiusS),
                          ),
                          child: Text(widget.output!, style: TextStyle(
                            fontSize: AppTokens.codeSize, fontFamily: AppTokens.monoFont,
                            color: isDark ? AppTokens.textPrimaryDark : AppTokens.textPrimary,
                          ), maxLines: 20, overflow: TextOverflow.ellipsis),
                        ),
                      ],
                      if (_expanded && widget.error != null) ...[
                        const SizedBox(height: AppTokens.spaceS),
                        Text(widget.error!, style: const TextStyle(color: AppTokens.danger, fontSize: AppTokens.bodyS)),
                      ],
                    ],
                  ),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}
