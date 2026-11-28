import 'dart:convert';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:latlong2/latlong.dart';

import 'groq.dart';
import 'models.dart';
import 'store.dart';
import 'widgets.dart' show currentPositionQuick;

class ChatMessage {
  final bool fromUser;
  final String text;
  final bool isError;

  /// Database ids of the places this answer is about; shown as action cards.
  final List<String> locationIds;
  const ChatMessage(this.fromUser, this.text, {this.isError = false, this.locationIds = const []});
}

class AssistantState {
  final List<ChatMessage> messages;
  final bool sending;
  const AssistantState({this.messages = const [], this.sending = false});
}

String _campusData(CampusState c, {bool withIds = false, Map<String, double>? distances}) {
  final b = StringBuffer();
  for (final s in c.sections) {
    b.writeln('Section: ${s.name}');
    for (final l in c.locationsIn(s.id)) {
      final d = distances?[l.id];
      b.writeln('- ${withIds ? '[id=${l.id}] ' : ''}${l.name} | ${l.place}'
          '${l.description.isEmpty ? '' : ' | ${l.description}'}'
          '${d == null ? '' : ' | ${d.round()} m from the user'}');
    }
  }
  return b.toString();
}

final _nearWords = RegExp(r'\b(nearest|closest|near me|nearby|qareeb|qareebi|paas)\b', caseSensitive: false);

// ---------------------------------------------------------------- chat

final assistantProvider =
    NotifierProvider<AssistantNotifier, AssistantState>(AssistantNotifier.new);

/// AI-powered campus guide: answers from the Supabase campus data only and
/// returns the matching places so the app can offer View / Navigate actions.
class AssistantNotifier extends Notifier<AssistantState> {
  @override
  AssistantState build() => const AssistantState(messages: [
        ChatMessage(false,
            'Hi! I am your campus guide. Ask me where a room, teacher\'s office or lab is, or say "Take me to Computer Lab 2". You can also tap the mic and speak.'),
      ]);

  /// "Nearest X" questions: distances from the user's GPS position,
  /// or from the Main Gate when there is no GPS.
  Future<(Map<String, double>, String)?> _distancesFor(String q) async {
    if (!_nearWords.hasMatch(q)) return null;
    var from = campusGate;
    var label = 'the Main Gate (GPS unavailable)';
    try {
      from = await currentPositionQuick();
      label = 'the user\'s current GPS position';
    } catch (_) {}
    const d = Distance();
    final campus = ref.read(campusProvider);
    return ({for (final l in campus.locations) l.id: d(from, l.position)}, label);
  }

  String _systemPrompt(CampusState campus, (Map<String, double>, String)? near) =>
      'You are the AI campus guide of the Campus Navigator app for $campusName. '
      'Help students and visitors find places. Use ONLY the campus data below; never invent places, rooms or teachers. '
      'Reply in the language the user used (English or Roman Urdu), in 1 to 3 short sentences, '
      'and mention building, floor and room when known. '
      'If the user asks for something the data cannot answer (for example which room is free right now), say so plainly. '
      'Never give turn-by-turn directions; the app calculates routes and offers a Start Navigation button. '
      '${near == null ? '' : 'Distances are measured from ${near.$2}; use them to pick the nearest place. '}'
      'Respond with JSON only: {"reply":"<your answer>","location_ids":["<id>", ...]} '
      'where location_ids lists the ids of the places your reply is about (most relevant first, at most 3, empty if none).'
      '\n\nCAMPUS DATA:\n${_campusData(campus, withIds: true, distances: near?.$1)}';

  Future<void> send(String text) async {
    final q = text.trim();
    if (q.isEmpty || state.sending) return;
    final history = [...state.messages, ChatMessage(true, q)];
    state = AssistantState(messages: history, sending: true);
    try {
      final campus = ref.read(campusProvider);
      final near = await _distancesFor(q);
      final recent = history.where((m) => !m.isError).toList();
      final tail = recent.length > 10 ? recent.sublist(recent.length - 10) : recent;
      final raw = await groqChat([
        {'role': 'system', 'content': _systemPrompt(campus, near)},
        for (final m in tail) {'role': m.fromUser ? 'user' : 'assistant', 'content': m.text},
      ], json: true);

      var reply = raw;
      var ids = <String>[];
      try {
        final data = jsonDecode(raw) as Map<String, dynamic>;
        reply = (data['reply'] ?? '').toString().trim();
        ids = ((data['location_ids'] ?? []) as List)
            .map((e) => e.toString())
            .where((id) => campus.locationById(id) != null) // only real places
            .take(3)
            .toList();
      } catch (_) {
        // Not JSON: show the text as-is, without cards.
      }
      if (reply.isEmpty) reply = 'I could not find that on campus. Try the search bar.';
      state = AssistantState(messages: [...state.messages, ChatMessage(false, reply, locationIds: ids)]);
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
