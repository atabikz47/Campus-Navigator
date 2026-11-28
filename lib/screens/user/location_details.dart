import 'package:flutter/material.dart';
import 'package:flutter_map/flutter_map.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../models.dart';
import '../../store.dart';
import '../../theme.dart';
import '../../widgets.dart';
import 'navigation_screen.dart';

class LocationDetailsScreen extends ConsumerWidget {
  final CampusLocation location;
  const LocationDetailsScreen({super.key, required this.location});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final store = ref.watch(campusProvider);
    final section = store.sectionById(location.sectionId);
    return Scaffold(
      appBar: AppBar(title: const Text('Location Details')),
      body: ListView(
        padding: const EdgeInsets.all(16),
        children: [
          Text(location.name,
              style: Theme.of(context).textTheme.headlineSmall?.copyWith(fontWeight: FontWeight.bold)),
          const SizedBox(height: 16),
          Card(
            child: Column(
              children: [
                _row(Icons.category, 'Section', section?.name ?? '-'),
                _row(Icons.apartment, 'Building', _or(location.building)),
                _row(Icons.layers, 'Floor', _or(location.floor)),
                _row(Icons.meeting_room, 'Room', _or(location.room)),
                _row(Icons.info_outline, 'Details', _or(location.description)),
              ],
            ),
          ),
          const SizedBox(height: 16),
          ClipRRect(
            borderRadius: BorderRadius.circular(16),
            child: SizedBox(
              height: 200,
              child: FlutterMap(
                options: MapOptions(
                  initialCenter: location.position,
                  initialZoom: 18,
                  interactionOptions: const InteractionOptions(flags: InteractiveFlag.none),
                ),
                children: [
                  osmTiles(),
                  MarkerLayer(markers: [pin(location.position, Colors.red, Icons.location_on)]),
                ],
              ),
            ),
          ),
          const SizedBox(height: 20),
          FilledButton.icon(
            onPressed: () => Navigator.push(
                context, MaterialPageRoute(builder: (_) => NavigationScreen(destination: location))),
            icon: const Icon(Icons.navigation),
            label: const Text('Start Navigation'),
          ),
        ],
      ),
    );
  }

  String _or(String s) => s.trim().isEmpty ? '-' : s;

  Widget _row(IconData icon, String label, String value) => ListTile(
        leading: Icon(icon, color: AppTheme.primary),
        title: Text(label, style: TextStyle(fontSize: 12, color: Colors.grey.shade600)),
        subtitle: Text(value, style: const TextStyle(fontSize: 16, color: Colors.black87)),
      );
}
