import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart' show ScrollCacheExtent;

import '../../../data/mock_data.dart';
import '../../../theme/app_theme.dart';
import '../tv_theme.dart';
import '../widgets/tv_focusable.dart';
import '../widgets/tv_rails.dart';
import 'tv_details_screen.dart';
import 'tv_player_screen.dart';

/// Big-screen home of the TV world: a backdrop that follows the focused title,
/// its info + Play / More info, then the same rails as the phone home.
class TvHomePage extends StatefulWidget {
  const TvHomePage({super.key});
  @override
  State<TvHomePage> createState() => _TvHomePageState();
}

class _TvHomePageState extends State<TvHomePage> {
  late final ValueNotifier<Media> _featured = ValueNotifier(tvSlice(0, 1).first);

  @override
  void dispose() {
    _featured.dispose();
    super.dispose();
  }

  void _open(Media m) => Navigator.of(context).push(TvDetailsScreen.route(m));

  @override
  Widget build(BuildContext context) {
    final continueItems = tvCatalog.where((m) => m.progress > 0).toList();
    return Stack(
      children: [
        Positioned.fill(child: _Backdrop(featured: _featured)),
        ListView(
          scrollCacheExtent: const ScrollCacheExtent.pixels(3000),
          padding: const EdgeInsets.only(bottom: TvSize.safeY * 2),
          children: [
            _HeroInfo(featured: _featured, onOpen: _open),
            const SizedBox(height: 24),
            if (continueItems.isNotEmpty)
              TvRail(
                title: 'Continue Watching',
                style: TvRailStyle.wide,
                items: continueItems,
                onOpen: _open,
                onFocusItem: (m) => _featured.value = m,
              ),
            TvRail(
              title: 'Top 10 in India Today',
              style: TvRailStyle.top10,
              items: tvSlice(3, 10),
              onOpen: _open,
              onFocusItem: (m) => _featured.value = m,
            ),
            TvRail(
              title: 'Only on IMAXX',
              style: TvRailStyle.large,
              items: tvCatalog.where((m) => m.original).toList(),
              onOpen: _open,
              onFocusItem: (m) => _featured.value = m,
            ),
            TvRail(
              title: 'Trending Now',
              items: tvSlice(5, 12),
              onOpen: _open,
              onFocusItem: (m) => _featured.value = m,
            ),
            TvRail(
              title: 'Gripping Thrillers',
              items: tvSlice(9, 12),
              onOpen: _open,
              onFocusItem: (m) => _featured.value = m,
            ),
            TvRail(
              title: 'Feel-Good Romance',
              items: tvSlice(15, 12),
              onOpen: _open,
              onFocusItem: (m) => _featured.value = m,
            ),
          ],
        ),
      ],
    );
  }
}

class _Backdrop extends StatelessWidget {
  const _Backdrop({required this.featured});
  final ValueNotifier<Media> featured;

  @override
  Widget build(BuildContext context) {
    return ValueListenableBuilder<Media>(
      valueListenable: featured,
      builder: (_, m, _) => AnimatedSwitcher(
        duration: const Duration(milliseconds: 450),
        child: Stack(
          key: ValueKey(m.id),
          fit: StackFit.expand,
          children: [
            Align(
              alignment: Alignment.topRight,
              child: SizedBox(
                width: TvSize.w * 0.72,
                height: TvSize.h * 0.75,
                child: m.landscapeArt == null
                    ? ColoredBox(color: m.palette.a)
                    : Image.asset(m.landscapeArt!, fit: BoxFit.cover),
              ),
            ),
            // Fade the art into the page from the left and the bottom.
            const DecoratedBox(
              decoration: BoxDecoration(
                gradient: LinearGradient(
                  colors: [AppColors.bg, Color(0xE60F0F11), Color(0x000F0F11)],
                  stops: [0.3, 0.5, 0.8],
                ),
              ),
            ),
            const DecoratedBox(
              decoration: BoxDecoration(
                gradient: LinearGradient(
                  begin: Alignment.topCenter,
                  end: Alignment.bottomCenter,
                  colors: [Color(0x000F0F11), AppColors.bg],
                  stops: [0.45, 0.78],
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class _HeroInfo extends StatelessWidget {
  const _HeroInfo({required this.featured, required this.onOpen});
  final ValueNotifier<Media> featured;
  final ValueChanged<Media> onOpen;

  @override
  Widget build(BuildContext context) {
    return SizedBox(
      height: 560,
      child: Padding(
        padding: const EdgeInsets.fromLTRB(TvSize.safeX, 40, TvSize.safeX, 0),
        child: ValueListenableBuilder<Media>(
          valueListenable: featured,
          builder: (_, m, _) => Align(
            alignment: Alignment.bottomLeft,
            child: SizedBox(
              width: 820,
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                mainAxisAlignment: MainAxisAlignment.end,
                children: [
                  if (m.original)
                    Text('IMAXX ORIGINAL', style: TvText.caption.copyWith(color: AppColors.gold, letterSpacing: 4)),
                  const SizedBox(height: 8),
                  Text(m.title, maxLines: 2, overflow: TextOverflow.ellipsis, style: TvText.display),
                  const SizedBox(height: 16),
                  Text(
                    [m.year, m.rating, m.duration, m.genres.take(3).join(' · ')].join('   '),
                    style: TvText.bodyStrong.copyWith(color: AppColors.textMuted),
                  ),
                  const SizedBox(height: 16),
                  Text(m.description, maxLines: 3, overflow: TextOverflow.ellipsis, style: TvText.body),
                  const SizedBox(height: 32),
                  FocusTraversalGroup(
                    child: Row(
                      children: [
                        if (m.trailer != null) ...[
                          TvButton(
                            label: 'Play Trailer',
                            icon: Icons.play_arrow_rounded,
                            autofocus: true,
                            onSelect: () => Navigator.of(context).push(TvPlayerScreen.route(m)),
                          ),
                          const SizedBox(width: 20),
                        ],
                        TvButton(
                          label: 'More Info',
                          icon: Icons.info_outline_rounded,
                          autofocus: m.trailer == null,
                          onSelect: () => onOpen(m),
                        ),
                      ],
                    ),
                  ),
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }
}
