import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:latlong2/latlong.dart';
import 'package:shared_preferences/shared_preferences.dart';

/// One COMSATS University Islamabad campus.
class Campus {
  final String id;
  final String name; // "Islamabad"
  final String city;
  final bool available;

  /// Map centre and default starting point. Only set for available campuses.
  final LatLng center;
  final LatLng gate;
  final String gateLabel;

  const Campus({
    required this.id,
    required this.name,
    required this.city,
    required this.available,
    this.center = const LatLng(0, 0),
    this.gate = const LatLng(0, 0),
    this.gateLabel = 'Main Gate',
  });

  String get fullName => 'COMSATS $name Campus';
}

/// All COMSATS University Islamabad campuses. Islamabad and Wah are live;
/// the others are listed as coming soon.
const campuses = <Campus>[
  Campus(
    id: 'isb',
    name: 'Islamabad',
    city: 'Islamabad',
    available: true,
    // Campus centre and gate from OpenStreetMap; the gate is approximate.
    center: LatLng(33.65000, 73.15550),
    gate: LatLng(33.64890, 73.15480),
  ),
  Campus(
    id: 'wah',
    name: 'Wah',
    city: 'Wah Cantt',
    available: true,
    // From OpenStreetMap: campus node and the mapped gate on the south side.
    center: LatLng(33.744443, 72.786586),
    gate: LatLng(33.742463, 72.785912),
    gateLabel: 'Campus Gate',
  ),
  Campus(id: 'lhr', name: 'Lahore', city: 'Lahore', available: false),
  Campus(id: 'atd', name: 'Abbottabad', city: 'Abbottabad', available: false),
  Campus(id: 'atk', name: 'Attock', city: 'Attock', available: false),
  Campus(id: 'swl', name: 'Sahiwal', city: 'Sahiwal', available: false),
  Campus(id: 'vhr', name: 'Vehari', city: 'Vehari', available: false),
];

Campus campusById(String id) =>
    campuses.firstWhere((c) => c.id == id && c.available, orElse: () => campuses.first);

/// The campus the user is browsing. Remembered on the device.
final selectedCampusProvider =
    NotifierProvider<SelectedCampusNotifier, String>(SelectedCampusNotifier.new);

class SelectedCampusNotifier extends Notifier<String> {
  static const _key = 'selected_campus';

  @override
  String build() {
    Future.microtask(_load);
    return campuses.first.id;
  }

  Future<void> _load() async {
    try {
      final prefs = await SharedPreferences.getInstance();
      final id = prefs.getString(_key);
      if (id != null && campusById(id).id == id) state = id;
    } catch (_) {}
  }

  Future<void> select(String id) async {
    if (campusById(id).id != id) return; // not available yet
    state = id;
    try {
      final prefs = await SharedPreferences.getInstance();
      await prefs.setString(_key, id);
    } catch (_) {}
  }
}

final currentCampusProvider = Provider<Campus>((ref) => campusById(ref.watch(selectedCampusProvider)));
