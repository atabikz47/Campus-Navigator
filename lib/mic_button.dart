import 'package:flutter/material.dart';
import 'package:speech_to_text/speech_to_text.dart';

import 'widgets.dart';

/// Feature 3: tap, speak, and receive the recognised text via [onText].
class MicButton extends StatefulWidget {
  final ValueChanged<String> onText;
  const MicButton({super.key, required this.onText});

  @override
  State<MicButton> createState() => _MicButtonState();
}

class _MicButtonState extends State<MicButton> {
  final _speech = SpeechToText();
  bool _ready = false;
  bool _listening = false;

  @override
  void dispose() {
    _speech.cancel();
    super.dispose();
  }

  Future<void> _toggle() async {
    if (_listening) {
      await _speech.stop();
      if (mounted) setState(() => _listening = false);
      return;
    }
    if (!_ready) {
      try {
        _ready = await _speech.initialize(
          onStatus: (s) {
            if ((s == 'done' || s == 'notListening') && mounted) {
              setState(() => _listening = false);
            }
          },
          onError: (_) {
            if (mounted) setState(() => _listening = false);
          },
        );
      } catch (_) {
        _ready = false;
      }
    }
    if (!_ready) {
      if (mounted) toast(context, 'Voice input is not available. Check the microphone permission.');
      return;
    }
    setState(() => _listening = true);
    await _speech.listen(
      onResult: (r) {
        if (r.finalResult && r.recognizedWords.trim().isNotEmpty) {
          widget.onText(r.recognizedWords);
        }
      },
      listenOptions: SpeechListenOptions(
        listenFor: const Duration(seconds: 12),
        pauseFor: const Duration(seconds: 3),
      ),
    );
  }

  @override
  Widget build(BuildContext context) => IconButton(
        tooltip: _listening ? 'Stop listening' : 'Speak',
        onPressed: _toggle,
        icon: Icon(_listening ? Icons.mic : Icons.mic_none,
            color: _listening ? Colors.red : null),
      );
}
