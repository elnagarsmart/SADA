import 'package:flutter/material.dart';

/// A screen change that reads as one app rather than a stack of pages: a short
/// fade with a small lift, and quick enough that a tap feels answered at once.
///
/// Material's default route runs for 300ms. On a phone that is long enough to
/// feel like waiting, and the default zoom makes the whole window move. This
/// one is 180ms in and 140ms back.
class SadaPageRoute<T> extends PageRouteBuilder<T> {
  SadaPageRoute({required WidgetBuilder builder, super.settings})
      : super(
          transitionDuration: const Duration(milliseconds: 180),
          reverseTransitionDuration: const Duration(milliseconds: 140),
          pageBuilder: (context, animation, secondaryAnimation) => builder(context),
          transitionsBuilder: (context, animation, secondaryAnimation, child) {
            final curved = CurvedAnimation(
              parent: animation,
              curve: Curves.easeOutCubic,
              reverseCurve: Curves.easeInCubic,
            );
            return FadeTransition(
              opacity: curved,
              child: SlideTransition(
                position: Tween<Offset>(
                  begin: const Offset(0, 0.02),
                  end: Offset.zero,
                ).animate(curved),
                child: child,
              ),
            );
          },
        );
}
