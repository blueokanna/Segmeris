import 'package:flutter/physics.dart';
import 'package:material_ui/material_ui.dart';

abstract final class SegmerisMotion {
  static const fast = Durations.short4;
  static const medium = Durations.medium2;
  static const slow = Durations.long2;
  static final Curve spatial = _SpringCurve(
    Springs.expressiveDefaultSpatial,
    medium,
  );
  static final Curve slowSpatial = _SpringCurve(
    Springs.expressiveSlowSpatial,
    slow,
  );
  static final Curve effects = _SpringCurve(
    Springs.expressiveDefaultEffects,
    medium,
  );

  static bool enabled(BuildContext context) =>
      !MediaQuery.disableAnimationsOf(context) &&
      TickerMode.valuesOf(context).enabled;

  static Duration duration(BuildContext context, Duration value) =>
      enabled(context) ? value : Duration.zero;

  static AnimationStyle overlay(BuildContext context) => enabled(context)
      ? AnimationStyle(
          duration: medium,
          reverseDuration: fast,
          curve: effects,
          reverseCurve: effects.flipped,
        )
      : AnimationStyle.noAnimation;
}

/// Samples the Material spring on the normalized clock used by implicit widgets.
/// Normalizing the displacement makes the last sample meet the exact target.
class _SpringCurve extends Curve {
  _SpringCurve(SpringDescription spring, Duration duration)
    : _simulation = SpringSimulation(spring, 0, 1, 0),
      _seconds = duration.inMicroseconds / Duration.microsecondsPerSecond;

  final SpringSimulation _simulation;
  final double _seconds;
  late final double _end = _simulation.x(_seconds);

  @override
  double transformInternal(double t) => _simulation.x(t * _seconds) / _end;
}
