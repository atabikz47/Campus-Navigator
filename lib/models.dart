import 'package:latlong2/latlong.dart';

class Section {
  final String id;
  final String name;
  const Section({required this.id, required this.name});

  factory Section.fromMap(Map<String, dynamic> m) =>
      Section(id: m['id'].toString(), name: m['name'] as String);
}

class CampusLocation {
  final String id;
  final String sectionId;
  final String name;
  final String building;
  final String floor;
  final String room;
  final String description;
  final LatLng position;

  const CampusLocation({
    required this.id,
    required this.sectionId,
    required this.name,
    required this.building,
    required this.floor,
    required this.room,
    required this.description,
    required this.position,
  });

  factory CampusLocation.fromMap(Map<String, dynamic> m) => CampusLocation(
        id: m['id'].toString(),
        sectionId: m['section_id'].toString(),
        name: m['name'] as String,
        building: (m['building'] ?? '') as String,
        floor: (m['floor'] ?? '') as String,
        room: (m['room'] ?? '') as String,
        description: (m['description'] ?? '') as String,
        position: LatLng((m['lat'] as num).toDouble(), (m['lng'] as num).toDouble()),
      );

  Map<String, dynamic> toMap() => {
        'section_id': sectionId,
        'name': name,
        'building': building,
        'floor': floor,
        'room': room,
        'description': description,
        'lat': position.latitude,
        'lng': position.longitude,
      };

  /// "Block A · Floor 1 · Room A-101"
  String get place => [
        if (building.isNotEmpty) building,
        if (floor.isNotEmpty) floor,
        if (room.isNotEmpty) room,
      ].join(' · ');
}

/// Waypoints recorded by the admin, from the campus entrance to the destination.
class RoutePath {
  final String locationId;
  final List<LatLng> waypoints;
  const RoutePath({required this.locationId, required this.waypoints});

  factory RoutePath.fromMap(Map<String, dynamic> m) => RoutePath(
        locationId: m['location_id'].toString(),
        waypoints: ((m['waypoints'] ?? []) as List)
            .map((p) => LatLng((p[0] as num).toDouble(), (p[1] as num).toDouble()))
            .toList(),
      );

  static List<List<double>> encode(List<LatLng> pts) =>
      pts.map((p) => [p.latitude, p.longitude]).toList();
}
