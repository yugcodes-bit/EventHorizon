import 'package:flutter/material.dart';
import 'package:provider/provider.dart';
import 'package:permission_handler/permission_handler.dart';

// FIXED: Using relative imports prevents "package not found" naming crashes
import '../../core/sensors/pdr_engine.dart';
import '../../ui/widgets/map_canvas.dart';

class PDRTestScreen extends StatefulWidget {
  const PDRTestScreen({super.key});

  @override
  State<PDRTestScreen> createState() => _PDRTestScreenState();
}

class _PDRTestScreenState extends State<PDRTestScreen> {
  // FIXED: Make the engine non-nullable since we initialize it immediately
  late PDREngine _pdrEngine;
  
  bool _isRunning = false;
  bool _permissionsGranted = false;
  
  String _statusText = 'Ready to start';
  int _stepCount = 0;
  double _heading = 0.0;
  String _headingDirection = 'N';
  String _positionText = '(0.00, 0.00)';
  String _distanceText = '0.00m';
  double _confidence = 1.0;
  
  double _scale = 50.0;
  double _baseScale = 50.0;
  Offset _offset = Offset.zero;
  double _strideLength = 0.75;

  @override
  void initState() {
    super.initState();
    _checkPermissions();
    _initializePDREngine(); // FIXED: Initialize ONLY ONCE when the screen loads
  }

  Future<void> _checkPermissions() async {
    // Only ask for Camera. Accelerometer doesn't need a pop-up!
    await Permission.camera.request(); 
    
    setState(() {
      _permissionsGranted = true; 
      _statusText = 'Ready to start';
    });
  }

  void _initializePDREngine() {
    _pdrEngine = PDREngine(
      strideLength: _strideLength,
      onPositionUpdate: (position) {
        if (mounted) {
          setState(() {
            _positionText = '(${position.x.toStringAsFixed(2)}, ${position.y.toStringAsFixed(2)})';
            _confidence = position.confidence;
          });
        }
      },
      onStepCountUpdate: (count) {
        if (mounted) {
          setState(() {
            _stepCount = count;
            _distanceText = '${(count * _strideLength).toStringAsFixed(2)}m';
          });
        }
      },
      onHeadingUpdate: (heading) {
        if (mounted) {
          setState(() {
            _heading = heading;
            _headingDirection = _getHeadingDirection(heading);
          });
        }
      },
    );
  }

  String _getHeadingDirection(double heading) {
    if (heading >= 337.5 || heading < 22.5) return 'N';
    if (heading >= 22.5 && heading < 67.5) return 'NE';
    if (heading >= 67.5 && heading < 112.5) return 'E';
    if (heading >= 112.5 && heading < 157.5) return 'SE';
    if (heading >= 157.5 && heading < 202.5) return 'S';
    if (heading >= 202.5 && heading < 247.5) return 'SW';
    if (heading >= 247.5 && heading < 292.5) return 'W';
    if (heading >= 292.5 && heading < 337.5) return 'NW';
    return 'N';
  }

  Future<void> _startPDR() async {
    if (!_permissionsGranted) {
      await _checkPermissions();
      if (!_permissionsGranted) return;
    }
    
    // FIXED: Just start the existing engine, don't recreate it!
    await _pdrEngine.start();
    
    setState(() {
      _isRunning = true;
      _statusText = 'PDR Running - Walk around!';
    });
  }

  void _stopPDR() {
    _pdrEngine.stop();
    setState(() {
      _isRunning = false;
      _statusText = 'PDR Stopped';
    });
  }

  void _resetPosition() {
    _pdrEngine.resetPosition();
    setState(() {
      _stepCount = 0;
      _distanceText = '0.00m';
      _positionText = '(0.00, 0.00)';
      _confidence = 1.0;
    });
  }

  void _clearTrajectory() {
    _pdrEngine.clearTrajectory();
  }

  @override
  void dispose() {
    _pdrEngine.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(
        title: const Text('Phase 1: PDR Sensor Test'),
        backgroundColor: Colors.blue.shade700,
        foregroundColor: Colors.white,
        actions: [
          IconButton(
            icon: const Icon(Icons.settings),
            onPressed: _showSettingsDialog,
          ),
        ],
      ),
      body: Column(
        children: [
          // Status Bar
          Container(
            width: double.infinity,
            padding: const EdgeInsets.all(12),
            color: _isRunning ? Colors.green.shade100 : Colors.orange.shade100,
            child: Row(
              mainAxisAlignment: MainAxisAlignment.center,
              children: [
                Icon(
                  _isRunning ? Icons.directions_walk : Icons.pause_circle_outline,
                  color: _isRunning ? Colors.green.shade700 : Colors.orange.shade700,
                ),
                const SizedBox(width: 8),
                Text(
                  _statusText,
                  style: TextStyle(
                    fontSize: 16,
                    fontWeight: FontWeight.w600,
                    color: _isRunning ? Colors.green.shade700 : Colors.orange.shade700,
                  ),
                ),
              ],
            ),
          ),
          
          // Map Canvas
          Expanded(
            flex: 3,
            child: Container(
              color: Colors.grey.shade100,
              child: GestureDetector(
                // 1. Remember the current scale when the user's fingers touch the screen
                onScaleStart: (details) {
                  _baseScale = _scale;
                },
                // 2. Handle both Panning and Zooming in one place
                onScaleUpdate: (details) {
                  setState(() {
                    // Panning: delta from the focal point of the fingers
                    _offset += details.focalPointDelta;
                    
                    // Zooming: multiply the base scale by the pinch gesture amount
                    _scale = (_baseScale * details.scale).clamp(20.0, 200.0);
                  });
                },
                child: CustomPaint(
                  painter: TrajectoryPainter(
                    trajectory: _pdrEngine.trajectory,
                    currentPosition: _pdrEngine.currentPosition,
                    scale: _scale,
                    offset: _offset,
                  ),
                  size: Size.infinite,
                ),
              ),
            ),
          ),
          
          // Stats Panel
          Container(
            padding: const EdgeInsets.all(16),
            decoration: BoxDecoration(
              color: Colors.white,
              boxShadow: [
                BoxShadow(
                  color: Colors.black.withOpacity(0.1),
                  blurRadius: 8,
                  offset: const Offset(0, -2),
                ),
              ],
            ),
            child: Column(
              children: [
                Row(
                  mainAxisAlignment: MainAxisAlignment.spaceAround,
                  children: [
                    _buildStatColumn('Steps', '$_stepCount', Icons.directions_walk),
                    _buildStatColumn('Distance', _distanceText, Icons.straighten),
                    _buildStatColumn('Position', _positionText, Icons.my_location),
                    _buildStatColumn('Heading', 
                      '${_heading.toStringAsFixed(0)}° $_headingDirection', 
                      Icons.explore),
                  ],
                ),
                
                const SizedBox(height: 12),
                
                Row(
                  children: [
                    const Text('Confidence: ', 
                      style: TextStyle(fontSize: 12, color: Colors.grey)),
                    Expanded(
                      child: LinearProgressIndicator(
                        value: _confidence,
                        backgroundColor: Colors.grey.shade300,
                        valueColor: AlwaysStoppedAnimation<Color>(
                          _confidence > 0.7 ? Colors.green : 
                          _confidence > 0.4 ? Colors.orange : Colors.red,
                        ),
                      ),
                    ),
                    Text(' ${(_confidence * 100).toStringAsFixed(0)}%',
                      style: const TextStyle(fontSize: 12, color: Colors.grey)),
                  ],
                ),
                
                const SizedBox(height: 16),
                
                Row(
                  children: [
                    Expanded(
                      child: ElevatedButton.icon(
                        onPressed: _isRunning ? _stopPDR : _startPDR,
                        icon: Icon(_isRunning ? Icons.stop : Icons.play_arrow),
                        label: Text(_isRunning ? 'STOP' : 'START PDR'),
                        style: ElevatedButton.styleFrom(
                          backgroundColor: _isRunning ? Colors.red : Colors.green,
                          foregroundColor: Colors.white,
                          padding: const EdgeInsets.symmetric(vertical: 12),
                        ),
                      ),
                    ),
                    const SizedBox(width: 8),
                    Expanded(
                      child: ElevatedButton.icon(
                        onPressed: _resetPosition,
                        icon: const Icon(Icons.my_location),
                        label: const Text('RESET'),
                        style: ElevatedButton.styleFrom(
                          backgroundColor: Colors.blue,
                          foregroundColor: Colors.white,
                          padding: const EdgeInsets.symmetric(vertical: 12),
                        ),
                      ),
                    ),
                    const SizedBox(width: 8),
                    Expanded(
                      child: ElevatedButton.icon(
                        onPressed: _clearTrajectory,
                        icon: const Icon(Icons.delete_outline),
                        label: const Text('CLEAR'),
                        style: ElevatedButton.styleFrom(
                          backgroundColor: Colors.grey,
                          foregroundColor: Colors.white,
                          padding: const EdgeInsets.symmetric(vertical: 12),
                        ),
                      ),
                    ),
                  ],
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildStatColumn(String label, String value, IconData icon) {
    return Column(
      mainAxisSize: MainAxisSize.min,
      children: [
        Icon(icon, size: 24, color: Colors.blue.shade700),
        const SizedBox(height: 4),
        Text(
          value,
          style: const TextStyle(
            fontSize: 16,
            fontWeight: FontWeight.bold,
          ),
        ),
        Text(
          label,
          style: TextStyle(
            fontSize: 11,
            color: Colors.grey.shade600,
          ),
        ),
      ],
    );
  }

  void _showSettingsDialog() {
    showDialog(
      context: context,
      builder: (context) => StatefulBuilder(
        builder: (context, setDialogState) => AlertDialog(
          title: const Text('PDR Settings'),
          content: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              Row(
                children: [
                  const Text('Stride Length: '),
                  Text('${_strideLength.toStringAsFixed(2)}m',
                    style: const TextStyle(fontWeight: FontWeight.bold)),
                ],
              ),
              Slider(
                value: _strideLength,
                min: 0.5,
                max: 1.0,
                divisions: 20,
                label: '${_strideLength.toStringAsFixed(2)}m',
                onChanged: (value) {
                  setDialogState(() {
                    _strideLength = value;
                  });
                },
              ),
              
              Row(
                children: [
                  const Text('Map Scale: '),
                  Text('${_scale.toStringAsFixed(0)} px/m',
                    style: const TextStyle(fontWeight: FontWeight.bold)),
                ],
              ),
              Slider(
                value: _scale,
                min: 20,
                max: 200,
                divisions: 18,
                label: '${_scale.toStringAsFixed(0)} px/m',
                onChanged: (value) {
                  setDialogState(() {
                    _scale = value;
                  });
                  setState(() {}); // FIXED: Update main screen scale instantly
                },
              ),
            ],
          ),
          actions: [
            TextButton(
              onPressed: () => Navigator.pop(context),
              child: const Text('Cancel'),
            ),
            ElevatedButton(
              onPressed: () {
                _pdrEngine.setStrideLength(_strideLength);
                setState(() {}); // FIXED: Trigger rebuild on main screen
                Navigator.pop(context);
              },
              child: const Text('Apply'),
            ),
          ],
        ),
      ),
    );
  }
}