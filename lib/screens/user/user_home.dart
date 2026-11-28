import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../assistant.dart';
import '../../auth.dart';
import '../../groq.dart';
import '../../mic_button.dart';
import '../../models.dart';
import '../../store.dart';
import '../../theme.dart';
import '../../widgets.dart';
import 'assistant_screen.dart';
import 'location_details.dart';

IconData sectionIcon(String name) {
  final n = name.toLowerCase();
  if (n.contains('lecture')) return Icons.school;
  if (n.contains('exam')) return Icons.edit_note;
  if (n.contains('office') || n.contains('teacher')) return Icons.badge;
  if (n.contains('lab')) return Icons.computer;
  if (n.contains('facilit')) return Icons.local_library;
  return Icons.place;
}

class UserHome extends ConsumerStatefulWidget {
  const UserHome({super.key});

  @override
  ConsumerState<UserHome> createState() => _UserHomeState();
}

class _UserHomeState extends ConsumerState<UserHome> {
  CampusState get store => ref.watch(campusProvider);
  Future<void> _refresh() => ref.read(campusProvider.notifier).refresh();
  final _search = TextEditingController();
  String _query = '';
  String? _aiQuery;

  @override
  void dispose() {
    _search.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(
        title: const Text('Campus Navigator'),
        actions: [
          IconButton(
            tooltip: 'Sign out',
            icon: const Icon(Icons.logout),
            onPressed: () => ref.read(authProvider.notifier).signOut(),
          ),
        ],
      ),
      floatingActionButton: FloatingActionButton.extended(
        onPressed: () => Navigator.push(
            context, MaterialPageRoute(builder: (_) => const AssistantScreen())),
        icon: const Icon(Icons.smart_toy),
        label: const Text('Ask AI'),
      ),
      body: Column(
        children: [
          Padding(
            padding: const EdgeInsets.fromLTRB(16, 16, 16, 8),
            child: TextField(
              controller: _search,
              onChanged: (v) => setState(() {
                _query = v;
                _aiQuery = null;
              }),
              decoration: InputDecoration(
                hintText: 'Search a room, teacher or facility',
                prefixIcon: const Icon(Icons.search),
                suffixIcon: Row(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    if (_query.isNotEmpty)
                      IconButton(
                        icon: const Icon(Icons.clear),
                        onPressed: () {
                          _search.clear();
                          setState(() {
                            _query = '';
                            _aiQuery = null;
                          });
                        },
                      ),
                    MicButton(onText: _onVoice),
                  ],
                ),
              ),
            ),
          ),
          Expanded(child: _query.trim().isEmpty ? _sections() : _results()),
        ],
      ),
    );
  }

  Widget _sections() {
    if (store.loading && store.sections.isEmpty) {
      return const Center(child: CircularProgressIndicator());
    }
    if (store.sections.isEmpty) {
      return RefreshIndicator(
        onRefresh: _refresh,
        child: ListView(children: [
          SizedBox(
            height: 400,
            child: EmptyState(
              icon: store.error != null ? Icons.wifi_off : Icons.folder_open,
              title: store.error != null ? 'Something went wrong' : 'No sections yet',
              message: store.error ?? 'The admin has not added any campus sections yet.',
            ),
          ),
        ]),
      );
    }
    return RefreshIndicator(
      onRefresh: _refresh,
      child: GridView.builder(
        padding: const EdgeInsets.fromLTRB(16, 16, 16, 90),
        gridDelegate: const SliverGridDelegateWithMaxCrossAxisExtent(
          maxCrossAxisExtent: 220,
          mainAxisSpacing: 12,
          crossAxisSpacing: 12,
          childAspectRatio: 0.85,
        ),
        itemCount: store.sections.length,
        itemBuilder: (_, i) {
          final s = store.sections[i];
          final count = store.locationsIn(s.id).length;
          return Card(
            clipBehavior: Clip.antiAlias,
            child: InkWell(
              onTap: () => Navigator.push(
                  context, MaterialPageRoute(builder: (_) => SectionLocationsScreen(section: s))),
              child: Padding(
                padding: const EdgeInsets.all(14),
                child: Column(
                  mainAxisAlignment: MainAxisAlignment.center,
                  children: [
                    CircleAvatar(
                      radius: 26,
                      backgroundColor: AppTheme.primary.withValues(alpha: 0.1),
                      child: Icon(sectionIcon(s.name), color: AppTheme.primary, size: 30),
                    ),
                    const SizedBox(height: 10),
                    Text(s.name,
                        textAlign: TextAlign.center,
                        maxLines: 2,
                        overflow: TextOverflow.ellipsis,
                        style: const TextStyle(fontWeight: FontWeight.w600, fontSize: 16)),
                    const SizedBox(height: 4),
                    Text('$count ${count == 1 ? 'location' : 'locations'}',
                        style: TextStyle(color: Colors.grey.shade600)),
                  ],
                ),
              ),
            ),
          );
        },
      ),
    );
  }

  Widget _results() {
    final r = store.search(_query);
    final aiOn = _aiQuery == _query.trim();
    return Column(
      children: [
        Padding(
          padding: const EdgeInsets.fromLTRB(16, 0, 16, 4),
          child: Align(
            alignment: Alignment.centerLeft,
            child: ActionChip(
              avatar: const Icon(Icons.auto_awesome, size: 18),
              label: Text(aiOn ? 'Showing AI results' : 'Search with AI'),
              onPressed: () => setState(() => _aiQuery = _query.trim()),
            ),
          ),
        ),
        Expanded(
          child: aiOn
              ? _aiResults()
              : r.isEmpty
                  ? EmptyState(
                      icon: Icons.search_off,
                      title: 'No results for "${_query.trim()}"',
                      message: 'Try a different name or room number, or tap "Search with AI".',
                    )
                  : LocationList(locations: r, showSection: true),
        ),
      ],
    );
  }

  Widget _aiResults() {
    return ref.watch(aiSearchProvider(_aiQuery!)).when(
          loading: () => const Center(child: CircularProgressIndicator()),
          error: (e, _) => EmptyState(
            icon: Icons.cloud_off,
            title: 'AI search unavailable',
            message: e is GroqException ? e.message : 'Something went wrong. Try again.',
          ),
          data: (list) => list.isEmpty
              ? EmptyState(
                  icon: Icons.search_off,
                  title: 'No matches for "$_aiQuery"',
                  message: 'Try describing the place differently.',
                )
              : LocationList(locations: list, showSection: true),
        );
  }

  /// Voice command: find the place with AI and open it when it is unambiguous.
  Future<void> _onVoice(String text) async {
    _search.text = text;
    setState(() {
      _query = text;
      _aiQuery = text.trim();
    });
    try {
      final list = await ref.read(aiSearchProvider(text.trim()).future);
      if (mounted && list.length == 1) {
        Navigator.push(context,
            MaterialPageRoute(builder: (_) => LocationDetailsScreen(location: list.first)));
      }
    } catch (_) {
      // The results panel already shows the error.
    }
  }
}

class SectionLocationsScreen extends ConsumerWidget {
  final Section section;
  const SectionLocationsScreen({super.key, required this.section});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final locs = ref.watch(campusProvider).locationsIn(section.id);
    return Scaffold(
      appBar: AppBar(title: Text(section.name)),
      body: locs.isEmpty
          ? const EmptyState(
              icon: Icons.location_off,
              title: 'No locations here yet',
              message: 'The admin has not added any locations to this section.',
            )
          : LocationList(locations: locs),
    );
  }
}

class LocationList extends ConsumerWidget {
  final List<CampusLocation> locations;
  final bool showSection;
  const LocationList({super.key, required this.locations, this.showSection = false});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final store = ref.watch(campusProvider);
    return ListView.separated(
      padding: const EdgeInsets.all(16),
      itemCount: locations.length,
      separatorBuilder: (_, _) => const SizedBox(height: 10),
      itemBuilder: (_, i) {
        final l = locations[i];
        final sec = store.sectionById(l.sectionId);
        return Card(
          child: ListTile(
            contentPadding: const EdgeInsets.symmetric(horizontal: 16, vertical: 6),
            leading: CircleAvatar(
              backgroundColor: AppTheme.primary.withValues(alpha: 0.1),
              child: Icon(sectionIcon(sec?.name ?? ''), color: AppTheme.primary),
            ),
            title: Text(l.name, style: const TextStyle(fontWeight: FontWeight.w600)),
            subtitle: Text(showSection && sec != null ? '${sec.name}\n${l.place}' : l.place),
            isThreeLine: showSection && sec != null,
            trailing: const Icon(Icons.chevron_right),
            onTap: () => Navigator.push(
                context, MaterialPageRoute(builder: (_) => LocationDetailsScreen(location: l))),
          ),
        );
      },
    );
  }
}
