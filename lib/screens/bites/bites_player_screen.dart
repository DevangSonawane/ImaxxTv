import 'package:flutter/material.dart';
import 'package:google_fonts/google_fonts.dart';

import '../../data/mock_data.dart';
import '../../theme/app_theme.dart';
import '../../widgets/common.dart';
import '../../widgets/poster_art.dart';

/// Full-screen vertical swipe player for micro-dramas (video is simulated for now).
class BitesPlayerScreen extends StatefulWidget {
  const BitesPlayerScreen({super.key, required this.items, required this.initial});
  final List<Media> items;
  final int initial;

  @override
  State<BitesPlayerScreen> createState() => _BitesPlayerScreenState();
}

class _BitesPlayerScreenState extends State<BitesPlayerScreen> {
  late final _pc = PageController(initialPage: widget.initial);

  @override
  void dispose() {
    _pc.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: Colors.black,
      body: Stack(children: [
        PageView.builder(
          controller: _pc,
          scrollDirection: Axis.vertical,
          itemCount: widget.items.length,
          itemBuilder: (_, i) => _BitePage(media: widget.items[i]),
        ),
        Positioned(
          top: MediaQuery.paddingOf(context).top + 6,
          left: 8,
          child: IconButton(
            icon: const Icon(Icons.arrow_back_rounded),
            onPressed: () => Navigator.pop(context),
          ),
        ),
      ]),
    );
  }
}

class _BitePage extends StatefulWidget {
  const _BitePage({required this.media});
  final Media media;
  @override
  State<_BitePage> createState() => _BitePageState();
}

class _BitePageState extends State<_BitePage> with SingleTickerProviderStateMixin {
  late final _progress = AnimationController(vsync: this, duration: const Duration(seconds: 90))..forward();
  bool _liked = false;
  bool _saved = false;

  @override
  void dispose() {
    _progress.dispose();
    super.dispose();
  }

  void _toggle() => setState(() => _progress.isAnimating ? _progress.stop() : _progress.forward());

  @override
  Widget build(BuildContext context) {
    final m = widget.media;
    final bottom = MediaQuery.paddingOf(context).bottom;
    return GestureDetector(
      onTap: _toggle,
      child: Stack(fit: StackFit.expand, children: [
        PosterArt(media: m, showTitle: false, showBrand: false),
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
        Center(
          child: AnimatedOpacity(
            opacity: _progress.isAnimating ? 0 : 1,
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
          child: Column(children: [
            _act(_liked ? Icons.favorite_rounded : Icons.favorite_border_rounded, _liked ? '12.4K' : '12.3K',
                () => setState(() => _liked = !_liked), _liked ? AppColors.ember : Colors.white),
            _act(_saved ? Icons.bookmark_rounded : Icons.bookmark_border_rounded, 'Save',
                () => setState(() => _saved = !_saved), _saved ? AppColors.gold : Colors.white),
            _act(Icons.view_list_rounded, 'Episodes', () {}, Colors.white),
            _act(Icons.send_rounded, 'Share', () {}, Colors.white),
          ]),
        ),
        Positioned(
          left: Gap.page,
          right: 80,
          bottom: bottom + 36,
          child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
            Text(m.title,
                style: GoogleFonts.archivoBlack(fontSize: 24, fontStyle: FontStyle.italic, color: Colors.white)),
            const SizedBox(height: 6),
            Text('EP 1 / ${m.episodes}  ·  ${m.genres.join(' · ')}', style: AppText.caption.copyWith(color: AppColors.text)),
            const SizedBox(height: 6),
            Text('Placeholder logline: one secret, one wedding, and one night that changes everything.',
                style: AppText.body.copyWith(color: AppColors.text.withValues(alpha: 0.8), fontSize: 13), maxLines: 2),
            const SizedBox(height: 12),
            Glass(
              radius: 10,
              blur: 10,
              color: Colors.white.withValues(alpha: 0.12),
              child: Padding(
                padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
                child: Row(mainAxisSize: MainAxisSize.min, children: [
                  const Icon(Icons.playlist_play_rounded, size: 20),
                  const SizedBox(width: 6),
                  Text('Watch full series · ${m.episodes} EP', style: AppText.caption.copyWith(color: AppColors.text)),
                  const Icon(Icons.chevron_right_rounded, size: 18),
                ]),
              ),
            ),
          ]),
        ),
        Positioned(
          left: 0,
          right: 0,
          bottom: bottom + 14,
          child: AnimatedBuilder(
            animation: _progress,
            builder: (_, _) => Padding(
              padding: const EdgeInsets.symmetric(horizontal: Gap.page),
              child: ClipRRect(
                borderRadius: BorderRadius.circular(2),
                child: Stack(children: [
                  Container(height: 3, color: Colors.white24),
                  FractionallySizedBox(
                    widthFactor: _progress.value,
                    child: Container(height: 3, decoration: const BoxDecoration(gradient: AppColors.emberGradient)),
                  ),
                ]),
              ),
            ),
          ),
        ),
      ]),
    );
  }

  Widget _act(IconData i, String l, VoidCallback onTap, Color c) => Padding(
        padding: const EdgeInsets.only(bottom: 18),
        child: Pressable(
          onTap: onTap,
          scale: 0.85,
          child: Column(children: [
            Icon(i, size: 30, color: c, shadows: const [Shadow(blurRadius: 8, color: Colors.black54)]),
            const SizedBox(height: 4),
            Text(l, style: AppText.label),
          ]),
        ),
      );
}
