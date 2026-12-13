import 'dart:js_interop';
import 'dart:js_interop_unsafe';

bool _isAudioPlaying = false;
JSObject? _bridge;

/// Installs the stable callback consumed by `web/flutter_bootstrap.js`.
void register() {
  if (_bridge != null) return;

  final bridge = JSObject();
  bridge['isAudioPlaying'] = _readAudioPlaying.toJS;
  globalContext['firdawsWebUpdateAudioBridge'] = bridge;
  _bridge = bridge;
}

/// Publishes the audio provider's current effective playback state.
void setAudioPlaying(bool isPlaying) {
  _isAudioPlaying = isPlaying;
  register();
}

JSBoolean _readAudioPlaying() => _isAudioPlaying.toJS;
