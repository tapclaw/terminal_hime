import 'package:flutter/material.dart';
import 'package:flutter_markdown/flutter_markdown.dart';

import '../../../../core/theme/app_tokens.dart';

class MessageBubble extends StatelessWidget {
  const MessageBubble({super.key, required this.text, required this.isUser});

  final String text;
  final bool isUser;

  @override
  Widget build(BuildContext context) {
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final bgColor = isUser
        ? AppTokens.userBubble
        : (isDark ? AppTokens.agentBubbleDark : AppTokens.agentBubble);
    final textColor = isUser
        ? Colors.white
        : (isDark ? AppTokens.textPrimaryDark : AppTokens.textPrimary);

    return Align(
      alignment: isUser ? Alignment.centerRight : Alignment.centerLeft,
      child: Container(
        constraints: BoxConstraints(maxWidth: MediaQuery.of(context).size.width * 0.85),
        margin: const EdgeInsets.symmetric(vertical: AppTokens.spaceXS, horizontal: AppTokens.spaceL),
        padding: const EdgeInsets.symmetric(horizontal: AppTokens.spaceM, vertical: AppTokens.spaceS),
        decoration: BoxDecoration(
          color: bgColor,
          borderRadius: BorderRadius.circular(AppTokens.radiusL),
        ),
        child: MarkdownBody(
          data: text,
          selectable: true,
          styleSheet: MarkdownStyleSheet(
            p: TextStyle(color: textColor, fontSize: AppTokens.bodyM),
            code: TextStyle(
              fontFamily: AppTokens.monoFont,
              fontSize: AppTokens.codeSize,
              color: textColor,
              backgroundColor: Colors.black12,
            ),
            codeblockDecoration: BoxDecoration(
              color: isDark ? Colors.black26 : Colors.black.withOpacity(0.05),
              borderRadius: BorderRadius.circular(AppTokens.radiusS),
            ),
          ),
        ),
      ),
    );
  }
}
