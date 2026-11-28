import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../assistant.dart';
import '../../mic_button.dart';
import '../../models.dart';
import '../../store.dart';
import '../../theme.dart';
import '../../widgets.dart';
import 'location_details.dart';
import 'navigation_screen.dart';

class AssistantScreen extends ConsumerStatefulWidget {
  const AssistantScreen({super.key});

  @override
  ConsumerState<AssistantScreen> createState() => _AssistantScreenState();
}

class _AssistantScreenState extends ConsumerState<AssistantScreen> {
  final _input = TextEditingController();
  final _scroll = ScrollController();

  static const _suggestions = [
    'Take me to Computer Lab 2',
    'Where is Examination Hall 2?',
    'Where is the nearest lab?',
    'Mujhe cafe jana hai',
  ];

  @override
  void dispose() {
    _input.dispose();
    _scroll.dispose();
    super.dispose();
  }

  void _send([String? text]) {
    final t = text ?? _input.text;
    if (t.trim().isEmpty) return;
    _input.clear();
    ref.read(assistantProvider.notifier).send(t);
  }

  void _toBottom() {
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (_scroll.hasClients) {
        _scroll.animateTo(_scroll.position.maxScrollExtent,
            duration: const Duration(milliseconds: 250), curve: Curves.easeOut);
      }
    });
  }

  @override
  Widget build(BuildContext context) {
    final chat = ref.watch(assistantProvider);
    final campus = ref.watch(campusProvider);
    ref.listen(assistantProvider, (_, _) => _toBottom());

    return Scaffold(
      appBar: AppBar(
        titleSpacing: 0,
        title: const Row(
          children: [
            BrandMark(size: 30),
            SizedBox(width: 10),
            Expanded(child: Text('AI Campus Guide', overflow: TextOverflow.ellipsis)),
          ],
        ),
        actions: [
          IconButton(
            tooltip: 'New chat',
            icon: const Icon(Icons.refresh_rounded),
            onPressed: () => ref.read(assistantProvider.notifier).clear(),
          ),
        ],
      ),
      body: Column(
        children: [
          Expanded(
            child: ListView.builder(
              controller: _scroll,
              padding: const EdgeInsets.fromLTRB(16, 16, 16, 8),
              itemCount: chat.messages.length + (chat.sending ? 1 : 0),
              itemBuilder: (_, i) {
                if (i == chat.messages.length) return const _Typing();
                final m = chat.messages[i];
                final places = [
                  for (final id in m.locationIds)
                    if (campus.locationById(id) != null) campus.locationById(id)!,
                ];
                return _Bubble(message: m, places: places, campus: campus);
              },
            ),
          ),
          if (chat.messages.length <= 1)
            SizedBox(
              height: 46,
              child: ListView(
                scrollDirection: Axis.horizontal,
                padding: const EdgeInsets.symmetric(horizontal: 12),
                children: [
                  for (final s in _suggestions)
                    Padding(
                      padding: const EdgeInsets.only(right: 8),
                      child: ActionChip(label: Text(s), onPressed: () => _send(s)),
                    ),
                ],
              ),
            ),
          Container(
            decoration: const BoxDecoration(
              color: Colors.white,
              border: Border(top: BorderSide(color: AppTheme.line)),
            ),
            child: SafeArea(
              top: false,
              child: Padding(
                padding: const EdgeInsets.fromLTRB(12, 8, 8, 8),
                child: Row(
                  children: [
                    Expanded(
                      child: TextField(
                        controller: _input,
                        textInputAction: TextInputAction.send,
                        onSubmitted: (_) => _send(),
                        minLines: 1,
                        maxLines: 4,
                        decoration: const InputDecoration(
                          hintText: 'Ask about a room, teacher or lab',
                          contentPadding: EdgeInsets.symmetric(horizontal: 16, vertical: 12),
                        ),
                      ),
                    ),
                    MicButton(onText: _send),
                    IconButton.filled(
                      style: IconButton.styleFrom(
                        backgroundColor: AppTheme.accent,
                        foregroundColor: AppTheme.primary,
                      ),
                      tooltip: 'Send',
                      onPressed: chat.sending ? null : _send,
                      icon: const Icon(Icons.send_rounded),
                    ),
                  ],
                ),
              ),
            ),
          ),
        ],
      ),
    );
  }
}

class _Bubble extends StatelessWidget {
  final ChatMessage message;
  final List<CampusLocation> places;
  final CampusState campus;
  const _Bubble({required this.message, required this.places, required this.campus});

  @override
  Widget build(BuildContext context) {
    final m = message;
    final maxW = MediaQuery.of(context).size.width * 0.82;
    return Padding(
      padding: const EdgeInsets.only(bottom: 12),
      child: Column(
        crossAxisAlignment: m.fromUser ? CrossAxisAlignment.end : CrossAxisAlignment.start,
        children: [
          Container(
            constraints: BoxConstraints(maxWidth: maxW),
            padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 11),
            decoration: BoxDecoration(
              color: m.fromUser
                  ? AppTheme.primary
                  : (m.isError ? const Color(0xFFFDECEC) : Colors.white),
              borderRadius: BorderRadius.only(
                topLeft: const Radius.circular(18),
                topRight: const Radius.circular(18),
                bottomLeft: Radius.circular(m.fromUser ? 18 : 4),
                bottomRight: Radius.circular(m.fromUser ? 4 : 18),
              ),
              border: m.fromUser ? null : Border.all(color: m.isError ? const Color(0xFFF5B5B5) : AppTheme.line),
            ),
            child: Text(m.text,
                style: TextStyle(
                  fontSize: 15.5,
                  height: 1.4,
                  color: m.fromUser ? Colors.white : (m.isError ? const Color(0xFF9B1C1C) : AppTheme.ink),
                )),
          ),
          for (final l in places)
            Padding(
              padding: const EdgeInsets.only(top: 8),
              child: ConstrainedBox(
                constraints: BoxConstraints(maxWidth: maxW),
                child: _PlaceCard(location: l, sectionName: campus.sectionById(l.sectionId)?.name),
              ),
            ),
        ],
      ),
    );
  }
}

/// "I found Computer Lab 2" turned into something you can act on.
class _PlaceCard extends StatelessWidget {
  final CampusLocation location;
  final String? sectionName;
  const _PlaceCard({required this.location, required this.sectionName});

  @override
  Widget build(BuildContext context) {
    final zone = zoneFor(sectionName ?? '');
    return Container(
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(16),
        border: Border.all(color: AppTheme.line),
      ),
      padding: const EdgeInsets.all(12),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Row(
            children: [
              ZoneTile(color: zone.color, code: plateCode(location), size: 48),
              const SizedBox(width: 12),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(location.name, style: const TextStyle(fontSize: 16, fontWeight: FontWeight.w700)),
                    Text(location.place, style: const TextStyle(fontSize: 13.5, color: AppTheme.muted)),
                  ],
                ),
              ),
            ],
          ),
          const SizedBox(height: 10),
          Row(
            children: [
              Expanded(
                child: OutlinedButton(
                  style: OutlinedButton.styleFrom(minimumSize: const Size(0, 42)),
                  onPressed: () => Navigator.push(context,
                      MaterialPageRoute(builder: (_) => LocationDetailsScreen(location: location))),
                  child: const Text('View Location'),
                ),
              ),
              const SizedBox(width: 8),
              Expanded(
                child: FilledButton.icon(
                  style: FilledButton.styleFrom(
                    minimumSize: const Size(0, 42),
                    backgroundColor: AppTheme.accent,
                    foregroundColor: AppTheme.primary,
                  ),
                  onPressed: () => Navigator.push(context,
                      MaterialPageRoute(builder: (_) => NavigationScreen(destination: location))),
                  icon: const Icon(Icons.navigation_rounded, size: 18),
                  label: const Text('Navigate', style: TextStyle(fontWeight: FontWeight.w700)),
                ),
              ),
            ],
          ),
        ],
      ),
    );
  }
}

/// Three dots that pulse while the guide is answering.
class _Typing extends StatefulWidget {
  const _Typing();

  @override
  State<_Typing> createState() => _TypingState();
}

class _TypingState extends State<_Typing> with SingleTickerProviderStateMixin {
  late final AnimationController _c =
      AnimationController(vsync: this, duration: const Duration(milliseconds: 900))..repeat();

  @override
  void dispose() {
    _c.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => Align(
        alignment: Alignment.centerLeft,
        child: Container(
          padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 14),
          decoration: BoxDecoration(
            color: Colors.white,
            borderRadius: BorderRadius.circular(18),
            border: Border.all(color: AppTheme.line),
          ),
          child: AnimatedBuilder(
            animation: _c,
            builder: (_, _) => Row(
              mainAxisSize: MainAxisSize.min,
              children: [
                for (var i = 0; i < 3; i++)
                  Padding(
                    padding: const EdgeInsets.symmetric(horizontal: 3),
                    child: Opacity(
                      opacity: 0.3 + 0.7 * (((_c.value * 3 - i) % 3) < 1 ? 1 : 0),
                      child: const CircleAvatar(radius: 4, backgroundColor: AppTheme.muted),
                    ),
                  ),
              ],
            ),
          ),
        ),
      );
}
