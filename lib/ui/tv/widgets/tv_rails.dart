import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart' show ScrollCacheExtent;

import '../../../data/mock_data.dart';
import '../../../theme/app_theme.dart';
import '../../../widgets/art_image.dart';
import '../tv_theme.dart';
import 'tv_focusable.dart';

/// Key art with a palette-gradient fallback when the title has no image.
class TvArt extends StatelessWidget {
  const TvArt({super.key, required this.media, this.portrait = false, this.showTitle = true});
  final Media media;
  final bool portrait;
  final bool showTitle;

  @override
  Widget build(BuildContext context) {
    final path = portrait ? (media.portraitArt ?? media.landscapeArt) : (media.landscapeArt ?? media.portraitArt);
    final p = media.palette;
    final needsTitle = showTitle && !(portrait && media.posterHasTitle && media.portraitArt != null);
    return Stack(
      fit: StackFit.expand,
      children: [
        DecoratedBox(
          decoration: BoxDecoration(
            gradient: LinearGradient(begin: Alignment.topLeft, end: Alignment.bottomRight, colors: [p.a, p.b]),
          ),
        ),
        if (path != null) ArtImage(path, filterQuality: FilterQuality.medium),
        if (needsTitle)
          const DecoratedBox(
            decoration: BoxDecoration(
              gradient: LinearGradient(
                begin: Alignment.topCenter,
                end: Alignment.bottomCenter,
                colors: [Colors.transparent, Color(0xCC000000)],
                stops: [0.55, 1],
              ),
            ),
          ),
        if (needsTitle)
          Positioned(
            left: 14,
            right: 14,
            bottom: 12,
            child: Text(
              media.title,
              maxLines: 2,
              overflow: TextOverflow.ellipsis,
              style: TvText.bodyStrong.copyWith(fontSize: 22, height: 1.15),
            ),
          ),
        if (media.progress > 0 && !portrait)
          Positioned(
            left: 0,
            right: 0,
            bottom: 0,
            child: LinearProgressIndicator(
              value: media.progress,
              minHeight: 6,
              backgroundColor: Colors.white24,
              color: AppColors.gold,
            ),
          ),
      ],
    );
  }
}

enum TvRailStyle { poster, large, wide, top10 }

/// A titled horizontal row of focusable cards.
class TvRail extends StatelessWidget {
  const TvRail({
    super.key,
    required this.title,
    required this.items,
    required this.onOpen,
    this.onFocusItem,
    this.style = TvRailStyle.poster,
    this.autofocusFirst = false,
    this.subtitle,
  });

  final String title;
  final String? subtitle;
  final List<Media> items;
  final TvRailStyle style;
  final ValueChanged<Media> onOpen;
  final ValueChanged<Media>? onFocusItem;
  final bool autofocusFirst;

  Size get _card => switch (style) {
    TvRailStyle.poster || TvRailStyle.top10 => const Size(TvSize.posterW, TvSize.posterH),
    TvRailStyle.large => const Size(TvSize.largeW, TvSize.largeH),
    TvRailStyle.wide => const Size(TvSize.wideW, TvSize.wideH),
  };

  @override
  Widget build(BuildContext context) {
    if (items.isEmpty) return const SizedBox.shrink();
    final card = _card;
    final rankW = style == TvRailStyle.top10 ? 110.0 : 0.0;
    return FocusTraversalGroup(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Padding(
            padding: const EdgeInsets.only(left: TvSize.safeX, bottom: 12),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(title, style: TvText.rail),
                if (subtitle != null && subtitle!.isNotEmpty) Text(subtitle!, style: TvText.caption),
              ],
            ),
          ),
          SizedBox(
            height: card.height * TvSize.focusScale + 24,
            child: ListView.separated(
              scrollDirection: Axis.horizontal,
              clipBehavior: Clip.none,
              scrollCacheExtent: const ScrollCacheExtent.pixels(2000),
              padding: const EdgeInsets.symmetric(horizontal: TvSize.safeX - 8, vertical: 12),
              itemCount: items.length,
              separatorBuilder: (_, _) => const SizedBox(width: TvSize.gap),
              itemBuilder: (_, i) {
                final m = items[i];
                final tile = TvFocusable(
                  autofocus: autofocusFirst && i == 0,
                  onFocus: () => onFocusItem?.call(m),
                  onSelect: () => onOpen(m),
                  child: SizedBox(
                    width: card.width,
                    height: card.height,
                    child: TvArt(media: m, portrait: style != TvRailStyle.wide),
                  ),
                );
                if (style != TvRailStyle.top10) return tile;
                return Row(
                  crossAxisAlignment: CrossAxisAlignment.end,
                  children: [
                    SizedBox(
                      width: rankW,
                      child: Text(
                        '${i + 1}',
                        textAlign: TextAlign.right,
                        style: TvText.display.copyWith(
                          fontSize: 180,
                          height: 0.9,
                          fontWeight: FontWeight.w900,
                          foreground: Paint()
                            ..style = PaintingStyle.stroke
                            ..strokeWidth = 4
                            ..color = AppColors.textDim,
                        ),
                      ),
                    ),
                    tile,
                  ],
                );
              },
            ),
          ),
        ],
      ),
    );
  }
}
