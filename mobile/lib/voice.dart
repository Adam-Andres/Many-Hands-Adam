import 'package:flutter/material.dart';
import 'package:speech_to_text/speech_to_text.dart';

/// One speech recognizer for the whole app (the platform only allows one at a time).
class Voice {
  Voice._();
  static final speech = SpeechToText();
  static bool? _ready;
  static String? lastError;

  static Future<bool> ensureReady() async {
    if (_ready == true) return true;
    _ready = await speech.initialize(onError: (e) => lastError = e.errorMsg);
    return _ready!;
  }
}

/// A mic button that types what you say into [controller].
/// Speech is added after whatever was already in the field.
class VoiceButton extends StatefulWidget {
  final TextEditingController controller;
  final ListenMode mode;
  /// Called once the person stops talking, with the final text (e.g. to run a search).
  final ValueChanged<String>? onDone;
  const VoiceButton({super.key, required this.controller, this.mode = ListenMode.dictation, this.onDone});

  @override
  State<VoiceButton> createState() => _VoiceButtonState();
}

class _VoiceButtonState extends State<VoiceButton> {
  bool _listening = false;
  String _before = '';

  Future<void> _toggle() async {
    if (_listening) {
      await Voice.speech.stop();
      if (mounted) setState(() => _listening = false);
      return;
    }
    final ok = await Voice.ensureReady();
    if (!mounted) return;
    if (!ok) {
      ScaffoldMessenger.of(context).showSnackBar(const SnackBar(
          content: Text('Voice input is not available. Check that the app may use the microphone and speech recognition.')));
      return;
    }
    _before = widget.controller.text.trim();
    setState(() => _listening = true);
    await Voice.speech.listen(
      listenOptions: SpeechListenOptions(listenMode: widget.mode, partialResults: true, cancelOnError: true),
      onResult: (r) {
        final spoken = r.recognizedWords;
        final text = _before.isEmpty ? spoken : '$_before $spoken';
        widget.controller.value = TextEditingValue(text: text, selection: TextSelection.collapsed(offset: text.length));
        if (r.finalResult) {
          if (mounted) setState(() => _listening = false);
          widget.onDone?.call(text);
        }
      },
    );
    // Speech ends on its own after a pause; keep the icon in sync.
    Voice.speech.statusListener = (s) {
      if ((s == 'done' || s == 'notListening') && mounted && _listening) setState(() => _listening = false);
    };
  }

  @override
  void dispose() {
    if (_listening) Voice.speech.stop();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final cs = Theme.of(context).colorScheme;
    return IconButton(
      tooltip: _listening ? 'Stop listening' : 'Speak',
      onPressed: _toggle,
      icon: Icon(_listening ? Icons.stop_circle : Icons.mic, color: _listening ? cs.error : null),
    );
  }
}
