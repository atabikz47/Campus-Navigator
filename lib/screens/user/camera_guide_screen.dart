import 'dart:async';
import 'dart:math' as math;

import 'package:camera/camera.dart';
import 'package:flutter/material.dart';
import 'package:flutter_compass/flutter_compass.dart';
import 'package:geolocator/geolocator.dart';
import 'package:latlong2/latlong.dart';

import '../../models.dart';
import '../../notification_service.dart';
import '../../theme.dart';
import '../../widgets.dart';

/// Camera view with a directional arrow pointing towards the next waypoint.
class CameraGuideScreen extends StatefulWidget {
  final CampusLocation destination;
  final List<LatLng> path;
  const CameraGuideScreen({super.key, required this.destination, required this.path});

  @override
  State<CameraGuideScreen> createState() => _CameraGuideScreenState();
}

class _CameraGuideScreenState extends State<CameraGuideScreen> {
  static const _dist = Distance();

  CameraController? _cam;
  String? _camError;
  StreamSubscription<Position>? _posSub;
  StreamSubscription<CompassEvent>? _compassSub;

  LatLng? _me;
  double? _heading; // degrees from north, null if no compass
  bool _simulated = false;
  int _simIndex = 0;
  String? _gpsNote;

  @override
  void initState() {
    super.initState();
    _initCamera();
    _initSensors();
  }

  Future<void> _initCamera() async {
    try {
      final cams = await availableCameras();
      if (cams.isEmpty) throw 'No camera found';
      final back = cams.firstWhere((c) => c.lensDirection == CameraLensDirection.back,
          orElse: () => cams.first);
      final c = CameraController(back, ResolutionPreset.medium, enableAudio: false);
      await c.initialize();
      if (!mounted) {
        await c.dispose();
        return;
      }
      setState(() => _cam = c);
    } catch (_) {
      if (mounted) setState(() => _camError = 'Camera not available. Showing the arrow only.');
    }
  }

  Future<void> _initSensors() async {
    try {
      await currentPosition(); // requests permission, throws a readable message
      _posSub = Geolocator.getPositionStream(
        locationSettings: const LocationSettings(accuracy: LocationAccuracy.best, distanceFilter: 2),
      ).listen((p) {
        if (mounted) {
          setState(() => _me = LatLng(p.latitude, p.longitude));
          _checkArrival();
        }
      });
    } catch (e) {
      _startSimulation('$e');
    }
    try {
      _compassSub = FlutterCompass.events?.listen((e) {
        if (mounted && e.heading != null) setState(() => _heading = e.heading);
      });
    } catch (_) {
      // No compass on this device.
    }
  }

  void _startSimulation(String reason) {
    if (!mounted) return;
    setState(() {
      _simulated = true;
      _simIndex = 0;
      _me = widget.path.first;
      _gpsNote = '$reason Simulated walk: use the button to step along the route.';
    });
  }

  void _simStep() {
    if (_simIndex < widget.path.length - 1) {
      setState(() {
        _simIndex++;
        _me = widget.path[_simIndex];
      });
      _checkArrival();
    }
  }

  bool _notified = false;

  void _checkArrival() {
    final me = _me;
    if (_notified || me == null) return;
    if (_dist(me, widget.destination.position) < 8) {
      _notified = true;
      NotificationService.show(
        id: 2,
        title: 'You have arrived',
        body: widget.destination.name,
      );
    }
  }

  /// Next point on the route that is still ahead of the user.
  LatLng _target(LatLng me) {
    final path = widget.path;
    var nearest = 0;
    var best = double.infinity;
    for (var i = 0; i < path.length; i++) {
      final d = _dist(me, path[i]);
      if (d < best) {
        best = d;
        nearest = i;
      }
    }
    for (var i = nearest; i < path.length; i++) {
      if (_dist(me, path[i]) > 6) return path[i];
    }
    return path.last;
  }

  @override
  void dispose() {
    _posSub?.cancel();
    _compassSub?.cancel();
    _cam?.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final dest = widget.destination;
    final me = _me;
    final toDest = me == null ? null : _dist(me, dest.position);
    final arrived = toDest != null && toDest < 8;

    double angle = 0;
    String hint = 'Finding your position…';
    if (me != null && !arrived) {
      final target = _target(me);
      final bearing = _dist.bearing(me, target);
      final rel = (bearing - (_heading ?? 0));
      angle = rel * math.pi / 180;
      hint = _heading == null
          ? 'Compass unavailable: arrow points relative to north'
          : 'Turn until the arrow points straight ahead';
    }
    if (arrived) hint = 'You have arrived!';

    return Scaffold(
      backgroundColor: Colors.black,
      appBar: AppBar(
        title: const Text('Camera Guide'),
        backgroundColor: Colors.black87,
      ),
      body: Stack(
        fit: StackFit.expand,
        children: [
          if (_cam != null && _cam!.value.isInitialized)
            Center(child: CameraPreview(_cam!))
          else
            Container(
              decoration: const BoxDecoration(
                gradient: LinearGradient(
                  begin: Alignment.topCenter,
                  end: Alignment.bottomCenter,
                  colors: [Color(0xFF0B1B2B), Color(0xFF16384F)],
                ),
              ),
              alignment: Alignment.topCenter,
              padding: const EdgeInsets.only(top: 16),
              child: _camError == null
                  ? const CircularProgressIndicator()
                  : Text(_camError!, style: const TextStyle(color: Colors.white70)),
            ),
          Center(
            child: arrived
                ? const Icon(Icons.flag_circle, size: 160, color: Colors.greenAccent)
                : Transform.rotate(
                    angle: angle,
                    child: const Icon(
                      Icons.navigation,
                      size: 160,
                      color: AppTheme.accent,
                      shadows: [Shadow(color: Colors.black87, blurRadius: 18)],
                    ),
                  ),
          ),
          Positioned(
            left: 16,
            right: 16,
            bottom: 24,
            child: SafeArea(
              child: Card(
                color: Colors.black.withValues(alpha: 0.72),
                child: Padding(
                  padding: const EdgeInsets.all(16),
                  child: Column(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      Text(dest.name,
                          textAlign: TextAlign.center,
                          style: const TextStyle(
                              color: Colors.white, fontSize: 18, fontWeight: FontWeight.bold)),
                      const SizedBox(height: 4),
                      Text(toDest == null ? '—' : '${formatDistance(toDest)} to go',
                          style: const TextStyle(color: AppTheme.accent, fontSize: 22)),
                      const SizedBox(height: 4),
                      Text(hint,
                          textAlign: TextAlign.center,
                          style: const TextStyle(color: Colors.white70)),
                      if (_gpsNote != null) ...[
                        const SizedBox(height: 6),
                        Text(_gpsNote!,
                            textAlign: TextAlign.center,
                            style: const TextStyle(color: Colors.white54, fontSize: 12)),
                      ],
                      if (_simulated && !arrived) ...[
                        const SizedBox(height: 10),
                        FilledButton.icon(
                          onPressed: _simStep,
                          icon: const Icon(Icons.directions_walk),
                          label: const Text('Walk to next point'),
                        ),
                      ],
                    ],
                  ),
                ),
              ),
            ),
          ),
        ],
      ),
    );
  }
}
