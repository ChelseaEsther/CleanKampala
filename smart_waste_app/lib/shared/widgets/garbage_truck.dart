import 'package:flutter/material.dart';

class GarbageTruck extends StatelessWidget {
  final double width;
  final double wheelAngle; // radians

  const GarbageTruck({super.key, required this.width, this.wheelAngle = 0});

  Widget _wheel(double w, double centerX) {
    final r = 0.085 * w;
    return Positioned(
      left: centerX * w - r,
      top: 0.46 * w - r,
      width: 2 * r,
      height: 2 * r,
      child: Transform.rotate(
        angle: wheelAngle,
        child: const CustomPaint(painter: _WheelPainter()),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final w = width;
    return SizedBox(
      width: w,
      height: w * 0.58,
      child: Stack(
        clipBehavior: Clip.none,
        children: [
          const Positioned.fill(child: CustomPaint(painter: _TruckPainter())),
          // Recycle sign on the side of the truck
          Positioned(
            left: w * 0.33 - w * 0.10,
            top: w * 0.215 - w * 0.10,
            width: w * 0.20,
            height: w * 0.20,
            child: Image.asset(
              'assets/branding/recycle_glyph.png',
              filterQuality: FilterQuality.high,
            ),
          ),
          _wheel(w, 0.20),
          _wheel(w, 0.80),
        ],
      ),
    );
  }
}

class _TruckPainter extends CustomPainter {
  const _TruckPainter();

  @override
  void paint(Canvas canvas, Size size) {
    final w = size.width;
    Rect r(double l, double t, double rt, double b) =>
        Rect.fromLTRB(l * w, t * w, rt * w, b * w);
    RRect rr(Rect rect, double radius) =>
        RRect.fromRectAndRadius(rect, Radius.circular(radius * w));
    Paint p(Color c) => Paint()..color = c;

    const body = Color(0xFF2F7D5C);
    const bodyDark = Color(0xFF1B4D3E);
    const cab = Color(0xFF3E9A6D);
    const glass = Color(0xFFE4F4E7);

    // Rear hopper lip
    canvas.drawRRect(rr(r(0.00, 0.00, 0.18, 0.07), 0.02), p(bodyDark));
    // Compactor body
    canvas.drawRRect(rr(r(0.02, 0.03, 0.64, 0.40), 0.045), p(body));
    // Soft highlight along the top of the body
    canvas.drawRRect(
      rr(r(0.05, 0.05, 0.61, 0.085), 0.018),
      p(Colors.white.withValues(alpha: 0.12)),
    );
    // Chassis
    canvas.drawRRect(rr(r(0.02, 0.39, 0.92, 0.45), 0.012), p(bodyDark));
    // Cab
    final cabPath = Path()
      ..moveTo(0.66 * w, 0.40 * w)
      ..lineTo(0.66 * w, 0.10 * w)
      ..lineTo(0.80 * w, 0.10 * w)
      ..lineTo(0.94 * w, 0.26 * w)
      ..lineTo(0.94 * w, 0.40 * w)
      ..close();
    canvas.drawPath(cabPath, p(cab));
    // Window
    final windowPath = Path()
      ..moveTo(0.70 * w, 0.135 * w)
      ..lineTo(0.785 * w, 0.135 * w)
      ..lineTo(0.87 * w, 0.235 * w)
      ..lineTo(0.70 * w, 0.235 * w)
      ..close();
    canvas.drawPath(windowPath, p(glass));
    // Headlight and bumper
    canvas.drawCircle(
        Offset(0.915 * w, 0.33 * w), 0.018 * w, p(const Color(0xFFFFE082)));
    canvas.drawRRect(rr(r(0.925, 0.39, 0.97, 0.44), 0.01), p(bodyDark));
  }

  @override
  bool shouldRepaint(covariant CustomPainter oldDelegate) => false;
}

class _WheelPainter extends CustomPainter {
  const _WheelPainter();

  @override
  void paint(Canvas canvas, Size size) {
    final c = size.center(Offset.zero);
    final radius = size.width / 2;
    const tyre = Color(0xFF1F2A27);

    canvas.drawCircle(c, radius, Paint()..color = tyre);
    canvas.drawCircle(c, radius * 0.58, Paint()..color = const Color(0xFFC5D3CC));

    final spoke = Paint()
      ..color = tyre
      ..strokeWidth = radius * 0.13
      ..strokeCap = StrokeCap.round;
    for (var i = 0; i < 4; i++) {
      final a = i * 3.14159265 / 2;
      canvas.drawLine(
        c,
        c + Offset.fromDirection(a, radius * 0.5),
        spoke,
      );
    }
    canvas.drawCircle(c, radius * 0.16, Paint()..color = tyre);
  }

  @override
  bool shouldRepaint(covariant CustomPainter oldDelegate) => false;
}