import 'package:flutter/material.dart';

class StitchedPaper extends StatelessWidget {
  const StitchedPaper({super.key, required this.child});
  final Widget child;

  @override
  Widget build(BuildContext context) => Container(
    margin: const EdgeInsets.only(bottom: 8),
    decoration: BoxDecoration(
      borderRadius: BorderRadius.circular(5),
      image: const DecorationImage(
        image: AssetImage('assets/manual/paper/Paper001_1K-JPG_Color.jpg'),
        fit: BoxFit.cover,
      ),
      boxShadow: const [
        BoxShadow(
          color: Color(0x44362110),
          blurRadius: 3,
          offset: Offset(1, 2),
        ),
      ],
    ),
    child: CustomPaint(
      foregroundPainter: const _DashedBorder(),
      child: Padding(padding: const EdgeInsets.all(12), child: child),
    ),
  );
}

class _DashedBorder extends CustomPainter {
  const _DashedBorder();

  @override
  void paint(Canvas canvas, Size size) {
    final edge = Path()
      ..addRRect(
        RRect.fromRectAndRadius(
          (Offset.zero & size).deflate(5),
          const Radius.circular(4),
        ),
      );
    final thread = Paint()
      ..color = const Color(0xff916c46)
      ..style = PaintingStyle.stroke
      ..strokeWidth = 1.3
      ..strokeCap = StrokeCap.round;
    final stitches = Path();
    for (final metric in edge.computeMetrics()) {
      final stride =
          metric.length / (metric.length / 9).round().clamp(1, 10000);
      for (double d = 0; d < metric.length; d += stride) {
        stitches.addPath(metric.extractPath(d, d + stride * .55), Offset.zero);
      }
    }
    canvas.drawPath(stitches, thread);
  }

  @override
  bool shouldRepaint(_DashedBorder oldDelegate) => false;
}
