import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:video_player/video_player.dart';

import '../../../core/api/api_client.dart';
import '../../../core/catalogue/catalogue_repository.dart';
import '../../../core/player/playback_controller.dart';
import '../../../data/mock_data.dart';
import '../../../theme/app_theme.dart';
import '../tv_theme.dart';
import '../widgets/tv_focusable.dart';
import 'tv_paywall_screen.dart';
import 'tv_sign_in_page.dart';

void _tvNotice(BuildContext context, String text) => ScaffoldMessenger.maybeOf(context)
  ?..hideCurrentSnackBar()
  ..showSnackBar(SnackBar(content: Text(text, style: TvText.bodyStrong)));

/// Play on the big screen: the main video from the resume point. Signed out → the
/// sign-in screen; not covered by the account → "Scan to subscribe", then it plays.
Future<void> tvPlay(BuildContext context, Media m, {Episode? episode}) =>
    _open(context, m, () => catalogue.play(m, episode: episode));

Future<void> tvPlayTrailer(BuildContext context, Media m) => _open(context, m, () => catalogue.trailer(m));

Future<void> _open(BuildContext context, Media m, Future<PlaySource?> Function() get) async {
  final nav = Navigator.of(context);
  try {
    final src = await get();
    if (!context.mounted) return catalogue.discard(src);
    if (src == null) return _tvNotice(context, '${m.title} is coming soon to IMAXX TV');
    await nav.push(TvPlayerScreen.route(m, src));
  } on ApiException catch (e) {
    if (!context.mounted) return;
    if (e.code == CatalogueRepository.signInRequired) {
      await nav.push(TvSignInScreen.route());
    } else if (e.status == 402) {
      final unlocked = await nav.push(TvPaywallScreen.route(m, e));
      if (unlocked == true && context.mounted) await _open(context, m, get);
    } else {
      _tvNotice(context, e.message);
    }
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
  late final PlaybackController _p = PlaybackController(widget.source);
  VideoPlayerController get _v => _p.video;
  final _focus = FocusNode();
  bool _chrome = true, _wasPlaying = false;
  Timer? _hide;

  @override
  void initState() {
    super.initState();
    _p.addListener(_tick);
  }

  void _tick() {
    if (!mounted) return;
    final playing = _v.value.isPlaying;
    if (playing && !_wasPlaying) _showChrome();
    if (!playing && _p.atEnd) _chrome = true;
    _wasPlaying = playing;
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
    _p.togglePlay();
    _showChrome();
  }

  void _seek(int seconds) {
    _p.skip(seconds);
    _showChrome();
  }

  /// ↓ opens the audio & subtitles panel (Back closes it).
  Future<void> _openTracks() => Navigator.of(context).push(
    PageRouteBuilder<void>(
      opaque: false,
      barrierColor: Colors.black54,
      pageBuilder: (_, _, _) => _TracksPanel(player: _p),
    ),
  );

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
    } else if (k == LogicalKeyboardKey.arrowDown && _p.hasTrackOptions) {
      _openTracks();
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
    _p.removeListener(_tick);
    _p.dispose();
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
              child: _p.error != null
                  ? Text(_p.error!, style: TvText.body)
                  : v.isInitialized
                  ? AspectRatio(aspectRatio: v.aspectRatio, child: VideoPlayer(_v))
                  : const CircularProgressIndicator(color: AppColors.gold),
            ),
            if (v.caption.text.isNotEmpty)
              Positioned(
                left: 200,
                right: 200,
                bottom: _chrome ? 220 : 80,
                child: Center(
                  child: ColoredBox(
                    color: Colors.black54,
                    child: Padding(
                      padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 4),
                      child: Text(v.caption.text, textAlign: TextAlign.center, style: TvText.h1),
                    ),
                  ),
                ),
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
                      Text(
                        'OK  play / pause      ◀ ▶  10 s      '
                        '${_p.hasTrackOptions ? '▼  audio & subtitles      ' : ''}BACK  exit',
                        style: TvText.caption,
                      ),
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

class _TracksPanel extends StatelessWidget {
  const _TracksPanel({required this.player});
  final PlaybackController player;

  @override
  Widget build(BuildContext context) {
    void choose(VoidCallback action) {
      Navigator.of(context).pop();
      action();
    }

    return ListenableBuilder(
      listenable: player,
      builder: (context, _) => Align(
        alignment: Alignment.centerRight,
        child: Material(
          color: AppColors.surface,
          child: SizedBox(
            width: 620,
            height: double.infinity,
            child: ListView(
              padding: const EdgeInsets.all(TvSize.safeY),
              children: [
                if (player.audioTracks.length > 1) ...[
                  Text('Audio', style: TvText.h2),
                  for (final (i, t) in player.audioTracks.indexed)
                    _TrackOption(
                      label: PlaybackController.audioLabel(t, i),
                      selected: t.isSelected,
                      autofocus: t.isSelected,
                      onSelect: () => choose(() => player.selectAudio(t)),
                    ),
                  const SizedBox(height: 40),
                ],
                if (player.source.subtitles.isNotEmpty) ...[
                  Text('Subtitles', style: TvText.h2),
                  _TrackOption(
                    label: 'Off',
                    selected: player.subtitle == null,
                    autofocus: player.audioTracks.length < 2,
                    onSelect: () => choose(() => player.selectSubtitle(null)),
                  ),
                  for (final t in player.source.subtitles)
                    _TrackOption(
                      label: t.label,
                      selected: player.subtitle?.url == t.url,
                      onSelect: () => choose(() => player.selectSubtitle(t)),
                    ),
                ],
              ],
            ),
          ),
        ),
      ),
    );
  }
}

class _TrackOption extends StatelessWidget {
  const _TrackOption({required this.label, required this.selected, required this.onSelect, this.autofocus = false});
  final String label;
  final bool selected, autofocus;
  final VoidCallback onSelect;

  @override
  Widget build(BuildContext context) => TvFocusable(
    autofocus: autofocus,
    scale: 1.02,
    onSelect: onSelect,
    child: Padding(
      padding: const EdgeInsets.symmetric(horizontal: 20, vertical: 16),
      child: Row(
        children: [
          Expanded(child: Text(label, style: TvText.bodyStrong)),
          if (selected) const Icon(Icons.check_rounded, color: AppColors.gold, size: 32),
        ],
      ),
    ),
  );
}
