import 'dart:convert';

import 'package:http/http.dart' as http;

import 'store.dart';

/// Thrown with a message that is safe to show to the user.
class GroqException implements Exception {
  final String message;
  GroqException(this.message);
  @override
  String toString() => message;
}

const _url = 'https://api.groq.com/openai/v1/chat/completions';

/// Default model; set GROQ_MODEL in .env to switch without a code change.
const _defaultModel = 'openai/gpt-oss-120b';

String get _model {
  final m = Backend.env('GROQ_MODEL').trim();
  return m.isEmpty ? _defaultModel : m;
}

/// Single entry point for every AI feature (chat, search, route explanation).
Future<String> groqChat(List<Map<String, String>> messages,
    {double temperature = 0.3, bool json = false}) async {
  final key = Backend.env('GROQ_API_KEY');
  if (key.isEmpty) {
    throw GroqException('The assistant is not set up yet. Add GROQ_API_KEY to the .env file and restart the app.');
  }
  try {
    final res = await http
        .post(
          Uri.parse(_url),
          headers: {'Authorization': 'Bearer $key', 'Content-Type': 'application/json'},
          body: jsonEncode({
            'model': _model,
            'temperature': temperature,
            'messages': messages,
            if (json) 'response_format': {'type': 'json_object'},
          }),
        )
        .timeout(const Duration(seconds: 30));
    if (res.statusCode == 401) {
      throw GroqException('The Groq API key was rejected. Check GROQ_API_KEY in .env.');
    }
    if (res.statusCode == 404) {
      throw GroqException('The AI model "$_model" is no longer available on Groq. Set GROQ_MODEL in .env to a current model.');
    }
    if (res.statusCode == 429) {
      throw GroqException('The assistant is getting too many requests. Wait a few seconds and try again.');
    }
    if (res.statusCode != 200) {
      throw GroqException('The assistant is unavailable right now (error ${res.statusCode}).');
    }
    final data = jsonDecode(utf8.decode(res.bodyBytes));
    return (data['choices'][0]['message']['content'] as String).trim();
  } on GroqException {
    rethrow;
  } catch (_) {
    throw GroqException('Could not reach the assistant. Check your internet connection.');
  }
}
