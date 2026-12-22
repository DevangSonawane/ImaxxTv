import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart' show ScrollCacheExtent;

import '../../../core/api/api_client.dart';
import '../../../core/catalogue/catalogue_repository.dart';
import '../../../data/mock_data.dart';
import '../../../theme/app_theme.dart';
import '../../../widgets/art_image.dart';
import '../tv_theme.dart';
import '../widgets/tv_focusable.dart';
import '../widgets/tv_rails.dart';
import '../widgets/tv_page.dart';
import 'tv_browse_screen.dart';
import 'tv_player_screen.dart';
import 'tv_sign_in_page.dart';
import 'tv_title_actions.dart';

/// Big-screen title page (`GET /titles/{slug}`): art, info, Play / Trailer /
/// My List, seasons + episodes for series, and "More like this".
class TvDetailsScreen extends StatefulWidget {
  const TvDetailsScreen({super.key, required this.media});
  final Media media;

  static Route<void> route(Media m) => PageRouteBuilder(
    pageBuilder: (_, _, _) => TvDetailsScreen(media: m),
    transitionsBuilder: (_, a, _, child) => FadeTransition(opacity: a, child: child),
  );

  @override
  State<TvDetailsScreen> createState() => _TvDetailsScreenState();
}

class _TvDetailsScreenState extends State<TvDetailsScreen> {
  late TitleView _view = TitleView(media: widget.media);
  String? _error;
  List<Media> _similar = const [];
  int _season = 1;
  List<Episode> _episodes = const [];

  /// After rating here; until then the title page's own.
  ({MyReview? mine, RatingSummary summary})? _rated;
  MyReview? get _mine => _rated != null ? _rated!.mine : _view.detail?.myReview;
  RatingSummary get _rating => _rated?.summary ?? _view.detail?.rating ?? const RatingSummary();

  @override
  void initState() {
    super.initState();
    catalogue.watched.addListener(_load);
    _load();
  }

  @override
  void dispose() {
    catalogue.watched.removeListener(_load);
    super.dispose();
  }

  Future<void> _load() async {
    try {
      final v = await catalogue.title(widget.media);
      if (!mounted) return;
      setState(() {
        _view = v;
        _rated = null;
        _season = v.resume?.seasonNumber ?? (v.seasons.isEmpty ? 1 : v.seasons.first.seasonNumber);
      });
      if (v.media.isShow && v.media.fromApi) _loadEpisodes();
    } on ApiException catch (e) {
      if (mounted) setState(() => _error = e.code == 'TITLE_NOT_FOUND' ? 'This title isn\'t available.' : e.message);
    }
    try {
      final sim = await catalogue.similar(_view.media);
      if (mounted) setState(() => _similar = sim);
    } on ApiException catch (_) {}
  }

  Future<void> _loadEpisodes() async {
    final season = _season;
    try {
      final eps = await catalogue.episodes(_view.media, season);
      if (mounted && season == _season) setState(() => _episodes = eps);
    } on ApiException catch (_) {}
  }

  void _selectSeason(int n) {
    if (n == _season) return;
    setState(() {
      _season = n;
      _episodes = const [];
    });
    _loadEpisodes();
  }

  /// Rating and reporting need a profile; signed out → the sign-in screen.
  bool _signedIn() {
    if (catalogue.hasProfile) return true;
    Navigator.of(context).push(TvSignInScreen.route());
    return false;
  }

  Future<void> _rate() async {
    if (!_signedIn()) return;
    final r = await Navigator.of(context)
        .push(tvRoute<({MyReview? mine, RatingSummary summary})>(TvRatingScreen(media: _view.media, mine: _mine)));
    if (r != null && mounted) setState(() => _rated = r);
  }

  void _report() {
    if (!_signedIn()) return;
    Navigator.of(context).push(tvRoute<void>(TvReportScreen(titleId: _view.media.id, name: _view.media.title)));
  }

  Future<void> _toggleList() async {
    final m = _view.media;
    final messenger = ScaffoldMessenger.of(context);
    try {
      final inList = await catalogue.toggleWatchlist(m);
      messenger.showSnackBar(
        SnackBar(content: Text(inList ? 'Added to My List' : 'Removed from My List', style: TvText.bodyStrong)),
      );
    } on ApiException catch (e) {
      messenger.showSnackBar(SnackBar(content: Text(e.message, style: TvText.bodyStrong)));
    }
  }

  Widget _links(String title, List<(String, Route<void>)> links) => links.isEmpty
      ? const SizedBox.shrink()
      : Padding(
          padding: const EdgeInsets.fromLTRB(TvSize.safeX, 60, TvSize.safeX, 0),
          child: FocusTraversalGroup(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(title, style: TvText.rail),
                const SizedBox(height: 20),
                Wrap(
                  spacing: 16,
                  runSpacing: 16,
                  children: [
                    for (final (name, route) in links)
                      TvButton(label: name, onSelect: () => Navigator.of(context).push(route)),
                  ],
                ),
              ],
            ),
          ),
        );

  @override
  Widget build(BuildContext context) {
    final m = _view.media;
    final d = _view.detail;
    final hasTrailer = m.fromApi ? m.hasTrailer == true : m.trailer != null;
    final canPlay = (m.fromApi && !_view.isComingSoon) || m.trailer != null;
    final director = d?.crewWithRole('director').map((c) => c.name).join(', ') ?? m.director;
    final art = m.bannerArt ?? m.landscapeArt;
    return Scaffold(
      backgroundColor: AppColors.bg,
      body: Stack(
        children: [
          Positioned(
            top: 0,
            right: 0,
            width: TvSize.w * 0.7,
            height: TvSize.h * 0.8,
            child: art == null
                ? ColoredBox(color: m.palette.a)
                : ArtImage(art, fallback: ColoredBox(color: m.palette.a)),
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
                        Text(m.title, style: TvText.display),
                        const SizedBox(height: 16),
                        Text(
                          [...m.metaParts, if (m.language.isNotEmpty) m.language].join('   '),
                          style: TvText.bodyStrong.copyWith(color: AppColors.textMuted),
                        ),
                        const SizedBox(height: 8),
                        Text(
                          [if (!_rating.isEmpty) '★ ${_rating.label} (${_rating.count})', ...m.genres].join(' · '),
                          style: TvText.caption,
                        ),
                        if (_view.isComingSoon) ...[
                          const SizedBox(height: 12),
                          Text(_view.playLabel, style: TvText.bodyStrong.copyWith(color: AppColors.gold)),
                        ],
                        if (_error != null) ...[
                          const SizedBox(height: 12),
                          Text(_error!, style: TvText.bodyStrong.copyWith(color: AppColors.live)),
                        ],
                        const SizedBox(height: 20),
                        Text(m.description, maxLines: 5, overflow: TextOverflow.ellipsis, style: TvText.body),
                        const SizedBox(height: 16),
                        Text(
                          [
                            if (m.cast.isNotEmpty) 'Starring: ${m.cast.join(', ')}',
                            if (director != null && director.isNotEmpty) 'Director: $director',
                          ].join('\n'),
                          maxLines: 3,
                          overflow: TextOverflow.ellipsis,
                          style: TvText.caption,
                        ),
                        const SizedBox(height: 36),
                        FocusTraversalGroup(
                          child: Wrap(
                            spacing: 20,
                            runSpacing: 16,
                            children: [
                              if (canPlay)
                                TvButton(
                                  label: m.fromApi ? _view.playLabel : (m.progress > 0 ? 'Resume' : 'Play Trailer'),
                                  icon: Icons.play_arrow_rounded,
                                  autofocus: true,
                                  onSelect: () => tvPlay(context, m),
                                ),
                              if (m.fromApi && hasTrailer)
                                TvButton(
                                  label: 'Trailer',
                                  icon: Icons.movie_outlined,
                                  onSelect: () => tvPlayTrailer(context, m),
                                ),
                              ListenableBuilder(
                                listenable: catalogue,
                                builder: (context, _) => TvButton(
                                  label: 'My List',
                                  icon: catalogue.isInWatchlist(m) ? Icons.check_rounded : Icons.add_rounded,
                                  autofocus: !canPlay,
                                  onSelect: _toggleList,
                                ),
                              ),
                              if (m.fromApi) ...[
                                TvButton(
                                  label: _mine == null ? 'Rate' : 'Rated ${_mine!.rating}/5',
                                  icon: _mine == null ? Icons.star_outline_rounded : Icons.star_rounded,
                                  onSelect: _rate,
                                ),
                                TvButton(label: 'Report', icon: Icons.flag_outlined, onSelect: _report),
                              ],
                            ],
                          ),
                        ),
                      ],
                    ),
                  ),
                ),
              ),
              if (m.fromApi && m.isShow) ...[
                const SizedBox(height: 60),
                if (_view.seasons.length > 1)
                  FocusTraversalGroup(
                    child: Padding(
                      padding: const EdgeInsets.only(left: TvSize.safeX, bottom: 16),
                      child: Row(
                        children: [
                          for (final s in _view.seasons) ...[
                            TvButton(
                              label: s.seasonNumber == _season ? '● ${s.label}' : s.label,
                              onSelect: () => _selectSeason(s.seasonNumber),
                            ),
                            const SizedBox(width: 16),
                          ],
                        ],
                      ),
                    ),
                  ),
                _EpisodeRail(media: m, episodes: _episodes, title: 'Episodes'),
              ],
              if (d != null) ...[
                _links('Cast & crew', [
                  for (final p in {
                    for (final c in [...d.cast, ...d.crew]) c.personId: c,
                  }.values.take(12))
                    (p.name, tvRoute<void>(TvPersonScreen(id: p.personId, name: p.name))),
                ]),
                _links('Categories', [
                  for (final c in d.categories) (c.name, TvBrowseScreen.route(c.name, BrowseFilter(category: c.slug))),
                ]),
              ],
              const SizedBox(height: 60),
              TvRail(
                title: 'More Like This',
                items: _similar,
                onOpen: (x) => Navigator.of(context).pushReplacement(TvDetailsScreen.route(x)),
              ),
            ],
          ),
        ],
      ),
    );
  }
}

/// Wide episode cards: thumbnail, "3. The Well", runtime and progress. OK plays it.
class _EpisodeRail extends StatelessWidget {
  const _EpisodeRail({required this.media, required this.episodes, required this.title});
  final Media media;
  final List<Episode> episodes;
  final String title;

  @override
  Widget build(BuildContext context) {
    if (episodes.isEmpty) return const SizedBox.shrink();
    return FocusTraversalGroup(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Padding(
            padding: const EdgeInsets.only(left: TvSize.safeX, bottom: 12),
            child: Text(title, style: TvText.rail),
          ),
          SizedBox(
            height: TvSize.wideH * TvSize.focusScale + 90,
            child: ListView.separated(
              scrollDirection: Axis.horizontal,
              clipBehavior: Clip.none,
              padding: const EdgeInsets.symmetric(horizontal: TvSize.safeX - 8, vertical: 12),
              itemCount: episodes.length,
              separatorBuilder: (_, _) => const SizedBox(width: TvSize.gap),
              itemBuilder: (_, i) {
                final e = episodes[i];
                final art = Media(
                  id: '${media.id}-${e.id}',
                  title: '',
                  type: media.type,
                  seed: media.seed + e.episodeNumber,
                  landscapeArt: e.thumbnailUrl ?? media.landscapeArt,
                  progress: e.progress?.fraction ?? 0,
                );
                return SizedBox(
                  width: TvSize.wideW,
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      TvFocusable(
                        onSelect: () => tvPlay(context, media, episode: e),
                        child: SizedBox(
                          width: TvSize.wideW,
                          height: TvSize.wideH,
                          child: TvArt(media: art, showTitle: false),
                        ),
                      ),
                      const SizedBox(height: 12),
                      Text(
                        '${e.episodeNumber}. ${e.title}${e.isFree ? '  · FREE' : ''}',
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: TvText.bodyStrong,
                      ),
                      if (e.durationSeconds != null) Text(formatRuntime(e.durationSeconds!), style: TvText.caption),
                    ],
                  ),
                );
              },
            ),
          ),
        ],
      ),
    );
  }
}
