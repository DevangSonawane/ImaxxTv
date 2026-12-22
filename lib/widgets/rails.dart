import 'package:flutter/material.dart';
import 'package:google_fonts/google_fonts.dart';

import '../core/api/api_client.dart';
import '../core/catalogue/catalogue_repository.dart';
import '../data/mock_data.dart';
import '../screens/details_screen.dart';
import '../screens/trailer_player_screen.dart';
import '../theme/app_theme.dart';
import 'common.dart';
import 'poster_art.dart';

void openDetails(BuildContext context, Media m) => Navigator.of(context).push(SmoothRoute(DetailsScreen(media: m)));

/// Adds / removes a title from the profile's list (`PUT` / `DELETE /me/watchlist`).
Future<void> toggleMyList(BuildContext context, Media m) async {
  final messenger = ScaffoldMessenger.maybeOf(context);
  try {
    final inList = await catalogue.toggleWatchlist(m);
    messenger
      ?..hideCurrentSnackBar()
      ..showSnackBar(SnackBar(content: Text(inList ? 'Added to My List' : 'Removed from My List')));
  } on ApiException catch (e) {
    messenger?.showSnackBar(SnackBar(content: Text(e.code == 'PROFILE_REQUIRED' ? 'Pick a profile first' : e.message)));
  }
}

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
  const PosterRail({
    super.key,
    required this.title,
    required this.items,
    this.large = false,
    this.onSeeAll,
    this.subtitle,
  });
  final String title;
  final String? subtitle;
  final List<Media> items;
  final bool large;

  /// Shows a chevron on the title that opens the full, paged list.
  final VoidCallback? onSeeAll;

  @override
  Widget build(BuildContext context) {
    final w = large ? 150.0 : 104.0;
    final h = large ? 250.0 : 148.0;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        SectionTitle(title, subtitle: subtitle, onMore: onSeeAll),
        _Rail(
          height: h,
          count: items.length,
          builder: (_, i) => PosterCard(media: items[i], width: w, height: h),
        ),
      ],
    );
  }
}

class ContinueWatchingRail extends StatefulWidget {
  const ContinueWatchingRail({
    super.key,
    required this.items,
    this.title = 'Continue Watching for You',
    this.onRemove,
    this.subtitle,
  });
  final String? subtitle;
  final List<Media> items;
  final String title;

  /// Removes it from history + continue watching (`DELETE /me/history/{id}`).
  final Future<void> Function(Media)? onRemove;

  @override
  State<ContinueWatchingRail> createState() => _ContinueWatchingRailState();
}

class _ContinueWatchingRailState extends State<ContinueWatchingRail> {
  /// Titles the user removed from the row this session.
  final _removed = <String>{};

  /// Compact Netflix-style options sheet: title header with close, then tight rows.
  void _menu(Media m) {
    showModalBottomSheet<void>(
      context: context,
      backgroundColor: const Color(0xFF2B2B2B),
      shape: const RoundedRectangleBorder(borderRadius: BorderRadius.vertical(top: Radius.circular(14))),
      builder: (sheet) {
        Widget row(IconData icon, String label, VoidCallback onTap) => InkWell(
          onTap: () {
            Navigator.pop(sheet);
            onTap();
          },
          child: Padding(
            padding: const EdgeInsets.symmetric(horizontal: Gap.page, vertical: 11),
            child: Row(
              children: [
                Icon(icon, size: 22, color: AppColors.text),
                const SizedBox(width: 16),
                Text(
                  label,
                  style: AppText.body.copyWith(color: AppColors.text, fontWeight: FontWeight.w500),
                ),
              ],
            ),
          ),
        );
        return SafeArea(
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              Padding(
                padding: const EdgeInsets.fromLTRB(Gap.page, 14, 10, 10),
                child: Row(
                  children: [
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(m.title, style: AppText.h2, maxLines: 1, overflow: TextOverflow.ellipsis),
                          const SizedBox(height: 2),
                          Text([?m.resume?.episodeLabel, ...m.metaParts].join('  ·  '), style: AppText.caption),
                        ],
                      ),
                    ),
                    IconButton(
                      visualDensity: VisualDensity.compact,
                      style: IconButton.styleFrom(backgroundColor: const Color(0xFF444444)),
                      icon: const Icon(Icons.close_rounded, size: 20),
                      onPressed: () => Navigator.pop(sheet),
                    ),
                  ],
                ),
              ),
              const Divider(height: 1, color: AppColors.stroke),
              const SizedBox(height: 4),
              row(Icons.play_arrow_rounded, 'Play', () => playTitle(context, m)),
              row(Icons.info_outline_rounded, 'Episodes & Info', () => openDetails(context, m)),
              row(Icons.remove_circle_outline_rounded, 'Remove From Row', () => _remove(m)),
              const SizedBox(height: 6),
            ],
          ),
        );
      },
    );
  }

  Future<void> _remove(Media m) async {
    setState(() => _removed.add(m.id));
    try {
      await widget.onRemove?.call(m);
    } on ApiException catch (e) {
      if (!mounted) return;
      setState(() => _removed.remove(m.id));
      ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(e.message)));
    }
  }

  @override
  Widget build(BuildContext context) {
    final items = widget.items.where((m) => !_removed.contains(m.id)).toList();
    if (items.isEmpty) return const SizedBox.shrink();
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        SectionTitle(widget.title, subtitle: widget.subtitle),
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
                      Expanded(
                        child: Row(
                          children: [
                            Expanded(child: _footerButton(Icons.info_outline_rounded, () => openDetails(context, m))),
                            Container(width: 1, height: 18, color: AppColors.strokeStrong),
                            Expanded(child: _footerButton(Icons.more_vert_rounded, () => _menu(m))),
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

  /// Full-height tap target so the small icons are easy to hit.
  Widget _footerButton(IconData icon, VoidCallback onTap) => GestureDetector(
    behavior: HitTestBehavior.opaque,
    onTap: onTap,
    child: Center(child: Icon(icon, size: 20, color: AppColors.textMuted)),
  );
}

class Top10Rail extends StatelessWidget {
  const Top10Rail({
    super.key,
    required this.title,
    required this.items,
    this.gradient = AppColors.goldGradient,
    this.subtitle,
  });
  final String title;
  final String? subtitle;
  final List<Media> items;
  final Gradient gradient;

  @override
  Widget build(BuildContext context) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        SectionTitle(title, subtitle: subtitle),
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
                    '${items[i].rank ?? i + 1}',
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
  const WideRail({super.key, required this.title, required this.items, this.live = false, this.subtitle});
  final String title;
  final String? subtitle;
  final List<Media> items;
  final bool live;

  @override
  Widget build(BuildContext context) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        SectionTitle(title, subtitle: subtitle),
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
