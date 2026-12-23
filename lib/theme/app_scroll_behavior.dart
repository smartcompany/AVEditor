import 'package:flutter/gestures.dart';
import 'package:flutter/material.dart';

/// Lets a mouse drag scroll lists and grids like a finger does (Mac).
/// Flutter leaves mouse out of drag scrolling by default; touch, stylus
/// and trackpad keep their default behaviour.
class AppScrollBehavior extends MaterialScrollBehavior {
  const AppScrollBehavior();

  @override
  Set<PointerDeviceKind> get dragDevices => {
    ...super.dragDevices,
    PointerDeviceKind.mouse,
  };
}
