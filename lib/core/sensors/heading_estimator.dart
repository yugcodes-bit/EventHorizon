import 'dart:async';
import 'dart:math' as math;
import 'package:sensors_plus/sensors_plus.dart';

class HeadingEstimator {
  StreamSubscription<GyroscopeEvent>? _gyroscopeSubscription;
  StreamSubscription<MagnetometerEvent>? _magnetometerSubscription;
  StreamSubscription<AccelerometerEvent>? _accelerometerSubscription;
  
  double _heading = 0.0;
  double get heading => _heading;
  
  double _headingRadians = 0.0;
  
  final Function(double headingDegrees, double headingRadians)? onHeadingUpdate;
  
  final double _alpha = 0.98;
  
  DateTime? _lastGyroTime;
  
  double _gyroZ = 0.0;              
  double _magX = 0.0;               
  double _magY = 0.0;               
  double _magZ = 0.0;               
  double _accelX = 0.0;             
  double _accelY = 0.0;
  double _accelZ = 0.0;
  
  final double _magAlpha = 0.1;
  double _filteredMagX = 0.0;
  double _filteredMagY = 0.0;
  double _filteredMagZ = 0.0;
  
  double _magOffsetX = 0.0;
  double _magOffsetY = 0.0;
  double _magOffsetZ = 0.0;
  
  int _updateCount = 0;
  double _gyroIntegratedHeading = 0.0;
  double _magHeading = 0.0;
  
  HeadingEstimator({
    this.onHeadingUpdate,
  });
  
  Future<void> start() async {
    reset();
    
    // FIXED: Added gameInterval for buttery smooth 50Hz updates
    _gyroscopeSubscription = gyroscopeEventStream(samplingPeriod: SensorInterval.gameInterval).listen(
      _processGyroscopeData,
      onError: (error) => print('Gyroscope error: $error'),
    );
    
    _magnetometerSubscription = magnetometerEventStream(samplingPeriod: SensorInterval.gameInterval).listen(
      _processMagnetometerData,
      onError: (error) => print('Magnetometer error: $error'),
    );
    
    _accelerometerSubscription = accelerometerEventStream(samplingPeriod: SensorInterval.gameInterval).listen(
      _processAccelerometerData,
      onError: (error) => print('Accelerometer error: $error'),
    );
    
    print('HeadingEstimator started');
  }
  
  void stop() {
    _gyroscopeSubscription?.cancel();
    _magnetometerSubscription?.cancel();
    _accelerometerSubscription?.cancel();
    print('HeadingEstimator stopped');
  }
  
  void reset([double headingDegrees = 0.0]) {
    _heading = headingDegrees;
    _headingRadians = headingDegrees * math.pi / 180.0;
    _gyroIntegratedHeading = _headingRadians;
    
    _filteredMagX = 0.0;
    _filteredMagY = 0.0;
    _filteredMagZ = 0.0;
    _lastGyroTime = null;
    _updateCount = 0;
    print('Heading reset to $headingDegrees°');
  }
  
  void _processGyroscopeData(GyroscopeEvent event) {
    final now = DateTime.now();
    
    // FIXED: Invert the Z-axis so Counter-Clockwise rotation matches Compass Math
    _gyroZ = -event.z; 
    
    if (_lastGyroTime != null) {
      final dt = now.difference(_lastGyroTime!).inMicroseconds / 1000000.0;
      final deltaTheta = _gyroZ * dt;
      
      _gyroIntegratedHeading += deltaTheta;
      
      // Calculate where the gyro thinks we are now
      double predictedHeading = _headingRadians + deltaTheta;
      
      // FIXED: The Wrap-Around Fix
      // Calculate the shortest angular distance to the magnetometer
      double diff = _magHeading - predictedHeading;
      
      // Normalize difference to [-pi, pi] so it takes the shortest path
      while (diff > math.pi) diff -= 2 * math.pi;
      while (diff < -math.pi) diff += 2 * math.pi;
      
      // Apply complementary filter using the shortest path difference
      _headingRadians = predictedHeading + (1 - _alpha) * diff;
      
      // Normalize back to 0-2π range for clean output
      while (_headingRadians < 0) _headingRadians += 2 * math.pi;
      while (_headingRadians >= 2 * math.pi) _headingRadians -= 2 * math.pi;
      
      _heading = _headingRadians * 180.0 / math.pi;
      
      onHeadingUpdate?.call(_heading, _headingRadians);
      _updateCount++;
    }
    
    _lastGyroTime = now;
  }
  
  void _processMagnetometerData(MagnetometerEvent event) {
    _filteredMagX = _magAlpha * (event.x - _magOffsetX) + (1 - _magAlpha) * _filteredMagX;
    _filteredMagY = _magAlpha * (event.y - _magOffsetY) + (1 - _magAlpha) * _filteredMagY;
    _filteredMagZ = _magAlpha * (event.z - _magOffsetZ) + (1 - _magAlpha) * _filteredMagZ;
    
    _calculateMagHeading();
  }
  
  void _processAccelerometerData(AccelerometerEvent event) {
    _accelX = event.x;
    _accelY = event.y;
    _accelZ = event.z;
  }
  
  void _calculateMagHeading() {
    final roll = math.atan2(_accelY, _accelZ);
    final pitch = math.atan2(-_accelX, math.sqrt(_accelY * _accelY + _accelZ * _accelZ));
    
    double magXComp = _filteredMagX * math.cos(pitch) + 
                      _filteredMagZ * math.sin(pitch);
    double magYComp = _filteredMagX * math.sin(roll) * math.sin(pitch) + 
                      _filteredMagY * math.cos(roll) - 
                      _filteredMagZ * math.sin(roll) * math.cos(pitch);
    
    _magHeading = math.atan2(magYComp, magXComp);
    
    // Normalize to 0-2π
    if (_magHeading < 0) _magHeading += 2 * math.pi;
  }
  
  void calibrate(List<MagnetometerEvent> samples) {
    if (samples.isEmpty) return;
    double minX = double.infinity, maxX = double.negativeInfinity;
    double minY = double.infinity, maxY = double.negativeInfinity;
    double minZ = double.infinity, maxZ = double.negativeInfinity;
    
    for (final sample in samples) {
      if (sample.x < minX) minX = sample.x;
      if (sample.x > maxX) maxX = sample.x;
      if (sample.y < minY) minY = sample.y;
      if (sample.y > maxY) maxY = sample.y;
      if (sample.z < minZ) minZ = sample.z;
      if (sample.z > maxZ) maxZ = sample.z;
    }
    
    _magOffsetX = (minX + maxX) / 2;
    _magOffsetY = (minY + maxY) / 2;
    _magOffsetZ = (minZ + maxZ) / 2;
    
    print('Magnetometer calibrated: offsets=($_magOffsetX, $_magOffsetY, $_magOffsetZ)');
  }
  
  String get headingDirection {
    if (_heading >= 337.5 || _heading < 22.5) return 'N';
    if (_heading >= 22.5 && _heading < 67.5) return 'NE';
    if (_heading >= 67.5 && _heading < 112.5) return 'E';
    if (_heading >= 112.5 && _heading < 157.5) return 'SE';
    if (_heading >= 157.5 && _heading < 202.5) return 'S';
    if (_heading >= 202.5 && _heading < 247.5) return 'SW';
    if (_heading >= 247.5 && _heading < 292.5) return 'W';
    if (_heading >= 292.5 && _heading < 337.5) return 'NW';
    return 'N';
  }
  
  Map<String, dynamic> get stats => {
    'heading_deg': _heading.toStringAsFixed(1),
    'heading_rad': _headingRadians.toStringAsFixed(3),
    'gyro_integrated': (_gyroIntegratedHeading * 180 / math.pi).toStringAsFixed(1),
    'mag_heading': (_magHeading * 180 / math.pi).toStringAsFixed(1),
    'direction': headingDirection,
    'update_count': _updateCount,
  };
  
  void dispose() {
    stop();
  }
}