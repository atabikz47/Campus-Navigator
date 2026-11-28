import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../auth.dart';
import '../../campus_picker.dart';
import '../../campuses.dart';
import '../../models.dart';
import '../../store.dart';
import '../../theme.dart';
import '../../widgets.dart';
import 'location_form.dart';
import 'route_editor.dart';

class AdminHome extends ConsumerStatefulWidget {
  const AdminHome({super.key});

  @override
  ConsumerState<AdminHome> createState() => _AdminHomeState();
}

class _AdminHomeState extends ConsumerState<AdminHome> {
  CampusState get store => ref.read(campusProvider);
  CampusNotifier get notifier => ref.read(campusDataProvider.notifier);
  int _tab = 0;

  // ------------------------------------------------------------ actions

  Future<void> _sectionDialog({Section? existing}) async {
    final c = TextEditingController(text: existing?.name ?? '');
    final name = await showDialog<String>(
      context: context,
      builder: (ctx) => AlertDialog(
        backgroundColor: Colors.white,
        surfaceTintColor: Colors.transparent,
        title: Text(existing == null ? 'New section' : 'Rename section', style: AppTheme.display(26)),
        content: TextField(
          controller: c,
          autofocus: true,
          textCapitalization: TextCapitalization.words,
          decoration: const InputDecoration(labelText: 'Section name', hintText: 'For example, Labs'),
          onSubmitted: (v) => Navigator.pop(ctx, v.trim()),
        ),
        actions: [
          TextButton(onPressed: () => Navigator.pop(ctx), child: const Text('Cancel')),
          FilledButton(
            style: FilledButton.styleFrom(minimumSize: const Size(96, 44)),
            onPressed: () => Navigator.pop(ctx, c.text.trim()),
            child: Text(existing == null ? 'Create' : 'Rename'),
          ),
        ],
      ),
    );
    if (name == null || name.isEmpty || !mounted) return;
    final dup = store.sections
        .any((s) => s.name.toLowerCase() == name.toLowerCase() && s.id != existing?.id);
    if (dup) {
      toast(context, 'A section named "$name" already exists.');
      return;
    }
    try {
      existing == null ? await notifier.addSection(name) : await notifier.renameSection(existing.id, name);
      if (mounted) toast(context, existing == null ? 'Section "$name" created' : 'Section renamed to "$name"');
    } catch (_) {
      if (mounted) toast(context, 'The section was not saved. Check your connection and try again.');
    }
  }

  Future<void> _deleteSection(Section s) async {
    final n = store.locationsIn(s.id).length;
    final ok = await confirmDelete(
      context,
      title: 'Delete "${s.name}"?',
      message: n == 0
          ? 'This section will be removed.'
          : 'Its $n ${n == 1 ? 'location' : 'locations'} and their routes will also be deleted. This cannot be undone.',
    );
    if (!ok) return;
    try {
      await notifier.deleteSection(s.id);
      if (mounted) toast(context, 'Section "${s.name}" deleted');
    } catch (_) {
      if (mounted) toast(context, 'The section was not deleted. Check your connection and try again.');
    }
  }

  Future<void> _deleteLocation(CampusLocation l) async {
    final ok = await confirmDelete(
      context,
      title: 'Delete "${l.name}"?',
      message: 'The location and its route will be removed for everyone. This cannot be undone.',
    );
    if (!ok) return;
    try {
      await notifier.deleteLocation(l.id);
      if (mounted) toast(context, '"${l.name}" deleted');
    } catch (_) {
      if (mounted) toast(context, 'The location was not deleted. Check your connection and try again.');
    }
  }

  void _openLocationForm({CampusLocation? existing}) {
    if (store.sections.isEmpty) {
      toast(context, 'Create a section first, then add locations to it.');
      setState(() => _tab = 1);
      return;
    }
    Navigator.push(context, MaterialPageRoute(builder: (_) => LocationFormScreen(existing: existing)));
  }

  void _openRoute(CampusLocation l) =>
      Navigator.push(context, MaterialPageRoute(builder: (_) => RouteEditorScreen(location: l)));

  void _manageRoutes() {
    if (store.locations.isEmpty) {
      toast(context, 'Add a location first, then record its route.');
      return;
    }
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
                padding: const EdgeInsets.fromLTRB(20, 0, 20, 4),
                child: Text('Manage routes', style: AppTheme.display(26)),
              ),
              const Padding(
                padding: EdgeInsets.fromLTRB(20, 0, 20, 8),
                child: Text('Pick a location to record or edit its walking route.',
                    style: TextStyle(color: AppTheme.muted)),
              ),
              for (final l in store.locations)
                ListTile(
                  leading: ZoneTile(
                      color: zoneFor(store.sectionById(l.sectionId)?.name ?? '').color,
                      code: plateCode(l),
                      size: 40),
                  title: Text(l.name),
                  subtitle: _RouteStatus(hasRoute: store.hasRoute(l.id)),
                  trailing: const Icon(Icons.chevron_right_rounded),
                  onTap: () {
                    Navigator.pop(ctx);
                    _openRoute(l);
                  },
                ),
            ],
          ),
        ),
      ),
    );
  }

  Future<void> _sendAnnouncement() async {
    final title = TextEditingController();
    final body = TextEditingController();
    final send = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        backgroundColor: Colors.white,
        surfaceTintColor: Colors.transparent,
        title: Text('Send announcement', style: AppTheme.display(26)),
        content: SizedBox(
          width: 420,
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              const Text('Everyone using the app gets this as a notification.',
                  style: TextStyle(color: AppTheme.muted)),
              const SizedBox(height: 14),
              TextField(
                controller: title,
                autofocus: true,
                textCapitalization: TextCapitalization.sentences,
                decoration: const InputDecoration(labelText: 'Title', hintText: 'Computer Lab 2 has moved'),
              ),
              const SizedBox(height: 12),
              TextField(
                controller: body,
                maxLines: 3,
                textCapitalization: TextCapitalization.sentences,
                decoration: const InputDecoration(labelText: 'Message', hintText: 'It is now in Block C, second floor.'),
              ),
            ],
          ),
        ),
        actions: [
          TextButton(onPressed: () => Navigator.pop(ctx, false), child: const Text('Cancel')),
          FilledButton.icon(
            style: FilledButton.styleFrom(minimumSize: const Size(110, 44)),
            onPressed: () => Navigator.pop(ctx, true),
            icon: const Icon(Icons.send_rounded, size: 18),
            label: const Text('Send'),
          ),
        ],
      ),
    );
    if (send != true || !mounted) return;
    if (title.text.trim().isEmpty) {
      toast(context, 'Add a title so people know what the announcement is about.');
      return;
    }
    try {
      await notifier.sendAnnouncement(title.text.trim(), body.text.trim());
      if (mounted) toast(context, 'Announcement sent');
    } catch (_) {
      if (mounted) toast(context, 'The announcement was not sent. Check your connection and try again.');
    }
  }

  // -------------------------------------------------------------- build

  @override
  Widget build(BuildContext context) {
    final s = ref.watch(campusProvider);
    return Scaffold(
      body: switch (_tab) {
        0 => _dashboard(s),
        1 => _sectionsTab(s),
        _ => _locationsTab(s),
      },
      floatingActionButton: switch (_tab) {
        1 => FloatingActionButton.extended(
            onPressed: () => _sectionDialog(),
            icon: const Icon(Icons.add_rounded),
            label: const Text('New section', style: TextStyle(fontWeight: FontWeight.w700)),
          ),
        2 => FloatingActionButton.extended(
            onPressed: () => _openLocationForm(),
            icon: const Icon(Icons.add_location_alt_rounded),
            label: const Text('New location', style: TextStyle(fontWeight: FontWeight.w700)),
          ),
        _ => null,
      },
      bottomNavigationBar: NavigationBar(
        selectedIndex: _tab,
        onDestinationSelected: (i) => setState(() => _tab = i),
        destinations: const [
          NavigationDestination(
              icon: Icon(Icons.dashboard_outlined), selectedIcon: Icon(Icons.dashboard_rounded), label: 'Dashboard'),
          NavigationDestination(
              icon: Icon(Icons.category_outlined), selectedIcon: Icon(Icons.category_rounded), label: 'Sections'),
          NavigationDestination(
              icon: Icon(Icons.place_outlined), selectedIcon: Icon(Icons.place_rounded), label: 'Locations'),
        ],
      ),
    );
  }

  Widget _header(String title, String subtitle) => Container(
        decoration: const BoxDecoration(
          color: AppTheme.primary,
          borderRadius: BorderRadius.vertical(bottom: Radius.circular(28)),
        ),
        child: SafeArea(
          bottom: false,
          child: Padding(
            padding: const EdgeInsets.fromLTRB(20, 8, 8, 24),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Row(
                  children: [
                    const BrandMark(size: 30),
                    const SizedBox(width: 10),
                    Expanded(child: Text('Campus Navigator Admin', style: AppTheme.display(20, color: Colors.white))),
                    IconButton(
                      tooltip: 'Sign out',
                      color: Colors.white,
                      icon: const Icon(Icons.logout_rounded),
                      onPressed: () => ref.read(authProvider.notifier).signOut(),
                    ),
                  ],
                ),
                const SizedBox(height: 12),
                const CampusSwitcher(),
                const SizedBox(height: 14),
                Text(title, style: AppTheme.display(34, color: Colors.white)),
                const SizedBox(height: 2),
                Text(subtitle, style: TextStyle(fontSize: 15, color: Colors.white.withValues(alpha: 0.75))),
              ],
            ),
          ),
        ),
      );

  // ---------------------------------------------------------- dashboard

  Widget _dashboard(CampusState s) {
    final routes = s.locations.where((l) => s.hasRoute(l.id)).length;
    final missing = s.locations.length - routes;
    return RefreshIndicator(
      onRefresh: notifier.refresh,
      child: ListView(
        padding: EdgeInsets.zero,
        children: [
          _header('Dashboard', ref.watch(currentCampusProvider).fullName),
          Padding(
            padding: const EdgeInsets.fromLTRB(16, 18, 16, 0),
            child: Row(
              children: [
                Expanded(child: _Stat(value: s.sections.length, label: 'Sections', icon: Icons.category_rounded)),
                const SizedBox(width: 10),
                Expanded(child: _Stat(value: s.locations.length, label: 'Locations', icon: Icons.place_rounded)),
                const SizedBox(width: 10),
                Expanded(child: _Stat(value: routes, label: 'Routes', icon: Icons.route_rounded)),
              ],
            ),
          ),
          if (missing > 0)
            Padding(
              padding: const EdgeInsets.fromLTRB(16, 10, 16, 0),
              child: Material(
                color: const Color(0xFFFFF4E0),
                borderRadius: BorderRadius.circular(12),
                child: InkWell(
                  borderRadius: BorderRadius.circular(12),
                  onTap: _manageRoutes,
                  child: Padding(
                    padding: const EdgeInsets.all(12),
                    child: Row(children: [
                      const Icon(Icons.warning_amber_rounded, color: Color(0xFFB45309)),
                      const SizedBox(width: 10),
                      Expanded(
                        child: Text(
                          '$missing ${missing == 1 ? 'location has' : 'locations have'} no route yet. Visitors will see a direct line.',
                          style: const TextStyle(color: Color(0xFF7C3A00)),
                        ),
                      ),
                    ]),
                  ),
                ),
              ),
            ),
          Padding(
            padding: const EdgeInsets.fromLTRB(20, 24, 20, 10),
            child: Text('Quick actions', style: AppTheme.display(24)),
          ),
          Padding(
            padding: const EdgeInsets.symmetric(horizontal: 16),
            child: LayoutBuilder(builder: (context, c) {
              final w = (c.maxWidth - 12) / 2;
              return Wrap(
                spacing: 12,
                runSpacing: 12,
                children: [
                  SizedBox(
                      width: w,
                      child: _Action(icon: Icons.create_new_folder_rounded, label: 'Add Section', onTap: () => _sectionDialog())),
                  SizedBox(
                      width: w,
                      child: _Action(
                          icon: Icons.add_location_alt_rounded, label: 'Add Location', onTap: () => _openLocationForm())),
                  SizedBox(
                      width: w, child: _Action(icon: Icons.route_rounded, label: 'Manage Routes', onTap: _manageRoutes)),
                  SizedBox(
                      width: w,
                      child: _Action(icon: Icons.campaign_rounded, label: 'Send Announcement', onTap: _sendAnnouncement)),
                ],
              );
            }),
          ),
          Padding(
            padding: const EdgeInsets.fromLTRB(20, 24, 20, 10),
            child: Text('Recent updates', style: AppTheme.display(24)),
          ),
          Padding(
            padding: const EdgeInsets.fromLTRB(16, 0, 16, 32),
            child: s.activity.isEmpty
                ? const Text('Changes you make to sections, locations and routes will be listed here.',
                    style: TextStyle(color: AppTheme.muted))
                : Card(
                    child: Column(
                      children: [
                        for (var i = 0; i < s.activity.length && i < 8; i++) ...[
                          if (i > 0) const Divider(indent: 60),
                          _ActivityRow(a: s.activity[i]),
                        ],
                      ],
                    ),
                  ),
          ),
        ],
      ),
    );
  }

  // ----------------------------------------------------------- sections

  Widget _sectionsTab(CampusState s) {
    return RefreshIndicator(
      onRefresh: notifier.refresh,
      child: ListView(
        padding: EdgeInsets.zero,
        children: [
          _header('Sections', '${s.sections.length} ${s.sections.length == 1 ? 'section' : 'sections'}'),
          if (s.sections.isEmpty)
            const Padding(
              padding: EdgeInsets.only(top: 40),
              child: EmptyState(
                icon: Icons.create_new_folder_outlined,
                title: 'No sections yet',
                message: 'Create one, such as Lecture Rooms or Labs, then add locations to it.',
              ),
            )
          else
            Padding(
              padding: const EdgeInsets.fromLTRB(16, 16, 16, 100),
              child: Column(
                children: [
                  for (final sec in s.sections)
                    Padding(
                      padding: const EdgeInsets.only(bottom: 10),
                      child: Card(
                        child: ListTile(
                          contentPadding: const EdgeInsets.fromLTRB(12, 6, 4, 6),
                          leading: Container(
                            width: 44,
                            height: 44,
                            decoration: BoxDecoration(
                              color: zoneFor(sec.name).color.withValues(alpha: 0.12),
                              borderRadius: BorderRadius.circular(12),
                            ),
                            child: Icon(zoneFor(sec.name).icon, color: zoneFor(sec.name).color),
                          ),
                          title: Text(sec.name, style: const TextStyle(fontWeight: FontWeight.w700, fontSize: 16)),
                          subtitle: Text(() {
                            final n = s.locationsIn(sec.id).length;
                            return '$n ${n == 1 ? 'location' : 'locations'}';
                          }()),
                          trailing: Row(
                            mainAxisSize: MainAxisSize.min,
                            children: [
                              IconButton(
                                  tooltip: 'Rename',
                                  icon: const Icon(Icons.edit_outlined),
                                  onPressed: () => _sectionDialog(existing: sec)),
                              IconButton(
                                  tooltip: 'Delete',
                                  icon: const Icon(Icons.delete_outline_rounded, color: Color(0xFFC62828)),
                                  onPressed: () => _deleteSection(sec)),
                            ],
                          ),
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

  // ---------------------------------------------------------- locations

  Widget _locationsTab(CampusState s) {
    return RefreshIndicator(
      onRefresh: notifier.refresh,
      child: ListView(
        padding: EdgeInsets.zero,
        children: [
          _header('Locations', '${s.locations.length} ${s.locations.length == 1 ? 'location' : 'locations'}'),
          if (s.locations.isEmpty)
            const Padding(
              padding: EdgeInsets.only(top: 40),
              child: EmptyState(
                icon: Icons.add_location_alt_outlined,
                title: 'No locations yet',
                message: 'Add a room, office or lab and place it on the map.',
              ),
            )
          else
            Padding(
              padding: const EdgeInsets.fromLTRB(16, 4, 16, 100),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  for (final sec in s.sections)
                    if (s.locationsIn(sec.id).isNotEmpty) ...[
                      Padding(
                        padding: const EdgeInsets.fromLTRB(4, 16, 4, 8),
                        child: Text(sec.name, style: AppTheme.display(22)),
                      ),
                      for (final l in s.locationsIn(sec.id))
                        Padding(
                          padding: const EdgeInsets.only(bottom: 10),
                          child: LocationRow(
                            location: l,
                            sectionName: sec.name,
                            showSectionText: false,
                            onTap: () => _openLocationForm(existing: l),
                            footer: _RouteStatus(hasRoute: s.hasRoute(l.id)),
                            trailing: PopupMenuButton<String>(
                              tooltip: 'More actions',
                              onSelected: (v) {
                                if (v == 'edit') _openLocationForm(existing: l);
                                if (v == 'route') _openRoute(l);
                                if (v == 'delete') _deleteLocation(l);
                              },
                              itemBuilder: (_) => const [
                                PopupMenuItem(value: 'edit', child: Text('Edit details')),
                                PopupMenuItem(value: 'route', child: Text('Edit route')),
                                PopupMenuItem(
                                    value: 'delete',
                                    child: Text('Delete', style: TextStyle(color: Color(0xFFC62828)))),
                              ],
                            ),
                          ),
                        ),
                    ],
                ],
              ),
            ),
        ],
      ),
    );
  }
}

class _Stat extends StatelessWidget {
  final int value;
  final String label;
  final IconData icon;
  const _Stat({required this.value, required this.label, required this.icon});

  @override
  Widget build(BuildContext context) => Card(
        child: Padding(
          padding: const EdgeInsets.fromLTRB(14, 14, 14, 12),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Icon(icon, color: AppTheme.accentDeep, size: 22),
              const SizedBox(height: 8),
              Text('$value', style: AppTheme.display(36, height: 1)),
              Text(label, style: const TextStyle(color: AppTheme.muted, fontSize: 14)),
            ],
          ),
        ),
      );
}

class _Action extends StatelessWidget {
  final IconData icon;
  final String label;
  final VoidCallback onTap;
  const _Action({required this.icon, required this.label, required this.onTap});

  @override
  Widget build(BuildContext context) => Material(
        color: AppTheme.primary,
        borderRadius: BorderRadius.circular(18),
        clipBehavior: Clip.antiAlias,
        child: InkWell(
          onTap: onTap,
          child: SizedBox(
            height: 122,
            child: Padding(
              padding: const EdgeInsets.all(14),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Container(
                    width: 40,
                    height: 40,
                    decoration: BoxDecoration(color: AppTheme.accent, borderRadius: BorderRadius.circular(12)),
                    child: Icon(icon, color: AppTheme.primary),
                  ),
                  const Spacer(),
                  Text(label,
                      maxLines: 2,
                      overflow: TextOverflow.ellipsis,
                      style: AppTheme.display(20, color: Colors.white, height: 1.0)),
                ],
              ),
            ),
          ),
        ),
      );
}

class _ActivityRow extends StatelessWidget {
  final Activity a;
  const _ActivityRow({required this.a});

  @override
  Widget build(BuildContext context) {
    final (icon, color) = switch (a.kind) {
      'added' => (Icons.add_circle_outline_rounded, const Color(0xFF1F9D6B)),
      'removed' => (Icons.remove_circle_outline_rounded, const Color(0xFFC62828)),
      'route' => (Icons.route_rounded, AppTheme.accentDeep),
      _ => (Icons.edit_outlined, AppTheme.you),
    };
    return ListTile(
      leading: CircleAvatar(backgroundColor: color.withValues(alpha: 0.12), child: Icon(icon, color: color, size: 20)),
      title: Text(a.text, style: const TextStyle(fontWeight: FontWeight.w600)),
      trailing: Text(timeAgo(a.createdAt), style: const TextStyle(color: AppTheme.muted, fontSize: 13)),
    );
  }
}

class _RouteStatus extends StatelessWidget {
  final bool hasRoute;
  const _RouteStatus({required this.hasRoute});

  @override
  Widget build(BuildContext context) => Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          Icon(hasRoute ? Icons.check_circle_rounded : Icons.warning_amber_rounded,
              size: 15, color: hasRoute ? const Color(0xFF1F9D6B) : const Color(0xFFB45309)),
          const SizedBox(width: 4),
          Text(hasRoute ? 'Route recorded' : 'No route yet',
              style: TextStyle(
                  fontSize: 13, color: hasRoute ? const Color(0xFF1F7A4D) : const Color(0xFFB45309))),
        ],
      );
}


