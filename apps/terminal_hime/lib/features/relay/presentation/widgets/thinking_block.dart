import 'package:flutter/material.dart';
import '../../../../core/theme/app_tokens.dart';

class ThinkingBlock extends StatefulWidget {
  const ThinkingBlock({super.key, required this.text});
  final String text;

  @override
  State<ThinkingBlock> createState() => _ThinkingBlockState();
}

class _ThinkingBlockState extends State<ThinkingBlock> {
  bool _expanded = false;

  @override
  Widget build(BuildContext context) {
    final isDark = Theme.of(context).brightness == Brightness.dark;

    return GestureDetector(
      onTap: () => setState(() => _expanded = !_expanded),
      child: Container(
        margin: const EdgeInsets.symmetric(vertical: AppTokens.spaceXS, horizontal: AppTokens.spaceL),
        padding: const EdgeInsets.all(AppTokens.spaceM),
        decoration: BoxDecoration(
          color: (isDark ? AppTokens.surfaceDark : AppTokens.surface).withOpacity(0.5),
          borderRadius: BorderRadius.circular(AppTokens.radiusM),
        ),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              children: [
                const Text('💭 ', style: TextStyle(fontSize: 14)),
                Text('Thinking...', style: TextStyle(
                  fontSize: AppTokens.bodyS, fontStyle: FontStyle.italic,
                  color: isDark ? AppTokens.textSecondaryDark : AppTokens.textSecondary,
                )),
                const Spacer(),
                Icon(_expanded ? Icons.expand_less : Icons.expand_more,
                  size: 14, color: isDark ? AppTokens.textSecondaryDark : AppTokens.textSecondary),
              ],
            ),
            if (_expanded) ...[
              const SizedBox(height: AppTokens.spaceS),
              Text(widget.text, style: TextStyle(
                fontSize: AppTokens.bodyS, fontStyle: FontStyle.italic,
                color: isDark ? AppTokens.textSecondaryDark : AppTokens.textSecondary,
              )),
            ],
          ],
        ),
      ),
    );
  }
}
