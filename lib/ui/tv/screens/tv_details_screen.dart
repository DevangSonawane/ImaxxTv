import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart' show ScrollCacheExtent;

import '../../../data/mock_data.dart';
import '../../../theme/app_theme.dart';
import '../tv_theme.dart';
import '../widgets/tv_focusable.dart';
import '../widgets/tv_rails.dart';
import 'tv_player_screen.dart';

/// Big-screen details: art, info, actions, cast, "More like this".
class TvDetailsScreen extends StatelessWidget {
  const TvDetailsScreen({super.key, required this.media});
  final Media media;

  static Route<void> route(Media m) => PageRouteBuilder(
    pageBuilder: (_, _, _) => TvDetailsScreen(media: m),
    transitionsBuilder: (_, a, _, child) => FadeTransition(opacity: a, child: child),
  );

  @override
  Widget build(BuildContext context) {
    final m = media;
    final similar = tvCatalog.where((x) => x.id != m.id && x.genres.any(m.genres.contains)).toList();
    final more = similar.isEmpty ? tvCatalog.where((x) => x.id != m.id).toList() : similar;
    return Scaffold(
      backgroundColor: AppColors.bg,
      body: Stack(
        children: [
          Positioned(
            top: 0,
            right: 0,
            width: TvSize.w * 0.7,
            height: TvSize.h * 0.8,
            child: m.landscapeArt == null
                ? ColoredBox(color: m.palette.a)
                : Image.asset(m.landscapeArt!, fit: BoxFit.cover),
          ),
          const Positioned.fill(
            child: DecoratedBox(
              decoration: BoxDecoration(
                gradient: LinearGradient(
                  colors: [AppColors.bg, Color(0xE60F0F11), Color(0x000F0F11)],
                  stops: [0.3, 0.48, 0.8],
                ),
              ),
            ),
          ),
          const Positioned.fill(
            child: DecoratedBox(
              decoration: BoxDecoration(
                gradient: LinearGradient(
                  begin: Alignment.topCenter,
                  end: Alignment.bottomCenter,
                  colors: [Color(0x000F0F11), AppColors.bg],
                  stops: [0.5, 0.8],
                ),
              ),
            ),
          ),
          ListView(
            scrollCacheExtent: const ScrollCacheExtent.pixels(2000),
            padding: const EdgeInsets.only(top: TvSize.safeY + 60, bottom: TvSize.safeY * 2),
            children: [
              Padding(
                padding: const EdgeInsets.symmetric(horizontal: TvSize.safeX),
                child: Align(
                  alignment: Alignment.centerLeft,
                  child: SizedBox(
                    width: 900,
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        if (m.original)
                          Text(
                            'IMAXX ORIGINAL',
                            style: TvText.caption.copyWith(color: AppColors.gold, letterSpacing: 4),
                          ),
                        const SizedBox(height: 8),
                        SizedBox(width: 900, child: Text(m.title, style: TvText.display)),
                        const SizedBox(height: 16),
                        Text(
                          [m.year, m.rating, m.duration, m.language].join('   '),
                          style: TvText.bodyStrong.copyWith(color: AppColors.textMuted),
                        ),
                        const SizedBox(height: 8),
                        Text(m.genres.join(' · '), style: TvText.caption),
                        const SizedBox(height: 20),
                        SizedBox(
                          width: 900,
                          child: Text(m.description, maxLines: 5, overflow: TextOverflow.ellipsis, style: TvText.body),
                        ),
                        const SizedBox(height: 16),
                        SizedBox(
                          width: 900,
                          child: Text(
                            'Starring: ${m.cast.join(', ')}${m.director == null ? '' : '\nDirector: ${m.director}'}',
                            maxLines: 3,
                            overflow: TextOverflow.ellipsis,
                            style: TvText.caption,
                          ),
                        ),
                        const SizedBox(height: 36),
                        FocusTraversalGroup(
                          child: Row(
                            children: [
                              if (m.trailer != null) ...[
                                TvButton(
                                  label: m.progress > 0 ? 'Resume' : 'Play Trailer',
                                  icon: Icons.play_arrow_rounded,
                                  autofocus: true,
                                  onSelect: () => Navigator.of(context).push(TvPlayerScreen.route(m)),
                                ),
                                const SizedBox(width: 20),
                              ],
                              TvButton(
                                label: 'My List',
                                icon: Icons.add_rounded,
                                autofocus: m.trailer == null,
                                // TODO(api): save to the profile's list once the endpoint exists.
                                onSelect: () => ScaffoldMessenger.of(context).showSnackBar(
                                  SnackBar(content: Text('Added ${m.title} to My List', style: TvText.bodyStrong)),
                                ),
                              ),
                            ],
                          ),
                        ),
                      ],
                    ),
                  ),
                ),
              ),
              const SizedBox(height: 120),
              TvRail(
                title: 'More Like This',
                items: more,
                onOpen: (x) => Navigator.of(context).pushReplacement(TvDetailsScreen.route(x)),
              ),
            ],
          ),
        ],
      ),
    );
  }
}
