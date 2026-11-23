import 'dart:async';
import 'dart:typed_data';

import 'package:audioplayers/audioplayers.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:image_picker/image_picker.dart' show XFile;
import 'package:path_provider/path_provider.dart';
import 'package:record/record.dart';

import 'voice_html_stub.dart' if (dart.library.js_interop) 'voice_html_web.dart';

const _blue = Color(0xFF1F4E79);

/// A recorded voice note, ready to upload.
typedef VoiceNote = ({Uint8List bytes, String mime, String ext, int seconds});

String _fmt(int s) => '${(s ~/ 60)}:${(s % 60).toString().padLeft(2, '0')}';

/// Record up to [maxSeconds] seconds, listen back, delete and re-record.
class VoiceRecorder extends StatefulWidget {
  final ValueChanged<VoiceNote?> onChanged;
  final int maxSeconds;
  const VoiceRecorder({super.key, required this.onChanged, this.maxSeconds = 60});

  @override
  State<VoiceRecorder> createState() => _VoiceRecorderState();
}

class _VoiceRecorderState extends State<VoiceRecorder> {
  final AudioRecorder _rec = AudioRecorder();
  Timer? _timer;
  bool _recording = false;
  int _elapsed = 0;
  VoiceNote? _note;
  AudioEncoder _enc = AudioEncoder.aacLc;

  @override
  void dispose() {
    _timer?.cancel();
    _rec.dispose();
    super.dispose();
  }

  void _msg(String m) {
    if (!mounted) return;
    ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(m)));
  }

  Future<void> _start() async {
    try {
      if (!await _rec.hasPermission()) {
        _msg('Microphone permission is needed to record a voice note.');
        return;
      }
      var path = '';
      if (!kIsWeb) {
        final dir = await getTemporaryDirectory();
        path = '${dir.path}/vn_${DateTime.now().millisecondsSinceEpoch}.m4a';
      }
      // AAC (m4a) plays on every phone and browser, so use it whenever the
      // browser can record it. Only fall back to Opus (WebM) when it cannot.
      _enc = AudioEncoder.aacLc;
      if (kIsWeb && !await _rec.isEncoderSupported(AudioEncoder.aacLc)) {
        _enc = AudioEncoder.opus;
      }
      await _rec.start(RecordConfig(encoder: _enc), path: path);
      setState(() {
        _recording = true;
        _elapsed = 0;
      });
      _timer = Timer.periodic(const Duration(seconds: 1), (t) {
        setState(() => _elapsed++);
        if (_elapsed >= widget.maxSeconds) _stop();
      });
    } catch (e) {
      _msg('Could not start recording: $e');
    }
  }

  Future<void> _stop() async {
    _timer?.cancel();
    try {
      final p = await _rec.stop();
      final secs = _elapsed;
      setState(() => _recording = false);
      if (p == null) return;
      final bytes = await XFile(p).readAsBytes();
      final note = (
        bytes: bytes,
        mime: _enc == AudioEncoder.opus ? 'audio/webm' : 'audio/mp4',
        ext: _enc == AudioEncoder.opus ? 'webm' : 'm4a',
        seconds: secs,
      );
      setState(() => _note = note);
      widget.onChanged(note);
    } catch (e) {
      setState(() => _recording = false);
      _msg('Could not save the recording: $e');
    }
  }

  void _delete() {
    setState(() => _note = null);
    widget.onChanged(null);
  }

  @override
  Widget build(BuildContext context) {
    if (_recording) {
      return Row(children: [
        const Icon(Icons.fiber_manual_record, color: Colors.red, size: 18),
        const SizedBox(width: 8),
        Text('Recording  ${_fmt(_elapsed)} / ${_fmt(widget.maxSeconds)}'),
        const Spacer(),
        FilledButton.icon(
          onPressed: _stop,
          style: FilledButton.styleFrom(backgroundColor: Colors.red),
          icon: const Icon(Icons.stop),
          label: const Text('Stop'),
        ),
      ]);
    }
    if (_note != null) {
      return Row(children: [
        Expanded(child: VoicePlayer(bytes: _note!.bytes, mime: _note!.mime)),
        IconButton(
          icon: const Icon(Icons.delete_outline, color: Colors.red),
          tooltip: 'Delete and re-record',
          onPressed: _delete,
        ),
      ]);
    }
    return OutlinedButton.icon(
      onPressed: _start,
      icon: const Icon(Icons.mic, color: _blue),
      label: const Text('Record voice note'),
    );
  }
}

/// Play a voice note from a link (officers) or from recorded bytes (preview).
class VoicePlayer extends StatefulWidget {
  final String? url;
  final Uint8List? bytes;
  final String mime;
  const VoicePlayer({super.key, this.url, this.bytes, this.mime = 'audio/mp4'});

  @override
  State<VoicePlayer> createState() => _VoicePlayerState();
}

class _VoicePlayerState extends State<VoicePlayer> {
  final AudioPlayer _p = AudioPlayer();
  bool _playing = false;
  Duration _pos = Duration.zero;
  Duration _dur = Duration.zero;
  final List<StreamSubscription> _subs = [];
  HtmlAudio? _h; // browser player for stored notes on web

  @override
  void initState() {
    super.initState();
    if (widget.url != null && HtmlAudio.available) {
      _h = HtmlAudio(widget.url!, onChange: () {
        if (mounted) setState(() {});
      });
    }
    _subs.add(_p.onPlayerStateChanged.listen((s) {
      if (mounted) setState(() => _playing = s == PlayerState.playing);
    }));
    _subs.add(_p.onPositionChanged.listen((d) {
      if (mounted) setState(() => _pos = d);
    }));
    _subs.add(_p.onDurationChanged.listen((d) {
      if (mounted) setState(() => _dur = d);
    }));
    _subs.add(_p.onPlayerComplete.listen((_) {
      if (mounted) setState(() => _pos = Duration.zero);
    }));
  }

  @override
  void dispose() {
    for (final s in _subs) {
      s.cancel();
    }
    _h?.dispose();
    _p.dispose();
    super.dispose();
  }

  Future<void> _toggle() async {
    try {
      if (_h != null) {
        await _h!.toggle();
      } else if (_playing) {
        await _p.pause();
      } else if (_pos > Duration.zero) {
        await _p.resume();
      } else {
        await _p.play(widget.bytes != null
            ? BytesSource(widget.bytes!, mimeType: widget.mime)
            : UrlSource(widget.url!));
      }
    } catch (e) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text('Could not play the voice note: $e')),
        );
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    if (_h != null) {
      final d = _h!.duration;
      return Row(children: [
        IconButton(
          icon: Icon(_h!.playing ? Icons.pause_circle : Icons.play_circle,
              color: _blue, size: 34),
          onPressed: _toggle,
        ),
        Expanded(
          child: LinearProgressIndicator(
            value: d > 0 ? (_h!.position / d).clamp(0.0, 1.0) : (_h!.playing ? null : 0.0),
            minHeight: 4,
          ),
        ),
        const SizedBox(width: 8),
        Text(_fmt(_h!.position.floor()), style: const TextStyle(fontSize: 12)),
      ]);
    }
    final total = _dur.inMilliseconds == 0 ? 1 : _dur.inMilliseconds;
    return Row(children: [
      IconButton(
        icon: Icon(_playing ? Icons.pause_circle : Icons.play_circle,
            color: _blue, size: 34),
        onPressed: _toggle,
      ),
      Expanded(
        child: LinearProgressIndicator(
          value: (_pos.inMilliseconds / total).clamp(0.0, 1.0),
          minHeight: 4,
        ),
      ),
      const SizedBox(width: 8),
      Text(_fmt(_dur.inSeconds > 0 ? _dur.inSeconds : _pos.inSeconds),
          style: const TextStyle(fontSize: 12)),
    ]);
  }
}