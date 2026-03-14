import 'dart:ui';

import 'package:flutter/material.dart';

/// A [PageRoute] with a card-expansion animation.
class CardExpansionRoute<T> extends PageRoute<T> {
  CardExpansionRoute({
    required this.child,
    required this.sourceRect,
    super.settings,
  });

  final Widget child;
  final Rect sourceRect;

  @override
  bool get opaque => false;

  @override
  bool get maintainState => true;

  @override
  Color? get barrierColor => null;

  @override
  String? get barrierLabel => null;

  @override
  Duration get transitionDuration => const Duration(milliseconds: 500);

  @override
  Duration get reverseTransitionDuration => const Duration(milliseconds: 400);

  @override
  Widget buildPage(
    BuildContext context,
    Animation<double> animation,
    Animation<double> secondaryAnimation,
  ) {
    return child;
  }

  @override
  Widget buildTransitions(
    BuildContext context,
    Animation<double> animation,
    Animation<double> secondaryAnimation,
    Widget child,
  ) {
    return _CardExpansionTransition(
      animation: animation,
      sourceRect: sourceRect,
      child: child,
    );
  }
}

class _CardExpansionTransition extends StatelessWidget {
  const _CardExpansionTransition({
    required this.animation,
    required this.sourceRect,
    required this.child,
  });

  final Animation<double> animation;
  final Rect sourceRect;
  final Widget child;

  @override
  Widget build(BuildContext context) {
    final screenSize = MediaQuery.of(context).size;
    final fullscreenRect = Offset.zero & screenSize;

    final curved = CurvedAnimation(
      parent: animation,
      curve: Curves.easeOutCubic,
      reverseCurve: Curves.easeInCubic,
    );

    return AnimatedBuilder(
      animation: curved,
      child: child,
      builder: (context, animatedChild) {
        final t = curved.value;

        final currentRect = Rect.lerp(sourceRect, fullscreenRect, t)!;
        final radius = lerpDouble(14.0, 0.0, t)!;
        final dimOpacity = t * 0.5;

        // Blur: dissolves in first 40% of animation, re-appears in last 40% on reverse
        final blurT = (t / 0.4).clamp(0.0, 1.0);
        final blurSigma = lerpDouble(8.0, 0.0, blurT)!;

        return Stack(
          children: [
            // Background dim overlay
            Positioned.fill(
              child: IgnorePointer(
                ignoring: t >= 1.0,
                child: ColoredBox(
                  color: Colors.black.withValues(alpha: dimOpacity),
                ),
              ),
            ),
            // Expanding/collapsing card
            Positioned.fromRect(
              rect: currentRect,
              child: ClipRRect(
                borderRadius: BorderRadius.circular(radius),
                child: blurSigma > 0.1
                    ? ImageFiltered(
                        imageFilter: ImageFilter.blur(
                          sigmaX: blurSigma,
                          sigmaY: blurSigma,
                          tileMode: TileMode.clamp,
                        ),
                        child: OverflowBox(
                          alignment: Alignment.topLeft,
                          minWidth: screenSize.width,
                          maxWidth: screenSize.width,
                          minHeight: screenSize.height,
                          maxHeight: screenSize.height,
                          child: animatedChild,
                        ),
                      )
                    : OverflowBox(
                        alignment: Alignment.topLeft,
                        minWidth: screenSize.width,
                        maxWidth: screenSize.width,
                        minHeight: screenSize.height,
                        maxHeight: screenSize.height,
                        child: animatedChild,
                      ),
              ),
            ),
          ],
        );
      },
    );
  }
}
