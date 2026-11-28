import 'package:flutter/material.dart';
import 'package:flutter_map/flutter_map.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:latlong2/latlong.dart';

import '../../assistant.dart';
import '../../groq.dart';
import '../../models.dart';
import '../../notification_service.dart';
import '../../store.dart';
import '../../theme.dart';
import '../../widgets.dart';
import 'camera_guide_screen.dart';

class NavigationScreen extends ConsumerStatefulWidget {
  final CampusLocation destination;
  const NavigationScreen({super.key, required this.destination});

  @override
  ConsumerState<NavigationScreen> createState() => _NavigationScreenState();
}

class _NavigationScreenState extends ConsumerState<NavigationScreen> {
  CampusState get store => ref.read(campusProvider);
  final _map = MapController();

  LatLng _start = campusGate;
  String _startLabel = 'Main Gate';
  bool _picking = false;
  bool _locating = false;
  bool _mapReady = false;

  List<LatLng> get _path {
    final route = store.routes[widget.destination.id]?.waypoints ?? const <LatLng>[];
    return dedupe([_start, ...route, widget.destination.position]);
  }

  bool get _hasRecordedRoute => (store.routes[widget.destination.id]?.waypoints.isNotEmpty ?? false);

  void _fit() {
    if (!_mapReady) return;
    _map.fitCamera(CameraFit.bounds(
      bounds: boundsFor([..._path, _start]),
      padding: const EdgeInsets.all(48),
      maxZoom: 19,
    ));
  }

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
      if (mounted) toast(context, '$e Using Main Gate instead.');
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
          constraints: BoxConstraints(maxHeight: MediaQuery.of(ctx).size.height * 0.7),
          child: ListView(
            shrinkWrap: true,
            children: [
              const Padding(
                padding: EdgeInsets.fromLTRB(16, 0, 16, 8),
                child: Text('Start from', style: TextStyle(fontSize: 18, fontWeight: FontWeight.bold)),
              ),
              ListTile(
                leading: const Icon(Icons.my_location),
                title: const Text('My current location'),
                onTap: () {
                  Navigator.pop(ctx);
                  _useGps();
                },
              ),
              ListTile(
                leading: const Icon(Icons.door_front_door),
                title: const Text('Main Gate'),
                onTap: () {
                  Navigator.pop(ctx);
                  _setStart(campusGate, 'Main Gate');
                },
              ),
              ListTile(
                leading: const Icon(Icons.touch_app),
                title: const Text('Choose a point on the map'),
                onTap: () {
                  Navigator.pop(ctx);
                  setState(() => _picking = true);
                },
              ),
              const Divider(),
              for (final l in store.locations.where((l) => l.id != widget.destination.id))
                ListTile(
                  leading: const Icon(Icons.place_outlined),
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

  static const _notifId = 1;

  @override
  void initState() {
    super.initState();
    NotificationService.show(
      id: _notifId,
      title: 'Navigation started',
      body: 'Heading to ${widget.destination.name}. ${widget.destination.place}',
    );
  }

  void _explain(List<LatLng> path) {
    final dest = widget.destination;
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
        builder: (context, ref, _) => Padding(
          padding: const EdgeInsets.fromLTRB(20, 0, 20, 28),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              const Row(children: [
                Icon(Icons.auto_awesome, color: AppTheme.primary),
                SizedBox(width: 8),
                Text('Route explained', style: TextStyle(fontSize: 18, fontWeight: FontWeight.bold)),
              ]),
              const SizedBox(height: 12),
              ref.watch(routeExplanationProvider(req)).when(
                    loading: () => const Padding(
                      padding: EdgeInsets.all(16),
                      child: Center(child: CircularProgressIndicator()),
                    ),
                    error: (e, _) => Text(
                      e is GroqException ? e.message : 'Could not explain the route.',
                      style: const TextStyle(color: Colors.red),
                    ),
                    data: (text) => Text(text, style: const TextStyle(fontSize: 16, height: 1.4)),
                  ),
            ],
          ),
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final dest = widget.destination;
    final path = _path;
    final total = pathLength(path);
    final steps = buildSteps(path, dest.name);

    return Scaffold(
      appBar: AppBar(title: Text('Navigate to ${dest.name}', overflow: TextOverflow.ellipsis)),
      body: Column(
        children: [
          Expanded(
            flex: 5,
            child: Stack(
              children: [
                FlutterMap(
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
                    PolylineLayer(polylines: [
                      Polyline(
                        points: path,
                        strokeWidth: 6,
                        color: AppTheme.primary,
                        borderStrokeWidth: 2,
                        borderColor: Colors.white,
                      ),
                    ]),
                    MarkerLayer(markers: [
                      dot(_start, Colors.green, size: 22),
                      pin(dest.position, Colors.red, Icons.location_on),
                    ]),
                  ],
                ),
                if (_picking)
                  Positioned(
                    top: 12,
                    left: 12,
                    right: 12,
                    child: Card(
                      color: AppTheme.accent,
                      child: const Padding(
                        padding: EdgeInsets.all(12),
                        child: Text('Tap the map to set your starting point',
                            textAlign: TextAlign.center,
                            style: TextStyle(fontWeight: FontWeight.w600)),
                      ),
                    ),
                  ),
                Positioned(
                  right: 12,
                  bottom: 12,
                  child: FloatingActionButton.small(
                    heroTag: 'fit',
                    onPressed: _fit,
                    child: const Icon(Icons.center_focus_strong),
                  ),
                ),
              ],
            ),
          ),
          Expanded(
            flex: 5,
            child: Column(
              children: [
                Padding(
                  padding: const EdgeInsets.fromLTRB(16, 12, 16, 4),
                  child: Row(
                    children: [
                      const Icon(Icons.trip_origin, color: Colors.green, size: 20),
                      const SizedBox(width: 8),
                      Expanded(
                        child: Text(_locating ? 'Finding your location…' : 'From: $_startLabel',
                            overflow: TextOverflow.ellipsis,
                            style: const TextStyle(fontWeight: FontWeight.w600)),
                      ),
                      TextButton(onPressed: _chooseStart, child: const Text('Change')),
                    ],
                  ),
                ),
                Padding(
                  padding: const EdgeInsets.symmetric(horizontal: 16),
                  child: Row(
                    children: [
                      Chip(
                        avatar: const Icon(Icons.straighten, size: 18),
                        label: Text(formatDistance(total)),
                      ),
                      const SizedBox(width: 8),
                      Chip(
                        avatar: const Icon(Icons.directions_walk, size: 18),
                        label: Text(walkingTime(total)),
                      ),
                      const Spacer(),
                      IconButton(
                        tooltip: 'Explain route with AI',
                        onPressed: () => _explain(path),
                        icon: const Icon(Icons.auto_awesome, color: AppTheme.primary),
                      ),
                      FilledButton.icon(
                        style: FilledButton.styleFrom(
                            minimumSize: const Size(0, 40),
                            backgroundColor: AppTheme.accent,
                            foregroundColor: Colors.black87),
                        onPressed: () => Navigator.push(
                          context,
                          MaterialPageRoute(
                            builder: (_) => CameraGuideScreen(destination: dest, path: path),
                          ),
                        ),
                        icon: const Icon(Icons.camera_alt, size: 18),
                        label: const Text('Camera'),
                      ),
                    ],
                  ),
                ),
                if (!_hasRecordedRoute)
                  Padding(
                    padding: const EdgeInsets.fromLTRB(16, 4, 16, 0),
                    child: Text('No route recorded yet, showing a direct line.',
                        style: TextStyle(color: Colors.orange.shade800, fontSize: 12)),
                  ),
                const Divider(height: 16),
                Expanded(
                  child: ListView.builder(
                    padding: const EdgeInsets.fromLTRB(8, 0, 8, 16),
                    itemCount: steps.length,
                    itemBuilder: (_, i) => ListTile(
                      dense: true,
                      leading: CircleAvatar(
                        radius: 16,
                        backgroundColor: i == steps.length - 1
                            ? Colors.red.withValues(alpha: 0.12)
                            : AppTheme.primary.withValues(alpha: 0.1),
                        child: Icon(steps[i].icon,
                            size: 18,
                            color: i == steps.length - 1 ? Colors.red : AppTheme.primary),
                      ),
                      title: Text(steps[i].text, style: const TextStyle(fontSize: 15)),
                    ),
                  ),
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }
}
