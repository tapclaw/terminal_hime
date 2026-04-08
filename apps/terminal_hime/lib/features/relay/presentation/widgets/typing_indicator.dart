import 'package:flutter/material.dart';
import '../../../../core/theme/app_tokens.dart';

/// Shows a pulsing "Claude is thinking..." indicator.
class TypingIndicator extends StatefulWidget {
  const TypingIndicator({super.key});

  @override
  State<TypingIndicator> createState() => _TypingIndicatorState();
}

class _TypingIndicatorState extends State<TypingIndicator>
    with SingleTickerProviderStateMixin {
  late final AnimationController _controller;
  late final Animation<double> _opacity;

  @override
  void initState() {
    super.initState();
    _controller = AnimationController(
      duration: const Duration(milliseconds: 1200),
      vsync: this,
    )..repeat(reverse: true);
    _opacity = Tween(begin: 0.3, end: 1.0).animate(
      CurvedAnimation(parent: _controller, curve: Curves.easeInOut),
    );
  }

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final isDark = Theme.of(context).brightness == Brightness.dark;

    return Align(
      alignment: Alignment.centerLeft,
      child: Container(
        margin: const EdgeInsets.symmetric(
          vertical: AppTokens.spaceXS,
          horizontal: AppTokens.spaceL,
        ),
        padding: const EdgeInsets.symmetric(
          horizontal: AppTokens.spaceM,
          vertical: AppTokens.spaceS,
        ),
        decoration: BoxDecoration(
          color: isDark ? AppTokens.agentBubbleDark : AppTokens.agentBubble,
          borderRadius: BorderRadius.circular(AppTokens.radiusL),
        ),
        child: FadeTransition(
          opacity: _opacity,
          child: Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              SizedBox(
                width: 14,
                height: 14,
                child: CircularProgressIndicator(
                  strokeWidth: 2,
                  color: isDark
                      ? AppTokens.textSecondaryDark
                      : AppTokens.textSecondary,
                ),
              ),
              const SizedBox(width: AppTokens.spaceS),
              Text(
                'Claude is thinking...',
                style: TextStyle(
                  fontSize: AppTokens.bodyS,
                  fontStyle: FontStyle.italic,
                  color: isDark
                      ? AppTokens.textSecondaryDark
                      : AppTokens.textSecondary,
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}
