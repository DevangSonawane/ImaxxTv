import 'dart:async';
import 'dart:ui';

import 'package:flutter/material.dart';

import '../../data/mock_data.dart';
import '../../theme/app_theme.dart';
import '../../widgets/common.dart';
import '../../widgets/poster_art.dart';
import '../../widgets/rails.dart';
import '../../widgets/world_switcher.dart';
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
  String? _category;
  int _hero = 0;

  List<Media> get _featured => tvSlice(0, 5, only: _filter);

  @override
  void initState() {
    super.initState();
    _scroll.addListener(() => _offset.value = _scroll.offset);
  }

  @override
  void dispose() {
    _scroll.dispose();
    _offset.dispose();
    super.dispose();
  }

  void _setFilter(MediaType? f) {
    setState(() {
      _filter = f;
      _hero = 0;
    });
    _scroll.animateTo(0, duration: const Duration(milliseconds: 450), curve: Curves.easeOutCubic);
  }

  Future<void> _openCategories() async {
    final picked = await showGeneralDialog<String>(
      context: context,
      barrierDismissible: true,
      barrierLabel: 'Categories',
      barrierColor: Colors.transparent,
      transitionDuration: const Duration(milliseconds: 260),
      pageBuilder: (_, _, _) => _CategoriesSheet(selected: _category),
      transitionBuilder: (_, a, _, child) => FadeTransition(opacity: a, child: child),
    );
    if (picked != null) setState(() => _category = picked == 'Home' ? null : picked);
  }

  @override
  Widget build(BuildContext context) {
    final top = MediaQuery.paddingOf(context).top;
    final featured = _featured;
    final heroColor = featured[_hero % featured.length].palette.glow;
    final only = _filter;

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
        CustomScrollView(
          controller: _scroll,
          slivers: [
            SliverToBoxAdapter(child: SizedBox(height: top + 68)),
            SliverToBoxAdapter(child: _chips()),
            SliverToBoxAdapter(
              child: _HeroCarousel(key: ValueKey(only), items: featured, onPage: (i) => setState(() => _hero = i)),
            ),
            if (_category != null)
              SliverToBoxAdapter(
                child: PosterRail(
                  title: 'Popular in $_category',
                  items: tvSlice(7, 10, only: only),
                ),
              ),
            SliverToBoxAdapter(child: ContinueWatchingRail(items: tvCatalog.where((m) => m.progress > 0).toList())),
            SliverToBoxAdapter(
              child: Top10Rail(
                title: only == MediaType.movie
                    ? 'Top 10 Movies in India Today'
                    : only == MediaType.show
                    ? 'Top 10 Shows in India Today'
                    : 'Top 10 in India Today',
                items: tvSlice(3, 10, only: only),
              ),
            ),
            SliverToBoxAdapter(
              child: PosterRail(
                title: 'Only on IMAXX',
                large: true,
                items: tvCatalog.where((m) => m.original && (only == null || m.type == only)).toList(),
              ),
            ),
            SliverToBoxAdapter(
              child: PosterRail(
                title: 'Trending Now',
                items: tvSlice(5, 12, only: only),
              ),
            ),
            SliverToBoxAdapter(
              child: WideRail(title: 'Live & Upcoming Sports', items: tvSlice(11, 6), live: true),
            ),
            SliverToBoxAdapter(
              child: PosterRail(
                title: 'Gripping Thrillers',
                items: tvSlice(9, 12, only: only),
              ),
            ),
            SliverToBoxAdapter(
              child: PosterRail(
                title: 'Feel-Good Romance',
                items: tvSlice(15, 12, only: only),
              ),
            ),
            SliverToBoxAdapter(
              child: PosterRail(
                title: 'Because You Watched Project XYZ',
                items: tvSlice(19, 12, only: only),
              ),
            ),
            SliverToBoxAdapter(child: SizedBox(height: Gap.navHeight + 60 + MediaQuery.paddingOf(context).bottom)),
          ],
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
      if (_filter != null || _category != null)
        Pressable(
          onTap: () {
            _setFilter(null);
            setState(() => _category = null);
          },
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
      if (_filter != MediaType.movie)
        PillChip(label: 'Shows', selected: _filter == MediaType.show, onTap: () => _setFilter(MediaType.show)),
      if (_filter != MediaType.show)
        PillChip(label: 'Movies', selected: _filter == MediaType.movie, onTap: () => _setFilter(MediaType.movie)),
      PillChip(label: _category ?? 'Categories', dropdown: true, selected: _category != null, onTap: _openCategories),
      if (_filter == null) PillChip(label: 'Sports', onTap: () {}),
      if (_filter == null) PillChip(label: 'Kids', onTap: () {}),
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
                      MetaLine([media.isShow ? 'Series' : 'Film', ...media.genres, media.language], center: true),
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
                        const Expanded(
                          child: CtaButton(label: 'My List', icon: Icons.add_rounded, primary: false),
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
  const _CategoriesSheet({this.selected});
  final String? selected;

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
                for (final c in tvCategories)
                  InkWell(
                    onTap: () => Navigator.pop(context, c),
                    child: Padding(
                      padding: const EdgeInsets.symmetric(vertical: 14),
                      child: Text(
                        c,
                        textAlign: TextAlign.center,
                        style: (c == (selected ?? 'Home') ? AppText.h1 : AppText.h2).copyWith(
                          color: c == (selected ?? 'Home') ? AppColors.gold : AppColors.textMuted,
                          fontWeight: c == (selected ?? 'Home') ? FontWeight.w800 : FontWeight.w500,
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
