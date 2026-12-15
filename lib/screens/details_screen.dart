import 'package:flutter/material.dart';

import '../data/mock_data.dart';
import '../theme/app_theme.dart';
import '../widgets/common.dart';
import '../widgets/poster_art.dart';
import '../widgets/rails.dart';
import 'trailer_player_screen.dart';

class DetailsScreen extends StatefulWidget {
  const DetailsScreen({super.key, required this.media});
  final Media media;

  @override
  State<DetailsScreen> createState() => _DetailsScreenState();
}

class _DetailsScreenState extends State<DetailsScreen> {
  int _tab = 0;
  bool _inList = false;

  @override
  Widget build(BuildContext context) {
    final m = widget.media;
    final top = MediaQuery.paddingOf(context).top;
    final tabs = [if (m.isShow) 'Episodes', 'More Like This', 'Trailers & More'];
    final extras = extrasByTitle[m.id.split('-clip-').first] ?? const <Extra>[];
    final similar = tvCatalog.where((t) => t.id != m.id).toList();

    return Scaffold(
      body: CustomScrollView(
        slivers: [
          SliverToBoxAdapter(
            child: Stack(
              children: [
                AspectRatio(
                  aspectRatio: 16 / 11,
                  child: Stack(
                    fit: StackFit.expand,
                    children: [
                      PosterArt(media: m, landscape: true, showTitle: false, showBrand: false),
                      const DecoratedBox(
                        decoration: BoxDecoration(
                          gradient: LinearGradient(
                            begin: Alignment.topCenter,
                            end: Alignment.bottomCenter,
                            colors: [Colors.black45, Colors.transparent, AppColors.bg],
                            stops: [0, 0.4, 1],
                          ),
                        ),
                      ),
                      Center(
                        child: Pressable(
                          onTap: () => playTitle(context, m),
                          child: Container(
                            width: 64,
                            height: 64,
                            decoration: BoxDecoration(
                              color: Colors.black38,
                              shape: BoxShape.circle,
                              border: Border.all(color: Colors.white, width: 2),
                            ),
                            child: const Icon(Icons.play_arrow_rounded, size: 40),
                          ),
                        ),
                      ),
                    ],
                  ),
                ),
                Positioned(
                  top: top + 8,
                  right: 12,
                  child: Row(
                    children: [
                      _roundIcon(Icons.cast_rounded, () {}),
                      const SizedBox(width: 10),
                      _roundIcon(Icons.close_rounded, () => Navigator.pop(context)),
                    ],
                  ),
                ),
              ],
            ),
          ),
          SliverPadding(
            padding: const EdgeInsets.symmetric(horizontal: Gap.page),
            sliver: SliverList.list(
              children: [
                if (m.original)
                  Text(
                    'IMAXX ${m.isShow ? 'SERIES' : 'FILM'}',
                    style: AppText.label.copyWith(color: AppColors.gold, letterSpacing: 2.5),
                  ),
                const SizedBox(height: 4),
                Text(m.title, style: AppText.display),
                const SizedBox(height: 10),
                Row(
                  children: [
                    Text('${m.year}', style: AppText.caption),
                    const SizedBox(width: 10),
                    _box(m.rating),
                    const SizedBox(width: 10),
                    Text(m.duration, style: AppText.caption),
                    const SizedBox(width: 10),
                    _box('4K'),
                    const SizedBox(width: 6),
                    _box('Dolby'),
                  ],
                ),
                if (m.rank != null || m.seed % 2 == 0) ...[
                  const SizedBox(height: 10),
                  Row(
                    children: [
                      const GoldBadge('TOP 10'),
                      const SizedBox(width: 8),
                      Text('#${m.seed % 10 + 1} in ${m.isShow ? 'Shows' : 'Movies'} Today', style: AppText.bodyStrong),
                    ],
                  ),
                ],
                const SizedBox(height: 16),
                CtaButton(
                  label: m.isShow ? 'Play S1 E1' : 'Play',
                  icon: Icons.play_arrow_rounded,
                  height: 46,
                  onTap: () => playTitle(context, m),
                ),
                const SizedBox(height: 10),
                if (m.trailer != null)
                  CtaButton(
                    label: 'Watch Trailer',
                    icon: Icons.movie_outlined,
                    primary: false,
                    height: 46,
                    onTap: () => openTrailer(context, m),
                  )
                else
                  CtaButton(label: 'Download', icon: Icons.download_rounded, primary: false, height: 46),
                const SizedBox(height: 16),
                Text(m.description, style: AppText.body.copyWith(color: AppColors.text)),
                const SizedBox(height: 10),
                Text(
                  'Starring: ${m.cast.join(', ')}',
                  style: AppText.caption,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                ),
                if (m.director != null) Text('Director: ${m.director}', style: AppText.caption),
                const SizedBox(height: 18),
                Row(
                  children: [
                    _action(
                      _inList ? Icons.check_rounded : Icons.add_rounded,
                      'My List',
                      () => setState(() => _inList = !_inList),
                    ),
                    _action(Icons.thumb_up_alt_outlined, 'Rate', () {}),
                    _action(Icons.send_outlined, 'Share', () {}),
                    if (m.isShow) _action(Icons.download_for_offline_outlined, 'Download Season', () {}),
                  ],
                ),
                const SizedBox(height: 18),
                _tabs(tabs),
              ],
            ),
          ),
          if (tabs[_tab] == 'Episodes')
            SliverList.builder(itemCount: m.episodes, itemBuilder: (_, i) => _episode(m, i))
          else if (tabs[_tab] == 'More Like This')
            SliverPadding(
              padding: const EdgeInsets.all(Gap.page),
              sliver: SliverGrid.builder(
                gridDelegate: const SliverGridDelegateWithFixedCrossAxisCount(
                  crossAxisCount: 3,
                  mainAxisSpacing: 8,
                  crossAxisSpacing: 8,
                  childAspectRatio: 0.7,
                ),
                itemCount: similar.length,
                itemBuilder: (_, i) => PosterCard(media: similar[i]),
              ),
            )
          else
            SliverList.builder(itemCount: extras.length, itemBuilder: (_, i) => _trailer(m, extras[i])),
          const SliverToBoxAdapter(child: SizedBox(height: 40)),
        ],
      ),
    );
  }

  Widget _roundIcon(IconData i, VoidCallback onTap) => Pressable(
    onTap: onTap,
    child: Glass(
      radius: 20,
      blur: 12,
      color: Colors.black45,
      child: SizedBox(width: 36, height: 36, child: Icon(i, size: 20)),
    ),
  );

  Widget _box(String t) => Container(
    padding: const EdgeInsets.symmetric(horizontal: 5, vertical: 1.5),
    decoration: BoxDecoration(color: AppColors.surfaceHigh, borderRadius: BorderRadius.circular(3)),
    child: Text(t, style: AppText.label.copyWith(color: AppColors.textMuted)),
  );

  Widget _action(IconData icon, String label, VoidCallback onTap) => Expanded(
    child: Pressable(
      onTap: onTap,
      child: Column(
        children: [
          AnimatedSwitcher(
            duration: const Duration(milliseconds: 220),
            transitionBuilder: (c, a) => ScaleTransition(scale: a, child: c),
            child: Icon(icon, key: ValueKey(icon), size: 26),
          ),
          const SizedBox(height: 6),
          Text(label, style: AppText.caption, textAlign: TextAlign.center),
        ],
      ),
    ),
  );

  Widget _tabs(List<String> tabs) => Container(
    decoration: const BoxDecoration(
      border: Border(top: BorderSide(color: AppColors.stroke)),
    ),
    child: Row(
      children: [
        for (var i = 0; i < tabs.length; i++)
          GestureDetector(
            onTap: () => setState(() => _tab = i),
            child: AnimatedContainer(
              duration: const Duration(milliseconds: 220),
              margin: const EdgeInsets.only(right: 20),
              padding: const EdgeInsets.only(top: 12, bottom: 8),
              decoration: BoxDecoration(
                border: Border(top: BorderSide(color: i == _tab ? AppColors.gold : Colors.transparent, width: 3)),
              ),
              child: Text(
                tabs[i],
                style: AppText.bodyStrong.copyWith(color: i == _tab ? AppColors.text : AppColors.textMuted),
              ),
            ),
          ),
      ],
    ),
  );

  Widget _episode(Media m, int i) {
    final ep = Media(
      id: '${m.id}e$i',
      title: m.title,
      type: m.type,
      seed: m.seed + i + 1,
      landscapeArt: m.landscapeArt,
    );
    return Pressable(
      onTap: () => playTitle(context, m),
      child: Padding(
        padding: const EdgeInsets.fromLTRB(Gap.page, 8, Gap.page, 14),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              children: [
                ClipRRect(
                  borderRadius: BorderRadius.circular(6),
                  child: SizedBox(
                    width: 128,
                    height: 72,
                    child: Stack(
                      fit: StackFit.expand,
                      children: [
                        PosterArt(media: ep, landscape: true, showTitle: false),
                        const Center(child: Icon(Icons.play_circle_outline_rounded, size: 32)),
                      ],
                    ),
                  ),
                ),
                const SizedBox(width: 12),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text('${i + 1}. Episode ${String.fromCharCode(65 + i % 26)}${i + 1}', style: AppText.bodyStrong),
                      const SizedBox(height: 2),
                      Text('${42 + i % 9}m', style: AppText.caption),
                    ],
                  ),
                ),
                const Icon(Icons.download_rounded, color: AppColors.textMuted),
              ],
            ),
            const SizedBox(height: 8),
            Text(
              'Placeholder episode summary. Something unexpected changes everything for our heroes.',
              style: AppText.body.copyWith(fontSize: 13),
            ),
          ],
        ),
      ),
    );
  }

  Widget _trailer(Media m, Extra x) {
    final t = Media(id: '${m.id}-${x.videoId}', title: m.title, type: m.type, seed: m.seed, landscapeArt: x.thumb);
    return Pressable(
      scale: 0.98,
      onTap: x.playable ? () => openTrailer(context, m) : () {},
      child: Padding(
        padding: const EdgeInsets.fromLTRB(Gap.page, 12, Gap.page, 6),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            ClipRRect(
              borderRadius: BorderRadius.circular(8),
              child: AspectRatio(
                aspectRatio: 16 / 9,
                child: Stack(
                  fit: StackFit.expand,
                  children: [
                    PosterArt(media: t, landscape: true, showTitle: false),
                    Center(
                      child: Icon(
                        x.playable ? Icons.play_circle_outline_rounded : Icons.smart_display_outlined,
                        size: 48,
                      ),
                    ),
                  ],
                ),
              ),
            ),
            const SizedBox(height: 8),
            Text(x.label, style: AppText.bodyStrong),
          ],
        ),
      ),
    );
  }
}
