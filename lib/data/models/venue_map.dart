import 'dart:math' as math; // FIXED: Imported math library
import 'node.dart';
import 'edge.dart';

/// VenueMap represents the complete topological graph of a venue
/// 
/// This is created by the Admin during the "Trace Walk" phase and
/// stored in Firebase for users to navigate.

class VenueMap {
  final String id;
  final String name;
  final String? description;
  final String venueId;             // Reference to the venue
  final String eventId;             // Reference to the specific event
  final List<Node> nodes;
  final List<Edge> edges;
  final MapBounds bounds;           // Map boundaries
  final DateTime createdAt;
  final DateTime updatedAt;
  final String createdBy;           // Admin user ID
  final bool isActive;

  const VenueMap({
    required this.id,
    required this.name,
    this.description,
    required this.venueId,
    required this.eventId,
    this.nodes = const [],
    this.edges = const [],
    required this.bounds,
    required this.createdAt,
    required this.updatedAt,
    required this.createdBy,
    this.isActive = true,
  });

  /// Get node by ID
  Node? getNode(String id) {
    try {
      return nodes.firstWhere((n) => n.id == id);
    } catch (_) {
      return null;
    }
  }

  /// Get all edges from a node
  List<Edge> getEdgesFromNode(String nodeId) {
    return edges.where((e) => e.fromNodeId == nodeId).toList();
  }

  /// Get all edges to a node
  List<Edge> getEdgesToNode(String nodeId) {
    return edges.where((e) => e.toNodeId == nodeId).toList();
  }

  /// Get all connected nodes (neighbors)
  List<Node> getNeighbors(String nodeId) {
    final neighborIds = <String>{};
    
    for (final edge in edges) {
      if (edge.fromNodeId == nodeId) {
        neighborIds.add(edge.toNodeId);
      }
      if (edge.isBidirectional && edge.toNodeId == nodeId) {
        neighborIds.add(edge.fromNodeId);
      }
    }
    
    return neighborIds.map((id) => getNode(id)).whereType<Node>().toList();
  }

  /// Find nodes by tag (for AI queries)
  List<Node> findNodesByTag(String tag) {
    return nodes.where((n) => n.tags.contains(tag)).toList();
  }

  /// Find nodes by type
  List<Node> findNodesByType(NodeType type) {
    return nodes.where((n) => n.type == type).toList();
  }

  /// Find nodes within radius of a point
  List<Node> findNodesNearPoint(double x, double y, double radiusMeters) {
    return nodes.where((n) {
      final dx = n.x - x;
      final dy = n.y - y;
      // FIXED: Used proper math.sqrt
      final distance = math.sqrt(dx * dx + dy * dy); 
      return distance <= radiusMeters;
    }).toList();
  }

  /// Find nearest node to a point
  Node? findNearestNode(double x, double y) {
    if (nodes.isEmpty) return null;
    
    Node? nearest;
    double minDistance = double.infinity;
    
    for (final node in nodes) {
      final dx = node.x - x;
      final dy = node.y - y;
      // FIXED: Used proper math.sqrt
      final distance = math.sqrt(dx * dx + dy * dy);
      
      if (distance < minDistance) {
        minDistance = distance;
        nearest = node;
      }
    }
    
    return nearest;
  }

  /// Find nearest edge to a point (for snap-to-path)
  /// Returns the edge and the point on the edge closest to the given point
  MapEntry<Edge, PointOnEdge>? findNearestEdge(double x, double y) {
    if (edges.isEmpty) return null;
    
    Edge? nearestEdge;
    PointOnEdge? nearestPoint;
    double minDistance = double.infinity;
    
    for (final edge in edges) {
      final fromNode = getNode(edge.fromNodeId);
      final toNode = getNode(edge.toNodeId);
      
      if (fromNode == null || toNode == null) continue;
      
      final pointOnEdge = _projectPointOnEdge(x, y, fromNode, toNode);
      
      if (pointOnEdge.distance < minDistance) {
        minDistance = pointOnEdge.distance;
        nearestEdge = edge;
        nearestPoint = pointOnEdge;
      }
    }
    
    if (nearestEdge != null && nearestPoint != null) {
      return MapEntry(nearestEdge, nearestPoint);
    }
    
    return null;
  }

  /// Project a point onto an edge (for snap-to-path)
  PointOnEdge _projectPointOnEdge(double px, double py, Node from, Node to) {
    final dx = to.x - from.x;
    final dy = to.y - from.y;
    final lengthSquared = dx * dx + dy * dy;
    
    if (lengthSquared == 0) {
      // Edge is a point
      // FIXED: Used proper math.sqrt
      final dist = math.sqrt((px - from.x) * (px - from.x) + (py - from.y) * (py - from.y));
      return PointOnEdge(
        x: from.x,
        y: from.y,
        distance: dist,
        t: 0.0,
      );
    }
    
    // Calculate projection parameter t
    final t = ((px - from.x) * dx + (py - from.y) * dy) / lengthSquared;
    final clampedT = t.clamp(0.0, 1.0);
    
    // Projected point
    final projX = from.x + clampedT * dx;
    final projY = from.y + clampedT * dy;
    
    // Distance from point to projected point
    final distX = px - projX;
    final distY = py - projY;
    // FIXED: Used proper math.sqrt
    final distance = math.sqrt(distX * distX + distY * distY);
    
    return PointOnEdge(
      x: projX,
      y: projY,
      distance: distance,
      t: clampedT,
    );
  }

  /// Convert to Firestore document
  Map<String, dynamic> toFirestore() {
    return {
      'id': id,
      'name': name,
      'description': description,
      'venueId': venueId,
      'eventId': eventId,
      'nodes': nodes.map((n) => n.toFirestore()).toList(),
      'edges': edges.map((e) => e.toFirestore()).toList(),
      'bounds': bounds.toMap(),
      'createdAt': createdAt.toIso8601String(),
      'updatedAt': updatedAt.toIso8601String(),
      'createdBy': createdBy,
      'isActive': isActive,
    };
  }

  /// Create from Firestore document
  factory VenueMap.fromFirestore(Map<String, dynamic> data) {
    return VenueMap(
      id: data['id'] as String,
      name: data['name'] as String,
      description: data['description'] as String?,
      venueId: data['venueId'] as String,
      eventId: data['eventId'] as String,
      nodes: (data['nodes'] as List)
          .map((n) => Node.fromFirestore(n as Map<String, dynamic>))
          .toList(),
      edges: (data['edges'] as List)
          .map((e) => Edge.fromFirestore(e as Map<String, dynamic>))
          .toList(),
      bounds: MapBounds.fromMap(data['bounds'] as Map<String, dynamic>),
      createdAt: DateTime.parse(data['createdAt'] as String),
      updatedAt: DateTime.parse(data['updatedAt'] as String),
      createdBy: data['createdBy'] as String,
      isActive: data['isActive'] as bool? ?? true,
    );
  }

  @override
  String toString() => 'VenueMap($name, ${nodes.length} nodes, ${edges.length} edges)';
}

/// Point on an edge (for snap-to-path correction)
class PointOnEdge {
  final double x;
  final double y;
  final double distance;  // Distance from original point
  final double t;         // Parameter (0 = start, 1 = end)

  const PointOnEdge({
    required this.x,
    required this.y,
    required this.distance,
    required this.t,
  });
}

/// Map boundaries
class MapBounds {
  final double minX;
  final double maxX;
  final double minY;
  final double maxY;

  const MapBounds({
    required this.minX,
    required this.maxX,
    required this.minY,
    required this.maxY,
  });

  double get width => maxX - minX;
  double get height => maxY - minY;

  Map<String, dynamic> toMap() {
    return {
      'minX': minX,
      'maxX': maxX,
      'minY': minY,
      'maxY': maxY,
    };
  }

  factory MapBounds.fromMap(Map<String, dynamic> map) {
    return MapBounds(
      minX: (map['minX'] as num).toDouble(),
      maxX: (map['maxX'] as num).toDouble(),
      minY: (map['minY'] as num).toDouble(),
      maxY: (map['maxY'] as num).toDouble(),
    );
  }
}