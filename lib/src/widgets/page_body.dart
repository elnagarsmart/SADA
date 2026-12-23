import 'package:flutter/material.dart';

/// Keeps the reading column narrow on desktop while filling a phone.
class PageBody extends StatelessWidget {
  const PageBody({super.key, required this.child, this.maxWidth = 720});

  final Widget child;
  final double maxWidth;

  @override
  Widget build(BuildContext context) {
    return Center(
      child: ConstrainedBox(
        constraints: BoxConstraints(maxWidth: maxWidth),
        child: child,
      ),
    );
  }
}
