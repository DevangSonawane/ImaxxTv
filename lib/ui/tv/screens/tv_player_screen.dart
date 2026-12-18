import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:video_player/video_player.dart';

import '../../../data/mock_data.dart';
import '../../../theme/app_theme.dart';
import '../tv_theme.dart';

/// Full-screen player driven by the remote:
/// OK / Play-Pause = play/pause · ← / → (and Rewind / Fast-forward) = −/+10 s ·
/// ↑ / ↓ = show controls · Back = exit.
class TvPlayerScreen extends StatefulWidget {
  const TvPlayerScreen({super.key, required this.media});
  final Media media;

  static Route<void> route(Media m) => PageRouteBuilder(
    pageBuilder: (_, _, _) => TvPlayerScreen(media: m),
    transitionsBuilder: (_, a, _, child) => FadeTransition(opacity: a, child: child),
  );

  @override
  State<TvPlayerScreen> createState() => _TvPlayerScreenState();
}

class _TvPlayerScreenState extends State<TvPlayerScreen> {
  // TODO(video): switch to HLS/DASH + DRM network streams (docs/platform-parity.md §4).
  late final VideoPlayerController _v = VideoPlayerController.asset(widget.media.trailer!);
  final _focus = FocusNode();
  bool _chrome = true;
  Timer? _hide;

  @override
  void initState() {
    super.initState();
    _v.addListener(_tick);
    _v.initialize().then((_) {
      if (!mounted) return;
      _v.play();
      _showChrome();
    });
  }

  void _tick() {
    if (!mounted) return;
    if (_v.value.isInitialized && !_v.value.isPlaying && _v.value.position >= _v.value.duration) _chrome = true;
    setState(() {});
  }

  void _showChrome() {
    setState(() => _chrome = true);
    _hide?.cancel();
    _hide = Timer(const Duration(seconds: 4), () {
      if (mounted && _v.value.isPlaying) setState(() => _chrome = false);
    });
  }

  void _togglePlay() {
    _v.value.isPlaying ? _v.pause() : _v.play();
    _showChrome();
  }

  void _seek(int seconds) {
    final d = _v.value.duration;
    var t = _v.value.position + Duration(seconds: seconds);
    if (t < Duration.zero) t = Duration.zero;
    if (t > d) t = d;
    _v.seekTo(t);
    _showChrome();
  }

  KeyEventResult _onKey(FocusNode _, KeyEvent e) {
    if (e is! KeyDownEvent && e is! KeyRepeatEvent) return KeyEventResult.ignored;
    final k = e.logicalKey;
    if (k == LogicalKeyboardKey.select ||
        k == LogicalKeyboardKey.enter ||
        k == LogicalKeyboardKey.space ||
        k == LogicalKeyboardKey.mediaPlayPause ||
        k == LogicalKeyboardKey.gameButtonA) {
      if (e is KeyDownEvent) _togglePlay();
    } else if (k == LogicalKeyboardKey.mediaPlay) {
      _v.play();
      _showChrome();
    } else if (k == LogicalKeyboardKey.mediaPause) {
      _v.pause();
      _showChrome();
    } else if (k == LogicalKeyboardKey.arrowLeft || k == LogicalKeyboardKey.mediaRewind) {
      _seek(-10);
    } else if (k == LogicalKeyboardKey.arrowRight || k == LogicalKeyboardKey.mediaFastForward) {
      _seek(10);
    } else if (k == LogicalKeyboardKey.arrowUp || k == LogicalKeyboardKey.arrowDown) {
      _showChrome();
    } else {
      return KeyEventResult.ignored; // Back is handled by the Navigator.
    }
    return KeyEventResult.handled;
  }

  @override
  void dispose() {
    _hide?.cancel();
    _v.dispose();
    _focus.dispose();
    super.dispose();
  }

  String _fmt(Duration d) {
    final m = d.inMinutes.remainder(60).toString().padLeft(2, '0');
    final s = d.inSeconds.remainder(60).toString().padLeft(2, '0');
    return d.inHours > 0 ? '${d.inHours}:$m:$s' : '$m:$s';
  }

  @override
  Widget build(BuildContext context) {
    final v = _v.value;
    final total = v.duration.inMilliseconds;
    final progress = total == 0 ? 0.0 : v.position.inMilliseconds / total;
    return Scaffold(
      backgroundColor: Colors.black,
      body: Focus(
        focusNode: _focus,
        autofocus: true,
        onKeyEvent: _onKey,
        child: Stack(
          fit: StackFit.expand,
          children: [
            Center(
              child: v.isInitialized
                  ? AspectRatio(aspectRatio: v.aspectRatio, child: VideoPlayer(_v))
                  : const CircularProgressIndicator(color: AppColors.gold),
            ),
            AnimatedOpacity(
              opacity: _chrome ? 1 : 0,
              duration: const Duration(milliseconds: 250),
              child: DecoratedBox(
                decoration: const BoxDecoration(
                  gradient: LinearGradient(
                    begin: Alignment.topCenter,
                    end: Alignment.bottomCenter,
                    colors: [Color(0xAA000000), Colors.transparent, Colors.transparent, Color(0xDD000000)],
                    stops: [0, 0.25, 0.6, 1],
                  ),
                ),
                child: Padding(
                  padding: const EdgeInsets.symmetric(horizontal: TvSize.safeX, vertical: TvSize.safeY),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(widget.media.title, style: TvText.h1),
                      const Spacer(),
                      Row(
                        children: [
                          Icon(
                            v.isPlaying ? Icons.pause_rounded : Icons.play_arrow_rounded,
                            size: 56,
                            color: AppColors.text,
                          ),
                          const SizedBox(width: 24),
                          Text(_fmt(v.position), style: TvText.bodyStrong),
                          const SizedBox(width: 24),
                          Expanded(
                            child: ClipRRect(
                              borderRadius: BorderRadius.circular(6),
                              child: LinearProgressIndicator(
                                value: progress.clamp(0, 1),
                                minHeight: 10,
                                backgroundColor: Colors.white24,
                                color: AppColors.gold,
                              ),
                            ),
                          ),
                          const SizedBox(width: 24),
                          Text(_fmt(v.duration), style: TvText.bodyStrong),
                        ],
                      ),
                      const SizedBox(height: 16),
                      Text('OK  play / pause      ◀ ▶  10 s      BACK  exit', style: TvText.caption),
                    ],
                  ),
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }
}
