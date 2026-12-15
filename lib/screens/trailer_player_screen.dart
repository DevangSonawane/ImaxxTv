import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:video_player/video_player.dart';

import '../data/mock_data.dart';
import '../theme/app_theme.dart';
import '../widgets/clip_gestures.dart';
import 'bites/bites_player_screen.dart';

Future<void> openTrailer(BuildContext context, Media m) {
  return Navigator.of(context).push(MaterialPageRoute(builder: (_) => TrailerPlayerScreen(media: m)));
}

/// Full-screen landscape player for a title's bundled trailer.
/// Tap: show/hide controls · double-tap left/right: -/+10s · hold: 2x ·
/// seek bar: tap or drag · buttons: play/pause, ±10s, mute, speed.
class TrailerPlayerScreen extends StatefulWidget {
  const TrailerPlayerScreen({super.key, required this.media});
  final Media media;

  @override
  State<TrailerPlayerScreen> createState() => _TrailerPlayerScreenState();
}

class _TrailerPlayerScreenState extends State<TrailerPlayerScreen> {
  late final VideoPlayerController _v = VideoPlayerController.asset(widget.media.trailer!);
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
    _v.initialize().then((_) {
      if (!mounted) return;
      _v.play();
      _scheduleHide();
    });
  }

  void _tick() {
    final playing = _v.value.isPlaying;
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
    _v.seekTo(to);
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
              child: v.isInitialized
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
                  child: Text(
                    '${widget.media.title} · Trailer',
                    style: AppText.h2,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                  ),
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

/// What every "Play" does until full episodes come from the API: the title's
/// trailer if bundled, else its Shorts in the IMAXX MINI player, else a notice.
void playTitle(BuildContext context, Media m) {
  if (m.trailer != null) {
    openTrailer(context, m);
    return;
  }
  final titleId = m.id.split('-clip-').first;
  final shorts = bitesCatalog.where((b) => b.id.startsWith('$titleId-clip-')).toList();
  if (shorts.isNotEmpty) {
    Navigator.of(context).push(MaterialPageRoute(builder: (_) => BitesPlayerScreen(items: shorts, initial: 0)));
    return;
  }
  ScaffoldMessenger.of(context)
    ..hideCurrentSnackBar()
    ..showSnackBar(SnackBar(content: Text('${m.title} is coming soon to IMAXX TV')));
}
