import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../auth.dart';
import '../../models.dart';
import '../../store.dart';
import '../../theme.dart';
import '../../widgets.dart';
import '../user/user_home.dart' show sectionIcon;
import 'location_form.dart';
import 'route_editor.dart';

class AdminHome extends ConsumerStatefulWidget {
  const AdminHome({super.key});

  @override
  ConsumerState<AdminHome> createState() => _AdminHomeState();
}

class _AdminHomeState extends ConsumerState<AdminHome> {
  CampusState get store => ref.read(campusProvider);
  CampusNotifier get notifier => ref.read(campusProvider.notifier);
  int _tab = 0;

  Future<void> _logout() => ref.read(authProvider.notifier).signOut();

  // ---------- sections ----------
  Future<void> _sectionDialog({Section? existing}) async {
    final c = TextEditingController(text: existing?.name ?? '');
    final name = await showDialog<String>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: Text(existing == null ? 'New Section' : 'Rename Section'),
        content: TextField(
          controller: c,
          autofocus: true,
          textCapitalization: TextCapitalization.words,
          decoration: const InputDecoration(labelText: 'Section name', hintText: 'e.g. Labs'),
        ),
        actions: [
          TextButton(onPressed: () => Navigator.pop(ctx), child: const Text('Cancel')),
          FilledButton(
            style: FilledButton.styleFrom(minimumSize: const Size(90, 44)),
            onPressed: () => Navigator.pop(ctx, c.text.trim()),
            child: const Text('Save'),
          ),
        ],
      ),
    );
    if (name == null || name.isEmpty || !mounted) return;
    final dup = store.sections.any(
        (s) => s.name.toLowerCase() == name.toLowerCase() && s.id != existing?.id);
    if (dup) {
      toast(context, 'A section named "$name" already exists.');
      return;
    }
    try {
      existing == null
          ? await notifier.addSection(name)
          : await notifier.renameSection(existing.id, name);
      if (mounted) toast(context, existing == null ? 'Section created' : 'Section renamed');
    } catch (_) {
      if (mounted) toast(context, 'Could not save. Check your connection.');
    }
  }

  Future<void> _deleteSection(Section s) async {
    final n = store.locationsIn(s.id).length;
    final ok = await confirmDelete(
      context,
      title: 'Delete "${s.name}"?',
      message: n == 0
          ? 'This section will be removed.'
          : 'This will also delete its $n ${n == 1 ? 'location' : 'locations'} and their routes. This cannot be undone.',
    );
    if (!ok) return;
    try {
      await notifier.deleteSection(s.id);
      if (mounted) toast(context, 'Section deleted');
    } catch (_) {
      if (mounted) toast(context, 'Could not delete. Check your connection.');
    }
  }

  // ---------- locations ----------
  Future<void> _deleteLocation(CampusLocation l) async {
    final ok = await confirmDelete(
      context,
      title: 'Delete "${l.name}"?',
      message: 'The location and its route will be removed. This cannot be undone.',
    );
    if (!ok) return;
    try {
      await notifier.deleteLocation(l.id);
      if (mounted) toast(context, 'Location deleted');
    } catch (_) {
      if (mounted) toast(context, 'Could not delete. Check your connection.');
    }
  }

  void _openLocationForm({CampusLocation? existing}) {
    if (store.sections.isEmpty) {
      toast(context, 'Create a section first.');
      setState(() => _tab = 0);
      return;
    }
    Navigator.push(
        context, MaterialPageRoute(builder: (_) => LocationFormScreen(existing: existing)));
  }

  @override
  Widget build(BuildContext context) {
    ref.watch(campusProvider);
    return Scaffold(
      appBar: AppBar(
        title: const Text('Admin Â· Campus Navigator'),
        actions: [
          IconButton(tooltip: 'Log out', icon: const Icon(Icons.logout), onPressed: _logout),
        ],
      ),
      body: _tab == 0 ? _sectionsTab() : _locationsTab(),
      floatingActionButton: FloatingActionButton.extended(
        onPressed: () => _tab == 0 ? _sectionDialog() : _openLocationForm(),
        icon: const Icon(Icons.add),
        label: Text(_tab == 0 ? 'Add Section' : 'Add Location'),
      ),
      bottomNavigationBar: NavigationBar(
        selectedIndex: _tab,
        onDestinationSelected: (i) => setState(() => _tab = i),
        destinations: const [
          NavigationDestination(icon: Icon(Icons.category_outlined), label: 'Sections'),
          NavigationDestination(icon: Icon(Icons.place_outlined), label: 'Locations'),
        ],
      ),
    );
  }

  Widget _sectionsTab() {
    if (store.sections.isEmpty) {
      return const EmptyState(
        icon: Icons.folder_open,
        title: 'No sections yet',
        message: 'Tap "Add Section" to create one, e.g. Lecture Rooms or Labs.',
      );
    }
    return RefreshIndicator(
      onRefresh: notifier.refresh,
      child: ListView.separated(
        padding: const EdgeInsets.fromLTRB(16, 16, 16, 96),
        itemCount: store.sections.length,
        separatorBuilder: (_, _) => const SizedBox(height: 10),
        itemBuilder: (_, i) {
          final s = store.sections[i];
          final n = store.locationsIn(s.id).length;
          return Card(
            child: ListTile(
              leading: CircleAvatar(
                backgroundColor: AppTheme.primary.withValues(alpha: 0.1),
                child: Icon(sectionIcon(s.name), color: AppTheme.primary),
              ),
              title: Text(s.name, style: const TextStyle(fontWeight: FontWeight.w600)),
              subtitle: Text('$n ${n == 1 ? 'location' : 'locations'}'),
              trailing: Row(
                mainAxisSize: MainAxisSize.min,
                children: [
                  IconButton(
                      tooltip: 'Rename',
                      icon: const Icon(Icons.edit),
                      onPressed: () => _sectionDialog(existing: s)),
                  IconButton(
                      tooltip: 'Delete',
                      icon: const Icon(Icons.delete, color: Colors.red),
                      onPressed: () => _deleteSection(s)),
                ],
              ),
            ),
          );
        },
      ),
    );
  }

  Widget _locationsTab() {
    if (store.locations.isEmpty) {
      return const EmptyState(
        icon: Icons.location_off,
        title: 'No locations yet',
        message: 'Tap "Add Location" to add a room, office or lab to a section.',
      );
    }
    return RefreshIndicator(
      onRefresh: notifier.refresh,
      child: ListView(
        padding: const EdgeInsets.fromLTRB(16, 8, 16, 96),
        children: [
          for (final s in store.sections)
            if (store.locationsIn(s.id).isNotEmpty) ...[
              Padding(
                padding: const EdgeInsets.fromLTRB(4, 12, 4, 8),
                child: Text(s.name.toUpperCase(),
                    style: TextStyle(
                        fontSize: 12,
                        letterSpacing: 1,
                        fontWeight: FontWeight.bold,
                        color: Colors.grey.shade700)),
              ),
              for (final l in store.locationsIn(s.id))
                Padding(
                  padding: const EdgeInsets.only(bottom: 10),
                  child: Card(
                    child: ListTile(
                      title: Text(l.name, style: const TextStyle(fontWeight: FontWeight.w600)),
                      subtitle: Row(
                        children: [
                          Flexible(child: Text(l.place, overflow: TextOverflow.ellipsis)),
                          const SizedBox(width: 8),
                          Icon(
                            store.hasRoute(l.id) ? Icons.route : Icons.warning_amber,
                            size: 16,
                            color: store.hasRoute(l.id) ? Colors.green : Colors.orange,
                          ),
                        ],
                      ),
                      onTap: () => _openLocationForm(existing: l),
                      trailing: PopupMenuButton<String>(
                        onSelected: (v) {
                          if (v == 'edit') _openLocationForm(existing: l);
                          if (v == 'route') {
                            Navigator.push(context,
                                MaterialPageRoute(builder: (_) => RouteEditorScreen(location: l)));
                          }
                          if (v == 'delete') _deleteLocation(l);
                        },
                        itemBuilder: (_) => const [
                          PopupMenuItem(value: 'edit', child: Text('Edit details')),
                          PopupMenuItem(value: 'route', child: Text('Manage route')),
                          PopupMenuItem(
                              value: 'delete',
                              child: Text('Delete', style: TextStyle(color: Colors.red))),
                        ],
                      ),
                    ),
                  ),
                ),
            ],
        ],
      ),
    );
  }
}


