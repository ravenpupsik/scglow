import 'theme/tokens.dart';
import 'package:flutter/material.dart';

import '../app/ui_state.dart';

/// Shares the effective motion preference with pages and popup routes.
class MotionScope extends InheritedNotifier<ReduceMotion> {
  const MotionScope({super.key, required super.notifier, required super.child});

  static bool reduced(BuildContext context) {
    final scope = context.dependOnInheritedWidgetOfExactType<MotionScope>();
    return scope?.notifier?.value ??
        MediaQuery.maybeDisableAnimationsOf(context) ??
        false;
  }

  static Duration duration(BuildContext context, int milliseconds) {
    if (reduced(context)) return Duration.zero;
    final factor = Theme.of(context).extension<AgColors>()?.timeFactor ?? 1;
    return Duration(milliseconds: (milliseconds * factor).round());
  }

  static AnimationStyle menu(BuildContext context) => reduced(context)
      ? AnimationStyle.noAnimation
      : AnimationStyle(
          duration: duration(context, 235),
          curve: Curves.easeOutCubic,
          reverseCurve: Curves.easeOutQuad,
        );
}
