import 'dart:async';
import 'dart:math' as math;

import 'package:flutter/material.dart';
import 'package:flutter_map/flutter_map.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:geolocator/geolocator.dart';
import 'package:latlong2/latlong.dart';

import '../../assistant.dart';
import '../../campuses.dart';
import '../../groq.dart';
import '../../models.dart';
import '../../notification_service.dart';
import '../../recent.dart';
import '../../store.dart';
import '../../theme.dart';
import '../../widgets.dart';
import 'camera_guide_screen.dart';

const _distance = Distance();

/// Route preview first; "Start Navigation" switches to a live, GPS-following
/// navigation mode (or a simulated walk where there is no GPS).
class NavigationScreen extends ConsumerStatefulWidget {
  final CampusLocation destination;
  const NavigationScreen({super.key, required this.destination});

  @override
  ConsumerState<NavigationScreen> createState() => _NavigationScreenState();
}

class _NavigationScreenState extends ConsumerState<NavigationScreen> {
  CampusState get store => ref.read(campusProvider);
  final _map = MapController();
  bool _mapReady = false;

  // Planning
  late LatLng _start = ref.read(currentCampusProvider).gate;
  late String _startLabel = ref.read(currentCampusProvider).gateLabel;
  bool _picking = false;
  bool _locating = false;

  // Live navigation
  bool _live = false;
  bool _simulated = false;
  bool _arrived = false;
  LatLng? _me;
  int _simIndex = 0;
  List<LatLng> _livePath = const [];
  StreamSubscription<Position>? _posSub;

  @override
  void initState() {
    super.initState();
    Future.microtask(() => ref.read(recentProvider.notifier).add(widget.destination.id));
    // Prefer the real position as the starting point when it is on campus.
    _tryGpsStart();
  }

  @override
  void dispose() {
    _posSub?.cancel();
    super.dispose();
  }

  CampusLocation get dest => widget.destination;

  List<LatLng> get _plannedPath {
    final route = store.routes[dest.id]?.waypoints ?? const <LatLng>[];
    return dedupe([_start, ...route, dest.position]);
  }

  bool get _hasRecordedRoute => store.routes[dest.id]?.waypoints.isNotEmpty ?? false;

  Future<void> _tryGpsStart() async {
    try {
      final p = await currentPosition();
      if (!mounted || _live) return;
      if (_distance(p, ref.read(currentCampusProvider).center) < 1500) _setStart(p, 'My current location');
    } catch (_) {
      // No GPS: keep the Main Gate.
    }
  }

  // ------------------------------------------------------------ camera

  void _fit([List<LatLng>? pts]) {
    if (!_mapReady) return;
    final h = MediaQuery.of(context).size.height;
    _map.fitCamera(CameraFit.bounds(
      bounds: boundsFor(pts ?? [..._plannedPath, _start]),
      padding: EdgeInsets.fromLTRB(40, _live ? 200 : 150, 40, _live ? 190 : h * 0.42),
      maxZoom: 19,
    ));
  }

  void _follow(LatLng p) {
    if (_mapReady) _map.move(p, math.max(_map.camera.zoom, 18.5));
  }

  // ---------------------------------------------------------- planning

  void _setStart(LatLng p, String label) {
    setState(() {
      _start = p;
      _startLabel = label;
      _picking = false;
    });
    WidgetsBinding.instance.addPostFrameCallback((_) => _fit());
  }

  Future<void> _useGps() async {
    setState(() => _locating = true);
    try {
      final p = await currentPosition();
      if (!mounted) return;
      _setStart(p, 'My current location');
    } catch (e) {
      if (mounted) toast(context, '$e Starting from the Main Gate instead.');
    }
    if (mounted) setState(() => _locating = false);
  }

  void _chooseStart() {
    showModalBottomSheet<void>(
      context: context,
      showDragHandle: true,
      isScrollControlled: true,
      builder: (ctx) => SafeArea(
        child: ConstrainedBox(
          constraints: BoxConstraints(maxHeight: MediaQuery.of(ctx).size.height * 0.75),
          child: ListView(
            shrinkWrap: true,
            padding: const EdgeInsets.only(bottom: 16),
            children: [
              Padding(
                padding: const EdgeInsets.fromLTRB(20, 0, 20, 8),
                child: Text('Start from', style: AppTheme.display(26)),
              ),
              _startOption(ctx, Icons.my_location_rounded, 'My current location', 'Uses your phone GPS', _useGps),
              _startOption(ctx, Icons.door_front_door_outlined, ref.read(currentCampusProvider).gateLabel, 'Campus entrance',
                  () => _setStart(ref.read(currentCampusProvider).gate, ref.read(currentCampusProvider).gateLabel)),
              _startOption(ctx, Icons.touch_app_outlined, 'Point on the map', 'Tap anywhere on the map',
                  () => setState(() => _picking = true)),
              const Padding(
                padding: EdgeInsets.fromLTRB(20, 16, 20, 4),
                child: Text('Or another place', style: TextStyle(color: AppTheme.muted, fontSize: 14)),
              ),
              for (final l in store.locations.where((l) => l.id != dest.id))
                ListTile(
                  leading: ZoneTile(
                      color: zoneFor(store.sectionById(l.sectionId)?.name ?? '').color,
                      code: plateCode(l),
                      size: 40),
                  title: Text(l.name),
                  subtitle: Text(l.place),
                  onTap: () {
                    Navigator.pop(ctx);
                    _setStart(l.position, l.name);
                  },
                ),
            ],
          ),
        ),
      ),
    );
  }

  Widget _startOption(BuildContext ctx, IconData icon, String title, String sub, VoidCallback onTap) =>
      ListTile(
        leading: CircleAvatar(backgroundColor: AppTheme.paper, child: Icon(icon, color: AppTheme.primary)),
        title: Text(title, style: const TextStyle(fontWeight: FontWeight.w600)),
        subtitle: Text(sub),
        onTap: () {
          Navigator.pop(ctx);
          onTap();
        },
      );

  void _explain(List<LatLng> path) {
    final steps = buildSteps(path, dest.name);
    final req = (
      destination: dest.name,
      place: dest.place,
      steps: [for (var i = 0; i < steps.length; i++) '${i + 1}. ${steps[i].text}'].join('\n'),
    );
    showModalBottomSheet<void>(
      context: context,
      showDragHandle: true,
      isScrollControlled: true,
      builder: (_) => Consumer(
        builder: (context, ref, _) => SafeArea(
          child: Padding(
            padding: const EdgeInsets.fromLTRB(20, 0, 20, 24),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Row(children: [
                  const Icon(Icons.auto_awesome_rounded, color: AppTheme.accentDeep),
                  const SizedBox(width: 8),
                  Text('The route in plain words', style: AppTheme.display(24)),
                ]),
                const SizedBox(height: 14),
                ref.watch(routeExplanationProvider(req)).when(
                      loading: () => const Padding(
                        padding: EdgeInsets.all(24),
                        child: Center(child: CircularProgressIndicator()),
                      ),
                      error: (e, _) => Text(
                        e is GroqException ? e.message : 'The route could not be explained right now.',
                        style: const TextStyle(color: Color(0xFFC62828), fontSize: 15),
                      ),
                      data: (text) => Text(text, style: const TextStyle(fontSize: 17, height: 1.5)),
                    ),
              ],
            ),
          ),
        ),
      ),
    );
  }

  // -------------------------------------------------------------- live

  Future<void> _startLive() async {
    final path = _plannedPath;
    setState(() {
      _live = true;
      _arrived = false;
      _livePath = path;
      _me = path.first;
      _simIndex = 0;
    });
    NotificationService.show(
      id: 1,
      title: 'Navigating to ${dest.name}',
      body: '${formatDistance(pathLength(path))}, about ${walkingTime(pathLength(path))} on foot.',
    );
    try {
      await currentPosition(); // permission + service check
      if (!mounted || !_live) return;
      _posSub = Geolocator.getPositionStream(
        locationSettings: const LocationSettings(accuracy: LocationAccuracy.best, distanceFilter: 2),
      ).listen((p) => _onPosition(LatLng(p.latitude, p.longitude)));
      setState(() => _simulated = false);
    } catch (_) {
      if (!mounted) return;
      setState(() => _simulated = true);
      toast(context, 'GPS is not available here, so this is a simulated walk.');
    }
    WidgetsBinding.instance.addPostFrameCallback((_) => _follow(_me!));
  }

  void _onPosition(LatLng p) {
    if (!mounted || !_live) return;
    setState(() => _me = p);
    _follow(p);
    _checkArrival();
  }

  void _simStep() {
    if (_simIndex >= _livePath.length - 1) return;
    _simIndex++;
    _onPosition(_livePath[_simIndex]);
  }

  void _checkArrival() {
    final me = _me;
    if (me == null || _arrived) return;
    if (_distance(me, dest.position) < 10) {
      setState(() => _arrived = true);
      NotificationService.show(id: 2, title: 'You have arrived', body: '${dest.name}, ${dest.place}');
    }
  }

  void _endLive() {
    _posSub?.cancel();
    _posSub = null;
    setState(() {
      _live = false;
      _simulated = false;
      _arrived = false;
    });
    NotificationService.cancel(1);
    WidgetsBinding.instance.addPostFrameCallback((_) => _fit());
  }

  /// Index of the route segment the user is closest to.
  int _segmentIndex(LatLng me, List<LatLng> path) {
    var best = 0;
    var bestD = double.infinity;
    for (var i = 0; i < path.length - 1; i++) {
      final d = _distToSegment(me, path[i], path[i + 1]);
      if (d < bestD) {
        bestD = d;
        best = i;
      }
    }
    return best;
  }

  double _distToSegment(LatLng p, LatLng a, LatLng b) {
    // Local flat projection in metres; accurate enough at campus scale.
    const mPerDeg = 111320.0;
    final k = math.cos(a.latitude * math.pi / 180);
    final ax = 0.0, ay = 0.0;
    final bx = (b.longitude - a.longitude) * mPerDeg * k, by = (b.latitude - a.latitude) * mPerDeg;
    final px = (p.longitude - a.longitude) * mPerDeg * k, py = (p.latitude - a.latitude) * mPerDeg;
    final len2 = bx * bx + by * by;
    final t = len2 == 0 ? 0.0 : (((px - ax) * bx + (py - ay) * by) / len2).clamp(0.0, 1.0);
    final dx = px - (ax + t * bx), dy = py - (ay + t * by);
    return math.sqrt(dx * dx + dy * dy);
  }

  /// Path still to walk, starting at the user's position.
  List<LatLng> _remaining(LatLng me) {
    final i = _segmentIndex(me, _livePath);
    return dedupe([me, ..._livePath.sublist(i + 1)]);
  }

  // -------------------------------------------------------------- build

  @override
  Widget build(BuildContext context) {
    ref.watch(campusProvider);
    final planned = _plannedPath;
    final remaining = _live && _me != null ? _remaining(_me!) : planned;
    final shownStart = _live ? (_me ?? _start) : _start;

    return PopScope(
      canPop: !_live,
      onPopInvokedWithResult: (didPop, _) {
        if (!didPop && _live) _endLive();
      },
      child: Scaffold(
        body: Stack(
          children: [
            Positioned.fill(
              child: FlutterMap(
                mapController: _map,
                options: MapOptions(
                  initialCenter: dest.position,
                  initialZoom: 18,
                  onMapReady: () {
                    _mapReady = true;
                    _fit();
                  },
                  onTap: (_, p) {
                    if (_picking) _setStart(p, 'Selected point');
                  },
                ),
                children: [
                  osmTiles(),
                  PolylineLayer(polylines: [routeLine(remaining)]),
                  MarkerLayer(markers: [
                    pin(dest.position, AppTheme.destination, Icons.location_on_rounded, size: 50),
                    youAreHere(shownStart),
                  ]),
                ],
              ),
            ),
            if (_live) ..._liveOverlay(remaining) else ..._planOverlay(planned),
          ],
        ),
      ),
    );
  }

  // ------------------------------------------------------ plan overlay

  List<Widget> _planOverlay(List<LatLng> path) {
    final total = pathLength(path);
    final steps = buildSteps(path, dest.name);
    return [
      Positioned(
        top: 0,
        left: 0,
        right: 0,
        child: SafeArea(
          child: Padding(
            padding: const EdgeInsets.fromLTRB(12, 8, 12, 0),
            child: Material(
              color: AppTheme.primary,
              borderRadius: BorderRadius.circular(18),
              elevation: 4,
              child: Padding(
                padding: const EdgeInsets.fromLTRB(4, 6, 12, 10),
                child: Row(
                  children: [
                    IconButton(
                      tooltip: 'Back',
                      color: Colors.white,
                      icon: const Icon(Icons.arrow_back_rounded),
                      onPressed: () => Navigator.pop(context),
                    ),
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          InkWell(
                            onTap: _chooseStart,
                            borderRadius: BorderRadius.circular(8),
                            child: Padding(
                              padding: const EdgeInsets.symmetric(vertical: 4),
                              child: Row(children: [
                                const Icon(Icons.radio_button_checked_rounded, color: Color(0xFF7FB2FF), size: 16),
                                const SizedBox(width: 8),
                                Expanded(
                                  child: Text(
                                    _locating ? 'Finding your location' : 'From $_startLabel',
                                    maxLines: 1,
                                    overflow: TextOverflow.ellipsis,
                                    style: TextStyle(color: Colors.white.withValues(alpha: 0.8), fontSize: 14),
                                  ),
                                ),
                                const Text('Change',
                                    style: TextStyle(color: AppTheme.accent, fontWeight: FontWeight.w700)),
                              ]),
                            ),
                          ),
                          Row(children: [
                            const Icon(Icons.location_on_rounded, color: Color(0xFFFF7A7E), size: 18),
                            const SizedBox(width: 6),
                            Expanded(
                              child: Text(dest.name,
                                  maxLines: 1,
                                  overflow: TextOverflow.ellipsis,
                                  style: AppTheme.display(22, color: Colors.white)),
                            ),
                          ]),
                        ],
                      ),
                    ),
                  ],
                ),
              ),
            ),
          ),
        ),
      ),
      if (_picking)
        Positioned(
          top: 130,
          left: 24,
          right: 24,
          child: SafeArea(
            child: Material(
              color: AppTheme.accent,
              borderRadius: BorderRadius.circular(12),
              child: const Padding(
                padding: EdgeInsets.all(12),
                child: Text('Tap the map where you are starting',
                    textAlign: TextAlign.center,
                    style: TextStyle(fontWeight: FontWeight.w700, color: AppTheme.primary)),
              ),
            ),
          ),
        ),
      DraggableScrollableSheet(
        initialChildSize: 0.44,
        minChildSize: 0.22,
        maxChildSize: 0.9,
        snap: true,
        builder: (context, scroll) => Material(
          color: Colors.white,
          elevation: 12,
          borderRadius: const BorderRadius.vertical(top: Radius.circular(24)),
          clipBehavior: Clip.antiAlias,
          child: ListView(
            controller: scroll,
            padding: const EdgeInsets.fromLTRB(20, 10, 20, 28),
            children: [
              Center(
                child: Container(
                  width: 40,
                  height: 4,
                  decoration: BoxDecoration(color: AppTheme.line, borderRadius: BorderRadius.circular(2)),
                ),
              ),
              const SizedBox(height: 14),
              _TripTable(rows: [
                ('Destination', dest.name),
                ('Building', dest.building),
                ('Floor', dest.floor),
                ('Distance', formatDistance(total)),
                ('Estimated time', '${walkingTime(total)} walking'),
              ]),
              if (!dest.verified)
                const Padding(
                  padding: EdgeInsets.only(top: 10),
                  child: UnsurveyedNotice(),
                )
              else if (!_hasRecordedRoute)
                const Padding(
                  padding: EdgeInsets.only(top: 8),
                  child: Text('No walking route recorded yet, so this is a direct line.',
                      style: TextStyle(color: Color(0xFFB45309), fontSize: 13)),
                ),
              const SizedBox(height: 16),
              FilledButton.icon(
                style: FilledButton.styleFrom(
                  backgroundColor: AppTheme.accent,
                  foregroundColor: AppTheme.primary,
                  minimumSize: const Size.fromHeight(56),
                ),
                onPressed: _startLive,
                icon: const Icon(Icons.navigation_rounded),
                label: const Text('Start Navigation',
                    style: TextStyle(fontWeight: FontWeight.w800, fontSize: 17)),
              ),
              const SizedBox(height: 10),
              Row(
                children: [
                  Expanded(
                    child: OutlinedButton.icon(
                      style: OutlinedButton.styleFrom(minimumSize: const Size(0, 48)),
                      onPressed: () => Navigator.push(
                        context,
                        MaterialPageRoute(builder: (_) => CameraGuideScreen(destination: dest, path: path)),
                      ),
                      icon: const Icon(Icons.camera_alt_outlined),
                      label: const Text('Camera guide'),
                    ),
                  ),
                  const SizedBox(width: 10),
                  Expanded(
                    child: OutlinedButton.icon(
                      style: OutlinedButton.styleFrom(minimumSize: const Size(0, 48)),
                      onPressed: () => _explain(path),
                      icon: const Icon(Icons.auto_awesome_rounded),
                      label: const Text('Explain route'),
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 20),
              Text('Directions', style: AppTheme.display(22)),
              const SizedBox(height: 4),
              // The steps are a real sequence, so they are drawn as a connected list.
              for (var i = 0; i < steps.length; i++)
                _StepRow(step: steps[i], first: i == 0, last: i == steps.length - 1),
            ],
          ),
        ),
      ),
    ];
  }

  // ------------------------------------------------------ live overlay

  List<Widget> _liveOverlay(List<LatLng> remaining) {
    final left = pathLength(remaining);
    final steps = buildSteps(remaining, dest.name);
    // steps[0] is "head ... for N m" from where you stand; steps[1] is the next turn.
    final next = steps.length > 1 ? steps[1] : steps.first;
    final toNext = remaining.length > 1 ? _distance(remaining[0], remaining[1]) : 0.0;
    final eta = DateTime.now().add(Duration(minutes: (left / 80).ceil()));
    final etaText = '${eta.hour.toString().padLeft(2, '0')}:${eta.minute.toString().padLeft(2, '0')}';

    return [
      // Next instruction banner.
      Positioned(
        top: 0,
        left: 0,
        right: 0,
        child: Container(
          decoration: const BoxDecoration(
            color: AppTheme.primary,
            borderRadius: BorderRadius.vertical(bottom: Radius.circular(24)),
            boxShadow: [BoxShadow(color: Colors.black26, blurRadius: 12)],
          ),
          child: SafeArea(
            bottom: false,
            child: Padding(
              padding: const EdgeInsets.fromLTRB(20, 12, 20, 20),
              child: AnimatedSwitcher(
                duration: const Duration(milliseconds: 250),
                child: _arrived
                    ? Row(
                        key: const ValueKey('arrived'),
                        children: [
                          const Icon(Icons.flag_circle_rounded, color: AppTheme.accent, size: 52),
                          const SizedBox(width: 14),
                          Expanded(
                            child: Column(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                Text('You have arrived', style: AppTheme.display(30, color: Colors.white)),
                                Text('${dest.name}, ${dest.place}',
                                    style: TextStyle(color: Colors.white.withValues(alpha: 0.8), fontSize: 15)),
                              ],
                            ),
                          ),
                        ],
                      )
                    : Row(
                        key: ValueKey(next.text),
                        children: [
                          Container(
                            width: 60,
                            height: 60,
                            decoration: BoxDecoration(
                              color: AppTheme.accent,
                              borderRadius: BorderRadius.circular(16),
                            ),
                            child: Icon(next.icon, color: AppTheme.primary, size: 36),
                          ),
                          const SizedBox(width: 14),
                          Expanded(
                            child: Column(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                Text(steps.length > 1 ? 'In ${formatDistance(toNext)}' : 'Straight ahead',
                                    style: AppTheme.display(32, color: Colors.white)),
                                Text(next.text,
                                    maxLines: 2,
                                    overflow: TextOverflow.ellipsis,
                                    style: TextStyle(color: Colors.white.withValues(alpha: 0.85), fontSize: 16)),
                              ],
                            ),
                          ),
                        ],
                      ),
              ),
            ),
          ),
        ),
      ),
      // Recenter.
      Positioned(
        right: 16,
        bottom: 170,
        child: FloatingActionButton.small(
          heroTag: 'recenter',
          backgroundColor: Colors.white,
          foregroundColor: AppTheme.primary,
          tooltip: 'Center on me',
          onPressed: () => _me == null ? null : _follow(_me!),
          child: const Icon(Icons.my_location_rounded),
        ),
      ),
      // Progress bar.
      Positioned(
        left: 12,
        right: 12,
        bottom: 12,
        child: SafeArea(
          top: false,
          child: Material(
            color: Colors.white,
            elevation: 10,
            borderRadius: BorderRadius.circular(22),
            child: Padding(
              padding: const EdgeInsets.fromLTRB(18, 14, 14, 14),
              child: Column(
                mainAxisSize: MainAxisSize.min,
                children: [
                  Row(
                    children: [
                      Expanded(
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Text(_arrived ? 'Arrived' : walkingTime(left),
                                style: AppTheme.display(30, color: AppTheme.ink, height: 1)),
                            const SizedBox(height: 2),
                            Text(_arrived ? dest.name : '${formatDistance(left)} left, arrive $etaText',
                                style: const TextStyle(color: AppTheme.muted, fontSize: 14)),
                          ],
                        ),
                      ),
                      if (!_arrived)
                        IconButton.outlined(
                          tooltip: 'Camera guide',
                          onPressed: () => Navigator.push(
                            context,
                            MaterialPageRoute(
                                builder: (_) => CameraGuideScreen(destination: dest, path: remaining)),
                          ),
                          icon: const Icon(Icons.camera_alt_outlined),
                        ),
                      const SizedBox(width: 8),
                      FilledButton(
                        style: FilledButton.styleFrom(
                          backgroundColor: _arrived ? AppTheme.primary : AppTheme.destination,
                          minimumSize: const Size(84, 48),
                        ),
                        onPressed: _arrived ? () => Navigator.pop(context) : _endLive,
                        child: Text(_arrived ? 'Done' : 'End'),
                      ),
                    ],
                  ),
                  if (_simulated && !_arrived) ...[
                    const SizedBox(height: 12),
                    OutlinedButton.icon(
                      style: OutlinedButton.styleFrom(minimumSize: const Size.fromHeight(44)),
                      onPressed: _simStep,
                      icon: const Icon(Icons.directions_walk_rounded),
                      label: const Text('Simulated walk: next point'),
                    ),
                  ],
                ],
              ),
            ),
          ),
        ),
      ),
    ];
  }
}

/// Trip facts as a two-column table.
class _TripTable extends StatelessWidget {
  final List<(String, String)> rows;
  const _TripTable({required this.rows});

  @override
  Widget build(BuildContext context) {
    final shown = rows.where((r) => r.$2.trim().isNotEmpty).toList();
    return Container(
      decoration: BoxDecoration(
        color: AppTheme.paper,
        borderRadius: BorderRadius.circular(16),
      ),
      padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 6),
      child: Column(
        children: [
          for (var i = 0; i < shown.length; i++) ...[
            if (i > 0) const Divider(),
            Padding(
              padding: const EdgeInsets.symmetric(vertical: 10),
              child: Row(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  SizedBox(
                    width: 118,
                    child: Text(shown[i].$1, style: const TextStyle(color: AppTheme.muted, fontSize: 15)),
                  ),
                  Expanded(
                    child: Text(shown[i].$2,
                        style: TextStyle(
                          fontSize: i == 0 ? 17 : 15,
                          fontWeight: i == 0 ? FontWeight.w700 : FontWeight.w600,
                        )),
                  ),
                ],
              ),
            ),
          ],
        ],
      ),
    );
  }
}

class _StepRow extends StatelessWidget {
  final RouteStep step;
  final bool first;
  final bool last;
  const _StepRow({required this.step, required this.first, required this.last});

  @override
  Widget build(BuildContext context) {
    final color = last ? AppTheme.destination : AppTheme.primary;
    return IntrinsicHeight(
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          SizedBox(
            width: 36,
            child: Column(
              children: [
                Expanded(child: Container(width: 2, color: first ? Colors.transparent : AppTheme.line)),
                Container(
                  width: 34,
                  height: 34,
                  decoration: BoxDecoration(color: last ? color : AppTheme.paper, shape: BoxShape.circle),
                  child: Icon(step.icon, size: 19, color: last ? Colors.white : color),
                ),
                Expanded(child: Container(width: 2, color: last ? Colors.transparent : AppTheme.line)),
              ],
            ),
          ),
          const SizedBox(width: 14),
          Expanded(
            child: Padding(
              padding: const EdgeInsets.symmetric(vertical: 14),
              child: Text(step.text,
                  style: TextStyle(fontSize: 16, fontWeight: last ? FontWeight.w700 : FontWeight.w500)),
            ),
          ),
        ],
      ),
    );
  }
}

