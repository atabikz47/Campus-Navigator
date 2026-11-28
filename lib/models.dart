import 'package:latlong2/latlong.dart';

class Section {
  final String id;
  final String name;
  final String campus; // campus id, e.g. 'isb' or 'wah'
  const Section({required this.id, required this.name, this.campus = 'isb'});

  factory Section.fromMap(Map<String, dynamic> m) => Section(
        id: m['id'].toString(),
        name: m['name'] as String,
        campus: (m['campus'] ?? 'isb') as String,
      );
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

  /// False when the map pin has not been surveyed yet (it sits at the
  /// campus centre). Becomes true when an admin places it on the map.
  final bool verified;

  const CampusLocation({
    required this.id,
    required this.sectionId,
    required this.name,
    required this.building,
    required this.floor,
    required this.room,
    required this.description,
    required this.position,
    this.verified = true,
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
        verified: (m['verified'] ?? true) as bool,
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
        'verified': verified,
      };

  /// "Block A, Floor 1, A-101"
  String get place => [
        if (building.isNotEmpty) building,
        if (floor.isNotEmpty) floor,
        if (room.isNotEmpty) room,
      ].join(', ');
}

/// A message the admin sends to everyone using the app.
class Announcement {
  final String id;
  final String title;
  final String body;
  final DateTime createdAt;
  final String? campus; // null = all campuses
  const Announcement({
    required this.id,
    required this.title,
    required this.body,
    required this.createdAt,
    this.campus,
  });

  factory Announcement.fromMap(Map<String, dynamic> m) => Announcement(
        id: m['id'].toString(),
        title: m['title'] as String,
        body: (m['body'] ?? '') as String,
        campus: m['campus'] as String?,
        createdAt: DateTime.tryParse(m['created_at']?.toString() ?? '')?.toLocal() ?? DateTime.now(),
      );
}

/// One change to the campus data, logged by database triggers.
class Activity {
  final String kind; // added | updated | removed | route
  final String entity; // section | location | route
  final String name;
  final String? locationId;
  final String? campus;
  final DateTime createdAt;
  const Activity({
    required this.kind,
    required this.entity,
    required this.name,
    this.locationId,
    this.campus,
    required this.createdAt,
  });

  factory Activity.fromMap(Map<String, dynamic> m) => Activity(
        kind: m['kind'] as String,
        entity: m['entity'] as String,
        name: m['name'] as String,
        locationId: m['location_id']?.toString(),
        campus: m['campus'] as String?,
        createdAt: DateTime.tryParse(m['created_at']?.toString() ?? '')?.toLocal() ?? DateTime.now(),
      );

  String get text => switch (kind) {
        'added' => entity == 'section' ? 'New section: $name' : '$name was added',
        'removed' => entity == 'section' ? 'Section removed: $name' : '$name was removed',
        'route' => 'Route to $name was updated',
        _ => entity == 'section' ? 'Section renamed to $name' : '$name was updated',
      };
}

/// "5 min ago", "3 h ago", "2 d ago".
String timeAgo(DateTime t) {
  final d = DateTime.now().difference(t);
  if (d.inMinutes < 1) return 'Just now';
  if (d.inMinutes < 60) return '${d.inMinutes} min ago';
  if (d.inHours < 24) return '${d.inHours} h ago';
  return '${d.inDays} d ago';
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
