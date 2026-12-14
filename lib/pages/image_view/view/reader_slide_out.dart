import 'dart:math' as math;

import 'package:extended_image/extended_image.dart';
import 'package:flutter/widgets.dart';

/// Divisor applied to the slide axis extent for distance-based dismissal
/// (~11.1% of the axis extent, shorter than extended_image's default 1/6).
const double kReaderSlideDistanceDivisor = 9.0;

/// Maximum distance threshold (in logical pixels) so large/landscape viewports
/// do not require overly long drags to dismiss the reader.
const double kReaderSlideMaxDistanceThreshold = 96.0;

/// Minimum axial fling speed (logical pixels per second) to trigger quick
/// dismissal or cancel a dismissal when flicked back toward the origin.
const double kReaderSlideMinFlingVelocity = 550.0;

/// Minimum displacement (in logical pixels) required alongside a forward fling
/// so accidental tiny flicks do not dismiss the reader.
const double kReaderSlideMinFlingDistance = 24.0;

/// Pure decision helper for [ExtendedImageSlidePage.slideEndHandler].
bool shouldPopReaderSlide({
  required Offset offset,
  required Size pageSize,
  required SlideAxis slideAxis,
  Velocity velocity = Velocity.zero,
}) {
  final Offset velocityOffset = velocity.pixelsPerSecond;

  if (slideAxis == SlideAxis.both) {
    final double axisExtent = Offset(pageSize.width, pageSize.height).distance;
    if (axisExtent <= 0) {
      return false;
    }
    final double distance = offset.distance;
    if (distance <= 0) {
      return false;
    }
    final double projectedVelocity =
        (velocityOffset.dx * offset.dx + velocityOffset.dy * offset.dy) /
            distance;
    if (projectedVelocity <= -kReaderSlideMinFlingVelocity) {
      return false;
    }
    if (projectedVelocity >= kReaderSlideMinFlingVelocity &&
        distance >= kReaderSlideMinFlingDistance) {
      return true;
    }
    final double threshold = math.min(
      axisExtent / kReaderSlideDistanceDivisor,
      kReaderSlideMaxDistanceThreshold,
    );
    return distance >= threshold;
  }

  final double axisOffset;
  final double axisVelocity;
  final double axisExtent;
  if (slideAxis == SlideAxis.horizontal) {
    axisOffset = offset.dx;
    axisVelocity = velocityOffset.dx;
    axisExtent = pageSize.width;
  } else {
    axisOffset = offset.dy;
    axisVelocity = velocityOffset.dy;
    axisExtent = pageSize.height;
  }

  if (axisExtent <= 0) {
    return false;
  }

  final double absOffset = axisOffset.abs();
  final double absVelocity = axisVelocity.abs();
  final double directionProduct = axisVelocity * axisOffset;

  // Cancel and bounce back when the user flicks strongly back toward origin.
  if (directionProduct < 0 && absVelocity >= kReaderSlideMinFlingVelocity) {
    return false;
  }

  // Dismiss quickly on a forward fling with sufficient displacement.
  if (directionProduct > 0 &&
      absVelocity >= kReaderSlideMinFlingVelocity &&
      absOffset >= kReaderSlideMinFlingDistance) {
    return true;
  }

  final double threshold = math.min(
    axisExtent / kReaderSlideDistanceDivisor,
    kReaderSlideMaxDistanceThreshold,
  );
  return absOffset >= threshold;
}

/// Shared [ExtendedImageSlidePage.slideEndHandler] for the horizontal reader.
bool readerSlideEndHandler(
  Offset offset, {
  ExtendedImageSlidePageState? state,
  ScaleEndDetails? details,
}) {
  if (state == null) {
    return false;
  }
  return shouldPopReaderSlide(
    offset: offset,
    pageSize: state.pageSize,
    slideAxis: state.widget.slideAxis,
    velocity: details?.velocity ?? Velocity.zero,
  );
}
