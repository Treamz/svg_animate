import 'dart:math' as math;

import 'package:path_parsing/path_parsing.dart';

/// The number of line segments each cubic is flattened into.
///
/// `<animateMotion>` paths are sampled for position and heading only, so a
/// fixed subdivision is accurate enough and keeps parsing cost predictable.
const int _cubicSegments = 24;

/// A point along a motion path, together with the direction of travel there.
class MotionPathSample {
  /// Creates a sample at ([x], [y]) heading [angleInDegrees].
  const MotionPathSample(this.x, this.y, this.angleInDegrees);

  /// The horizontal position in user units.
  final double x;

  /// The vertical position in user units.
  final double y;

  /// The direction of travel, in degrees clockwise from the positive x axis.
  final double angleInDegrees;
}

/// Keeps a run of headings continuous where `atan2` is not.
///
/// A heading comes from `atan2`, which answers in (-180, 180], so it jumps by
/// nearly a whole turn the moment the direction of travel crosses 180 degrees —
/// which is to say, whenever something is travelling leftwards. The keyframes
/// either side of that jump are interpolated linearly, so a step of -355.8
/// degrees is not read as "carry on turning" but as "turn almost all the way
/// round the other way", and the element spins.
///
/// Whole turns are added instead. The orientation each keyframe describes does
/// not change and the step between them becomes the small one it should always
/// have been. Going right round a closed path therefore accumulates a turn by
/// the last keyframe, which is what one revolution is; playback restarting from
/// the first keyframe is a whole turn and invisible.
///
/// Not fixable where the interpolating happens instead: a rotation cannot be
/// made to always take the short way round without breaking `from="0" to="720"`,
/// which is two deliberate turns and has to sweep both of them.
class ContinuousHeading {
  double? _previous;

  /// [degrees] shifted by whole turns to land within 180 degrees of the heading
  /// before it.
  double next(double degrees) {
    final double? previous = _previous;
    if (previous == null) {
      return _previous = degrees;
    }
    return _previous = degrees + 360 * ((previous - degrees) / 360).roundToDouble();
  }
}

/// One flattened chord of a cubic, remembering enough of the source curve to
/// differentiate it.
///
/// Position and arc length still come from the polyline; the heading comes from
/// the cubic's derivative at the parameter this chord covers. A chord's own
/// direction is only the average of the curve's direction across it, so it
/// matches the real tangent only in the middle.
class _CubicChord {
  const _CubicChord(
    this.x0,
    this.y0,
    this.x1,
    this.y1,
    this.x2,
    this.y2,
    this.x3,
    this.y3,
    this.t0,
    this.t1,
  );

  final double x0;
  final double y0;
  final double x1;
  final double y1;
  final double x2;
  final double y2;
  final double x3;
  final double y3;

  /// The cubic parameter at the start of this chord.
  final double t0;

  /// The cubic parameter at the end of this chord.
  final double t1;

  /// The derivative of the cubic at parameter [t] in \[0, 1\].
  (double, double) derivativeAt(double t) {
    final double u = 1 - t;
    // B'(t) = 3(1-t)²(P1−P0) + 6(1-t)t(P2−P1) + 3t²(P3−P2)
    final double a = 3 * u * u;
    final double b = 6 * u * t;
    final double c = 3 * t * t;
    return (
      a * (x1 - x0) + b * (x2 - x1) + c * (x3 - x2),
      a * (y1 - y0) + b * (y2 - y1) + c * (y3 - y2),
    );
  }

  /// The direction of travel at parameter [t], which is [derivativeAt] except
  /// at the two ends of the cubic.
  ///
  /// An end whose control point sits on it has a zero derivative there, yet
  /// the curve still leaves (or arrives) in a definite direction: the limit of
  /// the derivative. At `t == 0` with `P1 == P0` that is `P2 - P0`, then
  /// `P3 - P0` if that vanishes too; `t == 1` is symmetric, using `P3 - P2`,
  /// `P3 - P1` and `P3 - P0`. Anywhere else a zero derivative is a cusp and
  /// stays zero.
  (double, double) tangentAt(double t) {
    final (double dx, double dy) = derivativeAt(t);
    if (dx != 0 || dy != 0) {
      return (dx, dy);
    }
    if (t == 0) {
      for (final (double, double) p in <(double, double)>[(x2, y2), (x3, y3)]) {
        if (p.$1 != x0 || p.$2 != y0) {
          return (p.$1 - x0, p.$2 - y0);
        }
      }
    } else if (t == 1) {
      for (final (double, double) p in <(double, double)>[(x2, y2), (x1, y1), (x0, y0)]) {
        if (p.$1 != x3 || p.$2 != y3) {
          return (x3 - p.$1, y3 - p.$2);
        }
      }
    }
    return (dx, dy);
  }
}

/// An SVG path flattened into a polyline that can be sampled by arc length.
///
/// Used to evaluate `<animateMotion>`, which moves its target along a path
/// rather than between attribute values.
class MotionPath implements PathProxy {
  MotionPath._();

  /// Flattens the path described by [pathData], as it would appear in a `d`
  /// attribute.
  ///
  /// Returns null if the path is empty or cannot be parsed.
  static MotionPath? parse(String pathData) {
    if (pathData.trim().isEmpty) {
      return null;
    }
    final path = MotionPath._();
    try {
      writeSvgPathDataToPath(pathData, path);
    } on Object {
      // Malformed path data is ignored the same way the SVG parser ignores it,
      // rather than failing the whole picture.
      return null;
    }
    if (path._points.length < 2) {
      return null;
    }
    return path;
  }

  final List<double> _points = <double>[];
  final List<double> _lengths = <double>[0.0];

  /// For each chord, the cubic it came from, or null when the chord is a line
  /// (whose own direction is already its tangent).
  final List<_CubicChord?> _cubics = <_CubicChord?>[];
  double _startX = 0;
  double _startY = 0;
  double _currentX = 0;
  double _currentY = 0;
  bool _hasCurrent = false;

  /// The total length of the path in user units.
  double get length => _lengths.last;

  void _addPoint(double x, double y, {required bool connected, _CubicChord? cubic}) {
    if (_points.isNotEmpty) {
      _cubics.add(cubic);
      if (connected) {
        final double dx = x - _points[_points.length - 2];
        final double dy = y - _points[_points.length - 1];
        _lengths.add(_lengths.last + math.sqrt(dx * dx + dy * dy));
      } else {
        // A subpath break moves without drawing, so it adds no length.
        _lengths.add(_lengths.last);
      }
    }
    _points
      ..add(x)
      ..add(y);
    _currentX = x;
    _currentY = y;
    _hasCurrent = true;
  }

  @override
  void moveTo(double x, double y) {
    _startX = x;
    _startY = y;
    _addPoint(x, y, connected: false);
  }

  @override
  void lineTo(double x, double y) {
    if (!_hasCurrent) {
      moveTo(x, y);
      return;
    }
    _addPoint(x, y, connected: true);
  }

  @override
  void cubicTo(double x1, double y1, double x2, double y2, double x3, double y3) {
    final double x0 = _currentX;
    final double y0 = _currentY;
    for (var i = 1; i <= _cubicSegments; i += 1) {
      final double t = i / _cubicSegments;
      final double t0 = (i - 1) / _cubicSegments;
      final double inverse = 1 - t;
      final double a = inverse * inverse * inverse;
      final double b = 3 * inverse * inverse * t;
      final double c = 3 * inverse * t * t;
      final double d = t * t * t;
      _addPoint(
        a * x0 + b * x1 + c * x2 + d * x3,
        a * y0 + b * y1 + c * y2 + d * y3,
        connected: true,
        cubic: _CubicChord(x0, y0, x1, y1, x2, y2, x3, y3, t0, t),
      );
    }
  }

  @override
  void close() {
    if (_hasCurrent) {
      _addPoint(_startX, _startY, connected: true);
    }
  }

  /// Samples the path at [fraction] of its total length, from 0.0 to 1.0.
  MotionPathSample sampleAtFraction(double fraction) {
    final double target = (fraction.clamp(0.0, 1.0)) * length;
    var index = 0;
    while (index < _lengths.length - 2 && _lengths[index + 1] < target) {
      index += 1;
    }
    final double segmentStart = _lengths[index];
    final double segmentLength = _lengths[index + 1] - segmentStart;
    final double t = segmentLength <= 0 ? 0.0 : (target - segmentStart) / segmentLength;
    final double x0 = _points[index * 2];
    final double y0 = _points[index * 2 + 1];
    final double x1 = _points[index * 2 + 2];
    final double y1 = _points[index * 2 + 3];
    return MotionPathSample(x0 + (x1 - x0) * t, y0 + (y1 - y0) * t, _headingAt(index, t));
  }

  /// The direction of travel on the chord at [index], at local parameter
  /// [localT] along that chord, or of the nearest chord that has one.
  ///
  /// Cubics answer with their derivative at the parameter [localT] maps to;
  /// lines answer with the chord itself, which is already the tangent. A chord
  /// with no length has no direction, and `atan2(0, 0)` answers zero rather
  /// than admitting that, which would point a tracking element to the right
  /// for as long as a sample sat there. They arrive from the `Z` of a path
  /// whose last segment already ended where it started, and from the move
  /// between two subpaths, which covers ground without drawing.
  ///
  /// Looks back before it looks forward, so something standing on a repeated
  /// point keeps the direction it arrived with rather than snapping early to
  /// the one it is about to take. A neighbour is sampled at its far end when
  /// looking back, and at its near end when looking forward — the direction of
  /// arrival or departure, not the middle of a different chord.
  double _headingAt(int index, double localT) {
    for (var distance = 0; distance < _lengths.length; distance += 1) {
      for (final int at in <int>[index - distance, index + distance]) {
        if (at < 0 || at > _lengths.length - 2 || _lengths[at + 1] <= _lengths[at]) {
          continue;
        }
        final double t = distance == 0
            ? localT
            : at < index
            ? 1.0
            : 0.0;
        final double? degrees = _tangentDegrees(at, t);
        if (degrees != null) {
          return degrees;
        }
      }
    }
    // Every chord is degenerate, so the whole path is a point and there is no
    // direction to be had.
    return 0;
  }

  /// Degrees of the tangent on chord [index] at local [localT], or null when
  /// the derivative vanishes (a cusp) so a neighbour can be tried instead.
  double? _tangentDegrees(int index, double localT) {
    final _CubicChord? cubic = _cubics[index];
    late final double dx;
    late final double dy;
    if (cubic != null) {
      final double t = cubic.t0 + (cubic.t1 - cubic.t0) * localT;
      final (double derivX, double derivY) = cubic.tangentAt(t);
      dx = derivX;
      dy = derivY;
    } else {
      dx = _points[index * 2 + 2] - _points[index * 2];
      dy = _points[index * 2 + 3] - _points[index * 2 + 1];
    }
    if (dx == 0 && dy == 0) {
      return null;
    }
    return math.atan2(dy, dx) * 180 / math.pi;
  }
}
