import 'dart:async';
import 'dart:convert';

import 'package:flutter/foundation.dart';
import 'package:http/http.dart' as http;
import 'package:video_player/video_player.dart';

import '../api/api_client.dart';
import '../app/app_status.dart';
import '../catalogue/catalogue_repository.dart';
import '../downloads/downloads.dart';
import '../settings/playback_settings.dart';
import 'video_source.dart';

/// Player state shared by the phone and big-screen players: starts at the resume
/// point, reports progress, keeps the playback session alive (a new one when the server
/// ended it), gets a new link when the signed one expired, skips the intro, goes on to the
/// next episode, and switches subtitles / audio. Screens only render.
class PlaybackController extends ChangeNotifier {
  PlaybackController(this._source) {
    appStatus.addListener(_onStatus);
    _open(_source, _source.startAt);
  }

  /// Nothing goes on playing behind the maintenance or update screen.
  void _onStatus() {
    if ((appStatus.maintenance != null || appStatus.mustUpdate) && value.isPlaying) _video.pause();
  }

  PlaySource _source;
  PlaySource get source => _source;

  late VideoPlayerController _video;
  VideoPlayerController get video => _video;
  VideoPlayerValue get value => _video.value;

  ProgressReporter? _progress;
  PlaybackSession? _session;
  bool _disposed = false, _recovering = false;
  DateTime? _recoveredAt, _linkExpiresAt;
  Timer? _sessionRetry;
  double _speed = 1, _volume = 1;

  /// A failed player forgets where it was.
  Duration _lastPosition = Duration.zero;
  bool _switching = false, _ended = false;

  /// Set when the video can't be played.
  String? error;

  /// The API's reason for [error]: `409 SCREEN_LIMIT_REACHED` and `402 PAYMENT_REQUIRED`
  /// have their own screens.
  ApiException? problem;

  List<VideoAudioTrack> audioTracks = const [];
  SubtitleTrack? subtitle;

  /// The App Settings choices are applied once; after that the viewer's picks in the player stay
  /// (also across a link reload).
  bool _applied = false;

  bool get hasTrackOptions => _source.subtitles.isNotEmpty || audioTracks.length > 1;

  /// The video can be left with "Next episode" (credits, or the last 20 s without markers).
  bool get canPlayNext {
    if (_source.next == null || _switching || !value.isInitialized) return false;
    final credits = _source.info?.markers;
    if (atEnd || (credits?.inCredits(value.position.inSeconds) ?? false)) return true;
    if (credits?.creditsStart != null && credits!.creditsStart! > 0) return false;
    return value.duration > const Duration(minutes: 2) &&
        value.duration - value.position <= const Duration(seconds: 20);
  }

  bool get canSkipIntro => value.isInitialized && (_source.info?.markers.inIntro(value.position.inSeconds) ?? false);

  bool get atEnd => value.isInitialized && value.duration > Duration.zero && value.position >= value.duration;

  Future<void> _open(PlaySource s, Duration? at) async {
    _source = s;
    final v = _video = videoControllerFor(s);
    _progress = s.localId != null ? downloads.progressReporter(s.localId!) : catalogue.progressReporter(s.progress);
    _session = catalogue.playbackSession(s, onEnded: _renewSession);
    _linkExpiresAt = s.info?.expiresAt;
    _ended = false;
    v.addListener(_tick);
    try {
      await v.initialize();
      if (_disposed || v != _video) return;
      if (at != null && at > Duration.zero && at < v.value.duration) await v.seekTo(at);
      if (_volume != 1) await v.setVolume(_volume);
      if (_speed != 1) await v.setPlaybackSpeed(_speed);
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
      if (value.position > Duration.zero) _lastPosition = value.position;
      _progress?.update(value.position, value.duration, playing: value.isPlaying);
      if (atEnd && !value.isPlaying && !_ended) {
        _ended = true;
        if (_source.next != null && playbackSettings.autoplayNext) unawaited(playNext());
      } else if (!atEnd) {
        _ended = false;
      }
    }
    _notify();
  }

  void _notify() {
    if (!_disposed) notifyListeners();
  }

  /// The players don't expose the HTTP status, so any failure gets one new link
  /// (at most once a minute) before the error is shown.
  /// [force]: asked for by the viewer, or the link is known to have expired.
  Future<void> _recover({bool force = false}) async {
    if (_recovering || _disposed || error != null) return;
    final recent =
        !force && _recoveredAt != null && DateTime.now().difference(_recoveredAt!) < const Duration(minutes: 1);
    final reload = _source.reload;
    if (reload == null || recent) {
      error = 'This video could not be played.';
      return _notify();
    }
    _recovering = true;
    _recoveredAt = DateTime.now();
    final at = _lastPosition > Duration.zero ? _lastPosition : _source.startAt;
    _leave();
    try {
      final next = await reload();
      if (_disposed) return catalogue.discard(next);
      if (next == null) {
        error = 'This video could not be played.';
      } else {
        await _swap(next, at);
      }
    } on ApiException catch (e) {
      _fail(e);
    } finally {
      _recovering = false;
      _notify();
    }
  }

  void _fail(ApiException e) {
    problem = e;
    error = e.message;
  }

  /// Stops following the current video; its last picture stays until [_swap].
  void _leave() {
    if (!value.hasError) {
      _speed = value.playbackSpeed;
      _volume = value.volume;
    }
    _video.removeListener(_tick);
    if (value.isPlaying) _video.pause();
    _sessionRetry?.cancel();
    _progress?.close();
    _progress = null;
    _session?.close();
    _session = null;
  }

  Future<void> _swap(PlaySource next, Duration? at) async {
    final old = _video;
    unawaited(_open(next, at));
    _notify();
    await old.dispose();
  }

  /// `410 SESSION_ENDED`: play again for a new session. The video doesn't stop for it,
  /// since the link it has stays valid.
  Future<void> _renewSession() async {
    final reload = _source.reload;
    if (reload == null || _disposed || _recovering || _switching) return;
    _session = null;
    try {
      final next = await reload();
      if (_disposed || _recovering || _switching) return catalogue.discard(next);
      if (next == null) return;
      _source = next;
      _session = catalogue.playbackSession(next, onEnded: _renewSession);
    } on ApiException catch (e) {
      if (_disposed) return;
      if (e.isTemporary) {
        _sessionRetry = Timer(const Duration(minutes: 1), _renewSession);
        return;
      }
      await _video.pause();
      _fail(e);
      _notify();
    }
  }

  /// After the viewer dealt with [problem] (freed a screen, bought access).
  void retry() {
    error = null;
    problem = null;
    _recover(force: true);
  }

  void skipIntro() {
    final end = _source.info?.markers.introEnd;
    if (end != null) _seek(Duration(seconds: end));
  }

  /// The next episode, in the same player.
  Future<void> playNext() async {
    final next = _source.next;
    if (next == null || _switching || _recovering || _disposed) return;
    _switching = true;
    _leave();
    _notify();
    try {
      final s = await next();
      if (_disposed) return catalogue.discard(s);
      if (s == null) {
        error = 'The next episode isn\'t available.';
      } else {
        _lastPosition = Duration.zero;
        await _swap(s, s.startAt);
      }
    } on ApiException catch (e) {
      _fail(e);
    } finally {
      _switching = false;
      _notify();
    }
  }

  void togglePlay() {
    if (value.isPlaying) {
      _video.pause();
    } else if (_linkExpiresAt != null && DateTime.now().isAfter(_linkExpiresAt!)) {
      _recover(force: true); // paused longer than the link lasts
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
    _seek(to);
  }

  void _seek(Duration to) => _video.seekTo(to).then((_) => _progress?.seeked());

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
    return ch > 2
        ? '$name · ${ch == 6
              ? '5.1'
              : ch == 8
              ? '7.1'
              : '$ch ch'}'
        : name;
  }

  @override
  void dispose() {
    _disposed = true;
    appStatus.removeListener(_onStatus);
    _sessionRetry?.cancel();
    _video.removeListener(_tick);
    _progress?.close().whenComplete(() => catalogue.watched.value++);
    _session?.close();
    _video.dispose();
    super.dispose();
  }
}
