import 'dart:math' as math;

import 'package:flutter/material.dart';

import 'house_style.dart';

/// Uses Flutter's normal refresh threshold and callback. The hand only
/// changes how the scroll surface reacts to the gesture.
class HandRefresh extends StatefulWidget {
  const HandRefresh({
    super.key,
    this.indicatorKey,
    required this.onRefresh,
    required this.child,
  });

  final GlobalKey<RefreshIndicatorState>? indicatorKey;
  final RefreshCallback onRefresh;
  final Widget child;

  @override
  State<HandRefresh> createState() => _HandRefreshState();
}

class _HandRefreshState extends State<HandRefresh>
    with SingleTickerProviderStateMixin {
  late final _motion = AnimationController(
    vsync: this,
    duration: const Duration(milliseconds: 600),
    value: 1,
  );
  RefreshIndicatorStatus? _status;
  double _travel = 0;
  bool _grab = false;
  bool _fromButton = false;

  bool get _dragging =>
      _status == RefreshIndicatorStatus.drag ||
      _status == RefreshIndicatorStatus.armed;

  void _statusChanged(RefreshIndicatorStatus? status) {
    final wasDragging = _dragging;
    setState(() => _status = status);
    switch (status) {
      case RefreshIndicatorStatus.drag:
        _motion.value = 1;
        _travel = 0;
      case RefreshIndicatorStatus.snap:
      case RefreshIndicatorStatus.canceled:
        _grab = status == RefreshIndicatorStatus.snap;
        _fromButton = _grab && !wasDragging;
        _motion.forward(from: 0);
      default:
        break;
    }
  }

  bool _trackPull(ScrollNotification notice) {
    if (!_dragging || notice.depth != 0) return false;
    final double? delta = switch (notice) {
      OverscrollNotification(:final dragDetails, :final overscroll)
          when dragDetails != null =>
        -overscroll,
      ScrollUpdateNotification(:final dragDetails, :final scrollDelta)
          when dragDetails != null =>
        -(scrollDelta ?? 0),
      _ => null,
    };
    if (delta != null) {
      setState(() => _travel = math.max(0, _travel + delta));
    }
    return false;
  }

  @override
  void dispose() {
    _motion.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    if (houseMotion(context) == Duration.zero) {
      return RefreshIndicator(
        key: widget.indicatorKey,
        onRefresh: widget.onRefresh,
        child: widget.child,
      );
    }

    return AnimatedBuilder(
      animation: _motion,
      child: NotificationListener<ScrollNotification>(
        onNotification: _trackPull,
        child: RefreshIndicator.noSpinner(
          key: widget.indicatorKey,
          onStatusChange: _statusChanged,
          onRefresh: widget.onRefresh,
          semanticsLabel: 'Refresh menu',
          child: widget.child,
        ),
      ),
      builder: (context, child) {
        final t = _motion.value;
        final grabbing = _grab && t < 1 && !_dragging;
        final approach = Curves.easeOutCubic.transform((t / .40).clamp(0, 1));
        final pull = grabbing && _fromButton
            ? approach * 74
            : (_travel * .42).clamp(0.0, 99.0);
        final lift = (grabbing ? (t - .40) / .47 : t).clamp(0.0, 1.0);
        final pageTop =
            pull * (_dragging ? 1 : 1 - Curves.easeInOut.transform(lift));
        final exit = ((t - .81) / .19).clamp(0.0, 1.0);
        return Stack(
          fit: StackFit.expand,
          children: [
            Transform.translate(offset: Offset(0, pageTop), child: child),
            if (grabbing)
              Positioned(
                top: pageTop - 100 - 105 * (1 - approach) - 44 * exit,
                right: 16 + 54 * (1 - approach) + 22 * exit,
                child: IgnorePointer(
                  child: ExcludeSemantics(
                    child: Transform.rotate(
                      alignment: Alignment.topCenter,
                      angle: -1.45 * (1 - approach) + .35 * exit,
                      child: const RepaintBoundary(
                        child: CustomPaint(
                          key: ValueKey('refresh-hand'),
                          size: Size(92, 126),
                          painter: _RefreshHandPainter(),
                        ),
                      ),
                    ),
                  ),
                ),
              ),
          ],
        );
      },
    );
  }
}

class _RefreshHandPainter extends CustomPainter {
  const _RefreshHandPainter();

  @override
  void paint(Canvas canvas, Size size) {
    final hand = Path()
      ..moveTo(17, 0)
      ..cubicTo(22, 25, 26, 48, 40, 74)
      ..cubicTo(45, 86, 41, 94, 39, 101)
      ..cubicTo(37, 108, 44, 112, 49, 106)
      ..lineTo(52, 101)
      ..lineTo(53, 114)
      ..cubicTo(54, 121, 63, 121, 64, 113)
      ..lineTo(63, 105)
      ..lineTo(68, 116)
      ..cubicTo(71, 122, 79, 118, 76, 111)
      ..lineTo(73, 103)
      ..cubicTo(84, 112, 88, 103, 81, 97)
      ..lineTo(74, 90)
      ..cubicTo(73, 85, 78, 78, 75, 73)
      ..cubicTo(71, 68, 66, 76, 63, 78)
      ..cubicTo(48, 59, 45, 33, 48, 0)
      ..close();
    canvas.drawShadow(hand.shift(const Offset(0, 3)), houseShadow, 10, false);
    canvas.drawPath(
      hand,
      Paint()
        ..shader = const LinearGradient(
          begin: Alignment.topRight,
          end: Alignment.bottomLeft,
          colors: [Color(0xFFE7A28B), Color(0xFFFAC3AA), Color(0xFFA95248)],
          stops: [0, .48, 1],
        ).createShader(Offset.zero & size),
    );
    final sleeve = Path()
      ..moveTo(12, 0)
      ..lineTo(50, 0)
      ..quadraticBezierTo(48, 21, 52, 39)
      ..quadraticBezierTo(38, 47, 25, 46)
      ..quadraticBezierTo(16, 26, 12, 0)
      ..close();
    canvas.drawPath(
      sleeve,
      Paint()
        ..shader = const LinearGradient(
          colors: [houseDeepRed, houseHighlight, houseIvory],
        ).createShader(const Rect.fromLTWH(12, 0, 40, 46)),
    );
    final seam = Path()
      ..moveTo(24, 41)
      ..quadraticBezierTo(38, 42, 51, 35);
    canvas.drawPath(
      seam,
      Paint()
        ..color = houseSelection
        ..strokeWidth = 1.4
        ..style = PaintingStyle.stroke,
    );
  }

  @override
  bool shouldRepaint(_RefreshHandPainter oldDelegate) => false;
}
