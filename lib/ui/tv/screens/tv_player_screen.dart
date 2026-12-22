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
import '../widgets/tv_page.dart';
import 'tv_paywall_screen.dart';
import 'tv_sign_in_page.dart';
import 'tv_title_actions.dart';

/// Play on the big screen: the main video from the resume point. Signed out → the
/// sign-in screen; not covered by the account → the paywall (pay on the phone), then it plays.
Future<void> tvPlay(BuildContext context, Media m, {Episode? episode}) =>
    _open(context, m, () => catalogue.play(m, episode: episode));

Future<void> tvPlayTrailer(BuildContext context, Media m) => _open(context, m, () => catalogue.trailer(m));

Future<void> _open(BuildContext context, Media m, Future<PlaySource?> Function() get) async {
  final nav = Navigator.of(context);
  try {
    final src = await get();
    if (!context.mounted) return catalogue.discard(src);
    if (src == null) return tvNotice(context, '${m.title} is coming soon to IMAXX TV');
    await nav.push(TvPlayerScreen.route(m, src));
  } on ApiException catch (e) {
    if (!context.mounted) return;
    if (e.code == CatalogueRepository.signInRequired) {
      await nav.push(TvSignInScreen.route());
    } else if (await _solve(context, m, e) && context.mounted) {
      await _open(context, m, get);
    }
  }
}

/// Too many screens → stop one; no access → subscribe, rent or buy; else a message.
/// True when it can be tried again.
Future<bool> _solve(BuildContext context, Media m, ApiException e) async {
  final nav = Navigator.of(context);
  if (e.code == 'SCREEN_LIMIT_REACHED') return await nav.push(TvScreenLimitScreen.route(e)) ?? false;
  if (e.status == 402) return await nav.push(TvPaywallScreen.route(m, e)) ?? false;
  tvNotice(context, e.message);
  return false;
}

/// Full-screen player driven by the remote:
/// OK / Play-Pause = play/pause (OK = "Skip intro" / "Next episode" while one shows) · ← / → (and Rewind / Fast-forward) = −/+10 s ·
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

  /// The problem already shown, so its screen opens once.
  ApiException? _shown;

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
    final problem = _p.problem;
    if (problem == null) {
      _shown = null;
    } else if (!identical(problem, _shown)) {
      _shown = problem;
      WidgetsBinding.instance.addPostFrameCallback((_) => _solveHere(problem));
    }
    setState(() {});
  }

  Future<void> _solveHere(ApiException e) async {
    if (mounted && await _solve(context, widget.media, e) && mounted) _p.retry();
  }

  bool get _isMain => !_p.source.isTrailer;
  bool get _hasPanel => _p.hasTrackOptions || _isMain;

  /// OK: what the button on screen says, else play / pause.
  void _ok() {
    if (_p.problem != null) {
      _solveHere(_p.problem!);
    } else if (_p.error != null) {
      _p.retry();
    } else if (_p.canSkipIntro) {
      _p.skipIntro();
    } else if (_p.canPlayNext) {
      _p.playNext();
    } else {
      _togglePlay();
    }
  }

  void _report() {
    _v.pause();
    Navigator.of(context).push(
      tvRoute<void>(
        TvReportScreen(
          titleId: _p.source.progress?.titleId ?? widget.media.id,
          episodeId: _p.source.progress?.episodeId,
          name: _p.source.label,
        ),
      ),
    );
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
      pageBuilder: (_, _, _) => _TracksPanel(player: _p, onReport: _isMain ? _report : null),
    ),
  );

  KeyEventResult _onKey(FocusNode _, KeyEvent e) {
    if (e is! KeyDownEvent && e is! KeyRepeatEvent) return KeyEventResult.ignored;
    final k = e.logicalKey;
    if (k == LogicalKeyboardKey.select || k == LogicalKeyboardKey.enter || k == LogicalKeyboardKey.gameButtonA) {
      if (e is KeyDownEvent) _ok();
    } else if (k == LogicalKeyboardKey.space || k == LogicalKeyboardKey.mediaPlayPause) {
      if (e is KeyDownEvent) _togglePlay();
    } else if (k == LogicalKeyboardKey.mediaTrackNext && _p.source.next != null) {
      if (e is KeyDownEvent) _p.playNext();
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
    } else if (k == LogicalKeyboardKey.arrowDown && _hasPanel) {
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
                  ? Text(
                      '${_p.error!}${_p.source.reload == null ? '' : '\n\nOK  try again      BACK  exit'}',
                      style: TvText.body,
                      textAlign: TextAlign.center,
                    )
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
                      Text(_p.source.label, style: TvText.h1),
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
                        '${_hasPanel ? '▼  audio, subtitles & more      ' : ''}BACK  exit',
                        style: TvText.caption,
                      ),
                    ],
                  ),
                ),
              ),
            ),
            if (_p.error == null && (_p.canSkipIntro || _p.canPlayNext))
              Positioned(
                right: TvSize.safeX,
                bottom: _chrome ? 220 : 90,
                child: Container(
                  padding: const EdgeInsets.symmetric(horizontal: 32, vertical: 18),
                  decoration: BoxDecoration(gradient: AppColors.goldGradient, borderRadius: BorderRadius.circular(40)),
                  child: Text(
                    _p.canSkipIntro ? 'OK  Skip intro' : 'OK  Next: ${_p.source.nextLabel ?? 'episode'}',
                    style: TvText.button.copyWith(color: AppColors.onGold),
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
  const _TracksPanel({required this.player, this.onReport});
  final PlaybackController player;
  final VoidCallback? onReport;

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
                  const SizedBox(height: 40),
                ],
                if (player.source.next != null)
                  _TrackOption(
                    label: 'Next episode',
                    selected: false,
                    autofocus: !player.hasTrackOptions,
                    onSelect: () => choose(player.playNext),
                  ),
                if (onReport != null)
                  _TrackOption(
                    label: 'Report a problem',
                    selected: false,
                    autofocus: !player.hasTrackOptions && player.source.next == null,
                    onSelect: () => choose(onReport!),
                  ),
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
