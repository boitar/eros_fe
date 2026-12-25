import 'dart:math' as math;
import 'dart:ui' show lerpDouble;

import 'package:flutter/cupertino.dart';
import 'package:flutter/gestures.dart';
import 'package:flutter/scheduler.dart';
import 'package:get/get.dart';

/// High-priority start-edge gesture strip width, matching native iOS.
const double kFullScreenBackEdgeWidth = 20.0;

/// Shortened drag fraction of screen width needed to pop when released slowly
/// (`controller.value <= 0.72`).
const double kShortenedPopDistanceThreshold = 0.28;

/// Classic Cupertino drag fraction of screen width when shortened dismissal is
/// inactive (e.g. left-edge back while `enableSlideOutPage` is off).
const double kDefaultPopDistanceThreshold = 0.50;

/// Minimum horizontal fling velocity (in screen widths per second) for
/// shortened interactive dismissal / reverse-fling cancellation.
const double kShortenedMinFlingVelocity = 0.65;

/// Classic Cupertino minimum fling velocity (in screen widths per second).
const double kDefaultMinFlingVelocity = 1.0;

const int _kMaxDroppedSwipePageForwardAnimationTime = 800;
const int _kMaxPageBackAnimationTime = 300;
const int _kMaxPagePopAnimationTime = 350;

/// Interactive back swipe only responds to touch/stylus input, excluding
/// desktop mouse pointers so text selection in [SelectionArea] /
/// [SelectableText] works undisturbed across the entire viewport (including
/// near the left edge).
const Set<PointerDeviceKind> _kTouchPointerKinds = <PointerDeviceKind>{
  PointerDeviceKind.touch,
  PointerDeviceKind.stylus,
  PointerDeviceKind.invertedStylus,
};

typedef FullScreenBackPredicate = bool Function(
  BuildContext context,
  PageRoute<dynamic> route,
);

typedef FullScreenBackGestureCallback = void Function(
  BuildContext context,
  PageRoute<dynamic> route,
);

AnimationController? _routeControllerOf(PageRoute<dynamic> route) {
  // ignore: invalid_use_of_protected_member
  return route.controller;
}

/// Whether an interactive back swipe is currently driving [route]'s navigator.
bool isFullScreenBackGestureInProgress(PageRoute<dynamic> route) {
  return route.navigator?.userGestureInProgress ?? false;
}

/// Standard Cupertino preconditions for starting an interactive pop gesture.
bool isRoutePopGestureAllowed<T>(PageRoute<T> route) {
  if (route.isFirst) {
    return false;
  }
  if (route.willHandlePopInternally) {
    return false;
  }
  if (route.popDisposition == RoutePopDisposition.doNotPop) {
    return false;
  }
  if (route.fullscreenDialog) {
    return false;
  }
  if (route.animation?.status != AnimationStatus.completed) {
    return false;
  }
  if (route.secondaryAnimation?.status != AnimationStatus.dismissed) {
    return false;
  }
  final NavigatorState? navigator = route.navigator;
  if (navigator == null || navigator.userGestureInProgress) {
    return false;
  }
  return _routeControllerOf(route) != null;
}

/// Drives a [PageRoute]'s real [AnimationController] during an interactive
/// back swipe, guaranteeing paired `didStartUserGesture` / `didStopUserGesture`
/// notifications across pop, cancel, interruption, and widget disposal.
class FullScreenBackGestureController<T> {
  FullScreenBackGestureController({
    required this.navigator,
    required this.controller,
    required this.getIsActive,
    required this.getIsCurrent,
    required this.popDistanceThreshold,
    required this.minFlingVelocity,
    this.onSettled,
  }) {
    navigator.didStartUserGesture();
  }

  final AnimationController controller;
  final NavigatorState navigator;
  final ValueGetter<bool> getIsActive;
  final ValueGetter<bool> getIsCurrent;
  final double popDistanceThreshold;
  final double minFlingVelocity;
  final VoidCallback? onSettled;

  bool _ended = false;
  bool _pendingDeferredCancel = false;
  bool _didStopUserGesture = false;
  AnimationStatusListener? _statusListener;

  void _stopUserGestureOnce({bool fromDispose = false}) {
    if (_didStopUserGesture) {
      return;
    }
    _didStopUserGesture = true;
    if (_statusListener != null) {
      controller.removeStatusListener(_statusListener!);
      _statusListener = null;
    }
    onSettled?.call();
    if (!navigator.mounted) {
      return;
    }
    if (fromDispose &&
        SchedulerBinding.instance.schedulerPhase ==
            SchedulerPhase.persistentCallbacks) {
      SchedulerBinding.instance.addPostFrameCallback((_) {
        if (navigator.mounted && navigator.userGestureInProgress) {
          navigator.didStopUserGesture();
        }
      });
    } else if (navigator.userGestureInProgress) {
      navigator.didStopUserGesture();
    }
  }

  /// Applies a logical fractional drag delta (`> 0` moves toward dismissal).
  void dragUpdate(double delta) {
    if (_ended) {
      return;
    }
    final double previous = controller.value;
    final double next = (previous - delta).clamp(0.0, 1.0);
    // TransitionRoute flips overlayEntries.first.opaque = false on
    // `forward`/`reverse` status transitions, not on `dismissed`. Ensure a
    // single huge drag step from 1.0 to 0.0 visits an intermediate value first
    // so opaque routes always reveal the route beneath them.
    if (previous == 1.0 && next == 0.0) {
      controller.value = 1.0 - 1e-6;
    }
    controller.value = next;
  }

  /// Explicitly cancels the interactive drag (e.g. on [PointerCancelEvent],
  /// a second touch joining mid-drag, or an active participant unmounting).
  /// Always springs back to `1.0` when this route is still current, never
  /// popping even past the distance threshold.
  void cancel({bool fromDispose = false}) {
    if (_ended) {
      return;
    }
    if (fromDispose &&
        SchedulerBinding.instance.schedulerPhase ==
            SchedulerPhase.persistentCallbacks) {
      if (_pendingDeferredCancel) {
        return;
      }
      _pendingDeferredCancel = true;
      SchedulerBinding.instance.addPostFrameCallback((_) {
        _pendingDeferredCancel = false;
        if (!_ended) {
          dragEnd(0.0, cancelled: true);
        }
      });
      return;
    }
    dragEnd(0.0, cancelled: true, fromDispose: fromDispose);
  }

  /// Finishes the interactive drag with [velocity] in logical screen widths per
  /// second (`> 0` flings toward dismissal, `< 0` flings back to stay).
  void dragEnd(
    double velocity, {
    bool cancelled = false,
    bool fromDispose = false,
  }) {
    if (_ended) {
      return;
    }
    _ended = true;
    _pendingDeferredCancel = false;

    const Curve animationCurve = Curves.fastEaseInToSlowEaseOut;
    final bool isCurrent = getIsCurrent();
    final bool animateForward;

    if (!isCurrent) {
      animateForward = getIsActive();
    } else if (cancelled) {
      animateForward = true;
    } else if (velocity.abs() >= minFlingVelocity) {
      animateForward = velocity <= 0;
    } else {
      animateForward = controller.value > (1.0 - popDistanceThreshold);
    }

    if (animateForward) {
      if (controller.value < 1.0) {
        final int forwardMs = math.min(
          lerpDouble(
            _kMaxDroppedSwipePageForwardAnimationTime,
            0,
            controller.value,
          )!
              .floor(),
          _kMaxPageBackAnimationTime,
        );
        controller.animateTo(
          1.0,
          duration: Duration(milliseconds: forwardMs),
          curve: animationCurve,
        );
      }
    } else {
      if (isCurrent) {
        navigator.pop();
      }
      if (controller.isAnimating) {
        final int backMs = math.min(
          lerpDouble(
            0,
            _kMaxDroppedSwipePageForwardAnimationTime,
            controller.value,
          )!
              .floor(),
          _kMaxPagePopAnimationTime,
        );
        controller.animateBack(
          0.0,
          duration: Duration(milliseconds: backMs),
          curve: animationCurve,
        );
      }
    }

    if (controller.isAnimating) {
      _statusListener = (AnimationStatus status) {
        if (!status.isAnimating) {
          _stopUserGestureOnce();
        }
      };
      controller.addStatusListener(_statusListener!);
    } else {
      _stopUserGestureOnce(fromDispose: fromDispose);
    }
  }

  /// Cleans up any active listener or in-flight user gesture if the owning
  /// detector is disposed unexpectedly before settling.
  void dispose() {
    if (!_ended) {
      _ended = true;
      if (getIsCurrent() && controller.value < 1.0) {
        controller.value = 1.0;
      }
    }
    _stopUserGestureOnce(fromDispose: true);
  }
}

/// Cupertino page transition with dual-zone interactive back gestures:
/// - A high-priority start-edge strip (20pt + safe area) that stays active
///   whenever standard Cupertino back swipe is allowed and [edgeEnabled]
///   (if provided) returns `true`.
/// - An ancestor full-screen interior drag recognizer that yields to child
///   horizontal scrollables/drags, filters out mouse pointers and multi-touch,
///   and only activates when [fullScreenEnabled] returns `true`.
class FullScreenBackCupertinoTransition extends CustomTransition {
  FullScreenBackCupertinoTransition({
    required this.fullScreenEnabled,
    this.edgeEnabled,
    this.shortenedThresholdEnabled,
    this.onGestureStart,
    this.edgeGestureWidth = kFullScreenBackEdgeWidth,
  });

  final FullScreenBackPredicate fullScreenEnabled;
  final FullScreenBackPredicate? edgeEnabled;
  final FullScreenBackPredicate? shortenedThresholdEnabled;
  final FullScreenBackGestureCallback? onGestureStart;
  final double edgeGestureWidth;

  @override
  Widget buildTransition(
    BuildContext context,
    Curve? curve,
    Alignment? alignment,
    Animation<double> animation,
    Animation<double> secondaryAnimation,
    Widget child,
  ) {
    final ModalRoute<dynamic>? modalRoute = ModalRoute.of(context);
    final PageRoute<dynamic>? route =
        modalRoute is PageRoute<dynamic> ? modalRoute : null;
    final bool linearTransition =
        route != null && isFullScreenBackGestureInProgress(route);

    if (route != null && route.fullscreenDialog) {
      return CupertinoFullscreenDialogTransition(
        primaryRouteAnimation: animation,
        secondaryRouteAnimation: secondaryAnimation,
        linearTransition: linearTransition,
        child: child,
      );
    }

    final Widget wrappedChild = route == null
        ? child
        : FullScreenBackGestureDetector<dynamic>(
            route: route,
            edgeGestureWidth: edgeGestureWidth,
            edgeEnabled: edgeEnabled,
            fullScreenEnabled: fullScreenEnabled,
            shortenedThresholdEnabled:
                shortenedThresholdEnabled ?? fullScreenEnabled,
            onGestureStart: onGestureStart,
            child: child,
          );

    return CupertinoPageTransition(
      primaryRouteAnimation: animation,
      secondaryRouteAnimation: secondaryAnimation,
      linearTransition: linearTransition,
      child: wrappedChild,
    );
  }
}

/// Host interface exposed through [FullScreenBackGestureScope] so descendant
/// widgets wrapped inside a [ScaleGestureRecognizer] (such as `PhotoView`) can
/// arbitrate single-finger return drags before `ScaleGestureRecognizer` claims
/// fast single-frame moves (`>= kPanSlop`), while sharing the route's single
/// gesture controller and multi-touch cancellation state.
abstract class FullScreenBackGestureHost {
  bool canStartInteriorGesture();
  TextDirection get textDirection;
  int get activePointerCount;
  void registerAbortCallback(VoidCallback onAbort);
  void unregisterAbortCallback(VoidCallback onAbort);
  void handleDragStart(Object owner);
  void handleDragUpdate(Object owner, double dx);
  void handleDragEnd(Object owner, double velocityDx);
  void handleDragCancel(Object owner, {bool fromDispose = false});
}

/// Provides the enclosing [FullScreenBackGestureDetector] host to descendants.
class FullScreenBackGestureScope extends InheritedWidget {
  const FullScreenBackGestureScope({
    super.key,
    required this.host,
    required super.child,
  });

  final FullScreenBackGestureHost host;

  static FullScreenBackGestureHost? maybeOf(BuildContext context) {
    return context
        .dependOnInheritedWidgetOfExactType<FullScreenBackGestureScope>()
        ?.host;
  }

  @override
  bool updateShouldNotify(FullScreenBackGestureScope oldWidget) {
    return !identical(host, oldWidget.host);
  }
}

/// Places a directional back-drag participant inside a descendant subtree (e.g.
/// inside `PhotoView.customChild`'s `child`) so return-direction drags are
/// arbitrated before an enclosing `ScaleGestureRecognizer`, while yielding to
/// inner vertical scrollables and aborting on multi-touch.
class FullScreenBackGestureParticipant extends StatefulWidget {
  const FullScreenBackGestureParticipant({
    super.key,
    required this.child,
    this.enabled,
  });

  final Widget child;
  final ValueGetter<bool>? enabled;

  @override
  State<FullScreenBackGestureParticipant> createState() =>
      _FullScreenBackGestureParticipantState();
}

class _FullScreenBackGestureParticipantState
    extends State<FullScreenBackGestureParticipant> {
  FullScreenBackGestureHost? _host;
  _DirectionalBackDragGestureRecognizer? _recognizer;

  void _abortRecognizer() {
    _recognizer?.abortOrCancel();
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    final FullScreenBackGestureHost? nextHost =
        FullScreenBackGestureScope.maybeOf(context);
    if (!identical(_host, nextHost)) {
      final FullScreenBackGestureHost? previousHost = _host;
      previousHost?.unregisterAbortCallback(_abortRecognizer);
      previousHost?.handleDragCancel(this, fromDispose: true);
      _recognizer?.abortOrCancel();
      _host = nextHost;
      _host?.registerAbortCallback(_abortRecognizer);
    }
  }

  @override
  void dispose() {
    final FullScreenBackGestureHost? host = _host;
    _host = null;
    host?.unregisterAbortCallback(_abortRecognizer);
    host?.handleDragCancel(this, fromDispose: true);
    _recognizer = null;
    super.dispose();
  }

  bool _canStart() {
    final FullScreenBackGestureHost? host = _host;
    if (host == null) {
      return false;
    }
    if (widget.enabled != null && !widget.enabled!()) {
      return false;
    }
    return host.canStartInteriorGesture();
  }

  @override
  Widget build(BuildContext context) {
    final FullScreenBackGestureHost? host = _host;
    if (host == null) {
      return widget.child;
    }
    return RawGestureDetector(
      behavior: HitTestBehavior.translucent,
      gestures: <Type, GestureRecognizerFactory>{
        _DirectionalBackDragGestureRecognizer:
            GestureRecognizerFactoryWithHandlers<
              _DirectionalBackDragGestureRecognizer
            >(
              () => _DirectionalBackDragGestureRecognizer(
                debugOwner: this,
                supportedDevices: _kTouchPointerKinds,
                canStart: _canStart,
                textDirection: () => host.textDirection,
                activePointerCount: () => host.activePointerCount,
              ),
              (_DirectionalBackDragGestureRecognizer instance) {
                _recognizer = instance;
                instance.canStart = _canStart;
                instance.textDirection = () => host.textDirection;
                instance.activePointerCount = () => host.activePointerCount;
                instance.onStart = () => host.handleDragStart(this);
                instance.onUpdate = (double dx) =>
                    host.handleDragUpdate(this, dx);
                instance.onEnd = (double velocityDx) =>
                    host.handleDragEnd(this, velocityDx);
                instance.onCancel = () => host.handleDragCancel(this);
              },
            ),
      },
      child: widget.child,
    );
  }
}

/// Dual-zone interactive Cupertino back gesture detector.
class FullScreenBackGestureDetector<T> extends StatefulWidget {
  const FullScreenBackGestureDetector({
    super.key,
    required this.route,
    required this.fullScreenEnabled,
    required this.shortenedThresholdEnabled,
    required this.child,
    this.edgeEnabled,
    this.onGestureStart,
    this.edgeGestureWidth = kFullScreenBackEdgeWidth,
  });

  final PageRoute<T> route;
  final FullScreenBackPredicate? edgeEnabled;
  final FullScreenBackPredicate fullScreenEnabled;
  final FullScreenBackPredicate shortenedThresholdEnabled;
  final FullScreenBackGestureCallback? onGestureStart;
  final double edgeGestureWidth;
  final Widget child;

  @override
  State<FullScreenBackGestureDetector<T>> createState() =>
      _FullScreenBackGestureDetectorState<T>();
}

class _FullScreenBackGestureDetectorState<T>
    extends State<FullScreenBackGestureDetector<T>>
    implements FullScreenBackGestureHost {
  FullScreenBackGestureController<T>? _backGestureController;
  FullScreenBackGestureController<T>? _settlingGestureController;
  Object? _activeDragOwner;

  final Object _edgeOwner = Object();
  final Object _interiorOwner = Object();

  late _DirectionalBackDragGestureRecognizer _edgeRecognizer;
  _DirectionalBackDragGestureRecognizer? _interiorRecognizer;
  final Set<VoidCallback> _abortCallbacks = <VoidCallback>{};

  final Set<int> _downPointers = <int>{};
  bool _globalPointerRouteAttached = false;
  TextDirection _textDirection = TextDirection.ltr;

  @override
  TextDirection get textDirection => _textDirection;

  @override
  int get activePointerCount => _downPointers.length;

  @override
  void initState() {
    super.initState();
    _edgeRecognizer = _DirectionalBackDragGestureRecognizer(
      debugOwner: this,
      supportedDevices: _kTouchPointerKinds,
      canStart: _canStartEdgeGesture,
      textDirection: () => _textDirection,
      activePointerCount: () => _downPointers.length,
    );
    _edgeRecognizer.onStart = () => handleDragStart(_edgeOwner);
    _edgeRecognizer.onUpdate = (double dx) => handleDragUpdate(_edgeOwner, dx);
    _edgeRecognizer.onEnd = (double velocityDx) =>
        handleDragEnd(_edgeOwner, velocityDx);
    _edgeRecognizer.onCancel = () => handleDragCancel(_edgeOwner);
  }

  @override
  void dispose() {
    _detachGlobalPointerRoute();
    _edgeRecognizer.dispose();
    _interiorRecognizer = null;
    _abortCallbacks.clear();
    _downPointers.clear();
    _activeDragOwner = null;
    _backGestureController?.dispose();
    _backGestureController = null;
    _settlingGestureController?.dispose();
    _settlingGestureController = null;
    super.dispose();
  }

  void _attachGlobalPointerRoute() {
    if (_globalPointerRouteAttached) {
      return;
    }
    _globalPointerRouteAttached = true;
    GestureBinding.instance.pointerRouter.addGlobalRoute(
      _handleGlobalPointerEvent,
    );
  }

  void _detachGlobalPointerRoute() {
    if (!_globalPointerRouteAttached) {
      return;
    }
    _globalPointerRouteAttached = false;
    GestureBinding.instance.pointerRouter.removeGlobalRoute(
      _handleGlobalPointerEvent,
    );
  }

  void _maybeDetachGlobalPointerRoute() {
    if (_downPointers.isEmpty && _backGestureController == null) {
      _detachGlobalPointerRoute();
    }
  }

  void _abortAllAndCancelActive() {
    _edgeRecognizer.abortOrCancel();
    _interiorRecognizer?.abortOrCancel();
    for (final VoidCallback onAbort in List<VoidCallback>.of(_abortCallbacks)) {
      onAbort();
    }
    final FullScreenBackGestureController<T>? active = _backGestureController;
    if (active != null) {
      _activeDragOwner = null;
      _backGestureController = null;
      active.cancel();
    }
    _maybeDetachGlobalPointerRoute();
  }

  @override
  void registerAbortCallback(VoidCallback onAbort) {
    _abortCallbacks.add(onAbort);
  }

  @override
  void unregisterAbortCallback(VoidCallback onAbort) {
    _abortCallbacks.remove(onAbort);
  }

  bool _canStartEdgeGesture() {
    if (!mounted || _backGestureController != null) {
      return false;
    }
    if (!isRoutePopGestureAllowed(widget.route)) {
      return false;
    }
    final FullScreenBackPredicate? edgePredicate = widget.edgeEnabled;
    if (edgePredicate != null && !edgePredicate(context, widget.route)) {
      return false;
    }
    return true;
  }

  @override
  bool canStartInteriorGesture() {
    if (!_canStartEdgeGesture()) {
      return false;
    }
    return widget.fullScreenEnabled(context, widget.route);
  }

  double _convertToLogical(double value) {
    return switch (_textDirection) {
      TextDirection.rtl => -value,
      TextDirection.ltr => value,
    };
  }

  void _handleLocalPointerDown(PointerDownEvent event) {
    _attachGlobalPointerRoute();
    _downPointers.add(event.pointer);
    if (_downPointers.length > 1) {
      _abortAllAndCancelActive();
    }
  }

  void _handleGlobalPointerEvent(PointerEvent event) {
    if (event is PointerDownEvent) {
      _downPointers.add(event.pointer);
      if (_downPointers.length > 1) {
        _abortAllAndCancelActive();
      }
    } else if (event is PointerUpEvent || event is PointerCancelEvent) {
      _downPointers.remove(event.pointer);
      _maybeDetachGlobalPointerRoute();
    }
  }

  void _handleEdgePointerDown(PointerDownEvent event) {
    if (_canStartEdgeGesture()) {
      _edgeRecognizer.addPointer(event);
    }
  }

  @override
  void handleDragStart(Object owner) {
    if (!mounted || _backGestureController != null) {
      return;
    }
    if (!_canStartEdgeGesture()) {
      return;
    }
    final AnimationController? controller = _routeControllerOf(widget.route);
    final NavigatorState? navigator = widget.route.navigator;
    if (controller == null || navigator == null) {
      return;
    }
    final bool shortened =
        widget.shortenedThresholdEnabled(context, widget.route);
    late final FullScreenBackGestureController<T> gestureController;
    gestureController = FullScreenBackGestureController<T>(
      navigator: navigator,
      controller: controller,
      getIsActive: () => widget.route.isActive,
      getIsCurrent: () => widget.route.isCurrent,
      popDistanceThreshold: shortened
          ? kShortenedPopDistanceThreshold
          : kDefaultPopDistanceThreshold,
      minFlingVelocity: shortened
          ? kShortenedMinFlingVelocity
          : kDefaultMinFlingVelocity,
      onSettled: () {
        if (identical(_settlingGestureController, gestureController)) {
          _settlingGestureController = null;
        }
      },
    );
    _activeDragOwner = owner;
    _backGestureController = gestureController;
    _settlingGestureController = gestureController;
    _attachGlobalPointerRoute();
    widget.onGestureStart?.call(context, widget.route);
  }

  @override
  void handleDragUpdate(Object owner, double dx) {
    if (!mounted ||
        _backGestureController == null ||
        !identical(_activeDragOwner, owner)) {
      return;
    }
    final double width = context.size?.width ?? 0.0;
    if (width <= 0.0) {
      return;
    }
    _backGestureController!.dragUpdate(_convertToLogical(dx / width));
  }

  @override
  void handleDragEnd(Object owner, double velocityDx) {
    if (!mounted ||
        _backGestureController == null ||
        !identical(_activeDragOwner, owner)) {
      return;
    }
    final double width = context.size?.width ?? 0.0;
    final double logicalVelocity =
        width > 0.0 ? _convertToLogical(velocityDx / width) : 0.0;
    final FullScreenBackGestureController<T> controller =
        _backGestureController!;
    _activeDragOwner = null;
    _backGestureController = null;
    controller.dragEnd(logicalVelocity);
    _maybeDetachGlobalPointerRoute();
  }

  @override
  void handleDragCancel(Object owner, {bool fromDispose = false}) {
    if (!mounted ||
        _backGestureController == null ||
        !identical(_activeDragOwner, owner)) {
      return;
    }
    final FullScreenBackGestureController<T> controller =
        _backGestureController!;
    _activeDragOwner = null;
    _backGestureController = null;
    controller.cancel(fromDispose: fromDispose);
    _maybeDetachGlobalPointerRoute();
  }

  @override
  Widget build(BuildContext context) {
    assert(debugCheckHasDirectionality(context));
    _textDirection = Directionality.of(context);
    final EdgeInsets padding = MediaQuery.paddingOf(context);
    final double edgeInset = _textDirection == TextDirection.rtl
        ? padding.right
        : padding.left;
    final double dragAreaWidth = math.max(edgeInset, widget.edgeGestureWidth);

    return Listener(
      behavior: HitTestBehavior.translucent,
      onPointerDown: _handleLocalPointerDown,
      child: Stack(
        fit: StackFit.passthrough,
        children: <Widget>[
          RawGestureDetector(
            behavior: HitTestBehavior.translucent,
            gestures: <Type, GestureRecognizerFactory>{
              _DirectionalBackDragGestureRecognizer:
                  GestureRecognizerFactoryWithHandlers<
                    _DirectionalBackDragGestureRecognizer
                  >(
                    () => _DirectionalBackDragGestureRecognizer(
                      debugOwner: this,
                      supportedDevices: _kTouchPointerKinds,
                      canStart: canStartInteriorGesture,
                      textDirection: () => _textDirection,
                      activePointerCount: () => _downPointers.length,
                    ),
                    (_DirectionalBackDragGestureRecognizer instance) {
                      _interiorRecognizer = instance;
                      instance.canStart = canStartInteriorGesture;
                      instance.textDirection = () => _textDirection;
                      instance.activePointerCount = () => _downPointers.length;
                      instance.onStart = () => handleDragStart(_interiorOwner);
                      instance.onUpdate = (double dx) =>
                          handleDragUpdate(_interiorOwner, dx);
                      instance.onEnd = (double velocityDx) =>
                          handleDragEnd(_interiorOwner, velocityDx);
                      instance.onCancel = () =>
                          handleDragCancel(_interiorOwner);
                    },
                  ),
            },
            child: FullScreenBackGestureScope(
              host: this,
              child: widget.child,
            ),
          ),
          PositionedDirectional(
            start: 0.0,
            width: dragAreaWidth,
            top: 0.0,
            bottom: 0.0,
            child: Listener(
              behavior: HitTestBehavior.translucent,
              onPointerDown: _handleEdgePointerDown,
            ),
          ),
        ],
      ),
    );
  }
}

/// One-directional horizontal drag recognizer that accepts only back-direction
/// horizontal drags (`dx > 0 && |dx| > |dy|` in LTR; `dx < 0 && |dx| > |dy|`
/// in RTL) after crossing touch slop, immediately rejecting opposite-direction,
/// vertical, or multi-touch interactions without claiming the gesture arena.
class _DirectionalBackDragGestureRecognizer
    extends OneSequenceGestureRecognizer {
  _DirectionalBackDragGestureRecognizer({
    super.debugOwner,
    super.supportedDevices,
    required this.canStart,
    required this.textDirection,
    this.activePointerCount,
  });

  ValueGetter<bool> canStart;
  ValueGetter<TextDirection> textDirection;
  ValueGetter<int>? activePointerCount;

  VoidCallback? onStart;
  ValueChanged<double>? onUpdate;
  ValueChanged<double>? onEnd;
  VoidCallback? onCancel;

  int? _primaryPointer;
  Offset _accumulatedDelta = Offset.zero;
  double _pendingExcessDx = 0.0;
  bool _arenaAccepted = false;
  bool _acceptedByThreshold = false;
  bool _started = false;
  bool _cancelled = false;
  VelocityTracker? _velocityTracker;

  @override
  String get debugDescription => 'directional back drag';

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
    if ((activePointerCount?.call() ?? 0) > 1) {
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
    _pendingExcessDx = 0.0;
    _arenaAccepted = false;
    _acceptedByThreshold = false;
    _started = false;
    _cancelled = false;
    _velocityTracker = VelocityTracker.withKind(event.kind);
    _velocityTracker!.addPosition(event.timeStamp, event.localPosition);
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
    final double initialDx = _pendingExcessDx;
    _pendingExcessDx = 0.0;
    if (initialDx != 0.0) {
      invokeCallback<void>('onUpdate', () => onUpdate?.call(initialDx));
    }
  }

  @override
  void handleEvent(PointerEvent event) {
    if (event.pointer != _primaryPointer) {
      return;
    }
    if (event is PointerMoveEvent) {
      if (!event.synthesized) {
        _velocityTracker?.addPosition(event.timeStamp, event.localPosition);
      }
      if (!_started) {
        if ((activePointerCount?.call() ?? 0) > 1) {
          abortOrCancel();
          return;
        }
        _accumulatedDelta += event.localDelta;
        final double logicalDx = textDirection() == TextDirection.rtl
            ? -_accumulatedDelta.dx
            : _accumulatedDelta.dx;
        final double absDx = _accumulatedDelta.dx.abs();
        final double absDy = _accumulatedDelta.dy.abs();
        final double touchSlop = computeHitSlop(event.kind, gestureSettings);

        if (absDy > touchSlop && absDy >= absDx) {
          abortOrCancel();
          return;
        }
        if (logicalDx < -(touchSlop * 0.5)) {
          abortOrCancel();
          return;
        }
        if (logicalDx > touchSlop && logicalDx > absDy) {
          if (!canStart()) {
            abortOrCancel();
            return;
          }
          final double excessLogical = logicalDx - touchSlop;
          _pendingExcessDx = textDirection() == TextDirection.rtl
              ? -excessLogical
              : excessLogical;
          _acceptedByThreshold = true;
          if (_arenaAccepted) {
            _startGesture();
          } else {
            resolve(GestureDisposition.accepted);
          }
        }
      } else {
        if ((activePointerCount?.call() ?? 0) > 1) {
          abortOrCancel();
          return;
        }
        final double dx = event.localDelta.dx;
        if (dx != 0.0) {
          invokeCallback<void>('onUpdate', () => onUpdate?.call(dx));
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
