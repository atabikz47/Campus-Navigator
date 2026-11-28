import 'package:flutter_dotenv/flutter_dotenv.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:latlong2/latlong.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

import 'auth.dart';
import 'campuses.dart';
import 'models.dart';
import 'notification_service.dart';

/// Sample campus: places taken from OpenStreetMap for COMSATS Islamabad.
/// Teacher names, floors and room numbers are placeholders.
/// Row: name, building, floor, room, description, lat, lng.
const sampleCampus = <String, List<List<Object>>>{
  'Lecture Rooms': [
    ['Classroom 108', 'Engineering Block', 'Ground Floor', '108', 'Lecture room next to the RF Research Lab.', 33.651159, 73.156535],
    ['Lecture Room AB2-201', 'Academic Block 2 (AB-2)', 'Floor 2', '201', 'Seats 60. Multimedia projector.', 33.650025, 73.155667],
  ],
  'Examination Halls': [
    ['Examination Hall 1', 'Academic Block 2 (AB-2)', 'Ground Floor', 'EH-1', 'Main hall for mid-term and final exams.', 33.650232, 73.156068],
    ['Examination Hall 2', 'Physics Block', 'Floor 1', 'EH-2', 'Quizzes and computer-based tests.', 33.650824, 73.155784],
  ],
  "Teachers' Offices": [
    ["Dr. Ayesha Khan's Office", 'Academic Block 2 (AB-2)', 'Floor 1', 'F-112', 'Computer Science faculty. Office hours 10:00 to 12:00.', 33.650274, 73.155811],
    ["Prof. Bilal Ahmed's Office", 'Physics Block', 'Floor 1', 'F-105', 'Computer Engineering faculty.', 33.650616, 73.155953],
  ],
  'Labs': [
    ['Computer Lab 2', 'Academic Block 2 (AB-2)', 'Floor 2', 'Lab-2', '40 workstations for programming courses.', 33.650041, 73.155580],
    ['RF Research Lab', 'Engineering Block', 'Ground Floor', 'RF-1', 'Radio frequency and microwave research.', 33.651138, 73.156428],
  ],
  'Facilities': [
    ['Old Cafe', 'Student Area', 'Ground Floor', 'Cafe', 'Food and tea. Open 08:00 to 17:00.', 33.650976, 73.155126],
    ['Allied Bank', 'Bank Square', 'Ground Floor', 'ABL', 'Bank branch with ATM.', 33.649119, 73.155178],
  ],
  // From the Junaid Zaidi Library floor plan (library.comsats.edu.pk/floor-plan.aspx).
  // All share the library building's position; the floor tells them apart.
  'Library': [
    ['Junaid Zaidi Library', 'Junaid Zaidi Library', 'Ground Floor', 'JZL', 'Main entrance. Circulation counter with RFID self check-in and check-out, book drop box and catalogue terminals. Lift and washrooms on every floor.', 33.649305, 73.154567],
    ['PhD Research Lab', 'Junaid Zaidi Library', '1st Floor', 'PhD Lab', 'Research lab for PhD scholars. Group discussion rooms and octagon carrels with computers on the same floor.', 33.649305, 73.154567],
    ['Library Group Study Room', 'Junaid Zaidi Library', '2nd Floor', 'Study', 'Group study room, research cubicles with computers and a reading corner.', 33.649305, 73.154567],
    ['Library Conference Room', 'Junaid Zaidi Library', 'Basement', 'Conf', 'Conference room, video conferencing room and group discussion room.', 33.649305, 73.154567],
    ['China Study Center', 'Junaid Zaidi Library', 'Basement', 'CSC', 'China study center, next to the Thai, Japan, Azerbaijan and German corners and the art gallery.', 33.649305, 73.154567],
    ['Library Coffee Shop', 'Junaid Zaidi Library', 'Basement', 'Coffee', 'Coffee shop in the library basement.', 33.649305, 73.154567],
    ['Library IT Support', 'Junaid Zaidi Library', 'Basement', 'IT', 'IT support section and books technical section.', 33.649305, 73.154567],
  ],
};

/// COMSATS Wah Campus, from the official CUI Wah Student Handbook (2016-17).
/// Exact spots are not surveyed, so pins sit at the campus centre
/// (verified = false) and no routes are recorded.
/// Row: name, building, floor, description.
const sampleWah = <String, List<List<String>>>{
  'Department Offices': [
    ['Electrical Engineering Department', 'Allama Iqbal Block', '1st Floor', 'HOD office.'],
    ['Management Sciences Department', 'Quaid-e-Azam Block', '1st Floor', 'HOD office.'],
    ['Computer Science Department', 'New Faculty Block', '1st Floor', 'HOD office.'],
    ['Mathematics Department', 'New Faculty Block', 'Ground Floor', 'HOD office.'],
    ['Civil Engineering Department', 'Civil Engineering Block', 'Ground Floor', 'HOD office.'],
  ],
  'Administration': [
    ['Examination Office', 'Admin Block', 'Ground Floor', 'Exams, date sheets and results.'],
    ['Accounts Office', 'Admin Block', '1st Floor', 'Fee and accounts matters.'],
    ['Administration and Academics Office', 'Admin Block', '1st Floor', 'Administration and academic affairs.'],
    ['Admission Office', 'New Block', 'Ground Floor', 'Admissions and enquiries.'],
  ],
  'Library': [
    ['Central Library', 'Central Library', 'Ground Floor', 'Campus library.'],
  ],
  'Facilities': [
    ['Cafeteria I', '', '', 'Building not listed in the handbook.'],
    ['Cafeteria II', '', '', 'Building not listed in the handbook.'],
    ['Photocopy Centre', '', '', 'Building not listed in the handbook.'],
    ['Auditorium', '', '', 'Building not listed in the handbook.'],
  ],
};

/// Sample Islamabad route: gate, central junction, then along to the
/// destination. Places right next to the gate get a direct route.
List<LatLng> sampleRoute(LatLng dest) {
  final isb = campuses.first;
  return const Distance()(isb.gate, dest) < 150
      ? [isb.gate]
      : [isb.gate, isb.center, LatLng(dest.latitude, isb.center.longitude)];
}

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
  final List<Announcement> announcements; // newest first
  final List<Activity> activity; // newest first
  final bool loading;
  final String? error;

  const CampusState({
    this.sections = const [],
    this.locations = const [],
    this.routes = const {},
    this.announcements = const [],
    this.activity = const [],
    this.loading = false,
    this.error,
  });

  bool get isCloud => Backend.client != null;

  CampusState copyWith({
    List<Section>? sections,
    List<CampusLocation>? locations,
    Map<String, RoutePath>? routes,
    List<Announcement>? announcements,
    List<Activity>? activity,
    bool? loading,
    String? error,
    bool clearError = false,
  }) =>
      CampusState(
        sections: sections ?? this.sections,
        locations: locations ?? this.locations,
        routes: routes ?? this.routes,
        announcements: announcements ?? this.announcements,
        activity: activity ?? this.activity,
        loading: loading ?? this.loading,
        error: clearError ? null : (error ?? this.error),
      );

  /// Only the data that belongs to one campus.
  CampusState forCampus(String campusId) {
    final secs = sections.where((s) => s.campus == campusId).toList();
    final ids = secs.map((s) => s.id).toSet();
    final locs = locations.where((l) => ids.contains(l.sectionId)).toList();
    final locIds = locs.map((l) => l.id).toSet();
    return CampusState(
      sections: secs,
      locations: locs,
      routes: {for (final e in routes.entries) if (locIds.contains(e.key)) e.key: e.value},
      announcements: announcements.where((a) => a.campus == null || a.campus == campusId).toList(),
      activity: activity.where((a) => a.campus == null || a.campus == campusId).toList(),
      loading: loading,
      error: error,
    );
  }

  List<CampusLocation> locationsIn(String sectionId) =>
      locations.where((l) => l.sectionId == sectionId).toList();

  Section? sectionById(String id) {
    for (final s in sections) {
      if (s.id == id) return s;
    }
    return null;
  }

  CampusLocation? locationById(String id) {
    for (final l in locations) {
      if (l.id == id) return l;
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

/// Every campus's data. Use [campusProvider] in screens.
final campusDataProvider = NotifierProvider<CampusNotifier, CampusState>(CampusNotifier.new);

/// The selected campus's data: what every screen shows.
final campusProvider = Provider<CampusState>(
  (ref) => ref.watch(campusDataProvider).forCampus(ref.watch(selectedCampusProvider)),
);

/// Uses Supabase when configured, otherwise an in-memory demo campus.
class CampusNotifier extends Notifier<CampusState> {
  SupabaseClient? get _db => Backend.client;

  @override
  CampusState build() {
    final db = _db;
    if (db == null) return _seedDemo();
    Future.microtask(refresh);
    _listenLive(db);
    return const CampusState(loading: true);
  }

  /// Live updates: every device refreshes and visitors get notified
  /// when the admin changes a location or sends an announcement.
  void _listenLive(SupabaseClient db) {
    try {
      final channel = db
          .channel('campus-live')
          .onPostgresChanges(
            event: PostgresChangeEvent.insert,
            schema: 'public',
            table: 'activity',
            callback: (payload) {
              final a = Activity.fromMap(payload.newRecord);
              refresh();
              if (_isAdmin || a.entity != 'location' || a.kind == 'removed') return;
              if (a.campus != null && a.campus != _campus) return; // another campus
              final campusName = campusById(a.campus ?? _campus).name;
              NotificationService.show(
                id: 10,
                title: a.kind == 'added' ? 'New place at COMSATS $campusName' : 'Location updated',
                body: a.kind == 'added'
                    ? '${a.name} was added. Tap to view.'
                    : '${a.name} location has been updated. Tap to view the new location.',
                payload: a.locationId == null ? null : 'location:${a.locationId}',
              );
            },
          )
          .onPostgresChanges(
            event: PostgresChangeEvent.insert,
            schema: 'public',
            table: 'announcements',
            callback: (payload) {
              final a = Announcement.fromMap(payload.newRecord);
              state = state.copyWith(announcements: [a, ...state.announcements]);
              if (_isAdmin) return;
              if (a.campus != null && a.campus != _campus) return; // another campus
              NotificationService.show(id: 11, title: a.title, body: a.body, payload: 'announcements');
            },
          )
          .subscribe();
      ref.onDispose(() => db.removeChannel(channel));
    } catch (_) {
      // Realtime is optional; pull to refresh still works.
    }
  }

  bool get _isAdmin => ref.read(authProvider).isAdmin;
  String get _campus => ref.read(selectedCampusProvider);

  // ---------- loading ----------
  Future<void> refresh() async {
    final db = _db;
    if (db == null) return;
    state = state.copyWith(loading: true, clearError: true);
    try {
      final results = await Future.wait<dynamic>([
        db.from('sections').select().order('name'),
        db.from('locations').select().order('name'),
        db.from('routes').select(),
        db.from('announcements').select().order('created_at', ascending: false).limit(40),
        db.from('activity').select().order('created_at', ascending: false).limit(40),
      ]);
      final routes = <String, RoutePath>{};
      for (final e in results[2] as List) {
        final p = RoutePath.fromMap(e);
        routes[p.locationId] = p;
      }
      int byName(String a, String b) => a.toLowerCase().compareTo(b.toLowerCase());
      state = state.copyWith(
        sections: (results[0] as List).map((e) => Section.fromMap(e)).toList()
          ..sort((a, b) => byName(a.name, b.name)),
        locations: (results[1] as List).map((e) => CampusLocation.fromMap(e)).toList()
          ..sort((a, b) => byName(a.name, b.name)),
        routes: routes,
        announcements: (results[3] as List).map((e) => Announcement.fromMap(e)).toList(),
        activity: (results[4] as List).map((e) => Activity.fromMap(e)).toList(),
        loading: false,
      );
    } catch (_) {
      state = state.copyWith(
          loading: false, error: 'Campus data could not load. Check your connection and pull down to retry.');
    }
  }

  /// Demo mode keeps its own activity log, like the database triggers do.
  void _log(String kind, String entity, String name, [String? locationId]) {
    final a = Activity(
        kind: kind, entity: entity, name: name, locationId: locationId, campus: _campus, createdAt: DateTime.now());
    state = state.copyWith(activity: [a, ...state.activity].take(40).toList());
  }

  // ---------- sections ----------
  Future<void> addSection(String name) async {
    if (_db != null) {
      await _db!.from('sections').insert({'name': name, 'campus': _campus});
      await refresh();
    } else {
      state = state.copyWith(sections: [...state.sections, Section(id: _id(), name: name, campus: _campus)]);
      _log('added', 'section', name);
    }
  }

  Future<void> renameSection(String id, String name) async {
    if (_db != null) {
      await _db!.from('sections').update({'name': name}).eq('id', id);
      await refresh();
    } else {
      state = state.copyWith(sections: [
        for (final s in state.sections) s.id == id ? Section(id: id, name: name, campus: s.campus) : s
      ]);
      _log('updated', 'section', name);
    }
  }

  Future<void> deleteSection(String id) async {
    if (_db != null) {
      await _db!.from('sections').delete().eq('id', id);
      await refresh();
    } else {
      final name = state.sectionById(id)?.name ?? 'Section';
      final gone = state.locationsIn(id).map((l) => l.id).toSet();
      state = state.copyWith(
        sections: state.sections.where((s) => s.id != id).toList(),
        locations: state.locations.where((l) => l.sectionId != id).toList(),
        routes: {...state.routes}..removeWhere((k, _) => gone.contains(k)),
      );
      _log('removed', 'section', name);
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
      verified: loc.verified,
    );
    state = state.copyWith(
      locations: existingId == null
          ? [...state.locations, saved]
          : [for (final l in state.locations) l.id == id ? saved : l],
    );
    _log(existingId == null ? 'added' : 'updated', 'location', saved.name, id);
    return id;
  }

  Future<void> deleteLocation(String id) async {
    if (_db != null) {
      await _db!.from('locations').delete().eq('id', id);
      await refresh();
    } else {
      final name = state.locationById(id)?.name ?? 'Location';
      state = state.copyWith(
        locations: state.locations.where((l) => l.id != id).toList(),
        routes: {...state.routes}..remove(id),
      );
      _log('removed', 'location', name);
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
      _log('route', 'route', state.locationById(locationId)?.name ?? 'location', locationId);
    }
  }

  // ---------- announcements ----------
  Future<void> sendAnnouncement(String title, String body) async {
    if (_db != null) {
      await _db!.from('announcements').insert({'title': title, 'body': body, 'campus': _campus});
      await refresh();
    } else {
      final a = Announcement(id: _id(), title: title, body: body, createdAt: DateTime.now(), campus: _campus);
      state = state.copyWith(announcements: [a, ...state.announcements]);
    }
  }

  // ---------- demo data ----------
  int _n = 0;
  String _id() => 'local-${DateTime.now().microsecondsSinceEpoch}-${_n++}';

  CampusState _seedDemo() {
    final sections = <Section>[];
    final locations = <CampusLocation>[];
    final routes = <String, RoutePath>{};
    sampleCampus.forEach((secName, rows) {
      final sec = Section(id: _id(), name: secName, campus: 'isb');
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
        routes[loc.id] = RoutePath(locationId: loc.id, waypoints: sampleRoute(dest));
      }
    });
    final wah = campusById('wah');
    sampleWah.forEach((secName, rows) {
      final sec = Section(id: _id(), name: secName, campus: 'wah');
      sections.add(sec);
      for (final r in rows) {
        locations.add(CampusLocation(
          id: _id(),
          sectionId: sec.id,
          name: r[0],
          building: r[1],
          floor: r[2],
          room: '',
          description: '${r[3]} Source: CUI Wah Student Handbook 2016-17; confirm it has not moved.',
          position: wah.center,
          verified: false,
        ));
      }
    });
    return CampusState(
      sections: sections,
      locations: locations,
      routes: routes,
      announcements: [
        Announcement(
          id: _id(),
          title: 'Welcome to Campus Navigator',
          body: 'Search any room, office or lab and get walking directions.',
          createdAt: DateTime.now().subtract(const Duration(hours: 2)),
        ),
      ],
    );
  }
}

