import 'dart:math' as math; // FIXED: Added math import for square root

/// Node represents a point of interest on the venue map
/// 
/// This is the core data structure for the topological graph.
/// Nodes are created by Admin during the "Trace Walk" phase.

class Node {
  final String id;
  final String name;
  final String? description;
  final double x;                    // X coordinate in meters
  final double y;                    // Y coordinate in meters
  final NodeType type;
  final List<String> tags;           // For AI queries: ['food', 'spicy', 'vegetarian']
  final Map<String, dynamic>? metadata;  // Additional info: price, hours, etc.
  final DateTime createdAt;
  final bool isActive;               // For temporary stalls that may close

  const Node({
    required this.id,
    required this.name,
    this.description,
    required this.x,
    required this.y,
    required this.type,
    this.tags = const [],
    this.metadata,
    required this.createdAt,
    this.isActive = true,
  });

  /// Distance from another node (Used for A* or Dijkstra's heuristic)
  double distanceTo(Node other) {
    final dx = x - other.x;
    final dy = y - other.y;
    // FIXED: Used proper Dart math.sqrt instead of Bitwise XOR
    return math.sqrt(dx * dx + dy * dy);
  }

  /// Convert to Firestore document
  Map<String, dynamic> toFirestore() {
    return {
      'id': id,
      'name': name,
      'description': description,
      'x': x,
      'y': y,
      'type': type.name,
      'tags': tags,
      'metadata': metadata,
      'createdAt': createdAt.toIso8601String(),
      'isActive': isActive,
    };
  }

  /// Create from Firestore document
  factory Node.fromFirestore(Map<String, dynamic> data) {
    return Node(
      id: data['id'] as String,
      name: data['name'] as String,
      description: data['description'] as String?,
      x: (data['x'] as num).toDouble(),
      y: (data['y'] as num).toDouble(),
      type: NodeType.values.firstWhere(
        (t) => t.name == data['type'],
        orElse: () => NodeType.generic,
      ),
      tags: List<String>.from(data['tags'] ?? []),
      // FIXED: Safer map casting from Firestore
      metadata: data['metadata'] != null 
          ? Map<String, dynamic>.from(data['metadata'] as Map) 
          : null,
      createdAt: DateTime.parse(data['createdAt'] as String),
      isActive: data['isActive'] as bool? ?? true,
    );
  }

  Node copyWith({
    String? id,
    String? name,
    String? description,
    double? x,
    double? y,
    NodeType? type,
    List<String>? tags,
    Map<String, dynamic>? metadata,
    DateTime? createdAt,
    bool? isActive,
  }) {
    return Node(
      id: id ?? this.id,
      name: name ?? this.name,
      description: description ?? this.description,
      x: x ?? this.x,
      y: y ?? this.y,
      type: type ?? this.type,
      tags: tags ?? this.tags,
      metadata: metadata ?? this.metadata,
      createdAt: createdAt ?? this.createdAt,
      isActive: isActive ?? this.isActive,
    );
  }

  @override
  String toString() => 'Node($name at (${x.toStringAsFixed(1)}, ${y.toStringAsFixed(1)}), type: $type)';
}

/// Types of nodes in the venue
enum NodeType {
  entrance,      // Entry points with QR codes
  exit,          // Exit points
  foodStall,     // Food vendors
  drinkStall,    // Beverage vendors
  merchandise,   // Merchandise shops
  stage,         // Performance stages
  restroom,      // Restrooms
  staircase,     // Stairs (for multi-floor venues)
  elevator,      // Elevators
  junction,      // Path intersections
  landmark,      // Reference points
  helpDesk,      // Information/help desks
  medical,       // First aid stations
  atm,           // ATMs
  parking,       // Parking areas
  generic,       // Generic point of interest
}