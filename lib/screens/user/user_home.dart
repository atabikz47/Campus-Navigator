import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:latlong2/latlong.dart';

import '../../assistant.dart';
import '../../auth.dart';
import '../../campus_picker.dart';
import '../../campuses.dart';
import '../../groq.dart';
import '../../mic_button.dart';
import '../../models.dart';
import '../../recent.dart';
import '../../store.dart';
import '../../theme.dart';
import '../../widgets.dart';
import 'announcements_screen.dart';
import 'assistant_screen.dart';
import 'location_details.dart';

void openLocation(BuildContext context, CampusLocation l) => Navigator.push(
    context, MaterialPageRoute(builder: (_) => LocationDetailsScreen(location: l)));

class UserHome extends ConsumerStatefulWidget {
  const UserHome({super.key});

  @override
  ConsumerState<UserHome> createState() => _UserHomeState();
}

class _UserHomeState extends ConsumerState<UserHome> {
  final _search = TextEditingController();
  String _query = '';
  String? _aiQuery;

  Future<void> _refresh() => ref.read(campusDataProvider.notifier).refresh();

  @override
  void dispose() {
    _search.dispose();
    super.dispose();
  }

  void _setQuery(String v) => setState(() {
        _query = v;
        _aiQuery = null;
      });

  /// Voice command: find the place with AI and open it when unambiguous.
  Future<void> _onVoice(String text) async {
    _search.text = text;
    setState(() {
      _query = text;
      _aiQuery = text.trim();
    });
    try {
      final list = await ref.read(aiSearchProvider(text.trim()).future);
      if (mounted && list.length == 1) openLocation(context, list.first);
    } catch (_) {
      // The results panel shows the error.
    }
  }

  @override
  Widget build(BuildContext context) {
    final store = ref.watch(campusProvider);
    final auth = ref.watch(authProvider);
    final searching = _query.trim().isNotEmpty;

    return Scaffold(
      floatingActionButton: FloatingActionButton.extended(
        onPressed: () =>
            Navigator.push(context, MaterialPageRoute(builder: (_) => const AssistantScreen())),
        icon: const Icon(Icons.auto_awesome_rounded),
        label: const Text('AI Assistant', style: TextStyle(fontWeight: FontWeight.w700)),
      ),
      body: RefreshIndicator(
        onRefresh: _refresh,
        child: CustomScrollView(
          physics: const AlwaysScrollableScrollPhysics(),
          slivers: [
            SliverToBoxAdapter(child: _header(auth)),
            if (searching) ..._searchSlivers(store) else ..._homeSlivers(store),
            const SliverToBoxAdapter(child: SizedBox(height: 100)),
          ],
        ),
      ),
    );
  }

  Widget _header(AuthState auth) {
    final name = auth.email?.split('@').first;
    return Container(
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
                  Expanded(
                    child: Text('Campus Navigator', style: AppTheme.display(20, color: Colors.white)),
                  ),
                  IconButton(
                    tooltip: 'Announcements',
                    color: Colors.white,
                    icon: const Icon(Icons.notifications_none_rounded),
                    onPressed: () => Navigator.push(
                        context, MaterialPageRoute(builder: (_) => const AnnouncementsScreen())),
                  ),
                  IconButton(
                    tooltip: auth.guest ? 'Exit guest mode' : 'Sign out',
                    color: Colors.white,
                    icon: const Icon(Icons.logout_rounded),
                    onPressed: () => ref.read(authProvider.notifier).signOut(),
                  ),
                ],
              ),
              const SizedBox(height: 20),
              Padding(
                padding: const EdgeInsets.only(right: 12),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    const CampusSwitcher(),
                    const SizedBox(height: 14),
                    Text(
                      name == null
                          ? 'Welcome to ${ref.watch(currentCampusProvider).fullName}'
                          : 'Hi $name, welcome to ${ref.watch(currentCampusProvider).fullName}',
                      style: TextStyle(fontSize: 15, color: Colors.white.withValues(alpha: 0.75)),
                    ),
                    const SizedBox(height: 4),
                    Text('Where do you want to go today?',
                        style: AppTheme.display(36, color: Colors.white)),
                    const SizedBox(height: 18),
                    TextField(
                      controller: _search,
                      onChanged: _setQuery,
                      textInputAction: TextInputAction.search,
                      decoration: InputDecoration(
                        hintText: 'Search classrooms, labs, teachers',
                        prefixIcon: const Icon(Icons.search_rounded),
                        enabledBorder: OutlineInputBorder(
                          borderRadius: BorderRadius.circular(14),
                          borderSide: BorderSide.none,
                        ),
                        focusedBorder: OutlineInputBorder(
                          borderRadius: BorderRadius.circular(14),
                          borderSide: const BorderSide(color: AppTheme.accent, width: 2),
                        ),
                        suffixIcon: Row(
                          mainAxisSize: MainAxisSize.min,
                          children: [
                            if (_query.isNotEmpty)
                              IconButton(
                                tooltip: 'Clear search',
                                icon: const Icon(Icons.close_rounded),
                                onPressed: () {
                                  _search.clear();
                                  _setQuery('');
                                },
                              ),
                            MicButton(onText: _onVoice),
                          ],
                        ),
                      ),
                    ),
                  ],
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }

  // -------------------------------------------------------------- home

  List<Widget> _homeSlivers(CampusState store) {
    if (store.loading && store.sections.isEmpty) {
      return const [
        SliverFillRemaining(hasScrollBody: false, child: Center(child: CircularProgressIndicator())),
      ];
    }
    if (store.sections.isEmpty) {
      return [
        SliverFillRemaining(
          hasScrollBody: false,
          child: EmptyState(
            icon: store.error != null ? Icons.wifi_off_rounded : Icons.signpost_outlined,
            title: store.error != null ? 'Campus data did not load' : 'No places yet',
            message: store.error ?? 'Sections appear here once the admin adds them.',
          ),
        ),
      ];
    }

    final recents = [
      for (final id in ref.watch(recentProvider))
        if (store.locationById(id) != null) store.locationById(id)!,
    ].take(3).toList();

    return [
      SliverPadding(
        padding: const EdgeInsets.fromLTRB(16, 18, 16, 0),
        sliver: SliverToBoxAdapter(child: _CurrentLocationCard(store: store, campus: ref.watch(currentCampusProvider))),
      ),
      if (store.announcements.isNotEmpty)
        SliverPadding(
          padding: const EdgeInsets.fromLTRB(16, 12, 16, 0),
          sliver: SliverToBoxAdapter(
            child: AnnouncementCard(
              announcement: store.announcements.first,
              compact: true,
              onTap: () => Navigator.push(
                  context, MaterialPageRoute(builder: (_) => const AnnouncementsScreen())),
            ),
          ),
        ),
      _heading('Quick access'),
      SliverPadding(
        padding: const EdgeInsets.symmetric(horizontal: 16),
        sliver: SliverToBoxAdapter(child: QuickAccessGrid(store: store)),
      ),
      _heading('Recent destinations'),
      if (recents.isEmpty)
        const SliverPadding(
          padding: EdgeInsets.fromLTRB(20, 0, 20, 0),
          sliver: SliverToBoxAdapter(
            child: Text('Places you navigate to will be listed here for one-tap access.',
                style: TextStyle(fontSize: 14, color: AppTheme.muted)),
          ),
        )
      else
        locationSliver(context, store, recents, padTop: 0),
    ];
  }

  Widget _heading(String text) => SliverPadding(
        padding: const EdgeInsets.fromLTRB(20, 24, 20, 10),
        sliver: SliverToBoxAdapter(child: Text(text, style: AppTheme.display(24))),
      );

  // ------------------------------------------------------------ search

  List<Widget> _searchSlivers(CampusState store) {
    final q = _query.trim();
    final aiOn = _aiQuery == q;
    final top = SliverPadding(
      padding: const EdgeInsets.fromLTRB(16, 16, 16, 8),
      sliver: SliverToBoxAdapter(
        child: Row(
          children: [
            Expanded(child: Text(aiOn ? 'AI matches' : 'Results', style: AppTheme.display(24))),
            if (!aiOn)
              ActionChip(
                avatar: const Icon(Icons.auto_awesome_rounded, size: 18, color: AppTheme.accentDeep),
                label: const Text('Search with AI'),
                onPressed: () => setState(() => _aiQuery = q),
              ),
          ],
        ),
      ),
    );

    if (aiOn) {
      return [
        top,
        ...ref.watch(aiSearchProvider(q)).when(
              loading: () => const [
                SliverFillRemaining(hasScrollBody: false, child: Center(child: CircularProgressIndicator())),
              ],
              error: (e, _) => [
                SliverFillRemaining(
                  hasScrollBody: false,
                  child: EmptyState(
                    icon: Icons.cloud_off_rounded,
                    title: 'AI search is unavailable',
                    message: e is GroqException ? e.message : 'Try again in a moment.',
                  ),
                ),
              ],
              data: (list) => list.isEmpty
                  ? [
                      SliverFillRemaining(
                        hasScrollBody: false,
                        child: EmptyState(
                          icon: Icons.search_off_rounded,
                          title: 'No place matches "$q"',
                          message: 'Describe it differently, for example by building or floor.',
                        ),
                      ),
                    ]
                  : [locationSliver(context, store, list)],
            ),
      ];
    }

    final r = store.search(q);
    return [
      top,
      if (r.isEmpty)
        SliverFillRemaining(
          hasScrollBody: false,
          child: EmptyState(
            icon: Icons.search_off_rounded,
            title: 'No results for "$q"',
            message: 'Try a room number or building, or let AI search understand your words.',
          ),
        )
      else
        locationSliver(context, store, r),
    ];
  }
}

/// List of location rows as a sliver.
Widget locationSliver(BuildContext context, CampusState store, List<CampusLocation> list,
        {double padTop = 4}) =>
    SliverPadding(
      padding: EdgeInsets.fromLTRB(16, padTop, 16, 16),
      sliver: SliverList.separated(
        itemCount: list.length,
        separatorBuilder: (_, _) => const SizedBox(height: 10),
        itemBuilder: (_, i) => LocationRow(
          location: list[i],
          sectionName: store.sectionById(list[i].sectionId)?.name,
          onTap: () => openLocation(context, list[i]),
        ),
      ),
    );

/// "You are near Computer Lab 2": GPS position matched to the closest place.
class _CurrentLocationCard extends StatefulWidget {
  final CampusState store;
  final Campus campus;
  const _CurrentLocationCard({required this.store, required this.campus});

  @override
  State<_CurrentLocationCard> createState() => _CurrentLocationCardState();
}

class _CurrentLocationCardState extends State<_CurrentLocationCard> {
  bool _busy = false;
  String? _error;
  LatLng? _me;

  Future<void> _locate() async {
    setState(() {
      _busy = true;
      _error = null;
    });
    try {
      final p = await currentPosition();
      if (mounted) setState(() => _me = p);
    } catch (e) {
      if (mounted) setState(() => _error = '$e');
    }
    if (mounted) setState(() => _busy = false);
  }

  @override
  Widget build(BuildContext context) {
    String title = 'Your location';
    String subtitle = 'Tap to see where you are on campus';
    CampusLocation? near;
    if (_busy) {
      subtitle = 'Finding your position';
    } else if (_error != null) {
      subtitle = _error!;
    } else if (_me != null) {
      final n = nearestLocation(_me!, widget.store.locations);
      if (n == null || n.$2 > 1500) {
        final d = const Distance()(_me!, widget.campus.center);
        title = 'You are off campus';
        subtitle = '${formatDistance(d)} from ${widget.campus.fullName}';
      } else {
        near = n.$1;
        title = 'Near ${n.$1.name}';
        subtitle = '${formatDistance(n.$2)} away, ${n.$1.place}';
      }
    }

    return Material(
      color: Colors.white,
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(16),
        side: const BorderSide(color: AppTheme.line),
      ),
      clipBehavior: Clip.antiAlias,
      child: InkWell(
        onTap: _busy ? null : (near != null ? () => openLocation(context, near!) : _locate),
        child: Padding(
          padding: const EdgeInsets.all(14),
          child: Row(
            children: [
              Container(
                width: 44,
                height: 44,
                decoration: BoxDecoration(
                  color: AppTheme.you.withValues(alpha: 0.12),
                  shape: BoxShape.circle,
                ),
                child: _busy
                    ? const Padding(
                        padding: EdgeInsets.all(12),
                        child: CircularProgressIndicator(strokeWidth: 2.5, color: AppTheme.you))
                    : const Icon(Icons.my_location_rounded, color: AppTheme.you),
              ),
              const SizedBox(width: 12),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(title, style: const TextStyle(fontSize: 16, fontWeight: FontWeight.w700)),
                    const SizedBox(height: 2),
                    Text(subtitle,
                        maxLines: 2,
                        overflow: TextOverflow.ellipsis,
                        style: TextStyle(
                            fontSize: 14, color: _error != null ? const Color(0xFFC62828) : AppTheme.muted)),
                  ],
                ),
              ),
              IconButton(
                tooltip: 'Refresh location',
                onPressed: _busy ? null : _locate,
                icon: const Icon(Icons.refresh_rounded, color: AppTheme.muted),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

/// Quick access: one rounded tile per section. The tiles rise in once,
/// the only entrance motion on the screen.
class QuickAccessGrid extends StatefulWidget {
  final CampusState store;
  const QuickAccessGrid({super.key, required this.store});

  @override
  State<QuickAccessGrid> createState() => _QuickAccessGridState();
}

class _QuickAccessGridState extends State<QuickAccessGrid> with SingleTickerProviderStateMixin {
  late final AnimationController _c =
      AnimationController(vsync: this, duration: const Duration(milliseconds: 650));

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    if (_c.status == AnimationStatus.dismissed) {
      MediaQuery.of(context).disableAnimations ? _c.value = 1 : _c.forward();
    }
  }

  @override
  void dispose() {
    _c.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final sections = widget.store.sections;
    return LayoutBuilder(builder: (context, c) {
      final cols = c.maxWidth > 560 ? 3 : 2;
      final w = (c.maxWidth - (cols - 1) * 12) / cols;
      return Wrap(
        spacing: 12,
        runSpacing: 12,
        children: [
          for (var i = 0; i < sections.length; i++)
            SizedBox(width: w, child: _animated(i, sections.length, _tile(sections[i]))),
        ],
      );
    });
  }

  Widget _animated(int i, int n, Widget child) {
    final start = (i / (n + 2)).clamp(0.0, 0.8);
    final anim = CurvedAnimation(
      parent: _c,
      curve: Interval(start, (start + 0.45).clamp(0.0, 1.0), curve: Curves.easeOutCubic),
    );
    return FadeTransition(
      opacity: anim,
      child: SlideTransition(
        position: Tween(begin: const Offset(0, 0.12), end: Offset.zero).animate(anim),
        child: child,
      ),
    );
  }

  Widget _tile(Section s) {
    final zone = zoneFor(s.name);
    final n = widget.store.locationsIn(s.id).length;
    return Material(
      color: Colors.white,
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(18),
        side: const BorderSide(color: AppTheme.line),
      ),
      clipBehavior: Clip.antiAlias,
      child: InkWell(
        onTap: () => Navigator.push(
            context, MaterialPageRoute(builder: (_) => SectionLocationsScreen(section: s))),
        child: Padding(
          padding: const EdgeInsets.all(14),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Container(
                width: 44,
                height: 44,
                decoration: BoxDecoration(
                  color: zone.color.withValues(alpha: 0.12),
                  borderRadius: BorderRadius.circular(12),
                ),
                child: Icon(zone.icon, color: zone.color),
              ),
              const SizedBox(height: 12),
              Text(s.name,
                  maxLines: 2,
                  overflow: TextOverflow.ellipsis,
                  style: AppTheme.display(21, height: 1.05)),
              const SizedBox(height: 2),
              Text(n == 0 ? 'No places yet' : '$n ${n == 1 ? 'place' : 'places'}',
                  style: const TextStyle(fontSize: 13, color: AppTheme.muted)),
            ],
          ),
        ),
      ),
    );
  }
}

class SectionLocationsScreen extends ConsumerWidget {
  final Section section;
  const SectionLocationsScreen({super.key, required this.section});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final store = ref.watch(campusProvider);
    final locs = store.locationsIn(section.id);
    final zone = zoneFor(section.name);
    return Scaffold(
      body: CustomScrollView(
        slivers: [
          SliverAppBar(
            pinned: true,
            expandedHeight: 170,
            backgroundColor: AppTheme.primary,
            foregroundColor: Colors.white,
            flexibleSpace: FlexibleSpaceBar(
              titlePadding: const EdgeInsetsDirectional.only(start: 56, bottom: 14, end: 16),
              title: Text(section.name, style: AppTheme.display(24, color: Colors.white)),
              background: Stack(
                children: [
                  Positioned(
                    right: -10,
                    bottom: -24,
                    child: Icon(zone.icon, size: 150, color: zone.color.withValues(alpha: 0.35)),
                  ),
                  Positioned(
                    left: 20,
                    bottom: 50,
                    child: Text(
                      '${locs.length} ${locs.length == 1 ? 'place' : 'places'}',
                      style: TextStyle(fontSize: 15, color: Colors.white.withValues(alpha: 0.75)),
                    ),
                  ),
                ],
              ),
            ),
          ),
          if (locs.isEmpty)
            const SliverFillRemaining(
              hasScrollBody: false,
              child: EmptyState(
                icon: Icons.location_off_outlined,
                title: 'No places in this section yet',
                message: 'They appear here as soon as the admin adds them.',
              ),
            )
          else ...[
            const SliverToBoxAdapter(child: SizedBox(height: 12)),
            locationSliver(context, store, locs),
          ],
        ],
      ),
    );
  }
}


