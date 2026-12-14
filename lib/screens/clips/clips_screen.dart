import 'package:flutter/material.dart';

import '../../data/mock_data.dart';
import '../../theme/app_theme.dart';
import '../../widgets/common.dart';
import '../../widgets/poster_art.dart';
import '../../widgets/rails.dart';
import '../bites/bites_home_screen.dart';

/// Full-screen vertical "Clips" feed, used by both worlds:
/// - IMAXX TV: Netflix Clips layout (gold).
/// - BITES: Hotstar-style layout (ember) with "Watch Now · EP 1".
/// Video playback is simulated (slow zoom + progress) until stream URLs arrive from the API.
class ClipsScreen extends StatefulWidget {
  const ClipsScreen({super.key, required this.items, required this.active, this.bites = false});
  final List<Media> items;
  final bool bites;

  /// False while the tab is hidden, so the clip pauses.
  final bool active;

  @override
  State<ClipsScreen> createState() => _ClipsScreenState();
}

class _ClipsScreenState extends State<ClipsScreen> {
  final _pc = PageController();
  int _page = 0;
  bool _muted = false;

  @override
  void dispose() {
    _pc.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return ColoredBox(
      color: Colors.black,
      child: PageView.builder(
        controller: _pc,
        scrollDirection: Axis.vertical,
        itemCount: widget.items.length,
        onPageChanged: (i) => setState(() => _page = i),
        itemBuilder: (_, i) => _ClipPage(
          media: widget.items[i],
          playing: widget.active && i == _page,
          bites: widget.bites,
          muted: _muted,
          onMute: () => setState(() => _muted = !_muted),
          onWatch: () =>
              widget.bites ? openBite(context, widget.items, i) : openDetails(context, widget.items[i]),
        ),
      ),
    );
  }
}

class _ClipPage extends StatefulWidget {
  const _ClipPage({
    required this.media,
    required this.playing,
    required this.bites,
    required this.muted,
    required this.onMute,
    required this.onWatch,
  });
  final Media media;
  final bool playing;
  final bool bites;
  final bool muted;
  final VoidCallback onMute;
  final VoidCallback onWatch;

  @override
  State<_ClipPage> createState() => _ClipPageState();
}

class _ClipPageState extends State<_ClipPage> with SingleTickerProviderStateMixin {
  late final AnimationController _c = AnimationController(
    vsync: this,
    duration: Duration(seconds: widget.bites ? 50 : 75),
  )..addStatusListener((s) {
      if (s == AnimationStatus.completed && widget.playing) _c.forward(from: 0); // loop
    });
  bool _userPaused = false;
  bool _listed = false;
  bool _liked = false;

  @override
  void initState() {
    super.initState();
    if (widget.playing) _c.forward();
  }

  @override
  void didUpdateWidget(covariant _ClipPage old) {
    super.didUpdateWidget(old);
    if (widget.playing != old.playing) {
      if (widget.playing) {
        _userPaused = false;
        _c.forward();
      } else {
        _c.stop();
      }
    }
  }

  @override
  void dispose() {
    _c.dispose();
    super.dispose();
  }

  void _togglePause() {
    setState(() {
      _userPaused = !_userPaused;
      _userPaused ? _c.stop() : _c.forward();
    });
  }

  @override
  Widget build(BuildContext context) {
    final pad = MediaQuery.paddingOf(context);
    // Content sits just above the floating nav.
    final navSpace = pad.bottom + 10 + Gap.navHeight + 14;

    return GestureDetector(
      onTap: _togglePause,
      child: Stack(fit: StackFit.expand, children: [
        // "Video": slow Ken Burns zoom while playing.
        AnimatedBuilder(
          animation: _c,
          builder: (_, child) => Transform.scale(scale: 1 + _c.value * 0.12, child: child),
          child: PosterArt(media: widget.media, showTitle: false, showBrand: false),
        ),
        const DecoratedBox(
          decoration: BoxDecoration(
            gradient: LinearGradient(
              begin: Alignment.topCenter,
              end: Alignment.bottomCenter,
              colors: [Colors.black45, Colors.transparent, Colors.transparent, Colors.black],
              stops: [0, 0.18, 0.5, 1],
            ),
          ),
        ),
        Center(
          child: AnimatedOpacity(
            opacity: _userPaused ? 1 : 0,
            duration: const Duration(milliseconds: 180),
            child: Container(
              width: 72,
              height: 72,
              decoration: const BoxDecoration(color: Colors.black45, shape: BoxShape.circle),
              child: const Icon(Icons.play_arrow_rounded, size: 48),
            ),
          ),
        ),
        Positioned(
          top: pad.top + 12,
          left: widget.bites ? Gap.page : null,
          right: widget.bites ? null : Gap.page,
          child: widget.bites ? _bitesRating() : _rating(),
        ),
        Positioned(
          left: 0,
          right: 0,
          bottom: navSpace,
          child: widget.bites ? _bitesOverlay() : _overlay(),
        ),
      ]),
    );
  }

  Widget _rating() => Container(
        padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 3),
        decoration: BoxDecoration(color: Colors.black54, borderRadius: BorderRadius.circular(4)),
        child: Text(widget.media.rating, style: AppText.label.copyWith(fontWeight: FontWeight.w700)),
      );

  Widget _bitesRating() => Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
        Container(
          width: 3,
          height: 36,
          decoration: BoxDecoration(gradient: AppColors.emberGradient, borderRadius: BorderRadius.circular(2)),
        ),
        const SizedBox(width: 12),
        Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
          Text('Rated ${widget.media.rating}', style: AppText.bodyStrong),
          const SizedBox(height: 2),
          Text('Mild Language, Romance, Drama', style: AppText.caption),
        ]),
      ]);

  /// BITES: Hotstar-style overlay.
  Widget _bitesOverlay() {
    final m = widget.media;
    return Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
      Padding(
        padding: const EdgeInsets.only(left: Gap.page, right: 8),
        child: Row(crossAxisAlignment: CrossAxisAlignment.end, children: [
          Expanded(
            child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
              Row(children: [
                ClipRRect(
                  borderRadius: BorderRadius.circular(4),
                  child: SizedBox(width: 30, height: 40, child: PosterArt(media: m, showTitle: false, showBrand: false)),
                ),
                const SizedBox(width: 10),
                Expanded(child: Text(m.title, style: AppText.h2, maxLines: 1, overflow: TextOverflow.ellipsis)),
              ]),
              const SizedBox(height: 10),
              Text('Placeholder hook: one secret, one wedding, and one night that changes everything.',
                  style: AppText.body.copyWith(color: AppColors.text), maxLines: 2),
              const SizedBox(height: 12),
              Pressable(
                scale: 0.97,
                onTap: widget.onWatch,
                child: Glass(
                  radius: 10,
                  blur: 12,
                  color: Colors.white.withValues(alpha: 0.12),
                  child: SizedBox(
                    height: 44,
                    child: Row(mainAxisAlignment: MainAxisAlignment.center, children: [
                      const Icon(Icons.play_arrow_rounded, size: 22),
                      const SizedBox(width: 4),
                      Text('Watch Now', style: AppText.button),
                      const SizedBox(width: 8),
                      Text('EP 1', style: AppText.bodyStrong.copyWith(color: AppColors.textMuted)),
                    ]),
                  ),
                ),
              ),
            ]),
          ),
          const SizedBox(width: 12),
          SizedBox(
            width: 72,
            child: Column(children: [
              _labelled(_liked ? Icons.favorite_rounded : Icons.favorite_border_rounded, 'Like',
                  () => setState(() => _liked = !_liked), _liked ? AppColors.ember : Colors.white),
              _labelled(_listed ? Icons.check_rounded : Icons.add_rounded, 'Watchlist',
                  () => setState(() => _listed = !_listed), _listed ? AppColors.ember : Colors.white),
              _labelled(Icons.reply_rounded, 'Share', () {}, Colors.white, mirror: true),
              _labelled(widget.muted ? Icons.volume_off_outlined : Icons.volume_up_outlined,
                  widget.muted ? 'Unmute' : 'Mute', widget.onMute, Colors.white,
                  last: true),
            ]),
          ),
        ]),
      ),
      const SizedBox(height: 14),
      _Scrubber(controller: _c, accent: AppColors.ember, bigThumb: true),
    ]);
  }

  Widget _labelled(IconData i, String l, VoidCallback onTap, Color c, {bool mirror = false, bool last = false}) =>
      Padding(
        padding: EdgeInsets.only(bottom: last ? 0 : 16),
        child: Pressable(
          onTap: onTap,
          scale: 0.85,
          child: Column(children: [
            Transform.flip(
              flipX: mirror,
              child: AnimatedSwitcher(
                duration: const Duration(milliseconds: 200),
                transitionBuilder: (ch, a) => ScaleTransition(scale: a, child: ch),
                child: Icon(i, key: ValueKey(i), size: 28, color: c),
              ),
            ),
            const SizedBox(height: 4),
            Text(l, style: AppText.caption.copyWith(color: AppColors.text)),
          ]),
        ),
      );

  /// IMAXX TV: Netflix-style overlay.
  Widget _overlay() {
    final m = widget.media;
    return Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
      Padding(
        padding: const EdgeInsets.symmetric(horizontal: Gap.page),
        child: Row(crossAxisAlignment: CrossAxisAlignment.end, children: [
          Expanded(
            child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
              Text(m.title, style: AppText.h1),
              const SizedBox(height: 6),
              MetaLine(m.genres, style: AppText.caption.copyWith(color: AppColors.text, fontWeight: FontWeight.w700)),
              const SizedBox(height: 6),
              Row(children: [
                Flexible(
                  child: Text(m.description,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: AppText.body.copyWith(color: AppColors.text)),
                ),
                const SizedBox(width: 4),
                GestureDetector(onTap: widget.onWatch, child: Text('more', style: AppText.bodyStrong)),
              ]),
            ]),
          ),
          const SizedBox(width: 12),
          Column(children: [
            _iconBtn(widget.muted ? Icons.volume_off_rounded : Icons.volume_up_rounded, widget.onMute),
            const SizedBox(height: 22),
            _iconBtn(_listed ? Icons.check_rounded : Icons.add_rounded, () => setState(() => _listed = !_listed),
                color: _listed ? AppColors.gold : Colors.white),
            const SizedBox(height: 22),
            _iconBtn(Icons.share_outlined, () {}),
            const SizedBox(height: 18),
            Pressable(
              onTap: widget.onWatch,
              child: Column(children: [
                Container(
                  width: 84,
                  height: 84,
                  padding: const EdgeInsets.all(2),
                  decoration: const BoxDecoration(gradient: AppColors.goldGradient, shape: BoxShape.circle),
                  child: ClipOval(child: PosterArt(media: m, showTitle: false, showBrand: false)),
                ),
                const SizedBox(height: 4),
                SizedBox(
                  width: 90,
                  child: Text(m.title.toUpperCase(),
                      textAlign: TextAlign.center,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: PosterArt.titleStyle(m, 14)),
                ),
              ]),
            ),
          ]),
        ]),
      ),
      const SizedBox(height: 12),
      _Scrubber(controller: _c, accent: AppColors.gold, showRemaining: true),
    ]);
  }

  Widget _iconBtn(IconData i, VoidCallback onTap, {Color color = Colors.white}) => Pressable(
        onTap: onTap,
        scale: 0.85,
        child: AnimatedSwitcher(
          duration: const Duration(milliseconds: 200),
          transitionBuilder: (c, a) => ScaleTransition(scale: a, child: c),
          child: Icon(i, key: ValueKey(i), size: 30, color: color, shadows: const [Shadow(blurRadius: 8, color: Colors.black54)]),
        ),
      );
}

/// Seekable progress bar. Drag or tap to scrub.
class _Scrubber extends StatelessWidget {
  const _Scrubber({
    required this.controller,
    required this.accent,
    this.showRemaining = false,
    this.bigThumb = false,
  });
  final AnimationController controller;
  final Color accent;
  final bool showRemaining;
  final bool bigThumb;

  String _remaining() {
    final total = controller.duration!.inSeconds;
    final left = (total * (1 - controller.value)).round();
    return '${left ~/ 60}:${(left % 60).toString().padLeft(2, '0')}';
  }

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: Gap.page),
      child: Row(children: [
        Expanded(
          child: LayoutBuilder(builder: (context, c) {
            void seek(double dx) => controller.value = (dx / c.maxWidth).clamp(0.0, 1.0);
            return GestureDetector(
              behavior: HitTestBehavior.opaque,
              onTapDown: (d) => seek(d.localPosition.dx),
              onHorizontalDragUpdate: (d) => seek(d.localPosition.dx),
              onHorizontalDragEnd: (_) => controller.forward(),
              onTapUp: (_) => controller.forward(),
              child: SizedBox(
                height: 24,
                child: AnimatedBuilder(
                  animation: controller,
                  builder: (_, _) {
                    final x = c.maxWidth * controller.value;
                    return Stack(alignment: Alignment.centerLeft, clipBehavior: Clip.none, children: [
                      Container(height: 3, decoration: BoxDecoration(color: Colors.white24, borderRadius: BorderRadius.circular(2))),
                      Container(width: x, height: 3, decoration: BoxDecoration(color: accent, borderRadius: BorderRadius.circular(2))),
                      Positioned(
                        left: x - (bigThumb ? 8 : 5),
                        child: Container(
                          width: bigThumb ? 16 : 10,
                          height: bigThumb ? 16 : 10,
                          decoration: const BoxDecoration(color: Colors.white, shape: BoxShape.circle),
                        ),
                      ),
                    ]);
                  },
                ),
              ),
            );
          }),
        ),
        if (showRemaining) ...[
          const SizedBox(width: 14),
          AnimatedBuilder(
            animation: controller,
            builder: (_, _) => Text(_remaining(), style: AppText.caption.copyWith(color: AppColors.text)),
          ),
        ],
      ]),
    );
  }
}
