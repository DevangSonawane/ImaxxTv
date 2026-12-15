import 'dart:async';
import 'dart:ui';

import 'package:flutter/material.dart';
import 'package:google_fonts/google_fonts.dart';

import '../../data/mock_data.dart';
import '../../theme/app_theme.dart';
import '../../widgets/common.dart';
import '../../widgets/poster_art.dart';
import '../../widgets/world_switcher.dart';
import 'bites_player_screen.dart';

void openBite(BuildContext context, List<Media> list, int index) =>
    Navigator.of(context).push(SmoothRoute(BitesPlayerScreen(items: list, initial: index)));

/// IMAXX MINI Home (vertical Shorts): starts straight at Top 10, then latest rails and grids.
class BitesHomeScreen extends StatefulWidget {
  const BitesHomeScreen({super.key, required this.onWorldChanged});
  final ValueChanged<World> onWorldChanged;

  @override
  State<BitesHomeScreen> createState() => _BitesHomeScreenState();
}

class _BitesHomeScreenState extends State<BitesHomeScreen> {
  final _scroll = ScrollController();
  final _offset = ValueNotifier<double>(0);
  int _mood = 0;
  int _latestMood = 0;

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

  List<Media> _moodList(int mood) =>
      mood == 0 ? bitesCatalog : bitesCatalog.where((m) => m.genres.contains(biteMoods[mood])).toList();

  List<Media> get _filtered => _moodList(_mood);

  Widget _playRail(List<Media> items, {Key? key}) => AnimatedSwitcher(
    duration: const Duration(milliseconds: 280),
    child: SizedBox(
      key: key,
      height: 226,
      child: ListView.separated(
        scrollDirection: Axis.horizontal,
        padding: const EdgeInsets.fromLTRB(Gap.page, 14, Gap.page, 0),
        itemCount: items.length,
        separatorBuilder: (_, _) => const SizedBox(width: 8),
        itemBuilder: (_, i) => Pressable(
          onTap: () => openBite(context, items, i),
          child: SizedBox(width: 122, child: PlayPoster(media: items[i])),
        ),
      ),
    ),
  );

  @override
  Widget build(BuildContext context) {
    final top = MediaQuery.paddingOf(context).top;
    final top10 = _filtered;

    return Stack(
      children: [
        Container(
          height: 520,
          decoration: const BoxDecoration(
            gradient: LinearGradient(
              begin: Alignment.topCenter,
              end: Alignment.bottomCenter,
              colors: [Color(0x40F2C14E), Color(0x10C08A1E), AppColors.bg],
            ),
          ),
        ),
        CustomScrollView(
          controller: _scroll,
          slivers: [
            SliverToBoxAdapter(child: SizedBox(height: top + 76)),
            const SliverToBoxAdapter(
              child: Padding(
                padding: EdgeInsets.only(top: Gap.s, bottom: Gap.m),
                child: _PromoCarousel(),
              ),
            ),
            SliverToBoxAdapter(
              child: Padding(
                padding: const EdgeInsets.fromLTRB(Gap.page, Gap.s, Gap.page, Gap.m),
                child: Text('Top 10 in India Today', style: AppText.h2),
              ),
            ),
            SliverToBoxAdapter(
              child: SizedBox(
                height: 40,
                child: ListView.separated(
                  scrollDirection: Axis.horizontal,
                  padding: const EdgeInsets.symmetric(horizontal: Gap.page),
                  itemCount: biteMoods.length,
                  separatorBuilder: (_, _) => const SizedBox(width: 8),
                  itemBuilder: (_, i) => PillChip(
                    label: biteMoods[i],
                    selected: i == _mood,
                    accent: AppColors.ember,
                    onTap: () => setState(() => _mood = i),
                  ),
                ),
              ),
            ),
            SliverToBoxAdapter(
              child: AnimatedSwitcher(
                duration: const Duration(milliseconds: 280),
                child: SizedBox(
                  key: ValueKey(_mood),
                  height: 214,
                  child: ListView.separated(
                    scrollDirection: Axis.horizontal,
                    padding: const EdgeInsets.fromLTRB(Gap.page, 14, Gap.page, 0),
                    itemCount: top10.length.clamp(0, 10),
                    separatorBuilder: (_, _) => const SizedBox(width: 6),
                    itemBuilder: (_, i) =>
                        _RankedBite(media: top10[i], rank: i + 1, onTap: () => openBite(context, top10, i)),
                  ),
                ),
              ),
            ),
            SliverToBoxAdapter(
              child: Padding(
                padding: const EdgeInsets.fromLTRB(Gap.page, Gap.xl, Gap.page, Gap.m),
                child: Text('Latest on IMAXX MINI', style: AppText.h2),
              ),
            ),
            SliverToBoxAdapter(
              child: SizedBox(
                height: 40,
                child: ListView.separated(
                  scrollDirection: Axis.horizontal,
                  padding: const EdgeInsets.symmetric(horizontal: Gap.page),
                  itemCount: biteMoods.length,
                  separatorBuilder: (_, _) => const SizedBox(width: 8),
                  itemBuilder: (_, i) => PillChip(
                    label: biteMoods[i],
                    selected: i == _latestMood,
                    accent: AppColors.ember,
                    onTap: () => setState(() => _latestMood = i),
                  ),
                ),
              ),
            ),
            SliverToBoxAdapter(
              child: _playRail(_moodList(_latestMood).reversed.toList(), key: ValueKey('l$_latestMood')),
            ),
            _gridTitle('Non-Stop Drama!'),
            SliverToBoxAdapter(child: _playRail(bitesCatalog.skip(3).toList())),
            _gridTitle('Binge in One Go'),
            _grid(bitesCatalog),
            SliverToBoxAdapter(child: SizedBox(height: Gap.navHeight + 60 + MediaQuery.paddingOf(context).bottom)),
          ],
        ),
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
            child: WorldSwitcher(world: World.bites, onChanged: widget.onWorldChanged),
          ),
        ),
      ],
    );
  }

  Widget _gridTitle(String t) => SliverToBoxAdapter(
    child: Padding(
      padding: const EdgeInsets.fromLTRB(Gap.page, Gap.xl, Gap.page, Gap.m),
      child: Text(t, style: AppText.h2),
    ),
  );

  Widget _grid(List<Media> items) => SliverPadding(
    padding: const EdgeInsets.symmetric(horizontal: Gap.page),
    sliver: SliverGrid.builder(
      gridDelegate: const SliverGridDelegateWithFixedCrossAxisCount(
        crossAxisCount: 3,
        crossAxisSpacing: 8,
        mainAxisSpacing: 14,
        childAspectRatio: 0.52,
      ),
      itemCount: 6,
      itemBuilder: (_, i) => BiteTile(media: items[i], onTap: () => openBite(context, items, i)),
    ),
  );
}

class _RankedBite extends StatelessWidget {
  const _RankedBite({required this.media, required this.rank, required this.onTap});
  final Media media;
  final int rank;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    // Everything stays inside the 200dp box so the number is never clipped.
    return Pressable(
      onTap: onTap,
      child: SizedBox(
        width: rank == 10 ? 196 : 160,
        height: 200,
        child: Stack(
          children: [
            Positioned(right: 0, top: 0, bottom: 0, width: 116, child: PlayPoster(media: media)),
            Positioned(
              left: 0,
              bottom: 0,
              child: ShaderMask(
                shaderCallback: (r) => AppColors.emberGradient.createShader(r),
                child: Text(
                  '$rank',
                  style: GoogleFonts.anton(
                    fontSize: 92,
                    color: Colors.white,
                    height: 1.0,
                    shadows: const [Shadow(blurRadius: 12, color: Colors.black)],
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

/// Tall poster with the small round play button (Tadka style).
class PlayPoster extends StatelessWidget {
  const PlayPoster({super.key, required this.media});
  final Media media;

  @override
  Widget build(BuildContext context) {
    return ClipRRect(
      borderRadius: BorderRadius.circular(10),
      child: Stack(
        fit: StackFit.expand,
        children: [
          PosterArt(media: media, titleSize: 16, bottomInset: 30),
          Positioned(
            right: 8,
            bottom: 8,
            child: Container(
              width: 30,
              height: 30,
              decoration: BoxDecoration(
                color: Colors.black54,
                shape: BoxShape.circle,
                border: Border.all(color: Colors.white38),
              ),
              child: const Icon(Icons.play_arrow_rounded, size: 20),
            ),
          ),
        ],
      ),
    );
  }
}

class BiteTile extends StatelessWidget {
  const BiteTile({super.key, required this.media, required this.onTap});
  final Media media;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    return Pressable(
      onTap: onTap,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Expanded(
            child: ClipRRect(
              borderRadius: BorderRadius.circular(10),
              child: Stack(
                fit: StackFit.expand,
                children: [
                  PosterArt(media: media, titleSize: 15),
                  Positioned(
                    top: 6,
                    right: 6,
                    child: Container(
                      padding: const EdgeInsets.symmetric(horizontal: 5, vertical: 2),
                      decoration: BoxDecoration(color: Colors.black54, borderRadius: BorderRadius.circular(4)),
                      child: Text(media.duration, style: AppText.label),
                    ),
                  ),
                ],
              ),
            ),
          ),
          const SizedBox(height: 6),
          Text(
            media.tagline.isNotEmpty ? media.tagline : media.title,
            style: AppText.caption.copyWith(color: AppColors.text),
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
          ),
        ],
      ),
    );
  }
}

/// Auto-advancing promo banners at the top of IMAXX MINI.
class _PromoCarousel extends StatefulWidget {
  const _PromoCarousel();

  @override
  State<_PromoCarousel> createState() => _PromoCarouselState();
}

class _PromoCarouselState extends State<_PromoCarousel> {
  final _pc = PageController(viewportFraction: 0.92);
  Timer? _timer;
  int _page = 0;

  @override
  void initState() {
    super.initState();
    _timer = Timer.periodic(const Duration(seconds: 5), (_) {
      if (!_pc.hasClients) return;
      _pc.animateToPage(
        (_page + 1) % miniBanners.length,
        duration: const Duration(milliseconds: 600),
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

  void _open(PromoBanner b) {
    final shorts = b.shorts;
    if (shorts.isNotEmpty) openBite(context, shorts, 0);
  }

  @override
  Widget build(BuildContext context) {
    final w = MediaQuery.sizeOf(context).width * 0.92;
    return Column(
      children: [
        SizedBox(
          height: w * 9 / 16,
          child: PageView.builder(
            controller: _pc,
            itemCount: miniBanners.length,
            onPageChanged: (i) => setState(() => _page = i),
            itemBuilder: (_, i) {
              final b = miniBanners[i];
              return Padding(
                padding: const EdgeInsets.symmetric(horizontal: 5),
                child: Pressable(
                  scale: 0.98,
                  onTap: () => _open(b),
                  child: ClipRRect(
                    borderRadius: BorderRadius.circular(12),
                    child: Stack(
                      fit: StackFit.expand,
                      children: [
                        Image.asset(b.image, fit: BoxFit.cover),
                        const DecoratedBox(
                          decoration: BoxDecoration(
                            gradient: LinearGradient(
                              begin: Alignment.topCenter,
                              end: Alignment.bottomCenter,
                              colors: [Colors.transparent, Colors.black87],
                              stops: [0.35, 1],
                            ),
                          ),
                        ),
                        Positioned(
                          left: 14,
                          right: 14,
                          bottom: 12,
                          child: Row(
                            crossAxisAlignment: CrossAxisAlignment.end,
                            children: [
                              Expanded(
                                child: Column(
                                  crossAxisAlignment: CrossAxisAlignment.start,
                                  mainAxisSize: MainAxisSize.min,
                                  children: [
                                    Text(
                                      b.kicker,
                                      style: AppText.label.copyWith(color: AppColors.gold, letterSpacing: 1.8),
                                    ),
                                    const SizedBox(height: 3),
                                    Text(
                                      b.title.title,
                                      style: AppText.h2,
                                      maxLines: 1,
                                      overflow: TextOverflow.ellipsis,
                                    ),
                                    Text(
                                      b.headline,
                                      style: AppText.caption.copyWith(color: AppColors.text),
                                      maxLines: 1,
                                      overflow: TextOverflow.ellipsis,
                                    ),
                                  ],
                                ),
                              ),
                              const SizedBox(width: 10),
                              Container(
                                padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 7),
                                decoration: BoxDecoration(
                                  gradient: AppColors.goldGradient,
                                  borderRadius: BorderRadius.circular(20),
                                ),
                                child: Row(
                                  mainAxisSize: MainAxisSize.min,
                                  children: [
                                    const Icon(Icons.play_arrow_rounded, size: 18, color: AppColors.onGold),
                                    const SizedBox(width: 2),
                                    Text('Watch', style: AppText.label.copyWith(color: AppColors.onGold)),
                                  ],
                                ),
                              ),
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
        ),
        const SizedBox(height: 10),
        Row(
          mainAxisAlignment: MainAxisAlignment.center,
          children: [
            for (var i = 0; i < miniBanners.length; i++)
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
