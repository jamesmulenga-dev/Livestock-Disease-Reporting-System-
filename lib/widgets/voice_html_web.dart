import 'dart:js_interop';

import 'package:web/web.dart' as web;

/// Plays a stored voice note with the browser's own <audio> element.
/// Unlike audioplayers on web, this makes a plain request, so it works
/// without CORS being configured on the Storage bucket.
class HtmlAudio {
  static const bool available = true;
  final web.HTMLAudioElement _a = web.HTMLAudioElement();

  HtmlAudio(String url, {required void Function() onChange}) {
    _a.src = url;
    _a.preload = 'metadata';
    for (final ev in ['play', 'pause', 'ended', 'timeupdate', 'loadedmetadata']) {
      _a.addEventListener(ev, ((web.Event e) => onChange()).toJS);
    }
  }

  bool get playing => !_a.paused && !_a.ended;
  double get position => _a.currentTime;
  double get duration => _a.duration.isFinite ? _a.duration : 0;

  Future<void> toggle() async {
    if (_a.paused) {
      await _a.play().toDart;
    } else {
      _a.pause();
    }
  }

  void dispose() {
    _a.pause();
    _a.src = '';
  }
}