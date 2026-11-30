import 'package:flutter/gestures.dart';
import 'package:flutter/widgets.dart';

/// Horizontal swipe that only claims the gesture in a direction it can act on.
///
/// [allows] gets `1` for a swipe to the left (next) and `-1` for a swipe to the right
/// (previous). When it returns false the drag stays out of the gesture arena, so an outer
/// handler (the tab swipe) gets it instead of the gesture being swallowed with no effect.
class DirectionalSwipe extends StatelessWidget {
  const DirectionalSwipe({
    super.key,
    required this.allows,
    required this.onStart,
    required this.onUpdate,
    required this.onEnd,
    required this.child,
  });

  final bool Function(int dir) allows;
  final GestureDragStartCallback onStart;
  final GestureDragUpdateCallback onUpdate;
  final GestureDragEndCallback onEnd;
  final Widget child;

  @override
  Widget build(BuildContext context) => RawGestureDetector(
        // nhận vuốt cả ở khoảng trống giữa các widget con
        behavior: HitTestBehavior.translucent,
        gestures: {
          DirectionalDragRecognizer:
              GestureRecognizerFactoryWithHandlers<DirectionalDragRecognizer>(
            () => DirectionalDragRecognizer(debugOwner: this),
            (r) => r
              ..allows = allows
              ..onStart = onStart
              ..onUpdate = onUpdate
              ..onEnd = onEnd,
          ),
        },
        child: child,
      );
}

class DirectionalDragRecognizer extends HorizontalDragGestureRecognizer {
  DirectionalDragRecognizer({super.debugOwner});

  bool Function(int dir) allows = _always;
  static bool _always(int _) => true;

  @override
  bool hasSufficientGlobalDistanceToAccept(
    PointerDeviceKind pointerDeviceKind,
    double? deviceTouchSlop,
  ) =>
      super.hasSufficientGlobalDistanceToAccept(
        pointerDeviceKind,
        deviceTouchSlop,
      ) &&
      allows(globalDistanceMoved < 0 ? 1 : -1);
}
