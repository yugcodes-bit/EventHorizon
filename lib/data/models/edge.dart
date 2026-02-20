/// Edge represents a walkable path between two nodes
/// 
/// The graph is directed (edges have direction) but for navigation
/// we typically create edges in both directions.

class Edge {
  final String id;
  final String fromNodeId;          // Starting node ID
  final String toNodeId;            // Ending node ID
  final double distance;            // Distance in meters
  final double? width;              // Path width (for crowd estimation)
  final bool isAccessible;          // Wheelchair accessible
  final bool isBidirectional;       // Can walk both ways?
  final double? estimatedWalkTime;  // In seconds
  final DateTime createdAt;

  const Edge({
    required this.id,
    required this.fromNodeId,
    required this.toNodeId,
    required this.distance,
    this.width,
    this.isAccessible = true,
    this.isBidirectional = true,
    this.estimatedWalkTime,
    required this.createdAt,
  });

  /// Calculate estimated walk time based on distance
  /// Average walking speed: 1.4 m/s
  static double calculateWalkTime(double distanceMeters) {
    return distanceMeters / 1.4;  // seconds
  }

  /// Convert to Firestore document
  Map<String, dynamic> toFirestore() {
    return {
      'id': id,
      'fromNodeId': fromNodeId,
      'toNodeId': toNodeId,
      'distance': distance,
      'width': width,
      'isAccessible': isAccessible,
      'isBidirectional': isBidirectional,
      'estimatedWalkTime': estimatedWalkTime ?? calculateWalkTime(distance), // Auto-fill if null
      'createdAt': createdAt.toIso8601String(),
    };
  }

  /// Create from Firestore document
  factory Edge.fromFirestore(Map<String, dynamic> data) {
    return Edge(
      id: data['id'] as String,
      fromNodeId: data['fromNodeId'] as String,
      toNodeId: data['toNodeId'] as String,
      distance: (data['distance'] as num).toDouble(),
      width: (data['width'] as num?)?.toDouble(),
      isAccessible: data['isAccessible'] as bool? ?? true,
      isBidirectional: data['isBidirectional'] as bool? ?? true,
      estimatedWalkTime: (data['estimatedWalkTime'] as num?)?.toDouble(),
      createdAt: DateTime.parse(data['createdAt'] as String),
    );
  }

  /// Create reverse edge (for bidirectional paths)
  Edge createReverse(String newId) {
    return Edge(
      id: newId,
      fromNodeId: toNodeId,      // FLIPPED
      toNodeId: fromNodeId,      // FLIPPED
      distance: distance,
      width: width,
      isAccessible: isAccessible,
      isBidirectional: isBidirectional,
      estimatedWalkTime: estimatedWalkTime,
      createdAt: createdAt,
    );
  }

  Edge copyWith({
    String? id,
    String? fromNodeId,
    String? toNodeId,
    double? distance,
    double? width,
    bool? isAccessible,
    bool? isBidirectional,
    double? estimatedWalkTime,
    DateTime? createdAt,
  }) {
    return Edge(
      id: id ?? this.id,
      fromNodeId: fromNodeId ?? this.fromNodeId,
      toNodeId: toNodeId ?? this.toNodeId,
      distance: distance ?? this.distance,
      width: width ?? this.width,
      isAccessible: isAccessible ?? this.isAccessible,
      isBidirectional: isBidirectional ?? this.isBidirectional,
      estimatedWalkTime: estimatedWalkTime ?? this.estimatedWalkTime,
      createdAt: createdAt ?? this.createdAt,
    );
  }

  @override
  String toString() => 'Edge($fromNodeId -> $toNodeId, ${distance.toStringAsFixed(1)}m)';
}