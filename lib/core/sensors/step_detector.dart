import 'dart:async';
import 'dart:math' as math;
import 'package:sensors_plus/sensors_plus.dart';

enum StepDetectionState {
  idle,
  walking,
}

class StepDetector {
  StreamSubscription<UserAccelerometerEvent>? _accelerometerSubscription;
  Timer? _idleTimer; // Fixed: Timer to detect when walking stops
  
  int _stepCount = 0;
  int get stepCount => _stepCount;
  
  final Function(int stepCount, DateTime timestamp)? onStepDetected;
  final Function(double magnitude, double filteredMagnitude)? onAccelerometerData;
  final Function(StepDetectionState state)? onStateChanged; // Added for UI updates
  
  // Adjusted thresholds for gravity-free UserAccelerometer data
  final double _baseStepThreshold = 2.5;         // Minimum pure acceleration to count as a step
  final int _minStepIntervalMs = 300;            // Human steps are rarely faster than 300ms
  final double _lowPassAlpha = 0.2;              // Smoother filter for cleaner peaks
  
  double _filteredMagnitude = 0.0;               // Initial is 0 (Gravity is removed)
  DateTime? _lastStepTime;
  StepDetectionState _state = StepDetectionState.idle;
  
  bool _wasRising = false;
  double _previousMagnitude = 0.0;
  
  final List<double> _magnitudeHistory = [];
  final int _historySize = 40;
  
  double strideLength = 0.75;
  
  StepDetector({
    this.onStepDetected,
    this.onAccelerometerData,
    this.onStateChanged,
    this.strideLength = 0.75,
  });
  
  Future<void> start() async {
    reset();
    
    // FIXED: userAccelerometerEventStream removes gravity automatically!
    // gameInterval gives us ~50Hz, perfect for precise PDR without lagging the UI
    _accelerometerSubscription = userAccelerometerEventStream(
      samplingPeriod: SensorInterval.gameInterval,
    ).listen(
      _processAccelerometerData,
      onError: (error) {
        print('Accelerometer error: $error');
      },
    );
    
    print('StepDetector started');
  }
  
  void stop() {
    _accelerometerSubscription?.cancel();
    _accelerometerSubscription = null;
    _idleTimer?.cancel();
    _updateState(StepDetectionState.idle);
    print('StepDetector stopped. Total steps: $_stepCount');
  }
  
  void reset() {
    _stepCount = 0;
    _lastStepTime = null;
    _magnitudeHistory.clear();
    _filteredMagnitude = 0.0;
    _updateState(StepDetectionState.idle);
  }
  
  // Helper to manage state changes cleanly
  void _updateState(StepDetectionState newState) {
    if (_state != newState) {
      _state = newState;
      onStateChanged?.call(_state);
    }
  }
  
  void _processAccelerometerData(UserAccelerometerEvent event) {
    // 1. Calculate magnitude (gravity is already absent)
    final double magnitude = math.sqrt(
      event.x * event.x + 
      event.y * event.y + 
      event.z * event.z
    );
    
    // 2. Low-pass filter to smooth out high-frequency jitters (hand tremors)
    _filteredMagnitude = _lowPassAlpha * magnitude + 
                         (1 - _lowPassAlpha) * _filteredMagnitude;
    
    // 3. Update history for adaptive threshold
    _magnitudeHistory.add(_filteredMagnitude);
    if (_magnitudeHistory.length > _historySize) {
      _magnitudeHistory.removeAt(0);
    }
    
    onAccelerometerData?.call(magnitude, _filteredMagnitude);
    
    _detectPeak(_filteredMagnitude);
    
    _previousMagnitude = _filteredMagnitude;
  }
  
  void _detectPeak(double magnitude) {
    final bool isRising = magnitude > _previousMagnitude;
    
    if (_wasRising && !isRising) {
      final double peakValue = _previousMagnitude;
      final double threshold = _getAdaptiveThreshold();
      
      if (peakValue > threshold) {
        final now = DateTime.now();
        
        if (_lastStepTime == null || 
            now.difference(_lastStepTime!).inMilliseconds > _minStepIntervalMs) {
          
          _stepCount++;
          _lastStepTime = now;
          
          // Step detected: Update state to walking and reset the idle timer
          _updateState(StepDetectionState.walking);
          _idleTimer?.cancel();
          _idleTimer = Timer(const Duration(seconds: 2), () {
            _updateState(StepDetectionState.idle); // Back to idle if 2 seconds pass with no steps
          });
          
          onStepDetected?.call(_stepCount, now);
        }
      }
    }
    
    _wasRising = isRising;
  }
  
  double _getAdaptiveThreshold() {
    if (_magnitudeHistory.length < 10) return _baseStepThreshold;
    
    final double mean = _magnitudeHistory.reduce((a, b) => a + b) / _magnitudeHistory.length;
    
    final double variance = _magnitudeHistory
        .map((x) => math.pow(x - mean, 2))
        .reduce((a, b) => a + b) / _magnitudeHistory.length;
        
    final double stdDev = math.sqrt(variance);
    
    // Threshold adapts to how hard the person is walking (stomp vs tiptoe)
    final double adaptiveThreshold = mean + (1.2 * stdDev);
    
    // Clamp to ensure it stays within realistic human bounds
    return adaptiveThreshold.clamp(_baseStepThreshold, 8.0);
  }
  
  StepDetectionState get state => _state;
  double get estimatedDistance => _stepCount * strideLength;
  
  void setStrideLength(double meters) {
    strideLength = meters.clamp(0.4, 1.2);
  }
  
  void dispose() {
    stop();
  }
}