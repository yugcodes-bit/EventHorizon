import 'dart:math' as math;
import 'package:flutter/material.dart';
import '../../core/sensors/pdr_engine.dart'; // FIXED: Relative import

class TrajectoryPainter extends CustomPainter {
  final List<TrajectoryPoint> trajectory;
  final Position currentPosition;
  final double scale;             
  final Offset offset;            
  final bool showGrid;
  final bool showHeadingArrow;

  TrajectoryPainter({
    required this.trajectory,
    required this.currentPosition,
    this.scale = 50.0,             
    this.offset = Offset.zero,
    this.showGrid = true,
    this.showHeadingArrow = true,
  });

  @override
  void paint(Canvas canvas, Size size) {
    // Center the map and apply pan offset
    final center = Offset(size.width / 2, size.height / 2) + offset;
    
    if (showGrid) _drawGrid(canvas, size, center);
    _drawAxes(canvas, size, center);
    _drawTrajectory(canvas, center);
    _drawCurrentPosition(canvas, center);
    
    if (showHeadingArrow) {
      _drawHeadingArrow(canvas, center);
    }
    
    _drawScaleIndicator(canvas, size);
  }
  
  void _drawGrid(Canvas canvas, Size size, Offset center) {
    final gridPaint = Paint()
      ..color = Colors.grey.withOpacity(0.3)
      ..strokeWidth = 0.5
      ..style = PaintingStyle.stroke;
    
    final gridSpacing = scale; 
    
    final startX = (center.dx % gridSpacing) - gridSpacing;
    for (var x = startX; x < size.width + gridSpacing; x += gridSpacing) {
      canvas.drawLine(Offset(x, 0), Offset(x, size.height), gridPaint);
    }
    
    final startY = (center.dy % gridSpacing) - gridSpacing;
    for (var y = startY; y < size.height + gridSpacing; y += gridSpacing) {
      canvas.drawLine(Offset(0, y), Offset(size.width, y), gridPaint);
    }
  }
  
  void _drawAxes(Canvas canvas, Size size, Offset center) {
    final axisPaint = Paint()
      ..strokeWidth = 2.0
      ..style = PaintingStyle.stroke;
    
    axisPaint.color = Colors.red.withOpacity(0.5);
    canvas.drawLine(Offset(0, center.dy), Offset(size.width, center.dy), axisPaint);
    
    axisPaint.color = Colors.green.withOpacity(0.5);
    canvas.drawLine(Offset(center.dx, 0), Offset(center.dx, size.height), axisPaint);
    
    final textPainter = TextPainter(
      text: const TextSpan(
        text: 'ORIGIN',
        style: TextStyle(color: Colors.black54, fontSize: 10, fontWeight: FontWeight.bold),
      ),
      textDirection: TextDirection.ltr,
    )..layout();
    textPainter.paint(canvas, center + const Offset(5, 5));
    
    final dirPainter = TextPainter(textDirection: TextDirection.ltr);
    
    dirPainter.text = const TextSpan(text: 'N', style: TextStyle(color: Colors.green, fontSize: 14, fontWeight: FontWeight.bold));
    dirPainter.layout();
    dirPainter.paint(canvas, Offset(center.dx - 5, 10));
    
    dirPainter.text = const TextSpan(text: 'S', style: TextStyle(color: Colors.green, fontSize: 14));
    dirPainter.layout();
    dirPainter.paint(canvas, Offset(center.dx - 5, size.height - 25));
    
    dirPainter.text = const TextSpan(text: 'E', style: TextStyle(color: Colors.red, fontSize: 14));
    dirPainter.layout();
    dirPainter.paint(canvas, Offset(size.width - 25, center.dy - 8));
    
    dirPainter.text = const TextSpan(text: 'W', style: TextStyle(color: Colors.red, fontSize: 14));
    dirPainter.layout();
    dirPainter.paint(canvas, Offset(10, center.dy - 8));
  }
  
  void _drawTrajectory(Canvas canvas, Offset center) {
    if (trajectory.isEmpty) return;
    
    final pathPaint = Paint()
      ..color = Colors.blue
      ..strokeWidth = 3.0
      ..style = PaintingStyle.stroke
      ..strokeCap = StrokeCap.round
      ..strokeJoin = StrokeJoin.round;
    
    final correctionPointPaint = Paint()
      ..color = Colors.green
      ..style = PaintingStyle.fill;
    
    final path = Path();
    bool firstPoint = true;
    
    for (final point in trajectory) {
      final screenX = center.dx + (point.x * scale);
      final screenY = center.dy - (point.y * scale); 
      final screenPoint = Offset(screenX, screenY);
      
      if (firstPoint) {
        path.moveTo(screenX, screenY);
        firstPoint = false;
      } else {
        path.lineTo(screenX, screenY);
      }
      
      if (point.isCorrectionPoint) {
        canvas.drawCircle(screenPoint, 8, correctionPointPaint);
        final markerPaint = Paint()
          ..color = Colors.green
          ..strokeWidth = 2
          ..style = PaintingStyle.stroke;
        canvas.drawCircle(screenPoint, 12, markerPaint);
      }
    }
    
    canvas.drawPath(path, pathPaint);
    
    if (trajectory.isNotEmpty) {
      final start = trajectory.first;
      final startScreen = Offset(
        center.dx + (start.x * scale),
        center.dy - (start.y * scale),
      );
      
      final startPaint = Paint()..color = Colors.orange..style = PaintingStyle.fill;
      canvas.drawCircle(startScreen, 10, startPaint);
      
      final textPainter = TextPainter(
        text: const TextSpan(
          text: 'START',
          style: TextStyle(color: Colors.orange, fontSize: 10, fontWeight: FontWeight.bold),
        ),
        textDirection: TextDirection.ltr,
      )..layout();
      textPainter.paint(canvas, startScreen + const Offset(12, -5));
    }
  }
  
  void _drawCurrentPosition(Canvas canvas, Offset center) {
    final screenX = center.dx + (currentPosition.x * scale);
    final screenY = center.dy - (currentPosition.y * scale);
    final screenPoint = Offset(screenX, screenY);
    
    final confidenceRadius = 20.0 * (1.0 - currentPosition.confidence) + 10.0;
    final confidencePaint = Paint()
      ..color = Colors.blue.withOpacity(0.2)
      ..style = PaintingStyle.fill;
    canvas.drawCircle(screenPoint, confidenceRadius, confidencePaint);
    
    final dotPaint = Paint()..color = Colors.blue..style = PaintingStyle.fill;
    canvas.drawCircle(screenPoint, 12, dotPaint);
    
    final borderPaint = Paint()..color = Colors.white..strokeWidth = 2..style = PaintingStyle.stroke;
    canvas.drawCircle(screenPoint, 12, borderPaint);
    
    final coordText = '(${currentPosition.x.toStringAsFixed(1)}, ${currentPosition.y.toStringAsFixed(1)})';
    final textPainter = TextPainter(
      text: TextSpan(
        text: coordText,
        style: const TextStyle(color: Colors.black87, fontSize: 11, fontWeight: FontWeight.bold),
      ),
      textDirection: TextDirection.ltr,
    )..layout();
    textPainter.paint(canvas, screenPoint + const Offset(15, 10));
  }
  
  void _drawHeadingArrow(Canvas canvas, Offset center) {
    final screenX = center.dx + (currentPosition.x * scale);
    final screenY = center.dy - (currentPosition.y * scale);
    final screenPoint = Offset(screenX, screenY);
    
    // Convert heading from Degrees to Radians for math
    final headingRad = currentPosition.heading * math.pi / 180.0;
    final arrowLength = 40.0;
    
    // FIXED: Clean Trigonometry for the Arrow Tip
    // Math: sin() handles X (East/West), cos() handles Y (North/South)
    final tipX = screenX + arrowLength * math.sin(headingRad);
    final tipY = screenY - arrowLength * math.cos(headingRad); // Minus because Flutter Y is inverted
    
    final arrowPaint = Paint()
      ..color = Colors.red
      ..strokeWidth = 3
      ..style = PaintingStyle.stroke
      ..strokeCap = StrokeCap.round;
    
    canvas.drawLine(screenPoint, Offset(tipX, tipY), arrowPaint);
    
    // FIXED: Clean Trigonometry for the Arrowhead sides
    final headAngle = 0.5; // radians (how wide the arrowhead is)
    final headLength = 15.0; // how long the arrowhead sides are
    
    // Calculate the left side of the arrowhead
    final leftSideRad = headingRad - math.pi + headAngle;
    final head1X = tipX + headLength * math.sin(leftSideRad);
    final head1Y = tipY - headLength * math.cos(leftSideRad); 
    
    // Calculate the right side of the arrowhead
    final rightSideRad = headingRad - math.pi - headAngle;
    final head2X = tipX + headLength * math.sin(rightSideRad);
    final head2Y = tipY - headLength * math.cos(rightSideRad);
    
    canvas.drawLine(Offset(tipX, tipY), Offset(head1X, head1Y), arrowPaint);
    canvas.drawLine(Offset(tipX, tipY), Offset(head2X, head2Y), arrowPaint);
  }
  
  void _drawScaleIndicator(Canvas canvas, Size size) {
    final scalePaint = Paint()..color = Colors.black..strokeWidth = 2;
    final startX = 20.0;
    final startY = size.height - 40.0;
    final length = scale; 
    
    canvas.drawLine(Offset(startX, startY), Offset(startX + length, startY), scalePaint);
    canvas.drawLine(Offset(startX, startY - 5), Offset(startX, startY + 5), scalePaint);
    canvas.drawLine(Offset(startX + length, startY - 5), Offset(startX + length, startY + 5), scalePaint);
    
    final textPainter = TextPainter(
      text: const TextSpan(text: '1 meter', style: TextStyle(color: Colors.black87, fontSize: 12)),
      textDirection: TextDirection.ltr,
    )..layout();
    textPainter.paint(canvas, Offset(startX, startY + 8));
  }
  
  @override
  bool shouldRepaint(covariant TrajectoryPainter oldDelegate) {
    // FIXED: Force repaint to guarantee smooth 50Hz animation
    return true; 
  }
}