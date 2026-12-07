import 'dart:math' as math;

import 'package:flutter/material.dart';

import '../../../core/theme/app_spacing.dart';

/// The last onboarding step: the name, a road illustration and a button to slide to start.
/// Sliding the button (or tapping it) calls [onGetStarted]; the link at the bottom calls [onSignIn].
class GetStartedScreen extends StatelessWidget {
  final VoidCallback onGetStarted;
  final VoidCallback onSignIn;
  const GetStartedScreen({super.key, required this.onGetStarted, required this.onSignIn});

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final colors = theme.colorScheme;
    final navy = colors.onPrimaryContainer;
    final soft = colors.onPrimary.withValues(alpha: 0.85);
    return Scaffold(
      backgroundColor: navy,
      body: SafeArea(
        child: Column(children: [
          const SizedBox(height: AppSpacing.xxl),
          Row(mainAxisAlignment: MainAxisAlignment.center, children: [
            Icon(Icons.route, size: 22, color: colors.primaryContainer),
            const SizedBox(width: AppSpacing.sm),
            Text(
              'INTERCITY',
              style: theme.textTheme.labelLarge?.copyWith(color: soft, letterSpacing: 3, fontWeight: FontWeight.w700),
            ),
          ]),
          const SizedBox(height: AppSpacing.sm),
          Text.rich(
            TextSpan(children: [
              const TextSpan(text: 'Ride '),
              TextSpan(text: 'Share', style: TextStyle(color: colors.primaryContainer)),
            ]),
            style: theme.textTheme.displayMedium?.copyWith(
              color: colors.onPrimary,
              fontWeight: FontWeight.w800,
              letterSpacing: -1,
            ),
          ),
          const SizedBox(height: AppSpacing.sm),
          Text(
            'Share a ride between cities.\nSave on every trip.',
            textAlign: TextAlign.center,
            style: theme.textTheme.titleMedium?.copyWith(color: colors.onPrimary, height: 1.5),
          ),
          Expanded(
            child: Stack(children: [
              Positioned.fill(child: CustomPaint(painter: _RoadPainter(colors))),
              Positioned(left: 28, top: 40, child: _Bubble('Find a ride', color: colors.surface, textColor: navy)),
              Positioned(
                left: 108,
                top: 94,
                child: _Bubble('Offer your seats', color: colors.primary, textColor: colors.onPrimary, tailRight: true),
              ),
            ]),
          ),
          Padding(
            padding: const EdgeInsets.symmetric(horizontal: AppSpacing.xl),
            child: SlideToStart(label: 'Slide to get started', onCompleted: onGetStarted),
          ),
          const SizedBox(height: AppSpacing.md),
          Wrap(alignment: WrapAlignment.center, crossAxisAlignment: WrapCrossAlignment.center, children: [
            Text('Already have an account?', style: theme.textTheme.bodyMedium?.copyWith(color: soft)),
            TextButton(
              onPressed: onSignIn,
              style: TextButton.styleFrom(
                foregroundColor: colors.onPrimary,
                textStyle: theme.textTheme.bodyMedium?.copyWith(
                  fontWeight: FontWeight.w700,
                  decoration: TextDecoration.underline,
                ),
              ),
              child: const Text('Sign in'),
            ),
          ]),
          const SizedBox(height: AppSpacing.lg),
        ]),
      ),
    );
  }
}

/// A white track with a round blue knob. Dragging the knob most of the way across, or tapping
/// the control, calls [onCompleted].
class SlideToStart extends StatefulWidget {
  final String label;
  final VoidCallback onCompleted;
  const SlideToStart({super.key, required this.label, required this.onCompleted});

  @override
  State<SlideToStart> createState() => _SlideToStartState();
}

class _SlideToStartState extends State<SlideToStart> with SingleTickerProviderStateMixin {
  static const _height = 72.0;
  static const _knob = 56.0;
  static const _inset = 8.0;

  late final AnimationController _back = AnimationController(vsync: this, duration: const Duration(milliseconds: 250))
    ..addListener(() => setState(() => _dx = _from * (1 - _back.value)));
  double _dx = 0;
  double _from = 0;

  @override
  void dispose() {
    _back.dispose();
    super.dispose();
  }

  void _complete() {
    widget.onCompleted();
    // Back to the start, so the control is ready if the user comes back to this screen.
    _from = _dx;
    _back.forward(from: 0);
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final colors = theme.colorScheme;
    return LayoutBuilder(builder: (context, constraints) {
      final travel = constraints.maxWidth - _knob - _inset * 2;
      final progress = travel <= 0 ? 0.0 : (_dx / travel).clamp(0.0, 1.0);
      return Semantics(
        button: true,
        label: widget.label,
        onTap: widget.onCompleted,
        excludeSemantics: true,
        child: GestureDetector(
          onTap: _complete,
          onHorizontalDragUpdate: (d) => setState(() => _dx = (_dx + d.delta.dx).clamp(0.0, math.max(travel, 0.0))),
          onHorizontalDragEnd: (_) {
            // Read _dx here: the drag may end before the widget rebuilds with the last move.
            if (travel > 0 && _dx / travel > 0.8) {
              _complete();
            } else {
              _from = _dx;
              _back.forward(from: 0);
            }
          },
          child: Container(
            height: _height,
            decoration: BoxDecoration(color: colors.surface, borderRadius: BorderRadius.circular(_height / 2)),
            child: Stack(alignment: Alignment.centerLeft, children: [
              Positioned.fill(
                child: Opacity(
                  opacity: 1 - progress,
                  child: Row(children: [
                    const SizedBox(width: _knob + _inset * 2),
                    Expanded(
                      child: Text(
                        widget.label,
                        textAlign: TextAlign.center,
                        style: theme.textTheme.titleMedium?.copyWith(
                          fontWeight: FontWeight.w700,
                          color: colors.onPrimaryContainer,
                        ),
                      ),
                    ),
                    for (final alpha in [0.25, 0.55, 1.0])
                      Icon(Icons.chevron_right, size: 22, color: colors.primary.withValues(alpha: alpha)),
                    const SizedBox(width: AppSpacing.lg),
                  ]),
                ),
              ),
              Positioned(
                left: _inset + _dx,
                child: Container(
                  width: _knob,
                  height: _knob,
                  decoration: BoxDecoration(
                    color: colors.primary,
                    shape: BoxShape.circle,
                    boxShadow: [
                      BoxShadow(
                          color: colors.primary.withValues(alpha: 0.45), blurRadius: 16, offset: const Offset(0, 6)),
                    ],
                  ),
                  child: Icon(Icons.arrow_forward, color: colors.onPrimary),
                ),
              ),
            ]),
          ),
        ),
      );
    });
  }
}

class _Bubble extends StatelessWidget {
  final String text;
  final Color color;
  final Color textColor;
  final bool tailRight;
  const _Bubble(this.text, {required this.color, required this.textColor, this.tailRight = false});

  @override
  Widget build(BuildContext context) {
    const r = Radius.circular(18);
    const tail = Radius.circular(4);
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: AppSpacing.lg, vertical: 10),
      decoration: BoxDecoration(
        color: color,
        borderRadius: BorderRadius.only(
          topLeft: r,
          topRight: r,
          bottomLeft: tailRight ? r : tail,
          bottomRight: tailRight ? tail : r,
        ),
        boxShadow: const [BoxShadow(color: Color(0x40000000), blurRadius: 20, offset: Offset(0, 8))],
      ),
      child: Text(
        text,
        style: Theme.of(context).textTheme.labelLarge?.copyWith(fontWeight: FontWeight.w700, color: textColor),
      ),
    );
  }
}

/// A winding road from the bottom left to the top right, with town pins and a white car on it.
class _RoadPainter extends CustomPainter {
  final ColorScheme colors;
  _RoadPainter(this.colors);

  @override
  void paint(Canvas canvas, Size size) {
    // The drawing is made for a 390 x 400 box and scaled to the space available.
    final scale = math.min(size.width / 390, size.height / 400);
    canvas.save();
    canvas.translate((size.width - 390 * scale) / 2, (size.height - 400 * scale) / 2);
    canvas.scale(scale);

    final road = Path()
      ..moveTo(-30, 380)
      ..cubicTo(110, 350, 60, 240, 190, 210)
      ..cubicTo(320, 180, 330, 110, 430, 70);
    canvas.drawPath(
      road,
      Paint()
        ..color = colors.onPrimary.withValues(alpha: 0.08)
        ..style = PaintingStyle.stroke
        ..strokeWidth = 54
        ..strokeCap = StrokeCap.round,
    );
    final dash = Paint()
      ..color = colors.onPrimary.withValues(alpha: 0.22)
      ..style = PaintingStyle.stroke
      ..strokeWidth = 3;
    for (final metric in road.computeMetrics()) {
      for (double d = 0; d < metric.length; d += 26) {
        canvas.drawPath(metric.extractPath(d, d + 14), dash);
      }
    }

    _pin(canvas, const Offset(198, 207), 'Kandy', const Offset(214, 226));
    _pin(canvas, const Offset(352, 96), 'Jaffna', const Offset(300, 122));

    canvas.save();
    canvas.translate(70, 262);
    canvas.rotate(-14 * math.pi / 180);
    _car(canvas);
    canvas.restore();
    canvas.restore();
  }

  void _pin(Canvas canvas, Offset at, String name, Offset labelAt) {
    canvas.drawCircle(at, 8, Paint()..color = colors.primary);
    canvas.drawCircle(
      at,
      8,
      Paint()
        ..color = colors.onPrimary
        ..style = PaintingStyle.stroke
        ..strokeWidth = 3,
    );
    final label = TextPainter(
      text: TextSpan(
        text: name,
        style: TextStyle(
          color: colors.onPrimary.withValues(alpha: 0.85),
          fontSize: 13,
          fontWeight: FontWeight.w600,
          fontFamily: 'Inter',
        ),
      ),
      textDirection: TextDirection.ltr,
    )..layout();
    label.paint(canvas, labelAt);
  }

  void _car(Canvas canvas) {
    canvas.drawOval(
      Rect.fromCenter(center: const Offset(112, 70), width: 208, height: 14),
      Paint()..color = colors.shadow.withValues(alpha: 0.5),
    );
    final body = Path()
      ..moveTo(10, 58)
      ..quadraticBezierTo(10, 46, 24, 44)
      ..lineTo(62, 40)
      ..quadraticBezierTo(80, 22, 104, 20)
      ..lineTo(146, 20)
      ..quadraticBezierTo(166, 20, 182, 38)
      ..lineTo(204, 42)
      ..quadraticBezierTo(214, 44, 214, 56)
      ..lineTo(214, 62)
      ..quadraticBezierTo(214, 66, 210, 66)
      ..lineTo(14, 66)
      ..quadraticBezierTo(10, 66, 10, 62)
      ..close();
    canvas.drawPath(body, Paint()..color = colors.surface);
    final glass = Paint()..color = colors.primaryContainer;
    canvas.drawPath(
      Path()
        ..moveTo(74, 40)
        ..quadraticBezierTo(88, 28, 106, 26)
        ..lineTo(122, 26)
        ..lineTo(122, 40)
        ..close(),
      glass,
    );
    canvas.drawPath(
      Path()
        ..moveTo(128, 26)
        ..lineTo(146, 26)
        ..quadraticBezierTo(160, 26, 170, 40)
        ..lineTo(128, 40)
        ..close(),
      glass,
    );
    for (final x in [52.0, 172.0]) {
      canvas.drawCircle(Offset(x, 66), 14, Paint()..color = colors.inverseSurface);
      canvas.drawCircle(Offset(x, 66), 6, Paint()..color = colors.outline);
    }
  }

  @override
  bool shouldRepaint(_RoadPainter oldDelegate) => oldDelegate.colors != colors;
}
