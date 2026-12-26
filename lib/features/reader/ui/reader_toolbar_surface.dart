import 'dart:ui' show ImageFilter;

import 'package:flutter/cupertino.dart';

/// The reader only draws a backdrop for an open toolbar, and uses an opaque
/// surface when transparency or strong contrast would obscure its controls.
class ReaderToolbarSurface extends StatelessWidget {
  const ReaderToolbarSurface({
    required this.backdropColor,
    required this.solidFallback,
    required this.borderSide,
    required this.child,
    super.key,
  });

  final Color backdropColor;
  final bool solidFallback;
  final Border borderSide;
  final Widget child;

  @override
  Widget build(BuildContext context) {
    final surface = Container(
      decoration: BoxDecoration(color: backdropColor, border: borderSide),
      child: child,
    );
    if (solidFallback) return surface;
    return ClipRect(
      child: BackdropFilter(
        filter: ImageFilter.blur(sigmaX: 12, sigmaY: 12),
        child: surface,
      ),
    );
  }
}
