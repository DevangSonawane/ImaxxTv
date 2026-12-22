import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';
import 'package:flutter_secure_storage/flutter_secure_storage.dart';
import 'package:video_player/video_player.dart';

import '../catalogue/models.dart';

/// What this device can do with Dolby audio: decode it, or pass it to a TV / soundbar over HDMI.
class AudioCapabilities {
  const AudioCapabilities({this.dolbyDigital = false, this.dolbyDigitalPlus = false, this.dolbyAtmos = false});

  final bool dolbyDigital, dolbyDigitalPlus, dolbyAtmos;

  bool get anyDolby => dolbyDigital || dolbyDigitalPlus || dolbyAtmos;

  static const none = AudioCapabilities();

  /// Android asks its decoders and HDMI output; other platforms report nothing yet.
  static Future<AudioCapabilities> load() async {
    try {
      final m = await const MethodChannel('imaxx/platform').invokeMapMethod<String, bool>('audioCapabilities');
      if (m == null) return none;
      return AudioCapabilities(
        dolbyDigital: m['dolbyDigital'] ?? false,
        dolbyDigitalPlus: m['dolbyDigitalPlus'] ?? false,
        dolbyAtmos: m['dolbyAtmos'] ?? false,
      );
    } catch (_) {
      return none;
    }
  }

  /// "Dolby Atmos, Dolby Digital Plus", or empty.
  String get summary => [
    if (dolbyAtmos) 'Dolby Atmos',
    if (dolbyDigitalPlus) 'Dolby Digital Plus',
    if (dolbyDigital && !dolbyDigitalPlus) 'Dolby Digital',
  ].join(', ');
}

/// The viewer's audio and subtitle choices on this device, applied when a video starts.
/// HLS carries each audio language (and Dolby / stereo versions) as a separate track; the
/// player picks one with [pickAudio]. No DRM is involved: these are plain HLS renditions.
class PlaybackSettings extends ChangeNotifier {
  PlaybackSettings({FlutterSecureStorage? storage}) : _s = storage ?? const FlutterSecureStorage();

  final FlutterSecureStorage _s;

  static const original = 'original';
  static const _kAudio = 'settings.audioLanguage', _kSubs = 'settings.subtitleLanguage', _kDolby = 'settings.dolby';
  static const _kAutoplay = 'settings.autoplayNext', _kQuality = 'settings.downloadQuality';

  /// `quality` of `POST /me/downloads`.
  static const downloadQualities = ['1080p', '720p', '480p'];

  /// A language code, or [original] (the title's own audio).
  String audioLanguage = original;

  /// A language code, or null for subtitles off.
  String? subtitleLanguage;

  /// Prefer Dolby / surround tracks when the title and this device have them; off = always stereo.
  bool dolby = true;

  /// Start the next episode by itself when one ends.
  bool autoplayNext = true;

  /// One of [downloadQualities], or null for the best the plan allows.
  String? downloadQuality;

  AudioCapabilities capabilities = AudioCapabilities.none;

  bool _loaded = false;

  Future<void> load() async {
    if (_loaded) return;
    _loaded = true;
    capabilities = await AudioCapabilities.load();
    try {
      audioLanguage = await _s.read(key: _kAudio) ?? original;
      subtitleLanguage = await _s.read(key: _kSubs);
      dolby = (await _s.read(key: _kDolby)) != 'off';
      downloadQuality = await _s.read(key: _kQuality);
      autoplayNext = (await _s.read(key: _kAutoplay)) != 'off';
    } catch (_) {
      // No keystore (tests, some emulators): the defaults stay.
    }
    notifyListeners();
  }

  Future<void> setAudioLanguage(String code) => _save(() => audioLanguage = code, _kAudio, code);
  Future<void> setSubtitleLanguage(String? code) => _save(() => subtitleLanguage = code, _kSubs, code);
  Future<void> setDolby(bool on) => _save(() => dolby = on, _kDolby, on ? 'auto' : 'off');

  Future<void> setAutoplayNext(bool on) => _save(() => autoplayNext = on, _kAutoplay, on ? 'on' : 'off');

  Future<void> setDownloadQuality(String? q) => _save(() => downloadQuality = q, _kQuality, q);

  Future<void> _save(VoidCallback change, String key, String? value) async {
    change();
    notifyListeners();
    try {
      await (value == null ? _s.delete(key: key) : _s.write(key: key, value: value));
    } catch (_) {}
  }

  /// The audio track to switch to, or null to keep the current one.
  VideoAudioTrack? pickAudio(List<VideoAudioTrack> tracks) => chooseAudio(
    tracks,
    language: audioLanguage == original ? null : audioLanguage,
    dolby: dolby && capabilities.anyDolby,
  );

  /// The subtitles to show when a video starts, or null for none.
  SubtitleTrack? pickSubtitle(List<SubtitleTrack> tracks) => chooseSubtitle(tracks, subtitleLanguage);

  @visibleForTesting
  static VideoAudioTrack? chooseAudio(List<VideoAudioTrack> tracks, {String? language, required bool dolby}) {
    if (tracks.length < 2) return null;
    final current = tracks.where((t) => t.isSelected).firstOrNull ?? tracks.first;
    var pool = language == null
        ? const <VideoAudioTrack>[]
        : tracks.where((t) => sameLanguage(t.language, language)).toList();
    // Original audio, or that language isn't offered: stay in the current track's language.
    if (pool.isEmpty) pool = tracks.where((t) => sameLanguage(t.language, current.language)).toList();
    if (pool.isEmpty) pool = [current];
    int score(VideoAudioTrack t) {
      final surround = isDolby(t) || (t.channelCount ?? 2) > 2;
      return (surround == dolby ? 100 : 0) + (dolby ? (t.channelCount ?? 2) : 0) + (t == current ? 1 : 0);
    }

    final best = pool.reduce((a, b) => score(b) > score(a) ? b : a);
    return best.id == current.id ? null : best;
  }

  @visibleForTesting
  static SubtitleTrack? chooseSubtitle(List<SubtitleTrack> tracks, String? language) {
    if (language == null) return null;
    return tracks.where((t) => sameLanguage(t.languageCode, language)).firstOrNull;
  }

  static bool isDolby(VideoAudioTrack t) {
    final c = (t.codec ?? '').toLowerCase();
    return c.contains('ec-3') || c.contains('eac3') || c.contains('ac-3') || c.contains('ac3') || c.contains('atmos');
  }

  /// "en" matches "en-IN" and "eng" is not attempted: the API sends ISO 639-1 codes.
  static bool sameLanguage(String? a, String? b) {
    if (a == null || b == null) return false;
    String base(String s) => s.toLowerCase().split(RegExp('[-_]')).first;
    return base(a) == base(b);
  }
}

final playbackSettings = PlaybackSettings();
