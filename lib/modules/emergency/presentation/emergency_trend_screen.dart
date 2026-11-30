import 'package:flutter/material.dart';
import '../domain/emergency_measurement.dart';

class EmergencyTrendScreen extends StatelessWidget {
  const EmergencyTrendScreen({super.key, required this.reference, required this.measurements});
  final EmergencyMeasurement reference;
  final List<EmergencyMeasurement> measurements;

  @override
  Widget build(BuildContext context) {
    final points = emergencyTrend(reference, measurements);
    return Scaffold(
      appBar: AppBar(title: const Text('Evolución clínica')),
      body: ListView(padding: const EdgeInsets.all(16), children: [
        Text('${reference.parameter} · ${reference.unit}'),
        Text('Método: ${reference.method} · Contexto: ${reference.context}'),
        const Text('Mediciones comparables. Sin interpretación automática.'),
        if (points.length < 2)
          const Text('Se requieren al menos dos mediciones comparables.')
        else
          SizedBox(height: 220, child: CustomPaint(
            painter: _TrendPainter(points, Theme.of(context).colorScheme.primary),
          )),
        for (final point in points)
          ListTile(title: Text('${point.value} ${point.unit}'),
            subtitle: Text(point.observedAt.toLocal().toString())),
      ]),
    );
  }
}

class _TrendPainter extends CustomPainter {
  _TrendPainter(this.points, this.color);
  final List<EmergencyMeasurement> points;
  final Color color;
  @override
  void paint(Canvas canvas, Size size) {
    if (size.width <= 32 || size.height <= 32 || points.length < 2) return;
    var low = points.first.value;
    var high = low;
    for (final point in points) {
      if (point.value < low) low = point.value;
      if (point.value > high) high = point.value;
    }
    final start = points.first.observedAt.microsecondsSinceEpoch;
    final duration = points.last.observedAt.microsecondsSinceEpoch - start;
    final paint = Paint()..color = color..strokeWidth = 2;
    Offset? previous;
    for (final point in points) {
      final x = duration == 0 ? 0.5 : (point.observedAt.microsecondsSinceEpoch - start) / duration;
      final y = high == low ? 0.5 : (point.value - low) / (high - low);
      final position = Offset(16 + x * (size.width - 32), size.height - 16 - y * (size.height - 32));
      if (previous != null) canvas.drawLine(previous, position, paint);
      canvas.drawCircle(position, 4, paint);
      previous = position;
    }
  }

  @override
  bool shouldRepaint(covariant _TrendPainter oldDelegate) =>
      oldDelegate.points != points || oldDelegate.color != color;
}
