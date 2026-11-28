import 'package:flutter/material.dart';
import 'package:flutter_map/flutter_map.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../assistant.dart';
import '../../models.dart';
import '../../store.dart';
import '../../theme.dart';
import '../../widgets.dart';
import 'assistant_screen.dart';
import 'navigation_screen.dart';

class LocationDetailsScreen extends ConsumerWidget {
  final CampusLocation location;
  const LocationDetailsScreen({super.key, required this.location});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final store = ref.watch(campusProvider);
    final section = store.sectionById(location.sectionId);
    final zone = zoneFor(section?.name ?? '');
    final hasRoute = store.hasRoute(location.id);

    return Scaffold(
      body: CustomScrollView(
        slivers: [
          SliverAppBar(
            pinned: true,
            expandedHeight: 250,
            backgroundColor: zone.color,
            foregroundColor: Colors.white,
            title: const SizedBox.shrink(),
            flexibleSpace: LayoutBuilder(builder: (context, c) {
              final collapsed = c.maxHeight <= kToolbarHeight + MediaQuery.of(context).padding.top + 8;
              return FlexibleSpaceBar(
                titlePadding: const EdgeInsetsDirectional.only(start: 56, bottom: 16, end: 16),
                title: collapsed
                    ? Text(location.name,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: AppTheme.display(22, color: Colors.white))
                    : null,
                background: _DoorPlate(location: location, sectionName: section?.name, zone: zone),
              );
            }),
          ),
          SliverPadding(
            padding: const EdgeInsets.fromLTRB(16, 20, 16, 32),
            sliver: SliverList.list(
              children: [
                // Facts, laid out like a sign's information panel.
                Card(
                  child: Column(
                    children: [
                      _fact(Icons.category_outlined, 'Section', section?.name),
                      const Divider(indent: 56),
                      _fact(Icons.apartment_rounded, 'Building', location.building),
                      const Divider(indent: 56),
                      _fact(Icons.layers_outlined, 'Floor', location.floor),
                      const Divider(indent: 56),
                      _fact(Icons.meeting_room_outlined, 'Room', location.room),
                    ],
                  ),
                ),
                if (location.description.trim().isNotEmpty) ...[
                  const SizedBox(height: 20),
                  Text('About this place', style: AppTheme.display(22)),
                  const SizedBox(height: 6),
                  Text(location.description,
                      style: const TextStyle(fontSize: 16, height: 1.45, color: AppTheme.ink)),
                ],
                const SizedBox(height: 20),
                ClipRRect(
                  borderRadius: BorderRadius.circular(16),
                  child: SizedBox(
                    height: 190,
                    child: FlutterMap(
                      options: MapOptions(
                        initialCenter: location.position,
                        initialZoom: 18,
                        interactionOptions: const InteractionOptions(flags: InteractiveFlag.none),
                      ),
                      children: [
                        osmTiles(),
                        MarkerLayer(markers: [pin(location.position, AppTheme.destination, Icons.location_on_rounded, size: 46)]),
                      ],
                    ),
                  ),
                ),
                if (!location.verified) ...[
                  const SizedBox(height: 12),
                  const UnsurveyedNotice(),
                ] else if (!hasRoute) ...[
                  const SizedBox(height: 10),
                  const Text('No walking route recorded yet, so navigation shows a direct line.',
                      style: TextStyle(fontSize: 13, color: AppTheme.muted)),
                ],
                const SizedBox(height: 20),
                FilledButton.icon(
                  style: FilledButton.styleFrom(
                    backgroundColor: AppTheme.accent,
                    foregroundColor: AppTheme.primary,
                  ),
                  onPressed: () => Navigator.push(context,
                      MaterialPageRoute(builder: (_) => NavigationScreen(destination: location))),
                  icon: const Icon(Icons.navigation_rounded),
                  label: const Text('Start Navigation', style: TextStyle(fontWeight: FontWeight.w700)),
                ),
                const SizedBox(height: 10),
                OutlinedButton.icon(
                  onPressed: () {
                    ref.read(assistantProvider.notifier).send('How do I find ${location.name}?');
                    Navigator.push(
                        context, MaterialPageRoute(builder: (_) => const AssistantScreen()));
                  },
                  icon: const Icon(Icons.auto_awesome_rounded),
                  label: const Text('Ask AI about this place'),
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }

  Widget _fact(IconData icon, String label, String? value) {
    final v = (value ?? '').trim();
    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 12),
      child: Row(
        children: [
          Icon(icon, color: AppTheme.muted, size: 22),
          const SizedBox(width: 18),
          SizedBox(
            width: 76,
            child: Text(label, style: const TextStyle(fontSize: 14, color: AppTheme.muted)),
          ),
          Expanded(
            child: Text(v.isEmpty ? 'Not set' : v,
                style: TextStyle(
                  fontSize: 16,
                  fontWeight: FontWeight.w600,
                  color: v.isEmpty ? AppTheme.muted : AppTheme.ink,
                )),
          ),
        ],
      ),
    );
  }
}

/// Hero: the location rendered as the plate on its door.
class _DoorPlate extends StatelessWidget {
  final CampusLocation location;
  final String? sectionName;
  final Zone zone;
  const _DoorPlate({required this.location, required this.sectionName, required this.zone});

  @override
  Widget build(BuildContext context) {
    return Container(
      color: zone.color,
      padding: EdgeInsets.fromLTRB(20, MediaQuery.of(context).padding.top + 56, 20, 22),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        mainAxisAlignment: MainAxisAlignment.end,
        children: [
          Row(
            children: [
              Icon(zone.icon, color: Colors.white.withValues(alpha: 0.85), size: 18),
              const SizedBox(width: 6),
              Text(sectionName ?? '',
                  style: TextStyle(fontSize: 15, color: Colors.white.withValues(alpha: 0.85))),
            ],
          ),
          const SizedBox(height: 4),
          FittedBox(
            fit: BoxFit.scaleDown,
            alignment: Alignment.centerLeft,
            child: Text(plateCode(location),
                style: AppTheme.display(76, color: Colors.white, weight: FontWeight.w800, height: 0.95)),
          ),
          const SizedBox(height: 6),
          Text(location.name,
              maxLines: 2,
              overflow: TextOverflow.ellipsis,
              style: AppTheme.display(28, color: Colors.white, weight: FontWeight.w600)),
        ],
      ),
    );
  }
}
