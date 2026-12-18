import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:video_player/video_player.dart';

import '../../../core/api/api_client.dart';
import '../../../core/catalogue/catalogue_repository.dart';
import '../../../core/player/video_source.dart';
import '../../../data/mock_data.dart';
import '../../../theme/app_theme.dart';
import '../tv_theme.dart';

void _tvNotice(BuildContext context, String text) => ScaffoldMessenger.maybeOf(context)
  ?..hideCurrentSnackBar()
  ..showSnackBar(SnackBar(content: Text(text, style: TvText.bodyStrong)));

/// Play on the big screen: the main video once the playback API lands, the
/// trailer (bundled or signed HLS) until then.
Future<void> tvPlay(BuildContext context, Media m, {Episode? episode}) =>
    _open(context, m, () => catalogue.play(m, episode: episode));

Future<void> tvPlayTrailer(BuildContext context, Media m) => _open(context, m, () => catalogue.trailer(m));

Future<void> _open(BuildContext context, Media m, Future<PlaySource?> Function() get) async {
  final nav = Navigator.of(context);
  try {
    final src = await get();
    if (!context.mounted) return;
    if (src == null) return _tvNotice(context, '${m.title} is coming soon to IMAXX TV');
    await nav.push(TvPlayerScreen.route(m, src));
  } on ApiException catch (e) {
    if (context.mounted) _tvNotice(context, e.message);
  }
}

/// Full-screen player driven by the remote:
/// OK / Play-Pause = play/pause · ← / → (and Rewind / Fast-forward) = −/+10 s ·
/// ↑ / ↓ = show controls · Back = exit.
class TvPlayerScreen extends StatefulWidget {
  const TvPlayerScreen({super.key, required this.media, required this.source});
  final Media media;
  final PlaySource source;

  static Route<void> route(Media m, PlaySource source) => PageRouteBuilder(
    pageBuilder: (_, _, _) => TvPlayerScreen(media: m, source: source),
    transitionsBuilder: (_, a, _, child) => FadeTransition(opacity: a, child: child),
  );

  @override
  State<TvPlayerScreen> createState() => _TvPlayerScreenState();
}

class _TvPlayerScreenState extends State<TvPlayerScreen> {
  // HLS from the API or a bundled asset; DRM still to come (docs/platform-parity.md §4).
  late final VideoPlayerController _v = videoControllerFor(widget.source);
  late final ProgressReporter? _progress = catalogue.progressReporter(widget.source.progress);
  final _focus = FocusNode();
  bool _chrome = true;
  Timer? _hide;

  @override
  void initState() {
    super.initState();
    _v.addListener(_tick);
    _v.initialize().then(
      (_) async {
        if (!mounted) return;
        final start = widget.source.startAt;
        if (start != null && start > Duration.zero) await _v.seekTo(start);
        _v.play();
        _showChrome();
      },
      onError: (_) {
        if (mounted) setState(() {});
      },
    );
  }

  void _tick() {
    if (!mounted) return;
    _progress?.update(_v.value.position, _v.value.duration, playing: _v.value.isPlaying);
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
    _v.seekTo(t).then((_) => _progress?.seeked());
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
    _progress?.close();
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
              child: v.hasError
                  ? Text('This video could not be played.', style: TvText.body)
                  : v.isInitialized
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
                      Text(widget.source.label, style: TvText.h1),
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
