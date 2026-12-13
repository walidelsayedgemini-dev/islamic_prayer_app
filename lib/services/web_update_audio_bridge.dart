import 'web_update_audio_bridge_stub.dart'
    if (dart.library.js_interop) 'web_update_audio_bridge_web.dart' as platform;

/// Bridge used by the web update notice to avoid silently interrupting audio.
///
/// The audio provider should call [setAudioPlaying] whenever its effective
/// playback state changes. The bridge is intentionally a no-op off the web.
/// On web, [register] publishes this exact JavaScript API:
///
/// `window.firdawsWebUpdateAudioBridge.isAudioPlaying(): boolean`
///
/// [setAudioPlaying] and [register] are synchronous and safe to call more than
/// once. This file does not subscribe to, or control, the audio player.
abstract final class WebUpdateAudioBridge {
  /// Registers the web callback. Safe to call before the first state update.
  static void register() => platform.register();

  /// Publishes the current effective audio playback state to JavaScript.
  static void setAudioPlaying(bool isPlaying) =>
      platform.setAudioPlaying(isPlaying);
}
