import 'package:flutter/material.dart';
import 'package:google_fonts/google_fonts.dart';

import '../data/mock_data.dart';
import '../screens/details_screen.dart';
import '../screens/trailer_player_screen.dart';
import '../theme/app_theme.dart';
import 'common.dart';
import 'poster_art.dart';

void openDetails(BuildContext context, Media m) => Navigator.of(context).push(SmoothRoute(DetailsScreen(media: m)));

/// Base horizontal list with Netflix spacing.
class _Rail extends StatelessWidget {
  const _Rail({required this.height, required this.count, required this.builder, this.gap = Gap.railGap});
  final double height;
  final int count;
  final double gap;
  final IndexedWidgetBuilder builder;

  @override
  Widget build(BuildContext context) {
    return SizedBox(
      height: height,
      child: ListView.separated(
        scrollDirection: Axis.horizontal,
        padding: const EdgeInsets.symmetric(horizontal: Gap.page),
        itemCount: count,
        separatorBuilder: (_, _) => SizedBox(width: gap),
        itemBuilder: builder,
      ),
    );
  }
}

class PosterCard extends StatelessWidget {
  const PosterCard({super.key, required this.media, this.width = 104, this.height = 148, this.radius = 6});
  final Media media;
  final double width, height, radius;

  @override
  Widget build(BuildContext context) {
    return Pressable(
      onTap: () => openDetails(context, media),
      child: SizedBox(
        width: width,
        height: height,
        child: ClipRRect(
          borderRadius: BorderRadius.circular(radius),
          child: Stack(
            fit: StackFit.expand,
            children: [
              PosterArt(media: media, titleSize: width / 7, bottomInset: media.badge != null ? 16 : 0),
              if (media.badge != null)
                Positioned(left: 0, right: 0, bottom: 6, child: Center(child: GoldBadge(media.badge!))),
            ],
          ),
        ),
      ),
    );
  }
}

class PosterRail extends StatelessWidget {
  const PosterRail({super.key, required this.title, required this.items, this.large = false});
  final String title;
  final List<Media> items;
  final bool large;

  @override
  Widget build(BuildContext context) {
    final w = large ? 150.0 : 104.0;
    final h = large ? 250.0 : 148.0;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        SectionTitle(title),
        _Rail(
          height: h,
          count: items.length,
          builder: (_, i) => PosterCard(media: items[i], width: w, height: h),
        ),
      ],
    );
  }
}

class ContinueWatchingRail extends StatelessWidget {
  const ContinueWatchingRail({super.key, required this.items});
  final List<Media> items;

  @override
  Widget build(BuildContext context) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        const SectionTitle('Continue Watching for You'),
        _Rail(
          height: 190,
          count: items.length,
          builder: (_, i) {
            final m = items[i];
            return Pressable(
              onTap: () => playTitle(context, m),
              child: ClipRRect(
                borderRadius: BorderRadius.circular(6),
                child: Container(
                  width: 112,
                  color: AppColors.surface,
                  child: Column(
                    children: [
                      SizedBox(
                        height: 148,
                        child: Stack(
                          fit: StackFit.expand,
                          children: [
                            PosterArt(media: m, titleSize: 15),
                            Center(
                              child: Container(
                                width: 40,
                                height: 40,
                                decoration: BoxDecoration(
                                  color: Colors.black45,
                                  shape: BoxShape.circle,
                                  border: Border.all(color: Colors.white70, width: 1.5),
                                ),
                                child: const Icon(Icons.play_arrow_rounded, color: Colors.white, size: 26),
                              ),
                            ),
                          ],
                        ),
                      ),
                      Stack(
                        children: [
                          Container(height: 3, color: AppColors.surfaceHigh),
                          FractionallySizedBox(
                            widthFactor: m.progress == 0 ? 0.35 : m.progress,
                            child: Container(
                              height: 3,
                              decoration: const BoxDecoration(gradient: AppColors.goldGradient),
                            ),
                          ),
                        ],
                      ),
                      const Expanded(
                        child: Row(
                          mainAxisAlignment: MainAxisAlignment.spaceAround,
                          children: [
                            Icon(Icons.info_outline_rounded, size: 20, color: AppColors.textMuted),
                            Icon(Icons.more_vert_rounded, size: 20, color: AppColors.textMuted),
                          ],
                        ),
                      ),
                    ],
                  ),
                ),
              ),
            );
          },
        ),
      ],
    );
  }
}

class Top10Rail extends StatelessWidget {
  const Top10Rail({super.key, required this.title, required this.items, this.gradient = AppColors.goldGradient});
  final String title;
  final List<Media> items;
  final Gradient gradient;

  @override
  Widget build(BuildContext context) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        SectionTitle(title),
        _Rail(
          height: 160,
          gap: 0,
          count: items.length.clamp(0, 10),
          builder: (_, i) => SizedBox(
            width: i == 9 ? 200 : 168,
            child: Stack(
              children: [
                // Kept fully inside the row (bottom: 0) so the digit is never clipped.
                Positioned(
                  left: 0,
                  bottom: 0,
                  child: Text(
                    '${i + 1}',
                    style: GoogleFonts.anton(
                      fontSize: 120,
                      height: 1,
                      foreground: Paint()
                        ..style = PaintingStyle.stroke
                        ..strokeWidth = 2.5
                        ..color = AppColors.gold.withValues(alpha: 0.9),
                    ),
                  ),
                ),
                Positioned(right: 8, top: 0, bottom: 0, child: PosterCard(media: items[i], width: 106, height: 160)),
              ],
            ),
          ),
        ),
      ],
    );
  }
}

class WideRail extends StatelessWidget {
  const WideRail({super.key, required this.title, required this.items, this.live = false});
  final String title;
  final List<Media> items;
  final bool live;

  @override
  Widget build(BuildContext context) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        SectionTitle(title),
        _Rail(
          height: 150,
          count: items.length,
          builder: (_, i) {
            final m = items[i];
            return Pressable(
              onTap: () => openDetails(context, m),
              child: SizedBox(
                width: 220,
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    ClipRRect(
                      borderRadius: BorderRadius.circular(8),
                      child: SizedBox(
                        height: 124,
                        width: 220,
                        child: Stack(
                          fit: StackFit.expand,
                          children: [
                            PosterArt(media: m, landscape: true, titleSize: 22),
                            if (live)
                              Positioned(
                                top: 8,
                                left: 8,
                                child: Container(
                                  padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 2),
                                  decoration: BoxDecoration(
                                    color: AppColors.live,
                                    borderRadius: BorderRadius.circular(3),
                                  ),
                                  child: Text('LIVE', style: AppText.label.copyWith(fontWeight: FontWeight.w800)),
                                ),
                              ),
                          ],
                        ),
                      ),
                    ),
                    const SizedBox(height: 6),
                    Text(m.genres.join(' • '), style: AppText.caption, maxLines: 1),
                  ],
                ),
              ),
            );
          },
        ),
      ],
    );
  }
}
