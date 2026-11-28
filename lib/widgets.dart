import 'dart:math' as math;

import 'package:flutter/material.dart';
import 'package:flutter_map/flutter_map.dart';
import 'package:geolocator/geolocator.dart';
import 'package:latlong2/latlong.dart';

/// OpenStreetMap tile layer used by every map in the app.
Widget osmTiles() => TileLayer(
      urlTemplate: 'https://tile.openstreetmap.org/{z}/{x}/{y}.png',
      userAgentPackageName: 'com.visiospark.campus_navigator',
    );

Marker pin(LatLng p, Color color, IconData icon, {double size = 40}) => Marker(
      point: p,
      width: size,
      height: size,
      alignment: Alignment.topCenter,
      child: Icon(icon, color: color, size: size),
    );

Marker dot(LatLng p, Color color, {double size = 16}) => Marker(
      point: p,
      width: size,
      height: size,
      child: Container(
        decoration: BoxDecoration(
          color: color,
          shape: BoxShape.circle,
          border: Border.all(color: Colors.white, width: 2),
        ),
      ),
    );

/// Friendly empty / error state used on list screens.
class EmptyState extends StatelessWidget {
  final IconData icon;
  final String title;
  final String message;
  const EmptyState({super.key, required this.icon, required this.title, required this.message});

  @override
  Widget build(BuildContext context) => Center(
        child: Padding(
          padding: const EdgeInsets.all(32),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              Icon(icon, size: 56, color: Colors.grey.shade400),
              const SizedBox(height: 12),
              Text(title, style: Theme.of(context).textTheme.titleMedium, textAlign: TextAlign.center),
              const SizedBox(height: 6),
              Text(message,
                  textAlign: TextAlign.center, style: TextStyle(color: Colors.grey.shade600)),
            ],
          ),
        ),
      );
}

Future<bool> confirmDelete(BuildContext context, {required String title, required String message}) async {
  final ok = await showDialog<bool>(
    context: context,
    builder: (_) => AlertDialog(
      title: Text(title),
      content: Text(message),
      actions: [
        TextButton(onPressed: () => Navigator.pop(context, false), child: const Text('Cancel')),
        FilledButton(
          style: FilledButton.styleFrom(
              backgroundColor: Colors.red, minimumSize: const Size(90, 44)),
          onPressed: () => Navigator.pop(context, true),
          child: const Text('Delete'),
        ),
      ],
    ),
  );
  return ok ?? false;
}

void toast(BuildContext context, String msg) {
  ScaffoldMessenger.of(context)
    ..hideCurrentSnackBar()
    ..showSnackBar(SnackBar(content: Text(msg)));
}

/// Returns the device position, or throws a readable message.
Future<LatLng> currentPosition() async {
  if (!await Geolocator.isLocationServiceEnabled()) {
    throw 'Location services are turned off.';
  }
  var perm = await Geolocator.checkPermission();
  if (perm == LocationPermission.denied) perm = await Geolocator.requestPermission();
  if (perm == LocationPermission.denied || perm == LocationPermission.deniedForever) {
    throw 'Location permission was denied.';
  }
  final p = await Geolocator.getCurrentPosition(
    locationSettings: const LocationSettings(timeLimit: Duration(seconds: 12)),
  );
  return LatLng(p.latitude, p.longitude);
}

// ---------- directions ----------
const _dist = Distance();

double pathLength(List<LatLng> pts) {
  var d = 0.0;
  for (var i = 0; i < pts.length - 1; i++) {
    d += _dist(pts[i], pts[i + 1]);
  }
  return d;
}

String formatDistance(double m) =>
    m >= 1000 ? '${(m / 1000).toStringAsFixed(1)} km' : '${m.round()} m';

/// ~80 m/min walking pace.
String walkingTime(double m) {
  final mins = (m / 80).ceil();
  return mins <= 1 ? '1 min' : '$mins min';
}

class Step {
  final IconData icon;
  final String text;
  const Step(this.icon, this.text);
}

const _compass = ['north', 'north-east', 'east', 'south-east', 'south', 'south-west', 'west', 'north-west'];

/// Removes consecutive points that are practically the same spot.
List<LatLng> dedupe(List<LatLng> pts) {
  final out = <LatLng>[];
  for (final p in pts) {
    if (out.isEmpty || _dist(out.last, p) > 1.5) out.add(p);
  }
  return out;
}

List<Step> buildSteps(List<LatLng> pts, String destName) {
  final steps = <Step>[];
  if (pts.length < 2) {
    return [Step(Icons.flag, 'You are already at $destName.')];
  }
  double bearing(LatLng a, LatLng b) => _dist.bearing(a, b);
  double prev = 0;
  for (var i = 0; i < pts.length - 1; i++) {
    final b = bearing(pts[i], pts[i + 1]);
    final len = formatDistance(_dist(pts[i], pts[i + 1]));
    if (i == 0) {
      final idx = (((b + 360) % 360 + 22.5) ~/ 45) % 8;
      steps.add(Step(Icons.navigation, 'Head ${_compass[idx]} for $len'));
    } else {
      var delta = ((b - prev + 540) % 360) - 180; // -180..180
      if (delta.abs() < 20) {
        steps.add(Step(Icons.arrow_upward, 'Continue straight for $len'));
      } else if (delta.abs() > 150) {
        steps.add(Step(Icons.u_turn_left, 'Turn around and walk $len'));
      } else {
        final left = delta < 0;
        final sharp = delta.abs() > 100;
        steps.add(Step(
          left ? Icons.turn_left : Icons.turn_right,
          '${sharp ? 'Turn sharp' : 'Turn'} ${left ? 'left' : 'right'} and walk $len',
        ));
      }
    }
    prev = b;
  }
  steps.add(Step(Icons.flag, 'You have arrived at $destName'));
  return steps;
}

LatLngBounds boundsFor(List<LatLng> pts) {
  var minLat = pts.first.latitude, maxLat = minLat;
  var minLng = pts.first.longitude, maxLng = minLng;
  for (final p in pts) {
    minLat = math.min(minLat, p.latitude);
    maxLat = math.max(maxLat, p.latitude);
    minLng = math.min(minLng, p.longitude);
    maxLng = math.max(maxLng, p.longitude);
  }
  // Pad tiny boxes so the camera never zooms to infinity.
  const pad = 0.0003;
  return LatLngBounds(LatLng(minLat - pad, minLng - pad), LatLng(maxLat + pad, maxLng + pad));
}
