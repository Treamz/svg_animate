import 'dart:math' as math;

import 'package:flutter/animation.dart';
import 'package:xml/xml.dart';

import 'animation.dart';
import 'motion_path.dart';
import 'parsed_animation.dart';
import 'smil_schedule.dart';
import 'timing.dart';
import 'values.dart';

/// The names of the SMIL animation elements this package understands.
const Set<String> smilAnimationElements = <String>{
  'animate',
  'animateTransform',
  'animateMotion',
  'set',
};

/// How many points are taken along an `<animateMotion>` path.
///
/// The samples are evenly spaced by arc length, so linear interpolation between
/// them follows the path closely without needing to evaluate it at draw time.
const int _motionPathSamples = 48;

/// Reads an attribute by its local name, so that both `href` and `xlink:href`
/// resolve to the same value.
String? attributeByLocalName(XmlElement element, String name) {
  for (final XmlAttribute attribute in element.attributes) {
    if (attribute.name.local == name) {
      return attribute.value;
    }
  }
  return null;
}

/// Parses every SMIL animation element in [document].
///
/// [elementsById] is used to resolve `href` and `<mpath>` references, and
/// [baseValueOf] supplies the underlying value of an attribute for animations
/// that only declare a `to` or `by` value.
///
/// Animation elements that cannot run, such as those with an event based
/// `begin`, are skipped.
List<ParsedAnimation> parseSmilAnimations(
  XmlDocument document, {
  required Map<String, XmlElement> elementsById,
  required String? Function(XmlElement element, String attributeName) baseValueOf,
}) {
  final animations = <ParsedAnimation>[];
  final List<XmlElement> elements = <XmlElement>[
    for (final XmlElement element in document.descendantElements)
      if (smilAnimationElements.contains(element.name.local)) element,
  ];
  // Worked out for all of them at once, because a `begin` can name the begin
  // or the end of any other animation in the document.
  final Map<XmlElement, SmilSchedule> schedules = scheduleSmilAnimations(<SmilScheduleEntry>[
    for (final XmlElement element in elements)
      SmilScheduleEntry(
        element: element,
        id: element.getAttribute('id'),
        begin: attributeByLocalName(element, 'begin'),
        activeDuration: _parseDurations(element, isSet: element.name.local == 'set').activeFrom,
        restart: attributeByLocalName(element, 'restart')?.trim() ?? 'always',
      ),
  ]);
  for (final XmlElement element in elements) {
    final XmlElement? target = _resolveTarget(element, elementsById);
    if (target == null) {
      continue;
    }
    final SvgAttributeAnimation? animation = _parseAnimationElement(
      element,
      target,
      elementsById,
      baseValueOf,
      schedules[element],
    );
    if (animation != null) {
      animations.add(ParsedAnimation(target, animation));
    }
  }
  return animations;
}

XmlElement? _resolveTarget(XmlElement element, Map<String, XmlElement> elementsById) {
  final String? href = attributeByLocalName(element, 'href');
  if (href != null && href.startsWith('#')) {
    return elementsById[href.substring(1)];
  }
  final XmlNode? parent = element.parent;
  return parent is XmlElement ? parent : null;
}

SvgAttributeAnimation? _parseAnimationElement(
  XmlElement element,
  XmlElement target,
  Map<String, XmlElement> elementsById,
  String? Function(XmlElement element, String attributeName) baseValueOf,
  SmilSchedule? schedule,
) {
  final String elementName = element.name.local;
  final isMotion = elementName == 'animateMotion';
  final isTransform = elementName == 'animateTransform';
  final String attributeName = isMotion || isTransform
      ? 'transform'
      : attributeByLocalName(element, 'attributeName')?.trim() ?? '';
  if (attributeName.isEmpty) {
    return null;
  }

  final SvgAnimationTiming? timing = _parseTiming(
    element,
    isSet: elementName == 'set',
    schedule: schedule,
  );
  if (timing == null) {
    return null;
  }

  final additive = attributeByLocalName(element, 'additive')?.trim() == 'sum';
  final accumulate = attributeByLocalName(element, 'accumulate')?.trim() == 'sum';

  if (isMotion) {
    return _parseMotion(element, elementsById, timing, accumulate: accumulate);
  }

  final String? transformType =
      isTransform ? attributeByLocalName(element, 'type')?.trim() ?? 'translate' : null;
  final List<AnimatableValue>? values = _parseValues(
    element,
    target,
    attributeName,
    transformType,
    baseValueOf,
    isSet: elementName == 'set',
  );
  if (values == null || values.isEmpty) {
    return null;
  }

  SvgCalcMode calcMode = _parseCalcMode(element, defaultMode: SvgCalcMode.linear);
  if (elementName == 'set') {
    calcMode = SvgCalcMode.discrete;
  }

  List<double>? authoredKeyTimes;
  final String? rawKeyTimes = attributeByLocalName(element, 'keyTimes');
  if (rawKeyTimes != null && elementName != 'set' && calcMode != SvgCalcMode.paced) {
    authoredKeyTimes = _parseKeyTimes(rawKeyTimes, values.length, calcMode);
    if (authoredKeyTimes == null) {
      // SMIL puts an animation whose keyTimes do not fit its values in error,
      // and an animation in error does not run. Chrome leaves the attribute at
      // its own value; running it over evenly spaced times instead plays
      // motion the file never had, such as line-md's compass needle, whose
      // keyTimes go back from 0.8 to 0.3.
      return null;
    }
  }
  List<double> keyTimes = authoredKeyTimes ??
      (calcMode == SvgCalcMode.discrete
          ? discreteKeyTimes(values.length)
          : evenKeyTimes(values.length));
  List<Curve>? keySplines;
  if (calcMode == SvgCalcMode.paced) {
    keyTimes = pacedKeyTimes(values) ?? evenKeyTimes(values.length);
    calcMode = SvgCalcMode.linear;
  } else if (calcMode == SvgCalcMode.spline) {
    keySplines = _parseKeySplines(element, values.length - 1);
    if (keySplines == null) {
      calcMode = SvgCalcMode.linear;
    }
  }

  return SvgAttributeAnimation(
    attributeName: attributeName,
    values: values,
    keyTimes: keyTimes,
    timing: timing,
    calcMode: calcMode,
    keySplines: keySplines,
    additive: additive,
    accumulate: accumulate,
  );
}

SvgAttributeAnimation? _parseMotion(
  XmlElement element,
  Map<String, XmlElement> elementsById,
  SvgAnimationTiming timing, {
  required bool accumulate,
}) {
  String? pathData = attributeByLocalName(element, 'path');
  if (pathData == null) {
    for (final XmlElement child in element.childElements) {
      if (child.name.local != 'mpath') {
        continue;
      }
      final String? href = attributeByLocalName(child, 'href');
      if (href != null && href.startsWith('#')) {
        pathData = elementsById[href.substring(1)]?.getAttribute('d');
      }
    }
  }
  if (pathData == null) {
    return null;
  }
  final MotionPath? path = MotionPath.parse(pathData);
  if (path == null) {
    return null;
  }

  final String rotate = attributeByLocalName(element, 'rotate')?.trim() ?? '0';
  final double? fixedRotation = double.tryParse(rotate);
  // A heading that tracks the path passes through zero on any horizontal
  // stretch. The rotation is written out even then, so that every keyframe has
  // the same shape and can be interpolated; dropping it would make the samples
  // either side of such a stretch incompatible, and the motion would step
  // rather than move.
  final bool tracksPath = rotate == 'auto' || rotate == 'auto-reverse';
  final SvgCalcMode calcMode = _parseCalcMode(element, defaultMode: SvgCalcMode.paced);
  final List<(double, double)>? schedule = _motionSchedule(element, calcMode);
  if (schedule == null) {
    // keyPoints were asked for and do not fit. Chrome does not run the motion.
    return null;
  }
  final values = <AnimatableValue>[];
  final keyTimes = <double>[];
  // A fixed rotation never varies and has nothing to be continuous with; only
  // the headings that follow the path go through this.
  final heading = ContinuousHeading();
  for (final (double fraction, double time) in schedule) {
    final MotionPathSample sample = path.sampleAtFraction(fraction);
    // The tangent is the direction the path was drawn in, not the direction of
    // travel. Chrome leaves rotate="auto" pointing along the path when
    // keyPoints run backwards, so a reverse segment is not flipped here.
    final double angle = switch (rotate) {
      'auto' => heading.next(sample.angleInDegrees),
      'auto-reverse' => heading.next(sample.angleInDegrees + 180),
      _ => fixedRotation ?? 0,
    };
    values.add(
      TransformListValue(<TransformValue>[
        TransformValue('translate', <double>[sample.x, sample.y]),
        if (tracksPath || angle != 0) TransformValue('rotate', <double>[angle]),
      ]),
    );
    keyTimes.add(time);
  }

  return SvgAttributeAnimation(
    attributeName: 'transform',
    values: values,
    keyTimes: keyTimes,
    calcMode: calcMode == SvgCalcMode.discrete ? SvgCalcMode.discrete : SvgCalcMode.linear,
    timing: timing,
    // Motion moves the element within its parent's coordinate system, so it
    // composes outside of any transform the element already has.
    additive: true,
    prependsToUnderlyingValue: true,
    accumulate: accumulate,
  );
}

/// Where along the motion path to sample, and when, or null when `keyPoints`
/// were given and cannot be run.
///
/// Without `keyPoints` the path is sampled evenly by arc length. That is paced
/// motion, which is the default for `<animateMotion>`, and a `keyTimes` list
/// on its own is ignored, as Chrome ignores it.
///
/// With `keyPoints`, each entry is a fraction along the path and must have a
/// matching `keyTimes` entry. Chrome honours that pair even when `calcMode` is
/// left at its default of `paced`, which the spec says should ignore
/// `keyTimes`. A value outside 0 to 1, a list that does not match, or
/// `keyPoints` with no `keyTimes`, and Chrome does not run the motion at all.
///
/// Between two key points the path is sampled densely, so linear interpolation
/// of the positions follows the curve instead of cutting the chord. A repeated
/// key point is a hold: the same position at two times. `calcMode="discrete"`
/// is one sample per key point, held until the next key time.
/// `calcMode="spline"` reaches each key point at the asked-for time and moves
/// linearly between them; `keySplines` are not applied yet.
List<(double fraction, double time)>? _motionSchedule(XmlElement element, SvgCalcMode calcMode) {
  final String? rawKeyPoints = attributeByLocalName(element, 'keyPoints');
  if (rawKeyPoints == null) {
    return <(double, double)>[
      for (var i = 0; i < _motionPathSamples; i += 1)
        (i / (_motionPathSamples - 1), i / (_motionPathSamples - 1)),
    ];
  }
  final List<double>? points = _parseKeyPoints(rawKeyPoints);
  final String? rawKeyTimes = attributeByLocalName(element, 'keyTimes');
  final List<double>? times = points == null || rawKeyTimes == null
      ? null
      : _parseKeyTimes(
          rawKeyTimes,
          points.length,
          calcMode == SvgCalcMode.discrete ? SvgCalcMode.discrete : SvgCalcMode.linear,
        );
  if (points == null || times == null) {
    return null;
  }
  if (calcMode == SvgCalcMode.discrete || points.length == 1) {
    return <(double, double)>[
      for (var i = 0; i < points.length; i += 1) (points[i], times[i]),
    ];
  }
  final samples = <(double, double)>[];
  for (var i = 0; i < points.length - 1; i += 1) {
    final double from = points[i];
    final double to = points[i + 1];
    final double start = times[i];
    final double end = times[i + 1];
    final double span = (to - from).abs();
    // A hold has no distance to sample. Anything else is sampled in proportion
    // to how much of the path it covers, so a full traversal stays as dense as
    // the even sampling above.
    final int steps = span == 0 ? 1 : math.max(1, (_motionPathSamples * span).round());
    final int first = samples.isEmpty ? 0 : 1;
    for (var j = first; j <= steps; j += 1) {
      final double u = j / steps;
      samples.add((from + (to - from) * u, start + (end - start) * u));
    }
  }
  return samples;
}

/// The fractions [raw] names, or null when one is missing or outside 0 to 1.
List<double>? _parseKeyPoints(String raw) {
  final points = <double>[];
  for (final String token in raw.split(';')) {
    if (token.trim().isEmpty) {
      continue;
    }
    final double? value = double.tryParse(token.trim());
    if (value == null || value < 0 || value > 1) {
      return null;
    }
    points.add(value);
  }
  return points.isEmpty ? null : points;
}

/// How long an animation element runs, apart from when it begins.
class _Durations {
  const _Durations(this.simpleDuration, this.repeatCount, this.end);

  final Duration? simpleDuration;

  /// Null when it repeats indefinitely.
  final double? repeatCount;

  /// An `end` given as a clock value, measured from the start of the document.
  final Duration? end;

  /// How long a run beginning at [begin] lasts, or null if it never stops by
  /// itself.
  Duration? activeFrom(Duration begin) {
    final Duration? fromRepeats = switch ((simpleDuration, repeatCount)) {
      (final Duration duration, final double count) => duration * count,
      _ => null,
    };
    final Duration? fromEnd = end != null && end! > begin ? end! - begin : null;
    if (fromRepeats == null || fromEnd == null) {
      return fromRepeats ?? fromEnd;
    }
    return fromRepeats < fromEnd ? fromRepeats : fromEnd;
  }
}

_Durations _parseDurations(XmlElement element, {required bool isSet}) {
  final String? rawDuration = attributeByLocalName(element, 'dur');
  final Duration? simpleDuration = rawDuration == null ? null : parseClockValue(rawDuration);

  double? repeatCount;
  var repeatsIndefinitely = false;
  final String? rawRepeatCount = attributeByLocalName(element, 'repeatCount')?.trim();
  if (rawRepeatCount == 'indefinite') {
    repeatsIndefinitely = true;
  } else if (rawRepeatCount != null) {
    repeatCount = double.tryParse(rawRepeatCount);
  }
  final String? rawRepeatDuration = attributeByLocalName(element, 'repeatDur')?.trim();
  if (rawRepeatDuration == 'indefinite') {
    repeatsIndefinitely = true;
  } else if (rawRepeatDuration != null && simpleDuration != null) {
    final Duration? repeatDuration = parseClockValue(rawRepeatDuration);
    if (repeatDuration != null && simpleDuration > Duration.zero) {
      final double count = repeatDuration.inMicroseconds / simpleDuration.inMicroseconds;
      repeatCount = repeatCount == null ? count : math.min(repeatCount, count);
    }
  }

  final String? rawEnd = attributeByLocalName(element, 'end');
  final Duration? end = rawEnd == null ? null : parseClockValue(rawEnd);

  // `<set>` holds its value for its whole active duration, which is indefinite
  // unless the element says otherwise.
  final bool defaultsToIndefinite = isSet && rawDuration == null;

  return _Durations(
    simpleDuration,
    repeatsIndefinitely && repeatCount == null
        ? null
        : repeatCount ?? (defaultsToIndefinite ? null : 1.0),
    end,
  );
}

SvgAnimationTiming? _parseTiming(
  XmlElement element, {
  required bool isSet,
  SmilSchedule? schedule,
}) {
  final _Durations durations = _parseDurations(element, isSet: isSet);
  final SvgFillMode fill = attributeByLocalName(element, 'fill')?.trim() == 'freeze'
      ? SvgFillMode.freeze
      : SvgFillMode.remove;

  if (schedule != null) {
    // A begin list with more than one time, or with the begin or end of
    // another animation in it, resolved for the whole document beforehand.
    if (schedule.intervals.isEmpty) {
      return null;
    }
    return SvgAnimationTiming(
      begin: schedule.intervals.first.begin,
      simpleDuration: durations.simpleDuration,
      repeatCount: durations.repeatCount,
      end: durations.end,
      fill: fill,
      runs: schedule.intervals,
      period: schedule.period,
    );
  }

  final Duration? begin = singleBeginTime(attributeByLocalName(element, 'begin'));
  if (begin == null) {
    // The animation is triggered by an event or is explicitly indefinite, so
    // it never runs in a non-interactive rendering.
    return null;
  }

  return SvgAnimationTiming(
    begin: begin,
    simpleDuration: durations.simpleDuration,
    repeatCount: durations.repeatCount,
    end: durations.end,
    fill: fill,
  );
}

SvgCalcMode _parseCalcMode(XmlElement element, {required SvgCalcMode defaultMode}) {
  switch (attributeByLocalName(element, 'calcMode')?.trim()) {
    case 'discrete':
      return SvgCalcMode.discrete;
    case 'linear':
      return SvgCalcMode.linear;
    case 'paced':
      return SvgCalcMode.paced;
    case 'spline':
      return SvgCalcMode.spline;
    default:
      return defaultMode;
  }
}

List<AnimatableValue>? _parseValues(
  XmlElement element,
  XmlElement target,
  String attributeName,
  String? transformType,
  String? Function(XmlElement element, String attributeName) baseValueOf, {
  required bool isSet,
}) {
  AnimatableValue? parse(String raw) =>
      parseAnimationValue(attributeName, raw, transformType: transformType);

  final String? to = attributeByLocalName(element, 'to');
  if (isSet) {
    if (to == null) {
      return null;
    }
    final AnimatableValue? value = parse(to);
    return value == null ? null : <AnimatableValue>[value];
  }

  final String? rawValues = attributeByLocalName(element, 'values');
  if (rawValues != null) {
    final values = <AnimatableValue>[];
    for (final String raw in rawValues.split(';')) {
      if (raw.trim().isEmpty) {
        continue;
      }
      final AnimatableValue? value = parse(raw);
      if (value == null) {
        return null;
      }
      values.add(value);
    }
    return values.isEmpty ? null : values;
  }

  final String? from = attributeByLocalName(element, 'from');
  final String? by = attributeByLocalName(element, 'by');
  AnimatableValue? start;
  if (from != null) {
    start = parse(from);
  } else {
    final String? base = baseValueOf(target, attributeName) ?? _initialValues[attributeName];
    start = base == null ? null : parse(base);
  }
  if (start == null) {
    return null;
  }
  if (to != null) {
    final AnimatableValue? end = parse(to);
    return end == null ? null : <AnimatableValue>[start, end];
  }
  if (by != null) {
    final AnimatableValue? offset = parse(by);
    final AnimatableValue? end = offset == null ? null : start.add(offset);
    return end == null ? null : <AnimatableValue>[start, end];
  }
  return null;
}

/// The keyTimes [raw] describes, or null when they are in error: not one per
/// value, not starting at 0, going backwards, outside 0 to 1, or, where values
/// blend, not ending at 1.
List<double>? _parseKeyTimes(String raw, int expectedLength, SvgCalcMode calcMode) {
  final keyTimes = <double>[];
  for (final String token in raw.split(';')) {
    if (token.trim().isEmpty) {
      continue;
    }
    final double? value = double.tryParse(token.trim());
    if (value == null || value < 0 || value > 1) {
      return null;
    }
    keyTimes.add(value);
  }
  if (keyTimes.length != expectedLength || keyTimes.first != 0) {
    return null;
  }
  for (var i = 1; i < keyTimes.length; i += 1) {
    if (keyTimes[i] < keyTimes[i - 1]) {
      return null;
    }
  }
  if (calcMode != SvgCalcMode.discrete && keyTimes.length > 1 && keyTimes.last != 1) {
    return null;
  }
  return keyTimes;
}

List<Curve>? _parseKeySplines(XmlElement element, int expectedLength) {
  final String? raw = attributeByLocalName(element, 'keySplines');
  if (raw == null || expectedLength <= 0) {
    return null;
  }
  final splines = <Curve>[];
  for (final String token in raw.split(';')) {
    if (token.trim().isEmpty) {
      continue;
    }
    final Curve? curve = parseKeySpline(token);
    if (curve == null) {
      return null;
    }
    splines.add(curve);
  }
  return splines.length == expectedLength ? splines : null;
}

/// Parses an animation value, taking `<animateTransform type="...">` into
/// account.
AnimatableValue? parseAnimationValue(String attributeName, String raw, {String? transformType}) {
  if (transformType != null) {
    final TransformValue? transform = TransformValue.parse(transformType, raw);
    return transform == null ? null : TransformListValue(<TransformValue>[transform]);
  }
  if (attributeName == 'transform') {
    return TransformListValue.parse(raw);
  }
  return parseAnimatableValue(attributeName, raw);
}

/// What an attribute is when nothing sets it, for the attributes that do not
/// inherit.
///
/// A `to` animation starts from the value underneath it, and with no attribute
/// on the element that is this value, not nothing. Icon sets grow a circle in
/// with `<animate attributeName="r" to="4"/>` on a `<circle>` that has no `r`;
/// finding nothing to start from, the animation was dropped and the circle never
/// appeared. Chrome starts these from the values here.
///
/// Inherited properties are not listed: they start from whatever the nearest
/// ancestor sets, which `baseValueOf` already looks up.
const Map<String, String> _initialValues = <String, String>{
  'x': '0',
  'y': '0',
  'cx': '0',
  'cy': '0',
  'r': '0',
  'rx': '0',
  'ry': '0',
  'x1': '0',
  'y1': '0',
  'x2': '0',
  'y2': '0',
  'width': '0',
  'height': '0',
  'opacity': '1',
  'stop-opacity': '1',
  'flood-opacity': '1',
};
