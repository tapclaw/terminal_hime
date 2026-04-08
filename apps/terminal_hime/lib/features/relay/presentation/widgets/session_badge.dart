import 'package:flutter/material.dart';
import '../../../../core/theme/app_tokens.dart';

class SessionBadge extends StatelessWidget {
  const SessionBadge({super.key, required this.label, required this.color});

  final String label;
  final Color color;

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 2),
      decoration: BoxDecoration(
        color: color.withOpacity(0.15),
        borderRadius: BorderRadius.circular(4),
      ),
      child: Text(label, style: TextStyle(
        fontSize: AppTokens.bodyS - 1,
        fontWeight: FontWeight.w600,
        color: color,
      )),
    );
  }
}
