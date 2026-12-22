import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart' show ScrollCacheExtent;

import '../../../core/catalogue/catalogue_repository.dart';
import '../../../data/mock_data.dart';
import '../../../theme/app_theme.dart';
import '../../../widgets/art_image.dart';
import '../tv_theme.dart';
import '../widgets/tv_focusable.dart';
import '../widgets/tv_rails.dart';
import 'tv_browse_screen.dart';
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
  late HomeView _view = catalogue.bundledHome();
  List<(String, BrowseFilter)> _menus = const [];
  late final ValueNotifier<Media> _featured = ValueNotifier(_firstFeatured(_view));

  static Media _firstFeatured(HomeView v) =>
      v.hero?.items.firstOrNull ?? v.rows.expand((r) => r.items).firstOrNull ?? tvCatalog.first;

  @override
  void initState() {
    super.initState();
    _load();
  }

  /// `GET /home?platform=tv` (bundled rows until the API has titles).
  Future<void> _load() async {
    try {
      final v = await catalogue.home();
      if (!mounted) return;
      setState(() => _view = v);
      if (v.source == CatalogueSource.api) _featured.value = _firstFeatured(v);
      final (categories, genres) = await (catalogue.categories(), catalogue.genres()).wait;
      if (!mounted) return;
      setState(
        () => _menus = [
          for (final c in categories) (c.name, BrowseFilter(category: c.slug)),
          for (final g in genres) (g.name, BrowseFilter(genre: g.slug)),
        ],
      );
    } catch (_) {
      // Keep what is on screen.
    }
  }

  @override
  void dispose() {
    _featured.dispose();
    super.dispose();
  }

  void _open(Media m) => Navigator.of(context).push(TvDetailsScreen.route(m));

  TvRailStyle _style(HomeSection s) => switch ((s.type, s.style)) {
    (HomeRowType.continueWatching, _) => TvRailStyle.wide,
    (HomeRowType.top10, _) || (_, CardStyle.numbered) => TvRailStyle.top10,
    (_, CardStyle.landscape) => TvRailStyle.wide,
    _ => s.large ? TvRailStyle.large : TvRailStyle.poster,
  };

  @override
  Widget build(BuildContext context) {
    return Stack(
      children: [
        Positioned.fill(child: _Backdrop(featured: _featured)),
        ListView(
          scrollCacheExtent: const ScrollCacheExtent.pixels(3000),
          padding: const EdgeInsets.only(bottom: TvSize.safeY * 2),
          children: [
            _HeroInfo(featured: _featured, onOpen: _open),
            const SizedBox(height: 24),
            for (final s in _view.rows)
              if (s.items.isNotEmpty)
                TvRail(
                  key: ValueKey(s.id),
                  title: s.title ?? '',
                  subtitle: s.subtitle,
                  style: _style(s),
                  items: s.items,
                  onOpen: _open,
                  onFocusItem: (m) => _featured.value = m,
                ),
            if (_menus.isNotEmpty)
              Padding(
                padding: const EdgeInsets.fromLTRB(TvSize.safeX, 24, TvSize.safeX, 0),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text('Browse', style: TvText.rail),
                    const SizedBox(height: 20),
                    Wrap(
                      spacing: 16,
                      runSpacing: 16,
                      children: [
                        for (final (name, filter) in _menus)
                          TvButton(
                            label: name,
                            onSelect: () => Navigator.of(context).push(TvBrowseScreen.route(name, filter)),
                          ),
                      ],
                    ),
                  ],
                ),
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
                child: (m.bannerArt ?? m.landscapeArt) == null
                    ? ColoredBox(color: m.palette.a)
                    : ArtImage(m.bannerArt ?? m.landscapeArt!, fallback: ColoredBox(color: m.palette.a)),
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
                    [...m.metaParts, if (m.genres.isNotEmpty) m.genres.take(3).join(' · ')].join('   '),
                    style: TvText.bodyStrong.copyWith(color: AppColors.textMuted),
                  ),
                  const SizedBox(height: 16),
                  Text(m.description, maxLines: 3, overflow: TextOverflow.ellipsis, style: TvText.body),
                  const SizedBox(height: 32),
                  FocusTraversalGroup(
                    child: Row(
                      children: [
                        if (m.fromApi || m.trailer != null) ...[
                          TvButton(
                            label: m.fromApi ? (m.resume != null ? 'Resume' : 'Play') : 'Play Trailer',
                            icon: Icons.play_arrow_rounded,
                            autofocus: true,
                            onSelect: () => tvPlay(context, m),
                          ),
                          const SizedBox(width: 20),
                        ],
                        TvButton(
                          label: 'More Info',
                          icon: Icons.info_outline_rounded,
                          autofocus: !m.fromApi && m.trailer == null,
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
