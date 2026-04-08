import 'package:flutter/material.dart';
import '../../../../core/theme/app_tokens.dart';

class UsageBadge extends StatelessWidget {
  const UsageBadge({super.key, required this.inputTokens, required this.outputTokens, this.model});

  final int inputTokens;
  final int outputTokens;
  final String? model;

  String _format(int n) => n >= 1000 ? '${(n / 1000).toStringAsFixed(1)}k' : '$n';

  @override
  Widget build(BuildContext context) {
    final isDark = Theme.of(context).brightness == Brightness.dark;

    return Center(
      child: Container(
        margin: const EdgeInsets.symmetric(vertical: AppTokens.spaceXS),
        padding: const EdgeInsets.symmetric(horizontal: AppTokens.spaceS, vertical: AppTokens.spaceXS),
        decoration: BoxDecoration(
          color: (isDark ? AppTokens.surfaceDark : AppTokens.surface),
          borderRadius: BorderRadius.circular(AppTokens.radiusS),
          border: Border.all(color: isDark ? AppTokens.borderDark : AppTokens.border, width: 0.5),
        ),
        child: Text(
          '${_format(inputTokens)} in · ${_format(outputTokens)} out${model != null ? ' · $model' : ''}',
          style: TextStyle(fontSize: AppTokens.bodyS, color: isDark ? AppTokens.textSecondaryDark : AppTokens.textSecondary),
        ),
      ),
    );
  }
}
