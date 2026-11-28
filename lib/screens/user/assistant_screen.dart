import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../assistant.dart';
import '../../mic_button.dart';
import '../../store.dart';
import '../../theme.dart';
import 'location_details.dart';

class AssistantScreen extends ConsumerStatefulWidget {
  const AssistantScreen({super.key});

  @override
  ConsumerState<AssistantScreen> createState() => _AssistantScreenState();
}

class _AssistantScreenState extends ConsumerState<AssistantScreen> {
  final _input = TextEditingController();
  final _scroll = ScrollController();

  static const _suggestions = ['Where is the library?', 'Find the exam hall', 'Which labs are there?'];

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

  @override
  Widget build(BuildContext context) {
    final chat = ref.watch(assistantProvider);
    final campus = ref.watch(campusProvider);

    ref.listen(assistantProvider, (_, _) {
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (_scroll.hasClients) {
          _scroll.animateTo(_scroll.position.maxScrollExtent,
              duration: const Duration(milliseconds: 250), curve: Curves.easeOut);
        }
      });
    });

    return Scaffold(
      appBar: AppBar(
        title: const Text('AI Assistant'),
        actions: [
          IconButton(
            tooltip: 'New chat',
            icon: const Icon(Icons.refresh),
            onPressed: () => ref.read(assistantProvider.notifier).clear(),
          ),
        ],
      ),
      body: Column(
        children: [
          Expanded(
            child: ListView.builder(
              controller: _scroll,
              padding: const EdgeInsets.all(16),
              itemCount: chat.messages.length + (chat.sending ? 1 : 0),
              itemBuilder: (_, i) {
                if (i == chat.messages.length) {
                  return const Align(
                    alignment: Alignment.centerLeft,
                    child: Padding(
                      padding: EdgeInsets.all(8),
                      child: SizedBox(
                          height: 20, width: 20, child: CircularProgressIndicator(strokeWidth: 2)),
                    ),
                  );
                }
                final m = chat.messages[i];
                // Locations named in an assistant reply become tappable chips.
                final mentioned = m.fromUser || m.isError
                    ? const []
                    : campus.locations
                        .where((l) => m.text.toLowerCase().contains(l.name.toLowerCase()))
                        .toList();
                return Column(
                  crossAxisAlignment:
                      m.fromUser ? CrossAxisAlignment.end : CrossAxisAlignment.start,
                  children: [
                    Container(
                      margin: const EdgeInsets.only(bottom: 6),
                      padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 10),
                      constraints:
                          BoxConstraints(maxWidth: MediaQuery.of(context).size.width * 0.8),
                      decoration: BoxDecoration(
                        color: m.fromUser
                            ? AppTheme.primary
                            : (m.isError ? Colors.red.shade50 : Colors.white),
                        borderRadius: BorderRadius.circular(16),
                        border: m.isError ? Border.all(color: Colors.red.shade200) : null,
                      ),
                      child: Text(m.text,
                          style: TextStyle(
                              fontSize: 15,
                              color: m.fromUser
                                  ? Colors.white
                                  : (m.isError ? Colors.red.shade900 : Colors.black87))),
                    ),
                    if (mentioned.isNotEmpty)
                      Padding(
                        padding: const EdgeInsets.only(bottom: 10),
                        child: Wrap(
                          spacing: 8,
                          children: [
                            for (final l in mentioned)
                              ActionChip(
                                avatar: const Icon(Icons.place, size: 18),
                                label: Text(l.name),
                                onPressed: () => Navigator.push(
                                    context,
                                    MaterialPageRoute(
                                        builder: (_) => LocationDetailsScreen(location: l))),
                              ),
                          ],
                        ),
                      ),
                  ],
                );
              },
            ),
          ),
          if (chat.messages.length <= 1)
            SizedBox(
              height: 44,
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
          SafeArea(
            child: Padding(
              padding: const EdgeInsets.fromLTRB(12, 8, 12, 8),
              child: Row(
                children: [
                  Expanded(
                    child: TextField(
                      controller: _input,
                      textInputAction: TextInputAction.send,
                      onSubmitted: (_) => _send(),
                      decoration: const InputDecoration(
                        hintText: 'Ask about a room, office or lab',
                        contentPadding: EdgeInsets.symmetric(horizontal: 16, vertical: 12),
                      ),
                    ),
                  ),
                  MicButton(onText: _send),
                  IconButton.filled(
                    onPressed: chat.sending ? null : _send,
                    icon: const Icon(Icons.send),
                  ),
                ],
              ),
            ),
          ),
        ],
      ),
    );
  }
}
