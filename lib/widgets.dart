import 'dart:math' as math;

import 'package:flutter/material.dart';
import 'package:flutter_map/flutter_map.dart';
import 'package:flutter_svg/flutter_svg.dart';
import 'package:geolocator/geolocator.dart';
import 'package:google_fonts/google_fonts.dart';
import 'package:latlong2/latlong.dart';

import 'models.dart';
import 'theme.dart';

// =============================================================== zones

/// Every section is a colour-coded zone, like a campus sign system.
class Zone {
  final Color color;
  final IconData icon;
  const Zone(this.color, this.icon);
}

const _zonePalette = [
  Color(0xFF2F6FDB), // blue
  Color(0xFFD6453D), // red
  Color(0xFF1F9D6B), // green
  Color(0xFF7A4FD8), // violet
  Color(0xFFC96A0A), // orange
  Color(0xFF138C9E), // teal
];

Zone zoneFor(String sectionName) {
  final n = sectionName.toLowerCase();
  if (n.contains('lecture') || n.contains('class')) return const Zone(Color(0xFF2F6FDB), Icons.school_rounded);
  if (n.contains('exam')) return const Zone(Color(0xFFD6453D), Icons.assignment_rounded);
  if (n.contains('office') || n.contains('teacher') || n.contains('faculty')) {
    return const Zone(Color(0xFF1F9D6B), Icons.badge_rounded);
  }
  if (n.contains('lab')) return const Zone(Color(0xFF7A4FD8), Icons.computer_rounded);
  if (n.contains('facilit') || n.contains('library') || n.contains('cafe')) {
    return const Zone(Color(0xFFC96A0A), Icons.local_library_rounded);
  }
  final h = n.codeUnits.fold<int>(0, (a, b) => a + b);
  return Zone(_zonePalette[h % _zonePalette.length], Icons.place_rounded);
}

/// The short code printed on a door plate: room number, else initials.
String plateCode(CampusLocation l) {
  if (l.room.trim().isNotEmpty) return l.room.trim();
  final words = l.name.split(RegExp(r'\s+')).where((w) => w.isNotEmpty);
  return words.take(2).map((w) => w[0].toUpperCase()).join();
}

// ======================================================== brand pieces

/// App mark: a route-yellow plate carrying a direction arrow.
class BrandMark extends StatelessWidget {
  final double size;
  const BrandMark({super.key, this.size = 40});

  @override
  Widget build(BuildContext context) => Container(
        width: size,
        height: size,
        decoration: BoxDecoration(
          color: AppTheme.accent,
          borderRadius: BorderRadius.circular(size * 0.28),
        ),
        child: Transform.rotate(
          angle: math.pi / 4,
          child: Icon(Icons.navigation_rounded, color: AppTheme.primary, size: size * 0.6),
        ),
      );
}

/// Coloured square carrying a zone's letter or a room code.
class ZoneTile extends StatelessWidget {
  final Color color;
  final String code;
  final double size;
  const ZoneTile({super.key, required this.color, required this.code, this.size = 48});

  @override
  Widget build(BuildContext context) => Container(
        width: size,
        height: size,
        alignment: Alignment.center,
        padding: const EdgeInsets.symmetric(horizontal: 4),
        decoration: BoxDecoration(color: color, borderRadius: BorderRadius.circular(10)),
        child: FittedBox(
          fit: BoxFit.scaleDown,
          child: Text(code, style: AppTheme.display(size * 0.42, color: Colors.white)),
        ),
      );
}

/// One location row: door-plate code, name and where it is.
class LocationRow extends StatelessWidget {
  final CampusLocation location;
  final String? sectionName;
  final VoidCallback onTap;
  final Widget? trailing;
  final Widget? footer;

  /// Off where the section is already the group heading.
  final bool showSectionText;
  const LocationRow({
    super.key,
    required this.location,
    required this.onTap,
    this.sectionName,
    this.trailing,
    this.footer,
    this.showSectionText = true,
  });

  @override
  Widget build(BuildContext context) {
    final zone = zoneFor(sectionName ?? '');
    return Material(
      color: Colors.white,
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(14),
        side: const BorderSide(color: AppTheme.line),
      ),
      clipBehavior: Clip.antiAlias,
      child: InkWell(
        onTap: onTap,
        child: Padding(
          padding: const EdgeInsets.fromLTRB(12, 12, 8, 12),
          child: Row(
            children: [
              ZoneTile(color: zone.color, code: plateCode(location), size: 56),
              const SizedBox(width: 14),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(location.name,
                        maxLines: 2,
                        overflow: TextOverflow.ellipsis,
                        style: const TextStyle(fontSize: 16, fontWeight: FontWeight.w600)),
                    const SizedBox(height: 2),
                    Text(
                      [if (showSectionText) ?sectionName, if (location.place.isNotEmpty) location.place]
                          .join(', '),
                      maxLines: 2,
                      overflow: TextOverflow.ellipsis,
                      style: const TextStyle(fontSize: 14, color: AppTheme.muted),
                    ),
                    if (footer != null) ...[const SizedBox(height: 4), footer!],
                  ],
                ),
              ),
              trailing ?? const Icon(Icons.chevron_right_rounded, color: AppTheme.muted),
            ],
          ),
        ),
      ),
    );
  }
}

/// Google's standard dark "Sign in with Google" button.
class GoogleSignInButton extends StatelessWidget {
  final VoidCallback? onPressed;
  const GoogleSignInButton({super.key, required this.onPressed});

  static const _logo =
      '<svg xmlns="http://www.w3.org/2000/svg" viewBox="0 0 48 48">'
      '<path fill="#EA4335" d="M24 9.5c3.54 0 6.71 1.22 9.21 3.6l6.85-6.85C35.9 2.38 30.47 0 24 0 14.62 0 6.51 5.38 2.56 13.22l7.98 6.19C12.43 13.72 17.74 9.5 24 9.5z"/>'
      '<path fill="#4285F4" d="M46.98 24.55c0-1.57-.15-3.09-.38-4.55H24v9.02h12.94c-.58 2.96-2.26 5.48-4.78 7.18l7.73 6c4.51-4.18 7.09-10.36 7.09-17.65z"/>'
      '<path fill="#FBBC05" d="M10.53 28.59c-.48-1.45-.76-2.99-.76-4.59s.27-3.14.76-4.59l-7.98-6.19C.92 16.46 0 20.12 0 24c0 3.88.92 7.54 2.56 10.78l7.97-6.19z"/>'
      '<path fill="#34A853" d="M24 48c6.48 0 11.93-2.13 15.89-5.81l-7.73-6c-2.15 1.45-4.92 2.3-8.16 2.3-6.26 0-11.57-4.22-13.47-9.91l-7.98 6.19C6.51 42.62 14.62 48 24 48z"/>'
      '</svg>';

  @override
  Widget build(BuildContext context) {
    const label = TextStyle(color: Color(0xFFE3E3E3), fontSize: 15, fontWeight: FontWeight.w500);
    return Opacity(
      opacity: onPressed == null ? 0.6 : 1,
      child: Material(
        color: const Color(0xFF131314),
        shape: const StadiumBorder(side: BorderSide(color: Color(0xFF8E918F))),
        clipBehavior: Clip.antiAlias,
        child: InkWell(
          onTap: onPressed,
          child: SizedBox(
            height: 52,
            child: Row(
              mainAxisAlignment: MainAxisAlignment.center,
              children: [
                SvgPicture.string(_logo, width: 20, height: 20),
                const SizedBox(width: 12),
                Text('Sign in with Google',
                    style: AppTheme.useGoogleFonts ? GoogleFonts.roboto(textStyle: label) : label),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

/// Shown for places whose exact spot has not been surveyed yet.
class UnsurveyedNotice extends StatelessWidget {
  const UnsurveyedNotice({super.key});

  @override
  Widget build(BuildContext context) => Container(
        padding: const EdgeInsets.all(12),
        decoration: BoxDecoration(
          color: const Color(0xFFFFF4E0),
          borderRadius: BorderRadius.circular(12),
        ),
        child: const Row(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Icon(Icons.info_outline_rounded, color: Color(0xFFB45309), size: 20),
            SizedBox(width: 10),
            Expanded(
              child: Text(
                'The exact spot of this place has not been surveyed yet. The map pin shows the campus centre, '
                'so use the building and floor above, or ask at the campus gate.',
                style: TextStyle(color: Color(0xFF7C3A00), fontSize: 14, height: 1.35),
              ),
            ),
          ],
        ),
      );
}

/// Explains an empty or failed screen and what to do next.
class EmptyState extends StatelessWidget {
  final IconData icon;
  final String title;
  final String message;
  final Widget? action;
  const EmptyState({
    super.key,
    required this.icon,
    required this.title,
    required this.message,
    this.action,
  });

  @override
  Widget build(BuildContext context) => Center(
        child: Padding(
          padding: const EdgeInsets.all(32),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              Container(
                width: 72,
                height: 72,
                decoration: const BoxDecoration(color: Color(0xFFE4E8EC), shape: BoxShape.circle),
                child: Icon(icon, size: 34, color: AppTheme.muted),
              ),
              const SizedBox(height: 16),
              Text(title, textAlign: TextAlign.center, style: AppTheme.display(24)),
              const SizedBox(height: 6),
              ConstrainedBox(
                constraints: const BoxConstraints(maxWidth: 320),
                child: Text(message,
                    textAlign: TextAlign.center,
                    style: const TextStyle(fontSize: 15, color: AppTheme.muted, height: 1.35)),
              ),
              if (action != null) ...[const SizedBox(height: 16), action!],
            ],
          ),
        ),
      );
}

Future<bool> confirmDelete(BuildContext context, {required String title, required String message}) async {
  final ok = await showDialog<bool>(
    context: context,
    builder: (ctx) => AlertDialog(
      backgroundColor: Colors.white,
      surfaceTintColor: Colors.transparent,
      title: Text(title, style: AppTheme.display(24)),
      content: Text(message, style: const TextStyle(fontSize: 15, height: 1.35)),
      actions: [
        TextButton(onPressed: () => Navigator.pop(ctx, false), child: const Text('Cancel')),
        FilledButton(
          style: FilledButton.styleFrom(
              backgroundColor: const Color(0xFFC62828), minimumSize: const Size(96, 44)),
          onPressed: () => Navigator.pop(ctx, true),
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

// ================================================================ maps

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
      child: Icon(icon, color: color, size: size, shadows: const [Shadow(color: Colors.black26, blurRadius: 6)]),
    );

Marker dot(LatLng p, Color color, {double size = 16}) => Marker(
      point: p,
      width: size,
      height: size,
      child: Container(
        decoration: BoxDecoration(
          color: color,
          shape: BoxShape.circle,
          border: Border.all(color: Colors.white, width: 3),
          boxShadow: const [BoxShadow(color: Colors.black26, blurRadius: 4)],
        ),
      ),
    );

/// Blue "you are here" dot with a soft halo.
Marker youAreHere(LatLng p) => Marker(
      point: p,
      width: 44,
      height: 44,
      child: Container(
        decoration: BoxDecoration(
          color: AppTheme.you.withValues(alpha: 0.18),
          shape: BoxShape.circle,
        ),
        alignment: Alignment.center,
        child: Container(
          width: 20,
          height: 20,
          decoration: BoxDecoration(
            color: AppTheme.you,
            shape: BoxShape.circle,
            border: Border.all(color: Colors.white, width: 3),
            boxShadow: const [BoxShadow(color: Colors.black26, blurRadius: 4)],
          ),
        ),
      ),
    );

/// Route drawn as a highlighted cyan line with a navy edge.
Polyline routeLine(List<LatLng> points) => Polyline(
      points: points,
      strokeWidth: 7,
      color: AppTheme.accent,
      borderStrokeWidth: 3,
      borderColor: AppTheme.primary,
    );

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

/// Position without asking for permission; fails fast if not already granted.
Future<LatLng> currentPositionQuick() async {
  final perm = await Geolocator.checkPermission();
  if (perm != LocationPermission.always && perm != LocationPermission.whileInUse) {
    return currentPosition(); // asks once
  }
  final p = await Geolocator.getCurrentPosition(
    locationSettings: const LocationSettings(timeLimit: Duration(seconds: 6)),
  );
  return LatLng(p.latitude, p.longitude);
}

// ========================================================== directions

const _dist = Distance();

/// Closest place to [from] and its distance in metres.
(CampusLocation, double)? nearestLocation(LatLng from, Iterable<CampusLocation> places) {
  (CampusLocation, double)? best;
  for (final l in places) {
    final d = _dist(from, l.position);
    if (best == null || d < best.$2) best = (l, d);
  }
  return best;
}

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

class RouteStep {
  final IconData icon;
  final String text;
  const RouteStep(this.icon, this.text);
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

List<RouteStep> buildSteps(List<LatLng> pts, String destName) {
  if (pts.length < 2) {
    return [RouteStep(Icons.flag_rounded, 'You are already at $destName.')];
  }
  final steps = <RouteStep>[];
  double prev = 0;
  for (var i = 0; i < pts.length - 1; i++) {
    final b = _dist.bearing(pts[i], pts[i + 1]);
    final len = formatDistance(_dist(pts[i], pts[i + 1]));
    if (i == 0) {
      final idx = (((b + 360) % 360 + 22.5) ~/ 45) % 8;
      steps.add(RouteStep(Icons.navigation_rounded, 'Head ${_compass[idx]} for $len'));
    } else {
      final delta = ((b - prev + 540) % 360) - 180; // -180..180
      if (delta.abs() < 20) {
        steps.add(RouteStep(Icons.arrow_upward_rounded, 'Continue straight for $len'));
      } else if (delta.abs() > 150) {
        steps.add(RouteStep(Icons.u_turn_left_rounded, 'Turn around and walk $len'));
      } else {
        final left = delta < 0;
        final sharp = delta.abs() > 100;
        steps.add(RouteStep(
          left ? Icons.turn_left_rounded : Icons.turn_right_rounded,
          '${sharp ? 'Turn sharp' : 'Turn'} ${left ? 'left' : 'right'} and walk $len',
        ));
      }
    }
    prev = b;
  }
  steps.add(RouteStep(Icons.flag_rounded, 'You have arrived at $destName'));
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
  const pad = 0.0003;
  return LatLngBounds(LatLng(minLat - pad, minLng - pad), LatLng(maxLat + pad, maxLng + pad));
}

