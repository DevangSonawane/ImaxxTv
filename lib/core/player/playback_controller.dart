import 'dart:async';
import 'dart:convert';

import 'package:flutter/foundation.dart';
import 'package:http/http.dart' as http;
import 'package:video_player/video_player.dart';

import '../api/api_client.dart';
import '../catalogue/catalogue_repository.dart';
import '../settings/playback_settings.dart';
import 'video_source.dart';

/// Player state shared by the phone and big-screen players: starts at the resume
/// point, reports progress, keeps the playback session alive, gets a new link once
/// when the signed one expired, and switches subtitles / audio. Screens only render.
class PlaybackController extends ChangeNotifier {
  PlaybackController(this._source) {
    _open(_source, _source.startAt);
  }

  PlaySource _source;
  PlaySource get source => _source;

  late VideoPlayerController _video;
  VideoPlayerController get video => _video;
  VideoPlayerValue get value => _video.value;

  ProgressReporter? _progress;
  PlaybackSession? _session;
  bool _disposed = false, _recovering = false;
  DateTime? _recoveredAt;

  /// Set when the video can't be played.
  String? error;

  List<VideoAudioTrack> audioTracks = const [];
  SubtitleTrack? subtitle;

  /// The App Settings choices are applied once; after that the viewer's picks in the player stay
  /// (also across a link reload).
  bool _applied = false;

  bool get hasTrackOptions => _source.subtitles.isNotEmpty || audioTracks.length > 1;
  bool get atEnd => value.isInitialized && value.duration > Duration.zero && value.position >= value.duration;

  Future<void> _open(PlaySource s, Duration? at) async {
    _source = s;
    final v = _video = videoControllerFor(s);
    _progress = catalogue.progressReporter(s.progress);
    _session = catalogue.playbackSession(s);
    v.addListener(_tick);
    try {
      await v.initialize();
      if (_disposed || v != _video) return;
      if (at != null && at > Duration.zero && at < v.value.duration) await v.seekTo(at);
      await v.play();
      final first = !_applied;
      _applied = true;
      if (first) subtitle = playbackSettings.pickSubtitle(s.subtitles);
      if (subtitle != null) await selectSubtitle(subtitle);
      if (!_disposed && v.isAudioTrackSupportAvailable()) {
        audioTracks = await v.getAudioTracks();
        final preferred = first ? playbackSettings.pickAudio(audioTracks) : null;
        if (preferred != null && !_disposed) await selectAudio(preferred);
        _notify();
      }
    } catch (_) {
      if (v == _video && !v.value.isInitialized) await _recover();
    }
  }

  void _tick() {
    if (_disposed) return;
    if (value.hasError) {
      _recover();
    } else {
      _progress?.update(value.position, value.duration, playing: value.isPlaying);
    }
    _notify();
  }

  void _notify() {
    if (!_disposed) notifyListeners();
  }

  /// The players don't expose the HTTP status, so any failure gets one new link
  /// (at most once a minute) before the error is shown.
  Future<void> _recover() async {
    if (_recovering || _disposed || error != null) return;
    final recent = _recoveredAt != null && DateTime.now().difference(_recoveredAt!) < const Duration(minutes: 1);
    final reload = _source.reload;
    if (reload == null || recent) {
      error = 'This video could not be played.';
      return _notify();
    }
    _recovering = true;
    _recoveredAt = DateTime.now();
    final old = _video;
    final at = old.value.position > Duration.zero ? old.value.position : _source.startAt;
    old.removeListener(_tick);
    _session?.close();
    _session = null;
    _progress = null;
    try {
      final next = await reload();
      if (_disposed) return catalogue.discard(next);
      if (next == null) {
        error = 'This video could not be played.';
      } else {
        unawaited(_open(next, at));
        _notify();
        await old.dispose();
      }
    } on ApiException catch (e) {
      error = e.message;
    } finally {
      _recovering = false;
      _notify();
    }
  }

  void togglePlay() {
    if (value.isPlaying) {
      _video.pause();
    } else {
      if (atEnd) _video.seekTo(Duration.zero);
      _video.play();
    }
  }

  void skip(int seconds) {
    final d = value.duration;
    var to = value.position + Duration(seconds: seconds);
    if (to < Duration.zero) to = Duration.zero;
    if (to > d) to = d;
    _video.seekTo(to).then((_) => _progress?.seeked());
  }

  /// Shows [track] (its WebVTT file), or none. The video plugin doesn't draw the
  /// subtitles inside the HLS manifest, so the screens draw `value.caption`.
  Future<void> selectSubtitle(SubtitleTrack? track) async {
    subtitle = track;
    _notify();
    await _video.setClosedCaptionFile(track == null ? null : _loadVtt(track.url));
    _notify();
  }

  static Future<ClosedCaptionFile> _loadVtt(String url) async {
    try {
      final r = await http.get(Uri.parse(url)).timeout(const Duration(seconds: 15));
      return WebVTTCaptionFile(r.statusCode == 200 ? utf8.decode(r.bodyBytes) : 'WEBVTT\n');
    } catch (_) {
      return WebVTTCaptionFile('WEBVTT\n');
    }
  }

  Future<void> selectAudio(VideoAudioTrack track) async {
    await _video.selectAudioTrack(track.id);
    audioTracks = await _video.getAudioTracks();
    _notify();
  }

  static String audioLabel(VideoAudioTrack t, int index) {
    final label = t.label;
    final name = label != null && label.isNotEmpty ? label : (t.language ?? 'Audio ${index + 1}');
    if (PlaybackSettings.isDolby(t)) return '$name · Dolby';
    final ch = t.channelCount ?? 2;
    return ch > 2 ? '$name · ${ch == 6 ? '5.1' : ch == 8 ? '7.1' : '$ch ch'}' : name;
  }

  @override
  void dispose() {
    _disposed = true;
    _video.removeListener(_tick);
    _progress?.close().whenComplete(() => catalogue.watched.value++);
    _session?.close();
    _video.dispose();
    super.dispose();
  }
}
