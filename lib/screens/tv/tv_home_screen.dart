import 'dart:async';
import 'dart:ui';

import 'package:flutter/material.dart';

import '../../core/api/api_client.dart';
import '../../core/catalogue/catalogue_repository.dart';
import '../../data/mock_data.dart';
import '../../theme/app_theme.dart';
import '../../widgets/common.dart';
import '../../widgets/poster_art.dart';
import '../../widgets/rails.dart';
import '../../widgets/world_switcher.dart';
import '../browse_screen.dart';
import '../trailer_player_screen.dart';

class TvHomeScreen extends StatefulWidget {
  const TvHomeScreen({super.key, required this.onWorldChanged});
  final ValueChanged<World> onWorldChanged;

  @override
  State<TvHomeScreen> createState() => _TvHomeScreenState();
}

class _TvHomeScreenState extends State<TvHomeScreen> {
  final _scroll = ScrollController();
  final _offset = ValueNotifier<double>(0);
  MediaType? _filter;
  bool _kids = false;
  int _hero = 0;
  late HomeView _view = catalogue.bundledHome();
  int _loadId = 0;

  HomePageKind get _page => _kids
      ? HomePageKind.kids
      : switch (_filter) {
          MediaType.movie => HomePageKind.movies,
          MediaType.show => HomePageKind.series,
          _ => HomePageKind.home,
        };

  @override
  void initState() {
    super.initState();
    _scroll.addListener(() => _offset.value = _scroll.offset);
    _load();
  }

  @override
  void dispose() {
    _scroll.dispose();
    _offset.dispose();
    super.dispose();
  }

  /// `GET /home` for the current page (bundled rows until the API has titles).
  Future<void> _load() async {
    final id = ++_loadId;
    final page = _page;
    try {
      final v = await catalogue.home(page);
      if (mounted && id == _loadId) setState(() => _view = v);
    } on ApiException catch (e) {
      if (!mounted || id != _loadId) return;
      ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(e.message)));
    }
  }

  void _setFilter(MediaType? f, {bool kids = false}) {
    setState(() {
      _filter = f;
      _kids = kids;
      _hero = 0;
      if (!catalogue.isLive) _view = catalogue.bundledHome(_page);
    });
    _load();
    _scroll.animateTo(0, duration: const Duration(milliseconds: 450), curve: Curves.easeOutCubic);
  }

  Future<void> _openCategories() async {
    final cats = await catalogue.categories().catchError((_) => const <ContentCategory>[]);
    if (!mounted) return;
    final names = cats.isNotEmpty ? [for (final c in cats) c.name] : tvCategories.skip(1).toList();
    final picked = await showGeneralDialog<String>(
      context: context,
      barrierDismissible: true,
      barrierLabel: 'Categories',
      barrierColor: Colors.transparent,
      transitionDuration: const Duration(milliseconds: 260),
      pageBuilder: (_, _, _) => _CategoriesSheet(names: ['Home', ...names]),
      transitionBuilder: (_, a, _, child) => FadeTransition(opacity: a, child: child),
    );
    if (picked == null || picked == 'Home' || !mounted) return;
    final cat = cats.where((c) => c.name == picked).firstOrNull;
    openBrowse(
      context,
      title: picked,
      filter: cat != null
          ? BrowseFilter(category: cat.slug)
          : BrowseFilter(genre: picked.toLowerCase().replaceAll(' ', '-')),
    );
  }

  Widget _section(HomeSection s) {
    final title = s.title ?? '';
    return switch ((s.type, s.style)) {
      (HomeRowType.continueWatching, _) => ContinueWatchingRail(
        title: title.isEmpty ? 'Continue Watching for You' : title,
        subtitle: s.subtitle,
        items: s.items,
        onRemove: catalogue.removeFromHistory,
      ),
      (HomeRowType.top10, _) || (_, CardStyle.numbered) => Top10Rail(title: title, subtitle: s.subtitle, items: s.items),
      (_, CardStyle.landscape) => WideRail(title: title, subtitle: s.subtitle, items: s.items),
      _ => PosterRail(title: title, subtitle: s.subtitle, items: s.items, large: s.large),
    };
  }

  @override
  Widget build(BuildContext context) {
    final top = MediaQuery.paddingOf(context).top;
    final featured = _view.hero?.items ?? const <Media>[];
    final heroColor = featured.isEmpty ? AppColors.gold : featured[_hero % featured.length].palette.glow;

    return Stack(
      children: [
        // Ambient colour wash that follows the hero artwork (Netflix-style).
        ValueListenableBuilder<double>(
          valueListenable: _offset,
          builder: (_, o, child) => Opacity(opacity: (1 - o / 500).clamp(0.0, 1.0), child: child),
          child: AnimatedContainer(
            duration: const Duration(milliseconds: 700),
            height: 620,
            decoration: BoxDecoration(
              gradient: LinearGradient(
                begin: Alignment.topCenter,
                end: Alignment.bottomCenter,
                colors: [heroColor.withValues(alpha: 0.35), heroColor.withValues(alpha: 0.08), AppColors.bg],
              ),
            ),
          ),
        ),
        RefreshIndicator(
          onRefresh: _load,
          color: AppColors.gold,
          edgeOffset: top + 68,
          child: CustomScrollView(
            controller: _scroll,
            physics: const AlwaysScrollableScrollPhysics(),
            slivers: [
              SliverToBoxAdapter(child: SizedBox(height: top + 68)),
              SliverToBoxAdapter(child: _chips()),
              if (featured.isNotEmpty)
                SliverToBoxAdapter(
                  child: _HeroCarousel(
                    key: ValueKey('${_page.name}-${featured.map((m) => m.id).join()}'),
                    items: featured,
                    onPage: (i) => setState(() => _hero = i),
                  ),
                ),
              for (final s in _view.rows)
                if (s.items.isNotEmpty) SliverToBoxAdapter(key: ValueKey(s.id), child: _section(s)),
              SliverToBoxAdapter(child: SizedBox(height: Gap.navHeight + 60 + MediaQuery.paddingOf(context).bottom)),
            ],
          ),
        ),
        // Pinned header: the world switcher, frosting as content scrolls under it.
        Positioned(
          top: 0,
          left: 0,
          right: 0,
          child: ValueListenableBuilder<double>(
            valueListenable: _offset,
            builder: (_, o, child) {
              final t = (o / 80).clamp(0.0, 1.0);
              return ClipRect(
                child: BackdropFilter(
                  filter: ImageFilter.blur(sigmaX: 24 * t, sigmaY: 24 * t),
                  child: Container(
                    color: AppColors.bg.withValues(alpha: 0.72 * t),
                    padding: EdgeInsets.only(top: top),
                    child: child,
                  ),
                ),
              );
            },
            child: WorldSwitcher(world: World.tv, onChanged: widget.onWorldChanged),
          ),
        ),
      ],
    );
  }

  Widget _chips() {
    final chips = <Widget>[
      if (_filter != null || _kids)
        Pressable(
          onTap: () => _setFilter(null),
          child: Container(
            width: 36,
            height: 36,
            decoration: BoxDecoration(
              shape: BoxShape.circle,
              border: Border.all(color: AppColors.strokeStrong),
              color: Colors.white.withValues(alpha: 0.06),
            ),
            child: const Icon(Icons.close_rounded, size: 18),
          ),
        ),
      if (_filter != MediaType.movie && !_kids)
        PillChip(label: 'Shows', selected: _filter == MediaType.show, onTap: () => _setFilter(MediaType.show)),
      if (_filter != MediaType.show && !_kids)
        PillChip(label: 'Movies', selected: _filter == MediaType.movie, onTap: () => _setFilter(MediaType.movie)),
      PillChip(label: 'Categories', dropdown: true, onTap: _openCategories),
      if (_filter == null) PillChip(label: 'Kids', selected: _kids, onTap: () => _setFilter(null, kids: true)),
    ];
    return SizedBox(
      height: 52,
      child: ListView.separated(
        scrollDirection: Axis.horizontal,
        padding: const EdgeInsets.fromLTRB(Gap.page, 4, Gap.page, 12),
        itemCount: chips.length,
        separatorBuilder: (_, _) => const SizedBox(width: Gap.s),
        itemBuilder: (_, i) => chips[i],
      ),
    );
  }
}

class _HeroCarousel extends StatefulWidget {
  const _HeroCarousel({super.key, required this.items, required this.onPage});
  final List<Media> items;
  final ValueChanged<int> onPage;

  @override
  State<_HeroCarousel> createState() => _HeroCarouselState();
}

class _HeroCarouselState extends State<_HeroCarousel> {
  final _pc = PageController();
  Timer? _timer;
  int _page = 0;

  @override
  void initState() {
    super.initState();
    _timer = Timer.periodic(const Duration(seconds: 7), (_) {
      if (!_pc.hasClients) return;
      _pc.animateToPage(
        (_page + 1) % widget.items.length,
        duration: const Duration(milliseconds: 650),
        curve: Curves.easeInOutCubic,
      );
    });
  }

  @override
  void dispose() {
    _timer?.cancel();
    _pc.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final w = MediaQuery.sizeOf(context).width - Gap.page * 2;
    return Column(
      children: [
        SizedBox(
          height: w * 1.38,
          child: PageView.builder(
            controller: _pc,
            itemCount: widget.items.length,
            onPageChanged: (i) {
              setState(() => _page = i);
              widget.onPage(i);
            },
            itemBuilder: (_, i) => Padding(
              padding: const EdgeInsets.symmetric(horizontal: Gap.page),
              child: _HeroCard(media: widget.items[i]),
            ),
          ),
        ),
        const SizedBox(height: 12),
        Row(
          mainAxisAlignment: MainAxisAlignment.center,
          children: [
            for (var i = 0; i < widget.items.length; i++)
              AnimatedContainer(
                duration: const Duration(milliseconds: 300),
                margin: const EdgeInsets.symmetric(horizontal: 3),
                width: i == _page ? 18 : 6,
                height: 6,
                decoration: BoxDecoration(
                  color: i == _page ? AppColors.gold : AppColors.strokeStrong,
                  borderRadius: BorderRadius.circular(3),
                ),
              ),
          ],
        ),
      ],
    );
  }
}

class _HeroCard extends StatelessWidget {
  const _HeroCard({required this.media});
  final Media media;

  @override
  Widget build(BuildContext context) {
    return Pressable(
      scale: 0.985,
      onTap: () => openDetails(context, media),
      child: Container(
        decoration: BoxDecoration(
          borderRadius: BorderRadius.circular(14),
          border: Border.all(color: AppColors.strokeStrong),
          boxShadow: const [BoxShadow(color: Colors.black54, blurRadius: 24, offset: Offset(0, 10))],
        ),
        child: ClipRRect(
          borderRadius: BorderRadius.circular(13),
          child: Stack(
            fit: StackFit.expand,
            children: [
              PosterArt(media: media, showTitle: false),
              const DecoratedBox(
                decoration: BoxDecoration(
                  gradient: LinearGradient(
                    begin: Alignment.topCenter,
                    end: Alignment.bottomCenter,
                    colors: [Colors.transparent, Colors.black87],
                    stops: [0.45, 1],
                  ),
                ),
              ),
              Positioned(
                left: 20,
                right: 20,
                bottom: 20,
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    // Official posters already show the title: only the actions go on top.
                    if (media.original && !media.posterHasTitle)
                      Padding(
                        padding: const EdgeInsets.only(bottom: 6),
                        child: Text(
                          'IMAXX ORIGINAL',
                          style: AppText.label.copyWith(color: AppColors.gold, letterSpacing: 2.5),
                        ),
                      ),
                    if (!media.posterHasTitle) ...[
                      LayoutBuilder(
                        builder: (context, c) {
                          final text = media.title.toUpperCase();
                          final size = PosterArt.fitTitle(media, text, 44, c.maxWidth);
                          return Text(
                            text,
                            textAlign: TextAlign.center,
                            maxLines: 3,
                            style: PosterArt.titleStyle(media, size),
                          );
                        },
                      ),
                      const SizedBox(height: 12),
                      MetaLine([
                        media.isShow ? 'Series' : 'Film',
                        ...media.genres,
                        if (media.language.isNotEmpty) media.language,
                      ], center: true),
                      const SizedBox(height: 16),
                    ],
                    Row(
                      children: [
                        Expanded(
                          child: CtaButton(
                            label: 'Play',
                            icon: Icons.play_arrow_rounded,
                            onTap: () => playTitle(context, media),
                          ),
                        ),
                        const SizedBox(width: 10),
                        Expanded(
                          child: ListenableBuilder(
                            listenable: catalogue,
                            builder: (context, _) {
                              final inList = catalogue.isInWatchlist(media);
                              return CtaButton(
                                label: 'My List',
                                icon: inList ? Icons.check_rounded : Icons.add_rounded,
                                primary: false,
                                onTap: () => toggleMyList(context, media),
                              );
                            },
                          ),
                        ),
                      ],
                    ),
                  ],
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class _CategoriesSheet extends StatelessWidget {
  const _CategoriesSheet({required this.names});
  final List<String> names;
  static const selected = 'Home';

  @override
  Widget build(BuildContext context) {
    return BackdropFilter(
      filter: ImageFilter.blur(sigmaX: 30, sigmaY: 30),
      child: Material(
        color: AppColors.bg.withValues(alpha: 0.82),
        child: Stack(
          children: [
            ListView(
              padding: EdgeInsets.fromLTRB(0, MediaQuery.paddingOf(context).top + 60, 0, 160),
              children: [
                for (final c in names)
                  InkWell(
                    onTap: () => Navigator.pop(context, c),
                    child: Padding(
                      padding: const EdgeInsets.symmetric(vertical: 14),
                      child: Text(
                        c,
                        textAlign: TextAlign.center,
                        style: (c == selected ? AppText.h1 : AppText.h2).copyWith(
                          color: c == selected ? AppColors.gold : AppColors.textMuted,
                          fontWeight: c == selected ? FontWeight.w800 : FontWeight.w500,
                        ),
                      ),
                    ),
                  ),
              ],
            ),
            Positioned(
              left: 0,
              right: 0,
              bottom: MediaQuery.paddingOf(context).bottom + 32,
              child: Center(
                child: Pressable(
                  onTap: () => Navigator.pop(context),
                  child: Container(
                    width: 60,
                    height: 60,
                    decoration: const BoxDecoration(gradient: AppColors.goldGradient, shape: BoxShape.circle),
                    child: const Icon(Icons.close_rounded, color: AppColors.onGold, size: 30),
                  ),
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }
}
