import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:video_player/video_player.dart';

import '../core/api/api_client.dart';
import '../core/catalogue/catalogue_repository.dart';
import '../core/player/video_source.dart';
import '../data/mock_data.dart';
import '../theme/app_theme.dart';
import '../widgets/clip_gestures.dart';
import 'bites/bites_player_screen.dart';

void _notice(BuildContext context, String text) => ScaffoldMessenger.maybeOf(context)
  ?..hideCurrentSnackBar()
  ..showSnackBar(SnackBar(content: Text(text)));

/// Opens the title's trailer: bundled asset, or the API's signed HLS link.
Future<void> openTrailer(BuildContext context, Media m) async {
  final nav = Navigator.of(context);
  try {
    final src = await catalogue.trailer(m);
    if (!context.mounted) return;
    if (src == null) return _notice(context, 'No trailer for ${m.title} yet');
    await nav.push(
      MaterialPageRoute(
        builder: (_) => TrailerPlayerScreen(media: m, source: src),
      ),
    );
  } on ApiException catch (e) {
    if (context.mounted) _notice(context, e.message);
  }
}

/// Full-screen landscape player for a [PlaySource] (trailer now; the main video
/// with the progress heartbeat once the playback API lands).
/// Tap: show/hide controls · double-tap left/right: -/+10s · hold: 2x ·
/// seek bar: tap or drag · buttons: play/pause, ±10s, mute, speed.
class TrailerPlayerScreen extends StatefulWidget {
  const TrailerPlayerScreen({super.key, required this.media, required this.source});
  final Media media;
  final PlaySource source;

  @override
  State<TrailerPlayerScreen> createState() => _TrailerPlayerScreenState();
}

class _TrailerPlayerScreenState extends State<TrailerPlayerScreen> {
  late final VideoPlayerController _v = videoControllerFor(widget.source);
  late final ProgressReporter? _progress = catalogue.progressReporter(widget.source.progress);
  bool _chrome = true;
  bool _muted = false;
  double _speed = 1;
  Timer? _hide;
  bool _wasPlaying = false;

  @override
  void initState() {
    super.initState();
    SystemChrome.setPreferredOrientations([DeviceOrientation.landscapeLeft, DeviceOrientation.landscapeRight]);
    SystemChrome.setEnabledSystemUIMode(SystemUiMode.immersiveSticky);
    _v.addListener(_tick);
    _v.initialize().then(
      (_) async {
        if (!mounted) return;
        final start = widget.source.startAt;
        if (start != null && start > Duration.zero) await _v.seekTo(start);
        _v.play();
        _scheduleHide();
      },
      onError: (_) {
        if (mounted) setState(() {});
      },
    );
  }

  void _tick() {
    final playing = _v.value.isPlaying;
    _progress?.update(_v.value.position, _v.value.duration, playing: playing);
    // Bring the controls back when the trailer ends.
    if (_wasPlaying && !playing && _v.value.position >= _v.value.duration) _chrome = true;
    _wasPlaying = playing;
    if (mounted) setState(() {});
  }

  void _scheduleHide() {
    _hide?.cancel();
    _hide = Timer(const Duration(seconds: 3), () {
      if (mounted && _v.value.isPlaying) setState(() => _chrome = false);
    });
  }

  /// Any control use keeps the controls up a little longer.
  void _poke(VoidCallback action) {
    action();
    setState(() => _chrome = true);
    _scheduleHide();
  }

  void _skip(int s) {
    final d = _v.value.duration;
    var to = _v.value.position + Duration(seconds: s);
    if (to < Duration.zero) to = Duration.zero;
    if (to > d) to = d;
    _v.seekTo(to).then((_) => _progress?.seeked());
  }

  void _togglePlay() {
    if (_v.value.isPlaying) {
      _v.pause();
    } else {
      if (_v.value.position >= _v.value.duration) _v.seekTo(Duration.zero);
      _v.play();
    }
  }

  void _cycleSpeed() {
    const speeds = [1.0, 1.25, 1.5, 2.0, 0.75];
    _speed = speeds[(speeds.indexOf(_speed) + 1) % speeds.length];
    _v.setPlaybackSpeed(_speed);
  }

  @override
  void dispose() {
    _hide?.cancel();
    _v.removeListener(_tick);
    _progress?.close();
    _v.dispose();
    SystemChrome.setPreferredOrientations([DeviceOrientation.portraitUp]);
    SystemChrome.setEnabledSystemUIMode(SystemUiMode.edgeToEdge);
    super.dispose();
  }

  String _fmt(Duration d) => '${d.inMinutes}:${(d.inSeconds % 60).toString().padLeft(2, '0')}';

  @override
  Widget build(BuildContext context) {
    final v = _v.value;
    return Scaffold(
      backgroundColor: Colors.black,
      body: ClipGestures(
        onTap: () {
          setState(() => _chrome = !_chrome);
          if (_chrome) _scheduleHide();
        },
        onSkip: _skip,
        onHold: (on) => _v.setPlaybackSpeed(on ? 2 : _speed),
        child: Stack(
          fit: StackFit.expand,
          children: [
            Center(
              child: v.hasError
                  ? Text('This video could not be played.', style: AppText.body)
                  : v.isInitialized
                  ? AspectRatio(aspectRatio: v.aspectRatio, child: VideoPlayer(_v))
                  : const CircularProgressIndicator(color: AppColors.gold),
            ),
            if (v.isBuffering && v.isInitialized)
              const Center(child: CircularProgressIndicator(color: Colors.white70, strokeWidth: 2.5)),
            AnimatedOpacity(
              opacity: _chrome ? 1 : 0,
              duration: const Duration(milliseconds: 200),
              child: IgnorePointer(ignoring: !_chrome, child: _controls(v)),
            ),
          ],
        ),
      ),
    );
  }

  Widget _controls(VideoPlayerValue v) {
    return DecoratedBox(
      decoration: const BoxDecoration(
        gradient: LinearGradient(
          begin: Alignment.topCenter,
          end: Alignment.bottomCenter,
          colors: [Colors.black54, Colors.transparent, Colors.transparent, Colors.black54],
          stops: [0, 0.25, 0.7, 1],
        ),
      ),
      child: SafeArea(
        child: Column(
          children: [
            Row(
              children: [
                IconButton(icon: const Icon(Icons.arrow_back_rounded), onPressed: () => Navigator.pop(context)),
                Expanded(
                  child: Text(widget.source.label, style: AppText.h2, maxLines: 1, overflow: TextOverflow.ellipsis),
                ),
                TextButton(
                  onPressed: () => _poke(_cycleSpeed),
                  child: Text('${_speed}x', style: AppText.bodyStrong),
                ),
                IconButton(
                  icon: Icon(_muted ? Icons.volume_off_rounded : Icons.volume_up_rounded),
                  onPressed: () => _poke(() {
                    _muted = !_muted;
                    _v.setVolume(_muted ? 0 : 1);
                  }),
                ),
              ],
            ),
            const Spacer(),
            Row(
              mainAxisAlignment: MainAxisAlignment.center,
              children: [
                IconButton(
                  iconSize: 40,
                  icon: const Icon(Icons.replay_10_rounded),
                  onPressed: () => _poke(() => _skip(-10)),
                ),
                const SizedBox(width: 36),
                IconButton(
                  iconSize: 64,
                  icon: Icon(v.isPlaying ? Icons.pause_rounded : Icons.play_arrow_rounded),
                  onPressed: () => _poke(_togglePlay),
                ),
                const SizedBox(width: 36),
                IconButton(
                  iconSize: 40,
                  icon: const Icon(Icons.forward_10_rounded),
                  onPressed: () => _poke(() => _skip(10)),
                ),
              ],
            ),
            const Spacer(),
            Padding(
              padding: const EdgeInsets.fromLTRB(20, 0, 20, 8),
              child: Row(
                children: [
                  Text(_fmt(v.position), style: AppText.caption.copyWith(color: AppColors.text)),
                  const SizedBox(width: 12),
                  Expanded(child: ClipSeekBar(video: _v, thumb: 14)),
                  const SizedBox(width: 12),
                  Text(_fmt(v.duration), style: AppText.caption.copyWith(color: AppColors.text)),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }
}

/// What every "Play" does. API titles: the main video once the playback API
/// (Part 8) lands, the trailer until then. Bundled titles: the trailer if
/// bundled, else its Shorts in the IMAXX MINI player, else a notice.
Future<void> playTitle(BuildContext context, Media m, {Episode? episode}) async {
  final nav = Navigator.of(context);
  PlaySource? src;
  try {
    src = await catalogue.play(m, episode: episode);
  } on ApiException catch (e) {
    if (context.mounted) _notice(context, e.message);
    return;
  }
  if (!context.mounted) return;
  if (src != null) {
    await nav.push(
      MaterialPageRoute(
        builder: (_) => TrailerPlayerScreen(media: m, source: src!),
      ),
    );
    return;
  }
  final shorts = m.fromApi
      ? const <Media>[]
      : bitesCatalog.where((b) => b.id.startsWith('${m.titleId}-clip-')).toList();
  if (shorts.isNotEmpty) {
    await nav.push(MaterialPageRoute(builder: (_) => BitesPlayerScreen(items: shorts, initial: 0)));
    return;
  }
  _notice(context, '${m.title} is coming soon to IMAXX TV');
}
