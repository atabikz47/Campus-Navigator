import 'package:flutter/material.dart';
import 'package:flutter_map/flutter_map.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:latlong2/latlong.dart';

import '../../campuses.dart';
import '../../models.dart';
import '../../store.dart';
import '../../widgets.dart';
import 'route_editor.dart';

class LocationFormScreen extends ConsumerStatefulWidget {
  final CampusLocation? existing;
  const LocationFormScreen({super.key, this.existing});

  @override
  ConsumerState<LocationFormScreen> createState() => _LocationFormScreenState();
}

class _LocationFormScreenState extends ConsumerState<LocationFormScreen> {
  CampusState get store => ref.read(campusProvider);
  final _form = GlobalKey<FormState>();
  late final TextEditingController _name, _building, _floor, _room, _desc;
  String? _sectionId;
  LatLng? _pos;
  bool _saving = false;
  bool _locating = false;

  @override
  void initState() {
    super.initState();
    final e = widget.existing;
    _name = TextEditingController(text: e?.name);
    _building = TextEditingController(text: e?.building);
    _floor = TextEditingController(text: e?.floor);
    _room = TextEditingController(text: e?.room);
    _desc = TextEditingController(text: e?.description);
    _sectionId = e?.sectionId ?? (store.sections.isNotEmpty ? store.sections.first.id : null);
    _pos = e?.position;
  }

  @override
  void dispose() {
    for (final c in [_name, _building, _floor, _room, _desc]) {
      c.dispose();
    }
    super.dispose();
  }

  Future<void> _useGps() async {
    setState(() => _locating = true);
    try {
      final p = await currentPosition();
      if (mounted) setState(() => _pos = p);
    } catch (e) {
      if (mounted) toast(context, '$e');
    }
    if (mounted) setState(() => _locating = false);
  }

  Future<void> _pickOnMap() async {
    final p = await Navigator.push<LatLng>(
      context,
      MaterialPageRoute(builder: (_) => MapPickerScreen(initial: _pos ?? ref.read(currentCampusProvider).center)),
    );
    if (p != null) setState(() => _pos = p);
  }

  Future<void> _save({bool thenRoute = false}) async {
    if (!_form.currentState!.validate()) return;
    if (_pos == null) {
      toast(context, 'Set the location coordinates first.');
      return;
    }
    setState(() => _saving = true);
    try {
      final loc = CampusLocation(
        id: widget.existing?.id ?? '',
        sectionId: _sectionId!,
        name: _name.text.trim(),
        building: _building.text.trim(),
        floor: _floor.text.trim(),
        room: _room.text.trim(),
        description: _desc.text.trim(),
        position: _pos!,
        // A new pin, or one the admin moved, counts as surveyed.
        verified: widget.existing == null ||
            widget.existing!.verified ||
            _pos != widget.existing!.position,
      );
      final id = await ref.read(campusDataProvider.notifier).saveLocation(loc, existingId: widget.existing?.id);
      if (!mounted) return;
      if (thenRoute) {
        final saved = ref.read(campusProvider).locations.firstWhere((l) => l.id == id);
        Navigator.pushReplacement(
            context, MaterialPageRoute(builder: (_) => RouteEditorScreen(location: saved)));
      } else {
        toast(context, widget.existing == null ? 'Location added' : 'Location updated');
        Navigator.pop(context);
      }
    } catch (_) {
      if (mounted) {
        setState(() => _saving = false);
        toast(context, 'Could not save. Check your connection.');
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    final editing = widget.existing != null;
    return Scaffold(
      appBar: AppBar(title: Text(editing ? 'Edit Location' : 'Add Location')),
      body: Form(
        key: _form,
        child: ListView(
          padding: const EdgeInsets.all(16),
          children: [
            TextFormField(
              controller: _name,
              textCapitalization: TextCapitalization.words,
              decoration: const InputDecoration(labelText: 'Location name *'),
              validator: (v) => (v ?? '').trim().isEmpty ? 'Enter a name' : null,
            ),
            const SizedBox(height: 14),
            DropdownButtonFormField<String>(
              initialValue: _sectionId,
              isExpanded: true,
              decoration: const InputDecoration(labelText: 'Section *'),
              items: [
                for (final s in store.sections) DropdownMenuItem(value: s.id, child: Text(s.name)),
              ],
              onChanged: (v) => setState(() => _sectionId = v),
              validator: (v) => v == null ? 'Choose a section' : null,
            ),
            const SizedBox(height: 14),
            TextFormField(
              controller: _building,
              decoration: const InputDecoration(labelText: 'Building'),
            ),
            const SizedBox(height: 14),
            Row(
              children: [
                Expanded(
                  child: TextFormField(
                    controller: _floor,
                    decoration: const InputDecoration(labelText: 'Floor'),
                  ),
                ),
                const SizedBox(width: 12),
                Expanded(
                  child: TextFormField(
                    controller: _room,
                    decoration: const InputDecoration(labelText: 'Room number'),
                  ),
                ),
              ],
            ),
            const SizedBox(height: 14),
            TextFormField(
              controller: _desc,
              maxLines: 3,
              decoration: const InputDecoration(labelText: 'Description'),
            ),
            const SizedBox(height: 20),
            Text('Coordinates *', style: Theme.of(context).textTheme.titleSmall),
            const SizedBox(height: 8),
            Card(
              child: Padding(
                padding: const EdgeInsets.all(12),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Row(children: [
                      const Icon(Icons.location_on, color: Colors.red),
                      const SizedBox(width: 8),
                      Expanded(
                        child: Text(
                          _pos == null
                              ? 'Not set'
                              : '${_pos!.latitude.toStringAsFixed(6)}, ${_pos!.longitude.toStringAsFixed(6)}',
                        ),
                      ),
                    ]),
                    const SizedBox(height: 10),
                    Wrap(
                      spacing: 8,
                      runSpacing: 8,
                      children: [
                        OutlinedButton.icon(
                          onPressed: _pickOnMap,
                          icon: const Icon(Icons.map),
                          label: const Text('Pick on map'),
                        ),
                        OutlinedButton.icon(
                          onPressed: _locating ? null : _useGps,
                          icon: const Icon(Icons.my_location),
                          label: Text(_locating ? 'Locatingâ€¦' : 'Use my GPS'),
                        ),
                      ],
                    ),
                  ],
                ),
              ),
            ),
            const SizedBox(height: 24),
            FilledButton(
              onPressed: _saving ? null : () => _save(),
              child: Text(editing ? 'Save changes' : 'Save location'),
            ),
            const SizedBox(height: 10),
            OutlinedButton.icon(
              style: OutlinedButton.styleFrom(
                minimumSize: const Size.fromHeight(48),
                shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
              ),
              onPressed: _saving ? null : () => _save(thenRoute: true),
              icon: const Icon(Icons.route),
              label: const Text('Save and set route'),
            ),
          ],
        ),
      ),
    );
  }
}

/// Full-screen map where the admin taps to choose a coordinate.
class MapPickerScreen extends StatefulWidget {
  final LatLng initial;
  const MapPickerScreen({super.key, required this.initial});

  @override
  State<MapPickerScreen> createState() => _MapPickerScreenState();
}

class _MapPickerScreenState extends State<MapPickerScreen> {
  late LatLng _p = widget.initial;

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(title: const Text('Pick location')),
      body: Stack(
        children: [
          FlutterMap(
            options: MapOptions(
              initialCenter: widget.initial,
              initialZoom: 18,
              onTap: (_, p) => setState(() => _p = p),
            ),
            children: [
              osmTiles(),
              MarkerLayer(markers: [pin(_p, Colors.red, Icons.location_on)]),
            ],
          ),
          const Positioned(
            top: 12,
            left: 12,
            right: 12,
            child: Card(
              child: Padding(
                padding: EdgeInsets.all(12),
                child: Text('Tap the map to place the pin', textAlign: TextAlign.center),
              ),
            ),
          ),
        ],
      ),
      bottomNavigationBar: SafeArea(
        child: Padding(
          padding: const EdgeInsets.all(12),
          child: FilledButton(
            onPressed: () => Navigator.pop(context, _p),
            child: const Text('Use this location'),
          ),
        ),
      ),
    );
  }
}



