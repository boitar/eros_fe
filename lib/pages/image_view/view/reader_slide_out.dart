import 'dart:math' as math;

import 'package:extended_image/extended_image.dart';
import 'package:flutter/gestures.dart';
import 'package:flutter/scheduler.dart';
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

/// Minimum pullback distance from the peak displacement reached during a drag
/// (in logical pixels) that signals the user changed their mind and is pulling
/// back toward the resting origin.
const double kReaderSlidePullbackDistance = 24.0;

/// Minimum reverse axial velocity (logical pixels per second) that clearly
/// indicates a slow/moderate pullback toward the origin and cancels dismissal.
const double kReaderSlidePullbackVelocity = 150.0;

/// Tracks peak displacement and cancellation state across a single
/// [ExtendedImageSlidePage] gesture so slow pullbacks toward origin accurately
/// cancel dismissal instead of popping.
class ReaderSlideTracker {
  double _peakSignedOffset = 0.0;
  double _peakDistance = 0.0;
  bool _cancelled = false;

  double get peakSignedOffset => _peakSignedOffset;
  double get peakDistance => _peakDistance;
  bool get cancelled => _cancelled;

  void record(Offset offset, SlideAxis slideAxis, {required bool isSliding}) {
    if (!isSliding) {
      reset();
      return;
    }
    if (slideAxis == SlideAxis.both) {
      final double dist = offset.distance;
      if (dist > _peakDistance) {
        _peakDistance = dist;
      }
      return;
    }
    final double axial =
        slideAxis == SlideAxis.horizontal ? offset.dx : offset.dy;
    if (axial == 0.0) {
      return;
    }
    if (_peakSignedOffset != 0.0 && (axial * _peakSignedOffset) < 0) {
      _peakSignedOffset = axial;
    } else if (axial.abs() > _peakSignedOffset.abs()) {
      _peakSignedOffset = axial;
    }
  }

  void markCancelled() {
    _cancelled = true;
  }

  void reset() {
    _peakSignedOffset = 0.0;
    _peakDistance = 0.0;
    _cancelled = false;
  }
}

/// Host interface exposed by the enclosing horizontal reader container so
/// nested slide/paging bridges share global pointer tracking, rebound guards,
/// and build-safe slide cancellation.
abstract class ReaderSlideHost {
  ReaderSlideTracker get tracker;
  int get activePointerCount;
  bool get isSlideAnimatingOrActive;
  bool get isSlideSequenceCancelled;
  void registerAbortCallback(VoidCallback onAbort);
  void unregisterAbortCallback(VoidCallback onAbort);
  void cancelActiveSlide({bool fromDispose = false});
}

/// Exposes an enclosing [ExtendedImageSlidePage]'s [ReaderSlideTracker] and
/// optional [ReaderSlideHost] to descendant slide/paging bridges.
class ReaderSlideTrackerScope extends InheritedWidget {
  const ReaderSlideTrackerScope({
    super.key,
    required this.tracker,
    this.host,
    required super.child,
  });

  final ReaderSlideTracker tracker;
  final ReaderSlideHost? host;

  static ReaderSlideTracker? maybeOf(BuildContext context) {
    return context
        .dependOnInheritedWidgetOfExactType<ReaderSlideTrackerScope>()
        ?.tracker;
  }

  static ReaderSlideHost? hostOf(BuildContext context) {
    return context
        .dependOnInheritedWidgetOfExactType<ReaderSlideTrackerScope>()
        ?.host;
  }

  @override
  bool updateShouldNotify(ReaderSlideTrackerScope oldWidget) {
    return !identical(tracker, oldWidget.tracker) ||
        !identical(host, oldWidget.host);
  }
}

/// Pure decision helper for [ExtendedImageSlidePage.slideEndHandler].
bool shouldPopReaderSlide({
  required Offset offset,
  required Size pageSize,
  required SlideAxis slideAxis,
  Velocity velocity = Velocity.zero,
  double? peakAxisOffset,
  double? peakDistance,
  bool cancelled = false,
}) {
  if (cancelled) {
    return false;
  }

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
    if (projectedVelocity <= -kReaderSlidePullbackVelocity) {
      return false;
    }
    if (peakDistance != null &&
        (peakDistance - distance) >= kReaderSlidePullbackDistance &&
        projectedVelocity <= 0) {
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

  // Cancel and bounce back on any clear reverse fling/pullback velocity.
  if (directionProduct < 0 && absVelocity >= kReaderSlidePullbackVelocity) {
    return false;
  }

  // Cancel when the user dragged to a further peak and deliberately pulled
  // back toward origin without reversing forward again.
  if (peakAxisOffset != null && (peakAxisOffset * axisOffset) > 0) {
    final double retreat = peakAxisOffset.abs() - absOffset;
    if (retreat >= kReaderSlidePullbackDistance && directionProduct <= 0) {
      return false;
    }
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
  ReaderSlideTracker? tracker,
}) {
  if (state == null) {
    tracker?.reset();
    return false;
  }
  final bool shouldPop = shouldPopReaderSlide(
    offset: offset,
    pageSize: state.pageSize,
    slideAxis: state.widget.slideAxis,
    velocity: details?.velocity ?? Velocity.zero,
    peakAxisOffset: tracker?.peakSignedOffset,
    peakDistance: tracker?.peakDistance,
    cancelled: tracker?.cancelled ?? false,
  );
  tracker?.reset();
  return shouldPop;
}

void _cancelStandaloneSlide(
  ExtendedImageSlidePageState? slideState,
  ReaderSlideTracker? tracker, {
  bool fromDispose = false,
}) {
  if (slideState == null ||
      !slideState.mounted ||
      !slideState.isSliding ||
      slideState.backAnimationController.isAnimating) {
    tracker?.reset();
    return;
  }
  tracker?.markCancelled();
  if ((fromDispose ||
          SchedulerBinding.instance.schedulerPhase ==
              SchedulerPhase.persistentCallbacks) &&
      SchedulerBinding.instance.schedulerPhase ==
          SchedulerPhase.persistentCallbacks) {
    SchedulerBinding.instance.addPostFrameCallback((_) {
      if (slideState.mounted &&
          slideState.isSliding &&
          !slideState.backAnimationController.isAnimating) {
        tracker?.markCancelled();
        slideState.endSlide(ScaleEndDetails());
      }
    });
    return;
  }
  slideState.endSlide(ScaleEndDetails());
}

/// Bridges single-finger vertical drag gestures on non-gesture-image reader
/// views (such as double-page spreads wrapped in `PhotoView.customChild`) into
/// the enclosing [ExtendedImageSlidePage], while yielding to horizontal paging,
/// rebound animations, and multi-touch pinch-zoom.
class ReaderVerticalSlideOutBridge extends StatefulWidget {
  const ReaderVerticalSlideOutBridge({
    super.key,
    required this.enabled,
    required this.child,
    this.tracker,
  });

  final ValueGetter<bool> enabled;
  final ReaderSlideTracker? tracker;
  final Widget child;

  @override
  State<ReaderVerticalSlideOutBridge> createState() =>
      _ReaderVerticalSlideOutBridgeState();
}

class _ReaderVerticalSlideOutBridgeState
    extends State<ReaderVerticalSlideOutBridge> {
  final Set<int> _downPointers = <int>{};
  _VerticalSlideDragGestureRecognizer? _recognizer;
  ReaderSlideHost? _host;
  ExtendedImageSlidePageState? _cachedSlidePageState;
  ReaderSlideTracker? _cachedTracker;
  bool _sliding = false;

  ExtendedImageSlidePageState? get _slidePageState =>
      context.findAncestorStateOfType<ExtendedImageSlidePageState>();

  ReaderSlideTracker? get _tracker =>
      widget.tracker ?? _host?.tracker ?? _cachedTracker;

  int get _activePointerCount =>
      math.max(_downPointers.length, _host?.activePointerCount ?? 0);

  void _abortRecognizer() {
    _recognizer?.abortOrCancel();
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    final ReaderSlideHost? nextHost = ReaderSlideTrackerScope.hostOf(context);
    if (!identical(_host, nextHost)) {
      final ReaderSlideHost? previousHost = _host;
      previousHost?.unregisterAbortCallback(_abortRecognizer);
      if (_sliding) {
        _sliding = false;
        if (previousHost != null) {
          previousHost.cancelActiveSlide(fromDispose: true);
        } else {
          _cancelStandaloneSlide(
            _cachedSlidePageState,
            _cachedTracker,
            fromDispose: true,
          );
        }
      }
      _recognizer?.abortOrCancel();
      _host = nextHost;
      _host?.registerAbortCallback(_abortRecognizer);
    }
    _cachedSlidePageState = _slidePageState;
    _cachedTracker =
        widget.tracker ?? ReaderSlideTrackerScope.maybeOf(context);
  }

  @override
  void dispose() {
    final bool wasSliding = _sliding;
    _sliding = false;
    final ReaderSlideHost? host = _host;
    final ExtendedImageSlidePageState? slideState = _cachedSlidePageState;
    final ReaderSlideTracker? tracker = _cachedTracker ?? widget.tracker;
    _host = null;
    _cachedSlidePageState = null;
    _cachedTracker = null;
    host?.unregisterAbortCallback(_abortRecognizer);
    if (wasSliding) {
      if (host != null) {
        host.cancelActiveSlide(fromDispose: true);
      } else {
        _cancelStandaloneSlide(slideState, tracker, fromDispose: true);
      }
    }
    _recognizer = null;
    _downPointers.clear();
    super.dispose();
  }

  bool _canStart() {
    if (!mounted || _sliding) {
      return false;
    }
    if (_activePointerCount > 1) {
      return false;
    }
    if (_host?.isSlideSequenceCancelled ?? false) {
      return false;
    }
    if (!widget.enabled()) {
      return false;
    }
    final ExtendedImageSlidePageState? slideState = _slidePageState;
    if (slideState == null) {
      return false;
    }
    if (slideState.backAnimationController.isAnimating ||
        slideState.isSliding) {
      return false;
    }
    return true;
  }

  void _handleLocalPointerDown(PointerDownEvent event) {
    _downPointers.add(event.pointer);
    if (_activePointerCount > 1) {
      _recognizer?.abortOrCancel();
    }
  }

  void _handleLocalPointerEnd(PointerEvent event) {
    _downPointers.remove(event.pointer);
  }

  void _handleDragStart() {
    if (!mounted) {
      return;
    }
    final ExtendedImageSlidePageState? slideState = _slidePageState;
    if (slideState == null ||
        slideState.backAnimationController.isAnimating ||
        slideState.isSliding) {
      return;
    }
    _sliding = true;
  }

  void _handleDragUpdate(double dy) {
    if (!mounted || !_sliding) {
      return;
    }
    final ExtendedImageSlidePageState? slideState = _slidePageState;
    if (slideState == null || slideState.backAnimationController.isAnimating) {
      return;
    }
    slideState.slide(Offset(0.0, dy));
  }

  void _handleDragEnd(double velocityDy) {
    if (!mounted || !_sliding) {
      return;
    }
    _sliding = false;
    final ExtendedImageSlidePageState? slideState = _slidePageState;
    if (slideState != null &&
        slideState.isSliding &&
        !slideState.backAnimationController.isAnimating) {
      slideState.endSlide(
        ScaleEndDetails(
          velocity: Velocity(pixelsPerSecond: Offset(0.0, velocityDy)),
        ),
      );
    }
  }

  void _handleDragCancel() {
    if (!mounted || !_sliding) {
      return;
    }
    _sliding = false;
    final bool inBuild = SchedulerBinding.instance.schedulerPhase ==
        SchedulerPhase.persistentCallbacks;
    final ReaderSlideHost? host = _host;
    if (host != null) {
      host.cancelActiveSlide(fromDispose: inBuild);
      return;
    }
    _cancelStandaloneSlide(
      _slidePageState,
      _tracker,
      fromDispose: inBuild,
    );
  }

  @override
  Widget build(BuildContext context) {
    return Listener(
      behavior: HitTestBehavior.translucent,
      onPointerDown: _handleLocalPointerDown,
      onPointerUp: _handleLocalPointerEnd,
      onPointerCancel: _handleLocalPointerEnd,
      child: RawGestureDetector(
        behavior: HitTestBehavior.translucent,
        gestures: <Type, GestureRecognizerFactory>{
          _VerticalSlideDragGestureRecognizer:
              GestureRecognizerFactoryWithHandlers<
                _VerticalSlideDragGestureRecognizer
              >(
                () => _VerticalSlideDragGestureRecognizer(
                  debugOwner: this,
                  canStart: _canStart,
                  activePointerCount: () => _activePointerCount,
                ),
                (_VerticalSlideDragGestureRecognizer instance) {
                  _recognizer = instance;
                  instance.canStart = _canStart;
                  instance.activePointerCount = () => _activePointerCount;
                  instance.onStart = _handleDragStart;
                  instance.onUpdate = _handleDragUpdate;
                  instance.onEnd = _handleDragEnd;
                  instance.onCancel = _handleDragCancel;
                },
              ),
        },
        child: widget.child,
      ),
    );
  }
}

/// Bridges unzoomed single-finger horizontal drags inside `PhotoView.customChild`
/// spreads to the enclosing horizontal [Scrollable] (e.g. `PreloadPageView`) so
/// fast single-frame horizontal swipes (`>= kPanSlop`) turn pages cleanly
/// instead of being swallowed by `PhotoView`'s `ScaleGestureRecognizer`, while
/// yielding to vertical slide-out and two-finger pinch-zoom.
class ReaderHorizontalPageTurnBridge extends StatefulWidget {
  const ReaderHorizontalPageTurnBridge({
    super.key,
    required this.enabled,
    required this.child,
  });

  final ValueGetter<bool> enabled;
  final Widget child;

  @override
  State<ReaderHorizontalPageTurnBridge> createState() =>
      _ReaderHorizontalPageTurnBridgeState();
}

class _ActiveDragHandle {
  _ActiveDragHandle({
    required this.drag,
    required this.scrollable,
    required this.position,
  });

  final Drag drag;
  final ScrollableState scrollable;
  final ScrollPosition position;
  bool active = true;

  bool get canStillCancel =>
      active && scrollable.mounted && identical(scrollable.position, position);
}

class _ReaderHorizontalPageTurnBridgeState
    extends State<ReaderHorizontalPageTurnBridge> {
  final Set<int> _downPointers = <int>{};
  _HorizontalPageTurnGestureRecognizer? _recognizer;
  ReaderSlideHost? _host;
  _ActiveDragHandle? _activeDrag;

  int get _activePointerCount =>
      math.max(_downPointers.length, _host?.activePointerCount ?? 0);

  void _abortRecognizer() {
    _recognizer?.abortOrCancel();
  }

  void _cancelActiveDrag({bool fromDispose = false}) {
    final _ActiveDragHandle? handle = _activeDrag;
    if (handle == null) {
      return;
    }
    _activeDrag = null;
    if (!handle.canStillCancel) {
      handle.active = false;
      return;
    }
    if (fromDispose &&
        SchedulerBinding.instance.schedulerPhase ==
            SchedulerPhase.persistentCallbacks) {
      SchedulerBinding.instance.addPostFrameCallback((_) {
        if (handle.canStillCancel) {
          handle.active = false;
          handle.drag.cancel();
        }
      });
      return;
    }
    handle.active = false;
    handle.drag.cancel();
  }

  bool _isHorizontalPagingAllowed() {
    if (!mounted || !widget.enabled()) {
      return false;
    }
    if (_host?.isSlideAnimatingOrActive ?? false) {
      return false;
    }
    final ExtendedImageSlidePageState? slideState =
        context.findAncestorStateOfType<ExtendedImageSlidePageState>();
    if (slideState != null &&
        (slideState.isSliding ||
            slideState.backAnimationController.isAnimating)) {
      return false;
    }
    return true;
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    final ReaderSlideHost? nextHost = ReaderSlideTrackerScope.hostOf(context);
    if (!identical(_host, nextHost)) {
      _host?.unregisterAbortCallback(_abortRecognizer);
      _cancelActiveDrag(fromDispose: true);
      _recognizer?.abortOrCancel();
      _host = nextHost;
      _host?.registerAbortCallback(_abortRecognizer);
    }
  }

  @override
  void dispose() {
    _host?.unregisterAbortCallback(_abortRecognizer);
    _host = null;
    _cancelActiveDrag(fromDispose: true);
    _recognizer = null;
    _downPointers.clear();
    super.dispose();
  }

  bool _canStart() {
    if (!mounted || _activeDrag != null) {
      return false;
    }
    if (_activePointerCount > 1) {
      return false;
    }
    if (!_isHorizontalPagingAllowed()) {
      return false;
    }
    return Scrollable.maybeOf(context, axis: Axis.horizontal) != null;
  }

  void _handleLocalPointerDown(PointerDownEvent event) {
    _downPointers.add(event.pointer);
    if (_activePointerCount > 1) {
      _recognizer?.abortOrCancel();
    }
  }

  void _handleLocalPointerEnd(PointerEvent event) {
    _downPointers.remove(event.pointer);
  }

  void _handleDragStart(Offset globalPosition, Duration? timeStamp) {
    if (!mounted || _activeDrag != null || !_isHorizontalPagingAllowed()) {
      return;
    }
    final ScrollableState? scrollable =
        Scrollable.maybeOf(context, axis: Axis.horizontal);
    if (scrollable == null || !scrollable.mounted) {
      return;
    }
    final ScrollPosition position = scrollable.position;
    late final _ActiveDragHandle handle;
    final Drag drag = position.drag(
      DragStartDetails(
        sourceTimeStamp: timeStamp,
        globalPosition: globalPosition,
        localPosition: globalPosition,
      ),
      () {
        handle.active = false;
        if (identical(_activeDrag, handle)) {
          _activeDrag = null;
        }
      },
    );
    handle = _ActiveDragHandle(
      drag: drag,
      scrollable: scrollable,
      position: position,
    );
    _activeDrag = handle;
  }

  void _handleDragUpdate(
    double dx,
    Offset globalPosition,
    Duration? timeStamp,
  ) {
    final _ActiveDragHandle? handle = _activeDrag;
    if (handle == null) {
      return;
    }
    if (!_isHorizontalPagingAllowed() || !handle.canStillCancel) {
      _cancelActiveDrag();
      _recognizer?.abortOrCancel();
      return;
    }
    handle.drag.update(
      DragUpdateDetails(
        sourceTimeStamp: timeStamp,
        delta: Offset(dx, 0.0),
        primaryDelta: dx,
        globalPosition: globalPosition,
        localPosition: globalPosition,
      ),
    );
  }

  void _handleDragEnd(double velocityDx) {
    final _ActiveDragHandle? handle = _activeDrag;
    if (handle == null) {
      return;
    }
    if (!_isHorizontalPagingAllowed() || !handle.canStillCancel) {
      _cancelActiveDrag();
      return;
    }
    _activeDrag = null;
    handle.active = false;
    handle.drag.end(
      DragEndDetails(
        velocity: Velocity(pixelsPerSecond: Offset(velocityDx, 0.0)),
        primaryVelocity: velocityDx,
      ),
    );
  }

  void _handleDragCancel() {
    _cancelActiveDrag();
  }

  @override
  Widget build(BuildContext context) {
    return Listener(
      behavior: HitTestBehavior.translucent,
      onPointerDown: _handleLocalPointerDown,
      onPointerUp: _handleLocalPointerEnd,
      onPointerCancel: _handleLocalPointerEnd,
      child: RawGestureDetector(
        behavior: HitTestBehavior.translucent,
        gestures: <Type, GestureRecognizerFactory>{
          _HorizontalPageTurnGestureRecognizer:
              GestureRecognizerFactoryWithHandlers<
                _HorizontalPageTurnGestureRecognizer
              >(
                () => _HorizontalPageTurnGestureRecognizer(
                  debugOwner: this,
                  canStart: _canStart,
                  activePointerCount: () => _activePointerCount,
                ),
                (_HorizontalPageTurnGestureRecognizer instance) {
                  _recognizer = instance;
                  instance.canStart = _canStart;
                  instance.activePointerCount = () => _activePointerCount;
                  instance.onStart = _handleDragStart;
                  instance.onUpdate = _handleDragUpdate;
                  instance.onEnd = _handleDragEnd;
                  instance.onCancel = _handleDragCancel;
                },
              ),
        },
        child: widget.child,
      ),
    );
  }
}

class _VerticalSlideDragGestureRecognizer extends OneSequenceGestureRecognizer {
  _VerticalSlideDragGestureRecognizer({
    super.debugOwner,
    required this.canStart,
    required this.activePointerCount,
  });

  ValueGetter<bool> canStart;
  ValueGetter<int> activePointerCount;

  VoidCallback? onStart;
  ValueChanged<double>? onUpdate;
  ValueChanged<double>? onEnd;
  VoidCallback? onCancel;

  int? _primaryPointer;
  Offset _accumulatedDelta = Offset.zero;
  double _pendingExcessDy = 0.0;
  bool _arenaAccepted = false;
  bool _acceptedByThreshold = false;
  bool _started = false;
  bool _cancelled = false;
  VelocityTracker? _velocityTracker;

  @override
  String get debugDescription => 'vertical reader slide-out drag';

  @override
  bool isPointerAllowed(PointerDownEvent event) {
    if (!super.isPointerAllowed(event)) {
      return false;
    }
    if (event.buttons != 0 && event.buttons != kPrimaryButton) {
      return false;
    }
    if (_primaryPointer != null) {
      return true;
    }
    if (activePointerCount() > 1) {
      return false;
    }
    return canStart();
  }

  @override
  void addAllowedPointer(PointerDownEvent event) {
    if (_primaryPointer != null) {
      abortOrCancel();
      return;
    }
    if (!canStart()) {
      return;
    }
    _primaryPointer = event.pointer;
    _accumulatedDelta = Offset.zero;
    _pendingExcessDy = 0.0;
    _arenaAccepted = false;
    _acceptedByThreshold = false;
    _started = false;
    _cancelled = false;
    _velocityTracker = VelocityTracker.withKind(event.kind);
    _velocityTracker!.addPosition(event.timeStamp, event.position);
    startTrackingPointer(event.pointer, event.transform);
  }

  void abortOrCancel() {
    final int? pointer = _primaryPointer;
    if (pointer == null) {
      return;
    }
    if (!_started) {
      resolvePointer(pointer, GestureDisposition.rejected);
      stopTrackingPointer(pointer);
    } else {
      _cancelled = true;
      stopTrackingPointer(pointer);
    }
  }

  void _startGesture() {
    if (_started) {
      return;
    }
    final int? pointer = _primaryPointer;
    if (pointer == null || !canStart()) {
      if (pointer != null) {
        stopTrackingPointer(pointer);
      }
      return;
    }
    _started = true;
    invokeCallback<void>('onStart', () => onStart?.call());
    final double initialDy = _pendingExcessDy;
    _pendingExcessDy = 0.0;
    if (initialDy != 0.0) {
      invokeCallback<void>('onUpdate', () => onUpdate?.call(initialDy));
    }
  }

  @override
  void handleEvent(PointerEvent event) {
    if (event.pointer != _primaryPointer) {
      return;
    }
    if (event is PointerMoveEvent) {
      if (!event.synthesized) {
        _velocityTracker?.addPosition(event.timeStamp, event.position);
      }
      if (!_started) {
        if (activePointerCount() > 1) {
          abortOrCancel();
          return;
        }
        _accumulatedDelta += event.delta;
        final double absDx = _accumulatedDelta.dx.abs();
        final double absDy = _accumulatedDelta.dy.abs();
        final double touchSlop = computeHitSlop(event.kind, gestureSettings);

        if (absDx > touchSlop && absDx >= absDy) {
          abortOrCancel();
          return;
        }
        if (absDy > touchSlop && absDy > absDx) {
          if (!canStart()) {
            abortOrCancel();
            return;
          }
          final double excess = absDy - touchSlop;
          _pendingExcessDy = _accumulatedDelta.dy.sign * excess;
          _acceptedByThreshold = true;
          if (_arenaAccepted) {
            _startGesture();
          } else {
            resolve(GestureDisposition.accepted);
          }
        }
      } else {
        if (activePointerCount() > 1) {
          abortOrCancel();
          return;
        }
        final double dy = event.delta.dy;
        if (dy != 0.0) {
          invokeCallback<void>('onUpdate', () => onUpdate?.call(dy));
        }
      }
    } else if (event is PointerUpEvent) {
      stopTrackingPointer(event.pointer);
    } else if (event is PointerCancelEvent) {
      _cancelled = true;
      stopTrackingPointer(event.pointer);
    }
  }

  @override
  void acceptGesture(int pointer) {
    if (pointer != _primaryPointer) {
      return;
    }
    _arenaAccepted = true;
    if (_acceptedByThreshold) {
      _startGesture();
    }
  }

  @override
  void rejectGesture(int pointer) {
    if (pointer != _primaryPointer) {
      return;
    }
    stopTrackingPointer(pointer);
  }

  @override
  void didStopTrackingLastPointer(int pointer) {
    final bool wasStarted = _started;
    final bool wasCancelled = _cancelled;
    final VelocityTracker? tracker = _velocityTracker;

    _primaryPointer = null;
    _accumulatedDelta = Offset.zero;
    _pendingExcessDy = 0.0;
    _arenaAccepted = false;
    _acceptedByThreshold = false;
    _started = false;
    _cancelled = false;
    _velocityTracker = null;

    if (wasStarted) {
      if (wasCancelled) {
        invokeCallback<void>('onCancel', () => onCancel?.call());
      } else {
        final Velocity rawVelocity = tracker?.getVelocity() ?? Velocity.zero;
        final double clampedDy = rawVelocity.pixelsPerSecond.dy.clamp(
          -kMaxFlingVelocity,
          kMaxFlingVelocity,
        );
        invokeCallback<void>('onEnd', () => onEnd?.call(clampedDy));
      }
    } else {
      resolve(GestureDisposition.rejected);
    }
  }
}

class _HorizontalPageTurnGestureRecognizer
    extends OneSequenceGestureRecognizer {
  _HorizontalPageTurnGestureRecognizer({
    super.debugOwner,
    required this.canStart,
    required this.activePointerCount,
  });

  ValueGetter<bool> canStart;
  ValueGetter<int> activePointerCount;

  void Function(Offset globalPosition, Duration? timeStamp)? onStart;
  void Function(double dx, Offset globalPosition, Duration? timeStamp)? onUpdate;
  ValueChanged<double>? onEnd;
  VoidCallback? onCancel;

  int? _primaryPointer;
  Offset _accumulatedDelta = Offset.zero;
  Offset _lastPosition = Offset.zero;
  Duration? _lastTimeStamp;
  double _pendingExcessDx = 0.0;
  bool _arenaAccepted = false;
  bool _acceptedByThreshold = false;
  bool _started = false;
  bool _cancelled = false;
  VelocityTracker? _velocityTracker;

  @override
  String get debugDescription => 'horizontal reader spread page turn drag';

  @override
  bool isPointerAllowed(PointerDownEvent event) {
    if (!super.isPointerAllowed(event)) {
      return false;
    }
    if (event.buttons != 0 && event.buttons != kPrimaryButton) {
      return false;
    }
    if (_primaryPointer != null) {
      return true;
    }
    if (activePointerCount() > 1) {
      return false;
    }
    return canStart();
  }

  @override
  void addAllowedPointer(PointerDownEvent event) {
    if (_primaryPointer != null) {
      abortOrCancel();
      return;
    }
    if (!canStart()) {
      return;
    }
    _primaryPointer = event.pointer;
    _accumulatedDelta = Offset.zero;
    _lastPosition = event.position;
    _lastTimeStamp = event.timeStamp;
    _pendingExcessDx = 0.0;
    _arenaAccepted = false;
    _acceptedByThreshold = false;
    _started = false;
    _cancelled = false;
    _velocityTracker = VelocityTracker.withKind(event.kind);
    _velocityTracker!.addPosition(event.timeStamp, event.position);
    startTrackingPointer(event.pointer, event.transform);
  }

  void abortOrCancel() {
    final int? pointer = _primaryPointer;
    if (pointer == null) {
      return;
    }
    if (!_started) {
      resolvePointer(pointer, GestureDisposition.rejected);
      stopTrackingPointer(pointer);
    } else {
      _cancelled = true;
      stopTrackingPointer(pointer);
    }
  }

  void _startGesture() {
    if (_started) {
      return;
    }
    final int? pointer = _primaryPointer;
    if (pointer == null || !canStart()) {
      if (pointer != null) {
        stopTrackingPointer(pointer);
      }
      return;
    }
    _started = true;
    invokeCallback<void>(
      'onStart',
      () => onStart?.call(_lastPosition, _lastTimeStamp),
    );
    final double initialDx = _pendingExcessDx;
    _pendingExcessDx = 0.0;
    if (initialDx != 0.0) {
      invokeCallback<void>(
        'onUpdate',
        () => onUpdate?.call(initialDx, _lastPosition, _lastTimeStamp),
      );
    }
  }

  @override
  void handleEvent(PointerEvent event) {
    if (event.pointer != _primaryPointer) {
      return;
    }
    if (event is PointerMoveEvent) {
      _lastPosition = event.position;
      _lastTimeStamp = event.timeStamp;
      if (!event.synthesized) {
        _velocityTracker?.addPosition(event.timeStamp, event.position);
      }
      if (!_started) {
        if (activePointerCount() > 1) {
          abortOrCancel();
          return;
        }
        _accumulatedDelta += event.delta;
        final double absDx = _accumulatedDelta.dx.abs();
        final double absDy = _accumulatedDelta.dy.abs();
        final double touchSlop = computeHitSlop(event.kind, gestureSettings);

        if (absDy > touchSlop && absDy >= absDx) {
          abortOrCancel();
          return;
        }
        if (absDx > touchSlop && absDx > absDy) {
          if (!canStart()) {
            abortOrCancel();
            return;
          }
          final double excess = absDx - touchSlop;
          _pendingExcessDx = _accumulatedDelta.dx.sign * excess;
          _acceptedByThreshold = true;
          if (_arenaAccepted) {
            _startGesture();
          } else {
            resolve(GestureDisposition.accepted);
          }
        }
      } else {
        if (activePointerCount() > 1) {
          abortOrCancel();
          return;
        }
        final double dx = event.delta.dx;
        if (dx != 0.0) {
          invokeCallback<void>(
            'onUpdate',
            () => onUpdate?.call(dx, event.position, event.timeStamp),
          );
        }
      }
    } else if (event is PointerUpEvent) {
      stopTrackingPointer(event.pointer);
    } else if (event is PointerCancelEvent) {
      _cancelled = true;
      stopTrackingPointer(event.pointer);
    }
  }

  @override
  void acceptGesture(int pointer) {
    if (pointer != _primaryPointer) {
      return;
    }
    _arenaAccepted = true;
    if (_acceptedByThreshold) {
      _startGesture();
    }
  }

  @override
  void rejectGesture(int pointer) {
    if (pointer != _primaryPointer) {
      return;
    }
    stopTrackingPointer(pointer);
  }

  @override
  void didStopTrackingLastPointer(int pointer) {
    final bool wasStarted = _started;
    final bool wasCancelled = _cancelled;
    final VelocityTracker? tracker = _velocityTracker;

    _primaryPointer = null;
    _accumulatedDelta = Offset.zero;
    _lastPosition = Offset.zero;
    _lastTimeStamp = null;
    _pendingExcessDx = 0.0;
    _arenaAccepted = false;
    _acceptedByThreshold = false;
    _started = false;
    _cancelled = false;
    _velocityTracker = null;

    if (wasStarted) {
      if (wasCancelled) {
        invokeCallback<void>('onCancel', () => onCancel?.call());
      } else {
        final Velocity rawVelocity = tracker?.getVelocity() ?? Velocity.zero;
        final double clampedDx = rawVelocity.pixelsPerSecond.dx.clamp(
          -kMaxFlingVelocity,
          kMaxFlingVelocity,
        );
        invokeCallback<void>('onEnd', () => onEnd?.call(clampedDx));
      }
    } else {
      resolve(GestureDisposition.rejected);
    }
  }
}
