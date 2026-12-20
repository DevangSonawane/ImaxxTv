import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:video_player/video_player.dart';

import '../core/api/api_client.dart';
import '../core/catalogue/catalogue_repository.dart';
import '../core/player/playback_controller.dart';
import '../data/mock_data.dart';
import '../theme/app_theme.dart';
import '../widgets/clip_gestures.dart';
import 'bites/bites_player_screen.dart';
import 'payments/paywall_sheet.dart';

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

/// Full-screen landscape player for a [PlaySource] (main video or trailer);
/// playback state lives in [PlaybackController].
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
  late final PlaybackController _p = PlaybackController(widget.source);
  VideoPlayerController get _v => _p.video;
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
    _p.addListener(_tick);
    _scheduleHide();
  }

  void _tick() {
    final playing = _v.value.isPlaying;
    if (playing && !_wasPlaying) _scheduleHide();
    // Bring the controls back when the video ends.
    if (_wasPlaying && !playing && _p.atEnd) _chrome = true;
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

  void _cycleSpeed() {
    const speeds = [1.0, 1.25, 1.5, 2.0, 0.75];
    _speed = speeds[(speeds.indexOf(_speed) + 1) % speeds.length];
    _v.setPlaybackSpeed(_speed);
  }

  /// Audio & subtitles sheet.
  Future<void> _pickTracks() => showModalBottomSheet<void>(
    context: context,
    backgroundColor: AppColors.surface,
    isScrollControlled: true,
    builder: (sheet) {
      Widget option(String label, bool selected, VoidCallback onTap) => ListTile(
        dense: true,
        title: Text(label, style: AppText.bodyStrong),
        trailing: selected ? const Icon(Icons.check_rounded, color: AppColors.gold) : null,
        onTap: () {
          Navigator.pop(sheet);
          onTap();
        },
      );
      return SafeArea(
        child: ConstrainedBox(
          constraints: BoxConstraints(maxHeight: MediaQuery.sizeOf(sheet).height * 0.8),
          child: ListView(
            shrinkWrap: true,
            children: [
              if (_p.audioTracks.length > 1) ...[
                Padding(
                  padding: const EdgeInsets.fromLTRB(16, 16, 16, 4),
                  child: Text('Audio', style: AppText.h2),
                ),
                for (final (i, t) in _p.audioTracks.indexed)
                  option(PlaybackController.audioLabel(t, i), t.isSelected, () => _p.selectAudio(t)),
              ],
              if (_p.source.subtitles.isNotEmpty) ...[
                Padding(
                  padding: const EdgeInsets.fromLTRB(16, 16, 16, 4),
                  child: Text('Subtitles', style: AppText.h2),
                ),
                option('Off', _p.subtitle == null, () => _p.selectSubtitle(null)),
                for (final t in _p.source.subtitles)
                  option(t.label, _p.subtitle?.url == t.url, () => _p.selectSubtitle(t)),
              ],
            ],
          ),
        ),
      );
    },
  );

  @override
  void dispose() {
    _hide?.cancel();
    _p.removeListener(_tick);
    _p.dispose();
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
        onSkip: _p.skip,
        onHold: (on) => _v.setPlaybackSpeed(on ? 2 : _speed),
        child: Stack(
          fit: StackFit.expand,
          children: [
            Center(
              child: _p.error != null
                  ? Text(_p.error!, style: AppText.body)
                  : v.isInitialized
                  ? AspectRatio(aspectRatio: v.aspectRatio, child: VideoPlayer(_v))
                  : const CircularProgressIndicator(color: AppColors.gold),
            ),
            if (v.isBuffering && v.isInitialized)
              const Center(child: CircularProgressIndicator(color: Colors.white70, strokeWidth: 2.5)),
            if (v.caption.text.isNotEmpty)
              Positioned(
                left: 40,
                right: 40,
                bottom: _chrome ? 72 : 24,
                child: Center(
                  child: ColoredBox(
                    color: Colors.black54,
                    child: Padding(
                      padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 2),
                      child: Text(
                        v.caption.text,
                        textAlign: TextAlign.center,
                        style: AppText.bodyStrong.copyWith(fontSize: 18),
                      ),
                    ),
                  ),
                ),
              ),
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
                if (_p.hasTrackOptions)
                  IconButton(
                    tooltip: 'Audio & subtitles',
                    icon: const Icon(Icons.subtitles_outlined),
                    onPressed: _pickTracks,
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
                  onPressed: () => _poke(() => _p.skip(-10)),
                ),
                const SizedBox(width: 36),
                IconButton(
                  iconSize: 64,
                  icon: Icon(v.isPlaying ? Icons.pause_rounded : Icons.play_arrow_rounded),
                  onPressed: () => _poke(_p.togglePlay),
                ),
                const SizedBox(width: 36),
                IconButton(
                  iconSize: 40,
                  icon: const Icon(Icons.forward_10_rounded),
                  onPressed: () => _poke(() => _p.skip(10)),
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

/// What every "Play" does. API titles: the main video from the resume point (a title the
/// account can't watch opens the paywall, and plays once it is unlocked). Bundled titles:
/// the trailer if bundled, else its Shorts in the IMAXX MINI player, else a notice.
Future<void> playTitle(BuildContext context, Media m, {Episode? episode}) async {
  final nav = Navigator.of(context);
  PlaySource? src;
  try {
    src = await catalogue.play(m, episode: episode);
  } on ApiException catch (e) {
    if (!context.mounted) return;
    if (e.status != 402) return _notice(context, e.message);
    final unlocked = await showPaywall(context, m, e);
    if (unlocked && context.mounted) await playTitle(context, m, episode: episode);
    return;
  }
  if (!context.mounted) return catalogue.discard(src);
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
