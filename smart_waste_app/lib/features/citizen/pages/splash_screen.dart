import 'dart:math' as math;

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../../../shared/widgets/garbage_truck.dart';
import '../../../shared/widgets/recycle_badge.dart';

const Color kSplashGreen = Color(0xFFE4F4E7); // same colour as the native splash

class SplashScreen extends StatefulWidget {
  final VoidCallback onFinished;
  const SplashScreen({super.key, required this.onFinished});

  @override
  State<SplashScreen> createState() => _SplashScreenState();
}

class _SplashScreenState extends State<SplashScreen>
    with SingleTickerProviderStateMixin {
  // Change this to make the opening faster or slower
  static const _duration = Duration(milliseconds: 2000);
  static const _badgeSize = 115.0; // matches the native splash logo

  late final AnimationController _c =
  AnimationController(vsync: this, duration: _duration);

  late final Animation<double> _spin = CurvedAnimation(
      parent: _c, curve: const Interval(0.00, 0.40, curve: Curves.easeOutCubic));
  late final Animation<double> _lift = CurvedAnimation(
      parent: _c,
      curve: const Interval(0.22, 0.58, curve: Curves.easeInOutCubic));
  late final Animation<double> _scene = CurvedAnimation(
      parent: _c, curve: const Interval(0.00, 0.50, curve: Curves.easeOut));
  late final Animation<double> _title = CurvedAnimation(
      parent: _c, curve: const Interval(0.38, 0.70, curve: Curves.easeOutCubic));
  late final Animation<double> _tagline = CurvedAnimation(
      parent: _c, curve: const Interval(0.55, 0.85, curve: Curves.easeOut));
  late final Animation<double> _truck = CurvedAnimation(
      parent: _c, curve: const Interval(0.30, 0.92, curve: Curves.easeOutCubic));

  @override
  void initState() {
    super.initState();
    _c.forward().whenComplete(() async {
      await Future.delayed(const Duration(milliseconds: 150));
      if (mounted) widget.onFinished();
    });
  }

  @override
  void dispose() {
    _c.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final size = MediaQuery.sizeOf(context);
    final w = size.width;
    final h = size.height;

    final truckW = (w * 0.46).clamp(150.0, 220.0).toDouble();
    final roadTop = h * 0.885;
    final laneY = roadTop + (h - roadTop) * 0.34;
    final truckTop = laneY - truckW * 0.545;

    return AnnotatedRegion<SystemUiOverlayStyle>(
      value: const SystemUiOverlayStyle(
        statusBarColor: Colors.transparent,
        statusBarIconBrightness: Brightness.dark,
        statusBarBrightness: Brightness.light,
      ),
      child: Scaffold(
        backgroundColor: kSplashGreen,
        body: AnimatedBuilder(
          animation: _c,
          builder: (context, _) {
            final lift = _lift.value;
            final truckT = _truck.value;

            // Truck drives in from the left and slows to a stop
            final startX = -truckW * 1.25;
            final endX = (w - truckW) / 2;
            final truckX = startX + (endX - startX) * truckT;
            final wheelRadius = 0.085 * truckW;
            final wheelAngle = (truckX - startX) / wheelRadius;
            final moving = 1 - truckT;
            final bounce = math.sin(_c.value * 2 * math.pi * 16) * 1.8 * moving;

            return Stack(
              children: [
                // Background gradient
                Positioned.fill(
                  child: DecoratedBox(
                    decoration: BoxDecoration(
                      gradient: LinearGradient(
                        begin: Alignment.topCenter,
                        end: Alignment.bottomCenter,
                        colors: [
                          kSplashGreen,
                          Color.lerp(kSplashGreen, const Color(0xFFD3EDD8),
                              _scene.value)!,
                        ],
                      ),
                    ),
                  ),
                ),

                // Soft glow behind the badge
                Align(
                  alignment: Alignment.center,
                  child: Transform.translate(
                    offset: Offset(0, -70 * lift),
                    child: Opacity(
                      opacity: _scene.value * 0.9,
                      child: Container(
                        width: 320,
                        height: 320,
                        decoration: BoxDecoration(
                          shape: BoxShape.circle,
                          gradient: RadialGradient(
                            colors: [
                              Colors.white.withValues(alpha: 0.75),
                              Colors.white.withValues(alpha: 0),
                            ],
                          ),
                        ),
                      ),
                    ),
                  ),
                ),

                // Hills and road
                Positioned.fill(
                  child: CustomPaint(
                    painter: _LandscapePainter(_c, roadTop),
                  ),
                ),

                // Little puffs behind the truck while it drives
                for (var i = 0; i < 3; i++) _puff(i, truckX, laneY, truckW, moving),

                // The truck
                Positioned(
                  left: truckX,
                  top: truckTop + bounce,
                  child: GarbageTruck(width: truckW, wheelAngle: wheelAngle),
                ),

                // Badge: starts exactly in the centre (like the native splash)
                Align(
                  alignment: Alignment.center,
                  child: Transform.translate(
                    offset: Offset(0, -70 * lift),
                    child: Transform.scale(
                      scale: 1 + 0.08 * math.sin(math.pi * _spin.value),
                      child: RecycleBadge(
                        size: _badgeSize,
                        rotation: _spin.value * 2 * math.pi,
                        shadow: true,
                      ),
                    ),
                  ),
                ),

                // Wordmark
                Align(
                  alignment: Alignment.center,
                  child: Transform.translate(
                    offset: Offset(0, 46 + (1 - _title.value) * 14),
                    child: Opacity(
                      opacity: _title.value,
                      child: const _Wordmark(),
                    ),
                  ),
                ),

                // Tagline
                Align(
                  alignment: Alignment.center,
                  child: Transform.translate(
                    offset: Offset(0, 92 + (1 - _tagline.value) * 10),
                    child: Opacity(
                      opacity: _tagline.value,
                      child: const Text(
                        'Report waste. Keep Kampala clean.',
                        style: TextStyle(
                          fontSize: 14.5,
                          fontWeight: FontWeight.w600,
                          color: Color(0xFF4F7A66),
                          letterSpacing: 0.2,
                        ),
                      ),
                    ),
                  ),
                ),
              ],
            );
          },
        ),
      ),
    );
  }

  Widget _puff(int i, double truckX, double laneY, double truckW, double moving) {
    final phase = ((_c.value * 5) + i / 3) % 1.0;
    final opacity = ((1 - phase) * 0.55 * moving).clamp(0.0, 1.0).toDouble();
    final puffSize = 8 + phase * 14;
    return Positioned(
      left: truckX - 6 - phase * 46,
      top: laneY - truckW * 0.10 - phase * 20,
      child: Opacity(
        opacity: opacity,
        child: Container(
          width: puffSize,
          height: puffSize,
          decoration:
          const BoxDecoration(color: Colors.white, shape: BoxShape.circle),
        ),
      ),
    );
  }
}

class _Wordmark extends StatelessWidget {
  const _Wordmark();

  @override
  Widget build(BuildContext context) {
    return const Text.rich(
      TextSpan(
        children: [
          TextSpan(text: 'Clean', style: TextStyle(color: Color(0xFF1B4D3E))),
          TextSpan(text: 'Kampala', style: TextStyle(color: Color(0xFF3E9A6D))),
        ],
      ),
      style: TextStyle(
        fontSize: 34,
        fontWeight: FontWeight.w800,
        letterSpacing: -0.5,
      ),
    );
  }
}

class _LandscapePainter extends CustomPainter {
  final Animation<double> t; // the splash controller (0..1)
  final double roadTop;

  _LandscapePainter(this.t, this.roadTop) : super(repaint: t);

  @override
  void paint(Canvas canvas, Size size) {
    final w = size.width;
    final h = size.height;
    final time = t.value;

    double rise(int i) {
      final local = ((time - i * 0.06) / 0.45).clamp(0.0, 1.0).toDouble();
      return 1 - Curves.easeOutCubic.transform(local);
    }

    void hill(int i, double top, double amp, Color color) {
      final dy = rise(i) * h * 0.22;
      final path = Path()
        ..moveTo(0, h + dy)
        ..lineTo(0, top + dy)
        ..cubicTo(w * 0.25, top - amp + dy, w * 0.62, top + amp + dy, w,
            top - amp * 0.3 + dy)
        ..lineTo(w, h + dy)
        ..close();
      canvas.drawPath(path, Paint()..color = color);
    }

    hill(0, h * 0.70, h * 0.045, const Color(0xFFBEE5C7));
    hill(1, h * 0.78, -h * 0.040, const Color(0xFF9ED7AC));
    hill(2, h * 0.84, h * 0.030, const Color(0xFF79C190));

    // Road
    final roadDy = rise(2) * h * 0.2;
    final roadRect = Rect.fromLTWH(0, roadTop + roadDy, w, h - roadTop);
    canvas.drawRect(roadRect, Paint()..color = const Color(0xFF4F655B));
    canvas.drawRect(
      Rect.fromLTWH(0, roadRect.top, w, 5),
      Paint()..color = const Color(0xFF8FB09F),
    );

    // Lane dashes slide left while the truck drives in
    final travel = Curves.easeOutCubic
        .transform(((time - 0.30) / 0.62).clamp(0.0, 1.0).toDouble());
    final scroll = travel * 260;
    final dash = Paint()
      ..color = const Color(0xFFEAF6EC)
      ..strokeCap = StrokeCap.round
      ..strokeWidth = 5;
    final y = roadRect.top + roadRect.height * 0.74;
    const dashLen = 26.0;
    const gap = 22.0;
    const period = dashLen + gap;
    for (double x = -period - (scroll % period); x < w + period; x += period) {
      canvas.drawLine(Offset(x, y), Offset(x + dashLen, y), dash);
    }
  }

  @override
  bool shouldRepaint(covariant _LandscapePainter oldDelegate) =>
      oldDelegate.roadTop != roadTop;
}