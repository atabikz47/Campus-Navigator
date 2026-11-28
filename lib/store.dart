import 'package:flutter_dotenv/flutter_dotenv.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:latlong2/latlong.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

import 'models.dart';
import 'notification_service.dart';

/// The campus main gate: default starting point for visitors.
const campusGate = LatLng(31.52040, 74.35870);
const campusCenter = LatLng(31.52085, 74.35910);

const demoEmail = 'admin@campus.edu';
const demoPassword = 'admin123';

/// Reads .env once and exposes the Supabase client (null in demo mode).
class Backend {
  static SupabaseClient? client;

  static String env(String key) {
    try {
      return dotenv.maybeGet(key) ?? '';
    } catch (_) {
      return '';
    }
  }

  static Future<void> init() async {
    final url = env('SUPABASE_URL');
    final key = env('SUPABASE_ANON_KEY');
    if (url.isNotEmpty && key.isNotEmpty) {
      await Supabase.initialize(url: url, publishableKey: key);
      client = Supabase.instance.client;
    }
  }
}

/// Immutable snapshot of everything the Admin and Visitor screens show.
class CampusState {
  final List<Section> sections;
  final List<CampusLocation> locations;
  final Map<String, RoutePath> routes;
  final bool loading;
  final String? error;

  const CampusState({
    this.sections = const [],
    this.locations = const [],
    this.routes = const {},
    this.loading = false,
    this.error,
  });

  bool get isCloud => Backend.client != null;

  CampusState copyWith({
    List<Section>? sections,
    List<CampusLocation>? locations,
    Map<String, RoutePath>? routes,
    bool? loading,
    String? error,
    bool clearError = false,
  }) =>
      CampusState(
        sections: sections ?? this.sections,
        locations: locations ?? this.locations,
        routes: routes ?? this.routes,
        loading: loading ?? this.loading,
        error: clearError ? null : (error ?? this.error),
      );

  List<CampusLocation> locationsIn(String sectionId) =>
      locations.where((l) => l.sectionId == sectionId).toList();

  Section? sectionById(String id) {
    for (final s in sections) {
      if (s.id == id) return s;
    }
    return null;
  }

  bool hasRoute(String locationId) => (routes[locationId]?.waypoints.length ?? 0) > 0;

  List<CampusLocation> search(String q) {
    final t = q.trim().toLowerCase();
    if (t.isEmpty) return [];
    return locations.where((l) {
      final sec = sectionById(l.sectionId)?.name ?? '';
      return [l.name, l.building, l.floor, l.room, l.description, sec]
          .any((f) => f.toLowerCase().contains(t));
    }).toList();
  }
}

final campusProvider = NotifierProvider<CampusNotifier, CampusState>(CampusNotifier.new);

/// Uses Supabase when configured, otherwise an in-memory demo campus.
class CampusNotifier extends Notifier<CampusState> {
  SupabaseClient? get _db => Backend.client;

  @override
  CampusState build() {
    final db = _db;
    if (db == null) return _seedDemo();
    Future.microtask(refresh);
    // Realtime: notify when the admin adds a new location.
    try {
      final channel = db
          .channel('public:locations')
          .onPostgresChanges(
            event: PostgresChangeEvent.insert,
            schema: 'public',
            table: 'locations',
            callback: (payload) {
              final name = payload.newRecord['name'];
              NotificationService.show(
                id: 3,
                title: 'New location on campus',
                body: name == null ? 'A new location was added.' : '$name was added.',
              );
              refresh();
            },
          )
          .subscribe();
      ref.onDispose(() => db.removeChannel(channel));
    } catch (_) {
      // Realtime is optional.
    }
    return const CampusState(loading: true);
  }

  // ---------- loading ----------
  Future<void> refresh() async {
    final db = _db;
    if (db == null) return;
    state = state.copyWith(loading: true, clearError: true);
    try {
      final s = await db.from('sections').select().order('name');
      final l = await db.from('locations').select().order('name');
      final r = await db.from('routes').select();
      final routes = <String, RoutePath>{};
      for (final e in r as List) {
        final p = RoutePath.fromMap(e);
        routes[p.locationId] = p;
      }
      state = state.copyWith(
        sections: (s as List).map((e) => Section.fromMap(e)).toList(),
        locations: (l as List).map((e) => CampusLocation.fromMap(e)).toList(),
        routes: routes,
        loading: false,
      );
    } catch (_) {
      state = state.copyWith(loading: false, error: 'Could not load campus data. Pull down to retry.');
    }
  }

  // ---------- sections ----------
  Future<void> addSection(String name) async {
    if (_db != null) {
      await _db!.from('sections').insert({'name': name});
      await refresh();
    } else {
      state = state.copyWith(sections: [...state.sections, Section(id: _id(), name: name)]);
    }
  }

  Future<void> renameSection(String id, String name) async {
    if (_db != null) {
      await _db!.from('sections').update({'name': name}).eq('id', id);
      await refresh();
    } else {
      state = state.copyWith(sections: [
        for (final s in state.sections) s.id == id ? Section(id: id, name: name) : s
      ]);
    }
  }

  Future<void> deleteSection(String id) async {
    if (_db != null) {
      await _db!.from('sections').delete().eq('id', id);
      await refresh();
    } else {
      final gone = state.locationsIn(id).map((l) => l.id).toSet();
      state = state.copyWith(
        sections: state.sections.where((s) => s.id != id).toList(),
        locations: state.locations.where((l) => l.sectionId != id).toList(),
        routes: {...state.routes}..removeWhere((k, _) => gone.contains(k)),
      );
    }
  }

  // ---------- locations ----------
  /// Inserts when [existingId] is null, otherwise updates. Returns the id.
  Future<String> saveLocation(CampusLocation loc, {String? existingId}) async {
    final db = _db;
    if (db != null) {
      String id;
      if (existingId == null) {
        final row = await db.from('locations').insert(loc.toMap()).select().single();
        id = row['id'].toString();
      } else {
        await db.from('locations').update(loc.toMap()).eq('id', existingId);
        id = existingId;
      }
      await refresh();
      return id;
    }
    final id = existingId ?? _id();
    final saved = CampusLocation(
      id: id,
      sectionId: loc.sectionId,
      name: loc.name,
      building: loc.building,
      floor: loc.floor,
      room: loc.room,
      description: loc.description,
      position: loc.position,
    );
    state = state.copyWith(
      locations: existingId == null
          ? [...state.locations, saved]
          : [for (final l in state.locations) l.id == id ? saved : l],
    );
    return id;
  }

  Future<void> deleteLocation(String id) async {
    if (_db != null) {
      await _db!.from('locations').delete().eq('id', id);
      await refresh();
    } else {
      state = state.copyWith(
        locations: state.locations.where((l) => l.id != id).toList(),
        routes: {...state.routes}..remove(id),
      );
    }
  }

  // ---------- routes ----------
  Future<void> saveRoute(String locationId, List<LatLng> points) async {
    if (_db != null) {
      await _db!.from('routes').upsert(
        {'location_id': locationId, 'waypoints': RoutePath.encode(points)},
        onConflict: 'location_id',
      );
      await refresh();
    } else {
      state = state.copyWith(
        routes: {...state.routes, locationId: RoutePath(locationId: locationId, waypoints: points)},
      );
    }
  }

  // ---------- demo data ----------
  int _n = 0;
  String _id() => 'local-${DateTime.now().microsecondsSinceEpoch}-${_n++}';

  CampusState _seedDemo() {
    final data = <String, List<List<Object>>>{
      'Lecture Rooms': [
        ['Lecture Room A-101', 'Block A', 'Ground Floor', 'A-101', 'Seats 80. Projector and AC.', 31.52075, 74.35885],
        ['Lecture Room B-204', 'Block B', 'Floor 2', 'B-204', 'Seats 60. Smart board.', 31.52120, 74.35950],
      ],
      'Examination Halls': [
        ['Main Examination Hall', 'Exam Block', 'Ground Floor', 'EH-1', 'Seats 300. Used for mid and final exams.', 31.52150, 74.35900],
        ['Examination Hall 2', 'Exam Block', 'Floor 1', 'EH-2', 'Seats 120. Computer-based tests.', 31.52150, 74.35930],
      ],
      "Teachers' Offices": [
        ["Dr. Ayesha Khan's Office", 'Block A', 'Floor 1', 'A-110', 'Head of Computer Science. Open 10:00-14:00.', 31.52085, 74.35860],
        ["Prof. Bilal Ahmed's Office", 'Block B', 'Floor 1', 'B-105', 'Software Engineering faculty.', 31.52105, 74.35975],
      ],
      'Labs': [
        ['Computer Lab 1', 'Block C', 'Ground Floor', 'C-001', '40 workstations. Programming labs.', 31.52000, 74.35940],
        ['Networks Lab', 'Block C', 'Floor 1', 'C-102', 'Routers, switches and cabling bench.', 31.51985, 74.35975],
      ],
      'Facilities': [
        ['Library', 'Library Building', 'Ground Floor', 'LIB', 'Reading hall and book issue desk.', 31.52030, 74.35840],
        ['Cafeteria', 'Student Centre', 'Ground Floor', 'CAF', 'Open 08:00-17:00.', 31.52060, 74.35990],
      ],
    };
    final sections = <Section>[];
    final locations = <CampusLocation>[];
    final routes = <String, RoutePath>{};
    data.forEach((secName, rows) {
      final sec = Section(id: _id(), name: secName);
      sections.add(sec);
      for (final r in rows) {
        final dest = LatLng(r[5] as double, r[6] as double);
        final loc = CampusLocation(
          id: _id(),
          sectionId: sec.id,
          name: r[0] as String,
          building: r[1] as String,
          floor: r[2] as String,
          room: r[3] as String,
          description: r[4] as String,
          position: dest,
        );
        locations.add(loc);
        final mid = LatLng(campusCenter.latitude, (campusGate.longitude + dest.longitude) / 2);
        routes[loc.id] = RoutePath(
          locationId: loc.id,
          waypoints: [campusGate, campusCenter, mid, LatLng(dest.latitude, mid.longitude)],
        );
      }
    });
    return CampusState(sections: sections, locations: locations, routes: routes);
  }
}

