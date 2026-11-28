import 'dart:convert';

import 'package:flutter_riverpod/flutter_riverpod.dart';

import 'groq.dart';
import 'models.dart';
import 'store.dart';

class ChatMessage {
  final bool fromUser;
  final String text;
  final bool isError;
  const ChatMessage(this.fromUser, this.text, {this.isError = false});
}

class AssistantState {
  final List<ChatMessage> messages;
  final bool sending;
  const AssistantState({this.messages = const [], this.sending = false});
}

String _campusData(CampusState c, {bool withIds = false}) {
  final b = StringBuffer();
  for (final s in c.sections) {
    b.writeln('Section: ${s.name}');
    for (final l in c.locationsIn(s.id)) {
      b.writeln('- ${withIds ? '[id=${l.id}] ' : ''}${l.name} | ${l.place}'
          '${l.description.isEmpty ? '' : ' | ${l.description}'}');
    }
  }
  return b.toString();
}

// ---------------------------------------------------------------- chat

final assistantProvider =
    NotifierProvider<AssistantNotifier, AssistantState>(AssistantNotifier.new);

/// Feature 1: campus chat assistant (also receives voice commands).
class AssistantNotifier extends Notifier<AssistantState> {
  @override
  AssistantState build() => const AssistantState(messages: [
        ChatMessage(false,
            'Hi! I\'m the Campus Navigator assistant. Ask me where a room, office or lab is, e.g. "Where is the networks lab?" You can also tap the mic and speak.'),
      ]);

  String _systemPrompt() => 'You are the assistant of the Campus Navigator app. Help students and visitors find places on campus. '
      'Use ONLY the campus data below. Always write location names exactly as listed. '
      'Reply in the language the user used (English or Roman Urdu). Keep answers short (1-3 sentences). '
      'Mention building, floor and room when known. If a place is not in the data, say you cannot find it and suggest the search bar. '
      'Tell the user they can open the location and tap "Start Navigation" for a map route. '
      'Never invent routes or directions; the app calculates routes.\n\nCAMPUS DATA:\n${_campusData(ref.read(campusProvider))}';

  Future<void> send(String text) async {
    final q = text.trim();
    if (q.isEmpty || state.sending) return;
    final history = [...state.messages, ChatMessage(true, q)];
    state = AssistantState(messages: history, sending: true);
    try {
      final recent = history.where((m) => !m.isError).toList();
      final tail = recent.length > 10 ? recent.sublist(recent.length - 10) : recent;
      final reply = await groqChat([
        {'role': 'system', 'content': _systemPrompt()},
        for (final m in tail) {'role': m.fromUser ? 'user' : 'assistant', 'content': m.text},
      ]);
      _reply(reply);
    } on GroqException catch (e) {
      _reply(e.message, error: true);
    }
  }

  void _reply(String text, {bool error = false}) {
    state = AssistantState(messages: [...state.messages, ChatMessage(false, text, isError: error)]);
  }

  void clear() => state = build();
}

// ---------------------------------------------------------- AI search

/// Feature 2: natural-language search ("mujhe computer lab jana hai").
final aiSearchProvider =
    FutureProvider.family<List<CampusLocation>, String>((ref, query) async {
  final campus = ref.read(campusProvider);
  final raw = await groqChat([
    {
      'role': 'system',
      'content': 'You match a campus visitor\'s request to locations. The request may be English or Roman Urdu. '
          'Reply with JSON only: {"ids":["<id>", ...]} listing the ids of the best matching locations, most relevant first, at most 6. '
          'Use only ids from the data. If nothing fits, reply {"ids":[]}.\n\nCAMPUS DATA:\n${_campusData(campus, withIds: true)}',
    },
    {'role': 'user', 'content': query},
  ], temperature: 0, json: true);
  try {
    final ids = ((jsonDecode(raw)['ids'] ?? []) as List).map((e) => e.toString()).toList();
    return [
      for (final id in ids)
        for (final l in campus.locations)
          if (l.id == id) l,
    ];
  } catch (_) {
    return [];
  }
});

// ------------------------------------------------- route explanation

typedef RouteExplainRequest = ({String destination, String place, String steps});

/// Feature 4: explains an already-calculated route in plain language.
/// The AI never calculates the route; it only rephrases the app's steps.
final routeExplanationProvider =
    FutureProvider.family<String, RouteExplainRequest>((ref, req) {
  return groqChat([
    {
      'role': 'system',
      'content': 'You explain walking directions on a university campus in simple, friendly language (3-5 short sentences). '
          'You are given steps already calculated by the app. Rephrase them and mention the destination building, floor and room at the end. '
          'Do NOT add turns, landmarks or distances that are not in the steps.',
    },
    {
      'role': 'user',
      'content': 'Destination: ${req.destination}\nLocation details: ${req.place}\nSteps:\n${req.steps}',
    },
  ]);
});
