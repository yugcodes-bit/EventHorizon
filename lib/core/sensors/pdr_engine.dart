import 'dart:async';
import 'dart:math' as math;
import 'package:flutter/foundation.dart';

import 'step_detector.dart';
import 'heading_estimator.dart';

class Position {
  final double x;
  final double y;
  final DateTime timestamp;
  final int stepNumber;
  final double heading;
  final double confidence;

  const Position({
    required this.x,
    required this.y,
    required this.timestamp,
    required this.stepNumber,
    required this.heading,
    this.confidence = 1.0,
  });

  double get distanceFromOrigin => math.sqrt(x * x + y * y);

  Position copyWith({
    double? x,
    double? y,
    DateTime? timestamp,
    int? stepNumber,
    double? heading,
    double? confidence,
  }) {
    return Position(
      x: x ?? this.x,
      y: y ?? this.y,
      timestamp: timestamp ?? this.timestamp,
      stepNumber: stepNumber ?? this.stepNumber,
      heading: heading ?? this.heading,
      confidence: confidence ?? this.confidence,
    );
  }

  @override
  String toString() => 'Position(x: ${x.toStringAsFixed(2)}m, y: ${y.toStringAsFixed(2)}m, '
      'step: $stepNumber, heading: ${heading.toStringAsFixed(1)}°)';
}

class TrajectoryPoint {
  final double x;
  final double y;
  final DateTime timestamp;
  final double heading;
  final bool isCorrectionPoint;  

  const TrajectoryPoint({
    required this.x,
    required this.y,
    required this.timestamp,
    required this.heading,
    this.isCorrectionPoint = false,
  });
}

class PDREngine with ChangeNotifier {
  late final StepDetector _stepDetector;
  late final HeadingEstimator _headingEstimator;
  
  Position _currentPosition = Position(
    x: 0.0,
    y: 0.0,
    timestamp: DateTime.now(),
    stepNumber: 0,
    heading: 0.0,
  );
  
  Position get currentPosition => _currentPosition;
  
  final List<TrajectoryPoint> _trajectory = [];
  List<TrajectoryPoint> get trajectory => List.unmodifiable(_trajectory);
  
  // FIXED: Max points to prevent Out of Memory crashes
  final int _maxTrajectoryPoints = 200; 
  
  bool _isRunning = false;
  bool get isRunning => _isRunning;
  
  double strideLength;          
  double minConfidence;         
  
  final Function(Position position)? onPositionUpdate;
  final Function(int stepCount)? onStepCountUpdate;
  final Function(double heading)? onHeadingUpdate;
  
  int _totalSteps = 0;
  double _totalDistance = 0.0;
  DateTime? _startTime;
  
  PDREngine({
    this.strideLength = 0.75,
    this.minConfidence = 0.5,
    this.onPositionUpdate,
    this.onStepCountUpdate,
    this.onHeadingUpdate,
  }) {
    _stepDetector = StepDetector(
      strideLength: strideLength,
      onStepDetected: _onStepDetected,
    );
    
    _headingEstimator = HeadingEstimator(
      onHeadingUpdate: _onHeadingUpdate,
    );
  }
  
  Future<void> start() async {
    if (_isRunning) return;
    
    _isRunning = true;
    _startTime = DateTime.now();
    
    _trajectory.add(TrajectoryPoint(
      x: _currentPosition.x,
      y: _currentPosition.y,
      timestamp: DateTime.now(),
      heading: _currentPosition.heading,
      isCorrectionPoint: true,
    ));
    
    await _stepDetector.start();
    await _headingEstimator.start();
    
    print('PDREngine started at position (${_currentPosition.x}, ${_currentPosition.y})');
    notifyListeners();
  }
  
  void stop() {
    if (!_isRunning) return;
    
    _isRunning = false;
    _stepDetector.stop();
    _headingEstimator.stop();
    
    print('PDREngine stopped. Total steps: $_totalSteps, '
          'Distance: ${_totalDistance.toStringAsFixed(2)}m');
    notifyListeners();
  }
  
  void resetPosition({double x = 0.0, double y = 0.0, double heading = 0.0}) {
    final previousPosition = _currentPosition;
    
    // FIXED: Properly reset engine variables so math doesn't break
    _totalSteps = 0;
    _totalDistance = 0.0;
    _trajectory.clear();
    
    _currentPosition = Position(
      x: x,
      y: y,
      timestamp: DateTime.now(),
      stepNumber: _totalSteps,
      heading: heading,
      confidence: 1.0, 
    );
    
    _trajectory.add(TrajectoryPoint(
      x: x,
      y: y,
      timestamp: DateTime.now(),
      heading: heading,
      isCorrectionPoint: true,
    ));
    
    _headingEstimator.reset(heading);
    _stepDetector.reset();
    
    print('Position reset to ($x, $y) with heading $heading°');
    
    onPositionUpdate?.call(_currentPosition);
    notifyListeners();
  }
  
  void applyCorrection({
    required double correctedX,
    required double correctedY,
    double? correctedHeading,
    String? source,
  }) {
    // A correction is just snapping back to the path, it does NOT reset step count.
    _currentPosition = _currentPosition.copyWith(
      x: correctedX,
      y: correctedY,
      heading: correctedHeading,
      confidence: 1.0, // Confidence restored to 100%
      stepNumber: _totalSteps, // Update baseline step for confidence drain
    );
    
    _trajectory.add(TrajectoryPoint(
      x: correctedX,
      y: correctedY,
      timestamp: DateTime.now(),
      heading: correctedHeading ?? _currentPosition.heading,
      isCorrectionPoint: true,
    ));
    
    onPositionUpdate?.call(_currentPosition);
    notifyListeners();
  }
  
  void _onStepDetected(int stepCount, DateTime timestamp) {
    _totalSteps = stepCount;
    
    final headingDegrees = _headingEstimator.heading;
    final headingRadians = headingDegrees * math.pi / 180.0;
    
    final dx = strideLength * math.sin(headingRadians);
    final dy = strideLength * math.cos(headingRadians);
    
    final newX = _currentPosition.x + dx;
    final newY = _currentPosition.y + dy;
    
    // Confidence drain: Lose 2% confidence every step without a QR scan
    final stepsSinceReset = stepCount - _currentPosition.stepNumber;
    final confidence = math.max(0.1, 1.0 - (stepsSinceReset * 0.02));
    
    _currentPosition = Position(
      x: newX,
      y: newY,
      timestamp: timestamp,
      stepNumber: stepCount,
      heading: headingDegrees,
      confidence: confidence,
    );
    
    _totalDistance += strideLength;
    
    _trajectory.add(TrajectoryPoint(
      x: newX,
      y: newY,
      timestamp: timestamp,
      heading: headingDegrees,
    ));
    
    // FIXED: Memory Leak Protection
    if (_trajectory.length > _maxTrajectoryPoints) {
      _trajectory.removeAt(0); // Delete oldest dot
    }
    
    onPositionUpdate?.call(_currentPosition);
    onStepCountUpdate?.call(stepCount);
    notifyListeners();
  }
  
  void _onHeadingUpdate(double headingDegrees, double headingRadians) {
    onHeadingUpdate?.call(headingDegrees);
    _currentPosition = _currentPosition.copyWith(heading: headingDegrees);
  }
  
  void setStrideLength(double meters) {
    strideLength = meters.clamp(0.4, 1.2);
    _stepDetector.setStrideLength(strideLength);
  }
  
  Map<String, dynamic> get stats => {
    'position': '(${_currentPosition.x.toStringAsFixed(2)}, '
                '${_currentPosition.y.toStringAsFixed(2)})',
    'heading': '${_currentPosition.heading.toStringAsFixed(1)}° '
               '(${_headingEstimator.headingDirection})',
    'steps': _totalSteps,
    'distance': '${_totalDistance.toStringAsFixed(2)}m',
    'confidence': _currentPosition.confidence.toStringAsFixed(2),
    'trajectory_points': _trajectory.length,
    'running_time': _startTime != null 
        ? DateTime.now().difference(_startTime!).inSeconds 
        : 0,
  };
  
  void clearTrajectory() {
    _trajectory.clear();
    _trajectory.add(TrajectoryPoint(
      x: _currentPosition.x,
      y: _currentPosition.y,
      timestamp: DateTime.now(),
      heading: _currentPosition.heading,
      isCorrectionPoint: true,
    ));
    notifyListeners();
  }
  
  @override
  void dispose() {
    stop();
    _stepDetector.dispose();
    _headingEstimator.dispose();
    super.dispose();
  }
}