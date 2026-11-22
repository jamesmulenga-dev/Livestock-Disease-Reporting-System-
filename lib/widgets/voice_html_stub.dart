/// Non-web placeholder. Android/iOS use the audioplayers package instead.
class HtmlAudio {
  static const bool available = false;
  HtmlAudio(String url, {required void Function() onChange});
  bool get playing => false;
  double get position => 0;
  double get duration => 0;
  Future<void> toggle() async {}
  void dispose() {}
}