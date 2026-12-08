import 'package:flutter/cupertino.dart' show CupertinoPageTransitionsBuilder;
import 'package:flutter/material.dart';
import 'package:flutter/physics.dart';
import 'package:flutter/services.dart';

/// One transition for the whole app: Material 3 "shared axis" on the horizontal axis.
/// The incoming page slides in 30 dp from the leading edge while fading in; the outgoing page
/// slides 30 dp the other way while fading out. Reduce-motion turns it off.
const sharedAxisDuration = Duration(milliseconds: 250);
const sharedAxisDistance = 30.0;

/// Đổi tab bấm nhiều lần mỗi ngày: ngắn hơn chuyển trang và ease-out mạnh để phản hồi ngay
/// từ frame đầu, không đợi pha "ease-in". Viên chọn của AppNavBar dùng chung cặp giá trị này.
const sharedAxisTabDuration = Duration(milliseconds: 200);
const sharedAxisTabCurve = Cubic(0.23, 1, 0.32, 1);

bool _reduceMotion(BuildContext context) =>
    MediaQuery.maybeDisableAnimationsOf(context) ?? false;

/// [d], hoặc 0 khi người dùng bật giảm chuyển động.
Duration motionDuration(BuildContext context, Duration d) =>
    _reduceMotion(context) ? Duration.zero : d;

/// layoutBuilder cho AnimatedSwitcher nằm trong AnimatedSize: chỉ con mới quyết định
/// kích thước, con cũ mờ dần căn trên và tràn ra ngoài (AnimatedSize bao ngoài cắt), nên
/// khung co giãn cùng lúc với mờ chéo.
Widget topAlignedSwitcherLayout(Widget? current, List<Widget> previous) =>
    Stack(alignment: Alignment.topCenter, clipBehavior: Clip.none, children: [
      for (final p in previous) Positioned(top: 0, left: 0, right: 0, child: p),
      if (current != null) current,
    ]);

/// layoutBuilder cho mờ chéo một dòng chữ căn trái.
Widget leftAlignedSwitcherLayout(Widget? current, List<Widget> previous) =>
    Stack(alignment: Alignment.centerLeft, children: [
      ...previous,
      if (current != null) current,
    ]);

/// Wraps [child] for a page that is [animation] in, and [secondaryAnimation] out under a
/// newer page. Forward means "deeper" (push, or a later tab).
Widget sharedAxisTransition(
  BuildContext context,
  Animation<double> animation,
  Animation<double> secondaryAnimation,
  Widget child,
) {
  if (_reduceMotion(context)) return child;
  final dir = Directionality.of(context) == TextDirection.rtl ? -1.0 : 1.0;
  return AnimatedBuilder(
    animation: Listenable.merge([animation, secondaryAnimation]),
    child: child,
    builder: (context, child) {
      // Cùng curve ease-out mạnh với chuyển tab: phản hồi ngay từ frame đầu.
      final enter = sharedAxisTabCurve.transform(animation.value);
      final exit = sharedAxisTabCurve.transform(secondaryAnimation.value);
      final dx = dir * sharedAxisDistance * ((1 - enter) - exit);
      // Trang mới hiện ngay từ đầu (60% đầu quãng), trang cũ mờ đi trong 40% đầu: không còn
      // khoảng trống ở đầu chuyển cảnh.
      final opacity =
          (enter / .6).clamp(0.0, 1.0) * (1 - (exit / .4).clamp(0.0, 1.0));
      return Opacity(
        opacity: opacity,
        child: Transform.translate(offset: Offset(dx, 0), child: child),
      );
    },
  );
}

/// Theme builder so every [MaterialPageRoute] in the app uses [sharedAxisTransition].
class SharedAxisPageTransitionsBuilder extends PageTransitionsBuilder {
  const SharedAxisPageTransitionsBuilder();

  @override
  Duration get transitionDuration => sharedAxisDuration;

  @override
  Widget buildTransitions<T>(
    PageRoute<T> route,
    BuildContext context,
    Animation<double> animation,
    Animation<double> secondaryAnimation,
    Widget child,
  ) =>
      sharedAxisTransition(context, animation, secondaryAnimation, child);
}

const sharedAxisPageTransitionsTheme = PageTransitionsTheme(builders: {
  TargetPlatform.android: SharedAxisPageTransitionsBuilder(),
  // iOS giữ chuyển cảnh gốc để còn vuốt từ mép trái quay lại.
  TargetPlatform.iOS: CupertinoPageTransitionsBuilder(),
  TargetPlatform.fuchsia: SharedAxisPageTransitionsBuilder(),
  TargetPlatform.linux: SharedAxisPageTransitionsBuilder(),
  TargetPlatform.macOS: SharedAxisPageTransitionsBuilder(),
  TargetPlatform.windows: SharedAxisPageTransitionsBuilder(),
});

/// The only custom page route in the app: same motion as the theme, for routes that need
/// [PageRouteBuilder] features (a typed result, opaque false, a custom builder).
PageRouteBuilder<T> sharedAxisRoute<T>({
  required WidgetBuilder builder,
  RouteSettings? settings,
  bool opaque = true,
}) =>
    PageRouteBuilder<T>(
      settings: settings,
      opaque: opaque,
      transitionDuration: sharedAxisDuration,
      reverseTransitionDuration: sharedAxisDuration,
      pageBuilder: (context, _, __) => builder(context),
      transitionsBuilder: sharedAxisTransition,
    );

/// Đường đi của một lò xo từ 0 tới 1 trong [duration], dùng làm [Curve] cho route.
/// Lò xo xuất phát có sẵn vận tốc nên chuyển động bắt đầu ngay, không chậm ở đầu.
class SpringCurve extends Curve {
  SpringCurve(SpringDescription spring, this.duration, {double velocity = 0})
      : _sim = SpringSimulation(spring, 0, 1, velocity);
  final Duration duration;
  final SpringSimulation _sim;

  @override
  double transformInternal(double t) =>
      _sim.x(t * duration.inMicroseconds / Duration.microsecondsPerSecond);
}

/// Mở trang chi tiết: lò xo hơi non (damping .8) nảy quá đích ~1.5% rồi về, kiểu Apple
/// `bounce ≈ .2`. Trang đóng lại không nảy: ease-out mạnh, rời đi ngay.
const springSlideDuration = Duration(milliseconds: 500);
final springSlideCurve = SpringCurve(
    SpringDescription.withDampingRatio(mass: 1, stiffness: 220, ratio: .8),
    springSlideDuration,
    velocity: 3);
final springSlideReverseCurve = sharedAxisTabCurve.flipped;

/// Trang cũ lùi chừng này (theo bề rộng) khi trang mới phủ lên.
const _springSlideParallax = .3;

/// Route đẩy trang mới trượt hẳn từ mép phải theo lò xo nảy nhẹ, trang cũ lùi sang trái
/// một phần và tối nhẹ phía sau (qua [delegatedTransition], nên cùng nhịp lò xo).
/// iOS giữ chuyển cảnh Cupertino để còn vuốt mép quay lại; giảm chuyển động thì không trượt.
class SpringSlidePageRoute<T> extends MaterialPageRoute<T> {
  SpringSlidePageRoute({required super.builder, super.settings});

  @override
  Duration get transitionDuration => springSlideDuration;

  @override
  Duration get reverseTransitionDuration => sharedAxisDuration;

  static bool _native(BuildContext context) =>
      Theme.of(context).platform == TargetPlatform.iOS ||
      _reduceMotion(context);

  static Animation<double> _curved(Animation<double> a) => CurvedAnimation(
      parent: a,
      curve: springSlideCurve,
      reverseCurve: springSlideReverseCurve);

  @override
  Widget buildTransitions(BuildContext context, Animation<double> animation,
      Animation<double> secondaryAnimation, Widget child) {
    if (Theme.of(context).platform == TargetPlatform.iOS) {
      return super
          .buildTransitions(context, animation, secondaryAnimation, child);
    }
    if (_reduceMotion(context)) return child;
    final dir = Directionality.of(context) == TextDirection.rtl ? -1.0 : 1.0;
    final enter = _curved(animation);
    return AnimatedBuilder(
      animation: enter,
      child: DecoratedBox(
        // bóng mép trái tách trang mới khỏi trang cũ trong lúc trượt
        decoration: const BoxDecoration(boxShadow: [
          BoxShadow(
              color: Color(0x24000000), blurRadius: 24, offset: Offset(-6, 0)),
        ]),
        child: child,
      ),
      builder: (context, child) => FractionalTranslation(
          translation: Offset(dir * (1 - enter.value), 0), child: child),
    );
  }

  @override
  DelegatedTransitionBuilder? get delegatedTransition =>
      (context, animation, secondaryAnimation, allowSnapshotting, child) {
        if (_native(context)) return null;
        final dir =
            Directionality.of(context) == TextDirection.rtl ? -1.0 : 1.0;
        final under = _curved(secondaryAnimation);
        return AnimatedBuilder(
          animation: under,
          child: child,
          builder: (context, child) {
            final v = under.value;
            return FractionalTranslation(
              translation: Offset(-dir * _springSlideParallax * v, 0),
              // lớp tối phủ trên (rẻ hơn Opacity cả trang)
              child: DecoratedBox(
                position: DecorationPosition.foreground,
                decoration: BoxDecoration(
                    color: Colors.black
                        .withValues(alpha: .08 * v.clamp(0.0, 1.0))),
                child: child,
              ),
            );
          },
        );
      };
}

/// [IndexedStack] with a shared-axis switch between tabs, plus an optional swipe pager.
///
/// Every child keeps the same widget structure whatever its role (shown, leaving, hidden),
/// so tab state and scroll positions survive. Hidden tabs are offstage with tickers off,
/// like [IndexedStack]. Direction follows the tab index.
///
/// When [swipeTarget] and [onSwiped] are set, a horizontal swipe on the content moves to the
/// neighbouring tab. The pages track the finger 1:1; on release the swipe commits when it went
/// at least [_commitFraction] of the width or was flung faster than [_commitVelocity] that way,
/// otherwise it springs back. Either way a critically damped spring carries the finger's velocity,
/// so there is no seam between dragging and settling. Mostly-vertical drags are claimed by a
/// no-op vertical recognizer so a diagonal scroll never turns into a tab swipe.
/// Where there is no neighbour the page rubber-bands under the finger and springs back.
/// Progress is published on [swipe] in tab units (positive = next tab) so other UI, like the nav
/// bar pill, is derived from the same value instead of animating on its own. Inner horizontal
/// scrollables and drags win the gesture arena, since they sit deeper in the hit test.
class SharedAxisTabSwitcher extends StatefulWidget {
  const SharedAxisTabSwitcher(
      {super.key,
      required this.index,
      required this.children,
      this.swipeTarget,
      this.onSwiped,
      this.swipe,
      this.swipeActive = true});

  final int index;
  final List<Widget> children;

  /// Child index reached by swiping from [index] towards [dir] (+1 next, -1 previous), or
  /// null when there is nothing that way.
  final int? Function(int index, int dir)? swipeTarget;
  final ValueChanged<int>? onSwiped;
  final ValueNotifier<double>? swipe;

  /// Tắt vuốt ngang ở tab hiện tại mà không dựng lại cây (giữ state các tab).
  final bool swipeActive;

  @override
  State<SharedAxisTabSwitcher> createState() => _SharedAxisTabSwitcherState();
}

// Thả tay chốt sang tab khi đã kéo ít nhất ngần này bề rộng màn...
const _commitFraction = .35;
// ...hoặc hất nhanh hơn ngần này (px/s) về phía có tab.
const _commitVelocity = 700.0;
// Lò xo chốt/bật về sau khi thả tay: tắt dần tới hạn, không nảy, nhận vận tốc ngón tay.
final _pageSpring =
    SpringDescription.withDampingRatio(mass: 1, stiffness: 380, ratio: 1);
const _pageEdgeFriction = .25;
const _pageEdgeLimit = .15;

class _SharedAxisTabSwitcherState extends State<SharedAxisTabSwitcher>
    with TickerProviderStateMixin {
  late final AnimationController _controller = AnimationController(
      vsync: this, duration: sharedAxisTabDuration, value: 1)
    ..addStatusListener((status) {
      if (status == AnimationStatus.completed && mounted) {
        setState(() => _previous = null);
      }
    });
  // Tiến độ vuốt theo đơn vị tab: 0 = đứng yên, 1 = đã sang hẳn tab sau, -1 = tab trước.
  late final AnimationController _drag =
      AnimationController.unbounded(vsync: this)
        ..addListener(() => widget.swipe?.value = _drag.value);
  int? _previous;
  // Tab đổi do chính cú vuốt chốt lại: trang mới đã nằm đúng chỗ, không chạy shared-axis nữa.
  bool _swipeCommitted = false;
  // Hướng cú vuốt đang tự chạy sang tab (null = không có); trong lúc đó bỏ qua mọi thao tác kéo.
  int? _swipingTo;
  // Cú kéo bắt đầu khi trang còn đang tự chạy: bỏ qua cả cú kéo đó.
  bool _ignoreDrag = false;
  // Độ mờ của tab rời đi lúc bắt đầu: khác 1 khi đổi tab giữa chừng, để tab đó mờ tiếp
  // từ chỗ đang đứng thay vì nhảy về rồi mới mờ đi.
  double _leaveOpacity = 1;

  bool get _swipeEnabled =>
      widget.swipeTarget != null && widget.onSwiped != null;

  int? _neighbour(int dir) => widget.swipeTarget?.call(widget.index, dir);

  bool _forward(int index, int? previous) =>
      previous == null || index > previous;

  double _dir(bool forward) =>
      (Directionality.of(context) == TextDirection.rtl ? -1.0 : 1.0) *
      (forward ? 1.0 : -1.0);

  @override
  void didUpdateWidget(SharedAxisTabSwitcher old) {
    super.didUpdateWidget(old);
    if (old.index == widget.index) return;
    if (_swipeCommitted || _reduceMotion(context)) {
      _swipeCommitted = false;
      _previous = null;
      _controller.value = 1;
      return;
    }
    // Đổi tab bằng nút trong lúc trang còn đang trượt theo cú vuốt: bỏ cú vuốt.
    _drag.stop();
    _swipingTo = null;
    _drag.value = 0;
    if (_controller.isAnimating && _previous != null) {
      // Tab cũ (old.index) đang trượt vào dở: lấy đúng trạng thái hiện tại của nó.
      final t = sharedAxisTabCurve.transform(_controller.value);
      _leaveOpacity = _enterOpacity(t);
    } else {
      _leaveOpacity = 1;
    }
    _previous = old.index;
    _controller.forward(from: 0);
  }

  static double _enterOpacity(double t) => (t / .6).clamp(0.0, 1.0);

  @override
  void dispose() {
    _controller.dispose();
    _drag.dispose();
    super.dispose();
  }

  void _onDragStart(DragStartDetails _) {
    _ignoreDrag = _swipingTo != null;
    if (_ignoreDrag) return;
    if (_previous != null) {
      // đang chạy chuyển tab do bấm: kết thúc ngay để cú vuốt bắt đầu từ trạng thái đứng yên
      _controller.value = 1;
      setState(() => _previous = null);
    }
    _drag.stop();
  }

  void _onDragUpdate(DragUpdateDetails d, double width) {
    if (_ignoreDrag || _swipingTo != null) return;
    var delta = -d.delta.dx / width;
    final v = _drag.value;
    final next = v + delta;
    final dir = next.sign.toInt();
    if (dir == 0) {
      _drag.value = 0;
      return;
    }
    if (_neighbour(dir) != null) {
      // có tab phía đó: trang đi đúng theo ngón tay, tối đa trọn một tab
      _drag.value = next.clamp(-1.0, 1.0);
      return;
    }
    // không có tab phía đó: nặng dần dưới ngón tay, không dừng cứng
    if (next.abs() > v.abs()) delta *= _pageEdgeFriction;
    _drag.value = (v + delta).clamp(-_pageEdgeLimit, _pageEdgeLimit);
  }

  void _onDragEnd(DragEndDetails d, double width) {
    if (_ignoreDrag || _swipingTo != null) return;
    final pxPerSecond = -d.velocity.pixelsPerSecond.dx;
    final velocity = pxPerSecond / width;
    final v = _drag.value;
    // Hất nhanh: theo hướng hất. Kéo chậm: theo quãng đã kéo.
    final dir = pxPerSecond.abs() > _commitVelocity
        ? pxPerSecond.sign.toInt()
        : (v.abs() >= _commitFraction ? v.sign.toInt() : 0);
    if (dir != 0 && dir == v.sign.toInt() && _neighbour(dir) != null) {
      _swipeTo(dir, velocity);
    } else {
      _springBack(velocity);
    }
  }

  void _onDragCancel() {
    if (_ignoreDrag || _swipingTo != null) return;
    _springBack(0);
  }

  /// Thả tay đã đủ để chốt: lò xo mang tiếp vận tốc ngón tay chạy nốt sang tab kế.
  void _swipeTo(int dir, double velocity) {
    final target = _neighbour(dir);
    _swipingTo = dir;
    HapticFeedback.selectionClick();
    if (_reduceMotion(context)) {
      _drag.value = dir.toDouble();
      _commit(target);
      return;
    }
    _drag
        .animateWith(SpringSimulation(
            _pageSpring, _drag.value, dir.toDouble(), velocity))
        .orCancel
        .then((_) => _commit(target), onError: (Object _) {
      _swipingTo = null;
    });
  }

  void _springBack(double velocity) {
    if (_drag.value == 0) return;
    if (_reduceMotion(context)) {
      _drag.value = 0;
      return;
    }
    _drag
        .animateWith(SpringSimulation(_pageSpring, _drag.value, 0, velocity))
        .orCancel
        // spring dừng trong sai số nhỏ; chốt đúng 0 để trang và viên về hẳn chỗ cũ
        .then((_) => _drag.value = 0, onError: (Object _) {});
  }

  void _commit(int? target) {
    _swipingTo = null;
    if (!mounted) return;
    if (target == null) {
      _drag.value = 0;
      return;
    }
    _swipeCommitted = true;
    _drag.value = 0;
    widget.onSwiped!(target);
  }

  @override
  Widget build(BuildContext context) {
    final previous = _previous;
    final dir = _dir(_forward(widget.index, previous));
    return LayoutBuilder(builder: (context, constraints) {
      final width = constraints.maxWidth;
      final stack = AnimatedBuilder(
        animation: Listenable.merge([_controller, _drag]),
        builder: (context, _) {
          final t = sharedAxisTabCurve.transform(_controller.value);
          final swipe = previous == null ? _drag.value : 0.0;
          final neighbour = swipe == 0 ? null : _neighbour(swipe.sign.toInt());
          return Stack(
            fit: StackFit.expand,
            children: [
              for (var i = 0; i < widget.children.length; i++)
                swipe == 0
                    ? _tab(i, previous, t, dir)
                    : _page(i, swipe, neighbour, width),
            ],
          );
        },
      );
      if (!_swipeEnabled) return stack;
      return GestureDetector(
        // nhận vuốt cả ở vùng trống của trang (khoảng giữa các widget con)
        behavior: HitTestBehavior.translucent,
        onHorizontalDragStart: widget.swipeActive ? _onDragStart : null,
        onHorizontalDragUpdate:
            widget.swipeActive ? (d) => _onDragUpdate(d, width) : null,
        onHorizontalDragEnd:
            widget.swipeActive ? (d) => _onDragEnd(d, width) : null,
        onHorizontalDragCancel: widget.swipeActive ? _onDragCancel : null,
        // Kéo dọc (kể cả chéo, ở vùng không cuộn như banner) thắng trọng tài cử chỉ ở đây
        // thay vì để vuốt ngang chiếm; danh sách cuộn bên trong vẫn thắng trước vì nằm sâu hơn.
        onVerticalDragStart: (_) {},
        child: stack,
      );
    });
  }

  /// Vuốt: tab hiện tại và tab kế nằm cạnh nhau, cả hai dịch theo ngón tay.
  Widget _page(int i, double swipe, int? neighbour, double width) {
    final current = i == widget.index;
    final next = i == neighbour;
    final dx = current
        ? -swipe * width
        : next
            ? (swipe.sign - swipe) * width
            : 0.0;
    return _slot(i,
        visible: current || next, interactive: current, opacity: 1, dx: dx);
  }

  Widget _tab(int i, int? previous, double t, double dir) {
    final current = i == widget.index;
    final leaving = i == previous;
    var opacity = 1.0;
    // Đổi tab bấm nhiều lần mỗi ngày: chỉ cross-fade, không trượt (vuốt vẫn trượt theo tay).
    if (current && previous != null) {
      opacity = _enterOpacity(t);
    } else if (leaving) {
      opacity = _leaveOpacity * (1 - (t / .5).clamp(0.0, 1.0));
    }
    return _slot(i,
        visible: current || leaving,
        interactive: current,
        opacity: opacity,
        dx: 0);
  }

  // Bản widget cuối cùng mà mỗi tab được hiện. Tab đang ẩn dùng lại đúng bản này (cùng
  // instance) nên Flutter bỏ qua việc dựng lại nó mỗi lần shell setState; dữ liệu vẫn tới
  // tab ẩn qua các Scope/ChangeNotifier, còn props mới chỉ cần khi tab hiện lên.
  final _lastShown = <int, Widget>{};

  // Cùng một cấu trúc cho mọi vai trò để state của tab không bị dựng lại.
  Widget _slot(int i,
      {required bool visible,
      required bool interactive,
      required double opacity,
      required double dx}) {
    final child = visible
        ? (_lastShown[i] = widget.children[i])
        : (_lastShown[i] ??= widget.children[i]);
    return Offstage(
      key: ValueKey(i),
      offstage: !visible,
      child: TickerMode(
        enabled: visible,
        child: IgnorePointer(
          ignoring: !interactive,
          child: Opacity(
            opacity: opacity,
            child: Transform.translate(
              offset: Offset(dx, 0),
              // dịch cả trang mỗi frame chỉ là ghép lớp, không vẽ lại nội dung
              child: RepaintBoundary(child: child),
            ),
          ),
        ),
      ),
    );
  }
}
