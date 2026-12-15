import 'package:flutter/material.dart';
import 'package:google_fonts/google_fonts.dart';

import '../../data/mock_data.dart';
import '../../theme/app_theme.dart';
import '../../widgets/clip_gestures.dart';
import '../../widgets/common.dart';
import '../../widgets/poster_art.dart';
import '../../widgets/rails.dart';

/// IMAXX MINI full-screen vertical swipe player for Shorts.
/// Tap: pause · double-tap left/right: -/+10s · hold: 2x · drag the bar: seek.
class BitesPlayerScreen extends StatefulWidget {
  const BitesPlayerScreen({super.key, required this.items, required this.initial});
  final List<Media> items;
  final int initial;

  @override
  State<BitesPlayerScreen> createState() => _BitesPlayerScreenState();
}

class _BitesPlayerScreenState extends State<BitesPlayerScreen> {
  late final _pc = PageController(initialPage: widget.initial);
  late int _page = widget.initial;

  @override
  void dispose() {
    _pc.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: Colors.black,
      body: Stack(
        children: [
          PageView.builder(
            controller: _pc,
            scrollDirection: Axis.vertical,
            itemCount: widget.items.length,
            onPageChanged: (i) => setState(() => _page = i),
            itemBuilder: (_, i) => _BitePage(media: widget.items[i], playing: i == _page),
          ),
          Positioned(
            top: MediaQuery.paddingOf(context).top + 6,
            left: 8,
            child: IconButton(icon: const Icon(Icons.arrow_back_rounded), onPressed: () => Navigator.pop(context)),
          ),
        ],
      ),
    );
  }
}

class _BitePage extends StatefulWidget {
  const _BitePage({required this.media, required this.playing});
  final Media media;
  final bool playing;

  @override
  State<_BitePage> createState() => _BitePageState();
}

class _BitePageState extends State<_BitePage> with LazyClipPlayback {
  bool _liked = false;
  bool _saved = false;
  bool _userPaused = false;

  @override
  void initState() {
    super.initState();
    if (widget.playing) _play();
  }

  @override
  void didUpdateWidget(covariant _BitePage old) {
    super.didUpdateWidget(old);
    if (widget.playing != old.playing) {
      if (widget.playing) {
        _userPaused = false;
        _play();
      } else {
        clipVideo?.pause();
        holdClip(false);
      }
    }
  }

  @override
  void dispose() {
    disposeClip();
    super.dispose();
  }

  void _play() {
    final clip = widget.media.clip;
    if (clip == null) return;
    final v = ensureClip(
      clip,
      muted: false,
      onReady: () {
        if (widget.playing && !_userPaused) clipVideo!.play();
      },
    );
    if (v.value.isInitialized) v.play();
  }

  void _toggle() {
    final v = clipVideo;
    if (v == null) return;
    setState(() {
      _userPaused = !_userPaused;
      _userPaused ? v.pause() : v.play();
    });
  }

  /// The full title this Short belongs to, on IMAXX TV.
  Media get _parent => titleById(widget.media.id.split('-clip-').first);

  @override
  Widget build(BuildContext context) {
    final m = widget.media;
    final bottom = MediaQuery.paddingOf(context).bottom;
    final loading = clipVideo == null || !clipVideo!.value.isInitialized;
    return ClipGestures(
      onTap: _toggle,
      onSkip: skipClip,
      onHold: holdClip,
      child: Stack(
        fit: StackFit.expand,
        children: [
          clipView(PosterArt(media: m, showTitle: false, showBrand: false)),
          const DecoratedBox(
            decoration: BoxDecoration(
              gradient: LinearGradient(
                begin: Alignment.topCenter,
                end: Alignment.bottomCenter,
                colors: [Colors.black38, Colors.transparent, Colors.transparent, Colors.black87],
                stops: [0, 0.2, 0.55, 1],
              ),
            ),
          ),
          if (loading && widget.playing)
            const Center(
              child: SizedBox(
                width: 28,
                height: 28,
                child: CircularProgressIndicator(strokeWidth: 2.5, color: Colors.white70),
              ),
            ),
          Center(
            child: AnimatedOpacity(
              opacity: _userPaused ? 1 : 0,
              duration: const Duration(milliseconds: 200),
              child: Container(
                width: 72,
                height: 72,
                decoration: const BoxDecoration(color: Colors.black45, shape: BoxShape.circle),
                child: const Icon(Icons.play_arrow_rounded, size: 48),
              ),
            ),
          ),
          // Right action rail.
          Positioned(
            right: 12,
            bottom: bottom + 120,
            child: Column(
              children: [
                _act(
                  _liked ? Icons.favorite_rounded : Icons.favorite_border_rounded,
                  'Like',
                  () => setState(() => _liked = !_liked),
                  _liked ? AppColors.ember : Colors.white,
                ),
                _act(
                  _saved ? Icons.bookmark_rounded : Icons.bookmark_border_rounded,
                  'Save',
                  () => setState(() => _saved = !_saved),
                  _saved ? AppColors.gold : Colors.white,
                ),
                _act(Icons.send_rounded, 'Share', () {}, Colors.white),
              ],
            ),
          ),
          Positioned(
            left: Gap.page,
            right: 80,
            bottom: bottom + 44,
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  m.title,
                  style: GoogleFonts.archivoBlack(fontSize: 22, fontStyle: FontStyle.italic, color: Colors.white),
                ),
                const SizedBox(height: 6),
                Text([m.duration, ...m.genres].join('  ·  '), style: AppText.caption.copyWith(color: AppColors.text)),
                const SizedBox(height: 6),
                Text(
                  m.tagline,
                  style: AppText.body.copyWith(color: AppColors.text.withValues(alpha: 0.85), fontSize: 13),
                  maxLines: 2,
                ),
                const SizedBox(height: 12),
                Pressable(
                  onTap: () {
                    clipVideo?.pause();
                    _userPaused = true;
                    openDetails(context, _parent);
                  },
                  child: Glass(
                    radius: 10,
                    blur: 10,
                    color: Colors.white.withValues(alpha: 0.12),
                    child: Padding(
                      padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
                      child: Row(
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          const Icon(Icons.live_tv_rounded, size: 18),
                          const SizedBox(width: 6),
                          Text('Watch on IMAXX TV', style: AppText.caption.copyWith(color: AppColors.text)),
                          const Icon(Icons.chevron_right_rounded, size: 18),
                        ],
                      ),
                    ),
                  ),
                ),
              ],
            ),
          ),
          Positioned(
            left: Gap.page,
            right: Gap.page,
            bottom: bottom + 10,
            child: ClipSeekBar(video: clipVideo, color: AppColors.ember),
          ),
        ],
      ),
    );
  }

  Widget _act(IconData i, String l, VoidCallback onTap, Color c) => Padding(
    padding: const EdgeInsets.only(bottom: 18),
    child: Pressable(
      onTap: onTap,
      scale: 0.85,
      child: Column(
        children: [
          Icon(
            i,
            size: 30,
            color: c,
            shadows: const [Shadow(blurRadius: 8, color: Colors.black54)],
          ),
          const SizedBox(height: 4),
          Text(l, style: AppText.label),
        ],
      ),
    ),
  );
}
