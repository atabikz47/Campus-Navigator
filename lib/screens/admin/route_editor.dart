import 'package:flutter/material.dart';
import 'package:flutter_map/flutter_map.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:latlong2/latlong.dart';

import '../../campuses.dart';
import '../../models.dart';
import '../../store.dart';
import '../../theme.dart';
import '../../widgets.dart';

/// Admin records the walking route from the Main Gate to a destination,
/// by tapping waypoints on the map or adding GPS points while walking.
class RouteEditorScreen extends ConsumerStatefulWidget {
  final CampusLocation location;
  const RouteEditorScreen({super.key, required this.location});

  @override
  ConsumerState<RouteEditorScreen> createState() => _RouteEditorScreenState();
}

class _RouteEditorScreenState extends ConsumerState<RouteEditorScreen> {
  late List<LatLng> _points;
  bool _saving = false;
  bool _locating = false;
  bool _dirty = false;

  @override
  void initState() {
    super.initState();
    _points = [...(ref.read(campusProvider).routes[widget.location.id]?.waypoints ?? const <LatLng>[])];
  }

  void _add(LatLng p) => setState(() {
        _points.add(p);
        _dirty = true;
      });

  Future<void> _addGps() async {
    setState(() => _locating = true);
    try {
      _add(await currentPosition());
    } catch (e) {
      if (mounted) toast(context, '$e');
    }
    if (mounted) setState(() => _locating = false);
  }

  Future<void> _save() async {
    setState(() => _saving = true);
    try {
      await ref.read(campusDataProvider.notifier).saveRoute(widget.location.id, _points);
      if (!mounted) return;
      _dirty = false;
      toast(context, 'Route saved');
      Navigator.pop(context);
    } catch (_) {
      if (mounted) {
        setState(() => _saving = false);
        toast(context, 'Could not save. Check your connection.');
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    final dest = widget.location.position;
    final line = [...dedupe(_points), dest];
    return PopScope(
      canPop: !_dirty,
      onPopInvokedWithResult: (didPop, _) async {
        if (didPop) return;
        final leave = await confirmDelete(
          context,
          title: 'Discard changes?',
          message: 'Your unsaved route changes will be lost.',
        );
        if (leave && context.mounted) Navigator.pop(context);
      },
      child: Scaffold(
        appBar: AppBar(title: Text('Route to ${widget.location.name}', overflow: TextOverflow.ellipsis)),
        body: Column(
          children: [
            Expanded(
              child: Stack(
                children: [
                  FlutterMap(
                    options: MapOptions(
                      initialCenter: dest,
                      initialZoom: 18,
                      onTap: (_, p) => _add(p),
                    ),
                    children: [
                      osmTiles(),
                      PolylineLayer(polylines: [
                        routeLine(line),
                      ]),
                      MarkerLayer(markers: [
                        pin(ref.watch(currentCampusProvider).gate, AppTheme.you, Icons.door_front_door, size: 32),
                        for (final p in _points) dot(p, AppTheme.accent),
                        pin(dest, AppTheme.destination, Icons.location_on_rounded),
                      ]),
                    ],
                  ),
                  const Positioned(
                    top: 12,
                    left: 12,
                    right: 12,
                    child: Card(
                      child: Padding(
                        padding: EdgeInsets.all(10),
                        child: Text(
                          'Tap the map to add waypoints, starting from the campus gate (blue).',
                          textAlign: TextAlign.center,
                          style: TextStyle(fontSize: 13),
                        ),
                      ),
                    ),
                  ),
                ],
              ),
            ),
            SafeArea(
              child: Padding(
                padding: const EdgeInsets.all(12),
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Row(
                      children: [
                        Expanded(
                          child: Text('${_points.length} waypoints Â· ${formatDistance(pathLength(line))}',
                              style: const TextStyle(fontWeight: FontWeight.w600)),
                        ),
                        IconButton(
                          tooltip: 'Add my GPS point',
                          onPressed: _locating ? null : _addGps,
                          icon: const Icon(Icons.my_location),
                        ),
                        IconButton(
                          tooltip: 'Undo last point',
                          onPressed: _points.isEmpty
                              ? null
                              : () => setState(() {
                                    _points.removeLast();
                                    _dirty = true;
                                  }),
                          icon: const Icon(Icons.undo),
                        ),
                        IconButton(
                          tooltip: 'Clear route',
                          onPressed: _points.isEmpty
                              ? null
                              : () => setState(() {
                                    _points.clear();
                                    _dirty = true;
                                  }),
                          icon: const Icon(Icons.delete_sweep),
                        ),
                      ],
                    ),
                    FilledButton(
                      onPressed: _saving ? null : _save,
                      child: const Text('Save route'),
                    ),
                  ],
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }
}




