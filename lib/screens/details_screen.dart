import 'package:flutter/material.dart';

import '../core/api/api_client.dart';
import '../core/catalogue/catalogue_repository.dart';
import '../core/downloads/downloads.dart';
import '../data/mock_data.dart';
import '../theme/app_theme.dart';
import '../widgets/common.dart';
import '../widgets/poster_art.dart';
import '../widgets/rails.dart';
import 'browse_screen.dart';
import 'downloads_screen.dart';
import 'help/report_sheet.dart';
import 'links.dart';
import 'person_screen.dart';
import 'reviews/reviews.dart';
import 'trailer_player_screen.dart';

class DetailsScreen extends StatefulWidget {
  const DetailsScreen({super.key, required this.media});
  final Media media;

  @override
  State<DetailsScreen> createState() => _DetailsScreenState();
}

class _DetailsScreenState extends State<DetailsScreen> {
  int _tab = 0;
  late TitleView _view = TitleView(media: widget.media);
  String? _error;
  List<Media> _similar = const [];
  int _season = 1;
  List<Episode>? _episodes;
  bool _episodesFailed = false;

  /// After rating here; until then the title page's own.
  RatingChange? _rated;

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

  /// `GET /titles/{slug}` → episodes of the first season and "More like this".
  Future<void> _load() async {
    try {
      final v = await catalogue.title(widget.media);
      if (!mounted) return;
      setState(() {
        _view = v;
        _rated = null;
        _error = null;
        final r = v.resume?.seasonNumber;
        _season = r ?? (v.seasons.isEmpty ? 1 : v.seasons.first.seasonNumber);
      });
      if (v.media.isShow) _loadEpisodes();
    } on ApiException catch (e) {
      if (!mounted) return;
      setState(() => _error = e.code == 'TITLE_NOT_FOUND' ? 'This title isn\'t available.' : e.message);
    }
    try {
      final sim = await catalogue.similar(_view.media);
      if (mounted) setState(() => _similar = sim);
    } on ApiException catch (_) {}
  }

  Future<void> _loadEpisodes() async {
    setState(() {
      _episodes = null;
      _episodesFailed = false;
    });
    final season = _season;
    try {
      final eps = await catalogue.episodes(_view.media, season);
      if (mounted && season == _season) setState(() => _episodes = eps);
    } on ApiException catch (_) {
      if (mounted) setState(() => _episodesFailed = true);
    }
  }

  Future<void> _rate() async {
    final r = await showRatingSheet(context, _view.media, _mine);
    if (r != null && mounted) setState(() => _rated = r);
  }

  void _share() => shareTitle(context, _view.media);

  void _report() => showReportSheet(context, titleId: _view.media.id, name: _view.media.title);

  void _openReviews() => Navigator.of(context).push(SmoothRoute<void>(ReviewsScreen(media: _view.media)));

  /// The Download button of a movie or episode: start, else what its state allows.
  void _download([Episode? e]) {
    final i = downloads.find(_view.media.titleId, episodeId: e?.id);
    switch (i?.state) {
      case null:
        startDownload(context, _view.media, episode: e);
      case DownloadState.ready:
        playDownload(context, i!);
      case DownloadState.paused || DownloadState.failed:
        downloads.resume(i!);
      default:
        Navigator.of(context).push(SmoothRoute<void>(const DownloadsScreen()));
    }
  }

  bool _addingSeason = false;

  /// Queues every episode of the season; stops at the first one that is refused.
  Future<void> _downloadSeason() async {
    final eps = _episodes;
    if (eps == null || eps.isEmpty || _addingSeason) return;
    setState(() => _addingSeason = true);
    var added = 0;
    for (final e in eps) {
      if (!mounted || !await startDownload(context, _view.media, episode: e, quiet: true)) break;
      added++;
    }
    if (!mounted) return;
    setState(() => _addingSeason = false);
    if (added == eps.length) {
      _notice('Downloading $added ${added == 1 ? 'episode' : 'episodes'}. See My Space → Downloads.');
    }
  }

  void _notice(String text) => ScaffoldMessenger.of(context)
    ..hideCurrentSnackBar()
    ..showSnackBar(SnackBar(content: Text(text)));

  void _pickSeason() async {
    final picked = await showModalBottomSheet<int>(
      context: context,
      backgroundColor: AppColors.surface,
      builder: (sheet) => SafeArea(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            for (final s in _view.seasons)
              ListTile(
                title: Text(s.label, style: s.seasonNumber == _season ? AppText.h2 : AppText.bodyStrong),
                subtitle: Text('${s.episodeCount} episodes', style: AppText.caption),
                onTap: () => Navigator.pop(sheet, s.seasonNumber),
              ),
          ],
        ),
      ),
    );
    if (picked == null || picked == _season) return;
    setState(() => _season = picked);
    _loadEpisodes();
  }

  /// Badges from the title's playback info (bundled titles keep the marketing ones).
  List<String> get _qualityBoxes {
    final d = _view.detail;
    if (d == null) return const ['4K', 'Dolby'];
    final res = d.playback?.resolutions ?? const [];
    return [
      if (res.contains('2160p')) '4K' else if (res.contains('1080p') || res.contains('720p')) 'HD',
      if ((d.playback?.subtitles ?? const []).isNotEmpty) 'CC',
    ];
  }

  String? get _accessLine {
    final a = _view.detail?.access;
    if (a == null) return null;
    final parts = [
      if (a.types.contains('free')) 'Free to watch',
      if (a.types.contains('subscription')) 'Included with subscription',
      if (a.types.contains('rent') && a.rentPrice != null)
        'Rent ₹${a.rentPrice}${a.rentWindowHours == null ? '' : ' · ${a.rentWindowHours} h'}',
      if (a.types.contains('buy') && a.buyPrice != null) 'Buy ₹${a.buyPrice}',
    ];
    return parts.isEmpty ? null : parts.join('  ·  ');
  }

  @override
  Widget build(BuildContext context) {
    final m = _view.media;
    final d = _view.detail;
    final top = MediaQuery.paddingOf(context).top;
    final tabs = [if (m.isShow) 'Episodes', 'More Like This', 'Trailers & More'];
    if (_tab >= tabs.length) _tab = 0;
    final extras = m.fromApi
        ? [if (m.hasTrailer == true) const Extra('', 'Official Trailer', playable: true)]
        : extrasByTitle[m.titleId] ?? const <Extra>[];
    final similar = _similar;
    final hasTrailer = m.fromApi ? m.hasTrailer == true : m.trailer != null;
    final access = _accessLine;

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
                  child: Row(children: [_roundIcon(Icons.close_rounded, () => Navigator.pop(context))]),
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
                Wrap(
                  spacing: 10,
                  runSpacing: 6,
                  crossAxisAlignment: WrapCrossAlignment.center,
                  children: [
                    if (m.year > 0) Text('${m.year}', style: AppText.caption),
                    if (m.rating.isNotEmpty) _box(m.rating),
                    if (m.duration.isNotEmpty) Text(m.duration, style: AppText.caption),
                    if (m.language.isNotEmpty && m.fromApi) Text(m.language, style: AppText.caption),
                    for (final b in _qualityBoxes) _box(b),
                  ],
                ),
                if (m.rank != null) ...[
                  const SizedBox(height: 10),
                  Row(
                    children: [
                      const GoldBadge('TOP 10'),
                      const SizedBox(width: 8),
                      Text('#${m.rank} in India Today', style: AppText.bodyStrong),
                    ],
                  ),
                ],
                if (d != null) ...[
                  const SizedBox(height: 10),
                  Pressable(
                    onTap: _openReviews,
                    child: Row(
                      children: [
                        const Icon(Icons.star_rounded, size: 18, color: AppColors.gold),
                        const SizedBox(width: 4),
                        if (_rating.isEmpty)
                          Text('No ratings yet', style: AppText.caption)
                        else ...[
                          Text(_rating.label, style: AppText.bodyStrong),
                          const SizedBox(width: 6),
                          Text('${_rating.count} ${_rating.count == 1 ? 'rating' : 'ratings'}', style: AppText.caption),
                        ],
                        const Icon(Icons.chevron_right_rounded, size: 18, color: AppColors.textDim),
                      ],
                    ),
                  ),
                ],
                if (_error != null) ...[
                  const SizedBox(height: 12),
                  Text(_error!, style: AppText.bodyStrong.copyWith(color: AppColors.live)),
                ],
                if (access != null) ...[
                  const SizedBox(height: 10),
                  Text(access, style: AppText.caption.copyWith(color: AppColors.gold)),
                ],
                const SizedBox(height: 16),
                CtaButton(
                  label: _view.playLabel,
                  icon: _view.isComingSoon ? Icons.schedule_rounded : Icons.play_arrow_rounded,
                  height: 46,
                  primary: !_view.isComingSoon,
                  onTap: _view.isComingSoon ? null : () => playTitle(context, m),
                ),
                if ((_view.resume?.fraction ?? 0) > 0) ...[
                  const SizedBox(height: 6),
                  ClipRRect(
                    borderRadius: BorderRadius.circular(2),
                    child: LinearProgressIndicator(
                      value: _view.resume!.fraction,
                      minHeight: 3,
                      backgroundColor: AppColors.surfaceHigh,
                      color: AppColors.gold,
                    ),
                  ),
                ],
                const SizedBox(height: 10),
                if (hasTrailer)
                  CtaButton(
                    label: 'Watch Trailer',
                    icon: Icons.movie_outlined,
                    primary: false,
                    height: 46,
                    onTap: () => openTrailer(context, m),
                  ),
                // A series is downloaded by episode or season.
                if (!m.isShow && (d?.downloadsAllowed ?? false) && !_view.isComingSoon) ...[
                  if (hasTrailer) const SizedBox(height: 10),
                  ListenableBuilder(
                    listenable: downloads,
                    builder: (context, _) {
                      final i = downloads.find(m.titleId);
                      return CtaButton(
                        label: switch (i?.state) {
                          null => 'Download',
                          DownloadState.ready => 'Play download',
                          DownloadState.paused => 'Resume download',
                          DownloadState.failed => 'Try download again',
                          DownloadState.queued => 'Waiting to download',
                          DownloadState.downloading => 'Downloading ${(i!.fraction * 100).round()}%',
                        },
                        icon: i?.isReady ?? false ? Icons.download_done_rounded : Icons.download_rounded,
                        primary: false,
                        height: 46,
                        onTap: _download,
                      );
                    },
                  ),
                ],
                const SizedBox(height: 16),
                Text(m.description, style: AppText.body.copyWith(color: AppColors.text)),
                if (d != null && d.contentWarnings.isNotEmpty) ...[
                  const SizedBox(height: 6),
                  Text('Contains: ${d.contentWarnings.join(', ')}', style: AppText.caption),
                ],
                const SizedBox(height: 10),
                if (d != null && d.cast.isNotEmpty)
                  _people('Starring', d.cast)
                else if (m.cast.isNotEmpty)
                  Text(
                    'Starring: ${m.cast.join(', ')}',
                    style: AppText.caption,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                  ),
                if (d != null && d.crewWithRole('director').isNotEmpty)
                  _people('Director', d.crewWithRole('director').toList())
                else if (m.director != null)
                  Text('Director: ${m.director}', style: AppText.caption),
                if (d != null) ..._moreInfo(d),
                const SizedBox(height: 18),
                Row(
                  children: [
                    ListenableBuilder(
                      listenable: catalogue,
                      builder: (context, _) => _action(
                        catalogue.isInWatchlist(m) ? Icons.check_rounded : Icons.add_rounded,
                        'My List',
                        () => toggleMyList(context, m),
                      ),
                    ),
                    _action(
                      _mine == null ? Icons.star_outline_rounded : Icons.star_rounded,
                      _mine == null ? 'Rate' : 'Rated ${_mine!.rating}/5',
                      _rate,
                    ),
                    _action(Icons.send_outlined, 'Share', _share),
                    if (m.isShow && (d?.downloadsAllowed ?? false))
                      _action(
                        Icons.download_for_offline_outlined,
                        _addingSeason ? 'Adding…' : 'Download Season',
                        _downloadSeason,
                      ),
                    if (m.fromApi) _action(Icons.flag_outlined, 'Report', _report),
                  ],
                ),
                const SizedBox(height: 18),
                _tabs(tabs),
              ],
            ),
          ),
          if (tabs[_tab] == 'Episodes') ...[
            if (_view.seasons.length > 1)
              SliverToBoxAdapter(
                child: Padding(
                  padding: const EdgeInsets.fromLTRB(Gap.page, 4, Gap.page, 8),
                  child: Align(
                    alignment: Alignment.centerLeft,
                    child: PillChip(
                      label:
                          _view.seasons.where((s) => s.seasonNumber == _season).firstOrNull?.label ?? 'Season $_season',
                      dropdown: true,
                      selected: true,
                      onTap: _pickSeason,
                    ),
                  ),
                ),
              ),
            if (_episodes == null)
              SliverToBoxAdapter(
                child: Padding(
                  padding: const EdgeInsets.all(24),
                  child: Center(
                    child: _episodesFailed
                        ? TextButton(onPressed: _loadEpisodes, child: const Text('Couldn\'t load episodes. Retry'))
                        : const CircularProgressIndicator(color: AppColors.gold),
                  ),
                ),
              )
            else
              SliverList.builder(itemCount: _episodes!.length, itemBuilder: (_, i) => _episode(m, _episodes![i])),
          ] else if (tabs[_tab] == 'More Like This')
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

  static const _months = ['Jan', 'Feb', 'Mar', 'Apr', 'May', 'Jun', 'Jul', 'Aug', 'Sep', 'Oct', 'Nov', 'Dec'];

  /// Release date, audio / subtitle languages, writers & music, and categories (→ browse grid).
  List<Widget> _moreInfo(TitleDetail d) {
    final date = DateTime.tryParse(d.releaseDate ?? '');
    final audio = d.playback?.audioTracks.map((a) => a.name).toList() ?? const <String>[];
    final audioNames = audio.isNotEmpty ? audio : [for (final l in d.audioLanguages) l.name];
    final subs = [for (final s in d.playback?.subtitles ?? const <({String languageCode, String label})>[]) s.label];
    Widget line(String label, String value) => Padding(
      padding: const EdgeInsets.only(top: 2),
      child: Text('$label: $value', style: AppText.caption),
    );
    return [
      if (date != null) line('Released', '${date.day} ${_months[date.month - 1]} ${date.year}'),
      if (audioNames.isNotEmpty) line('Audio', audioNames.join(', ')),
      if (subs.isNotEmpty) line('Subtitles', subs.join(', ')),
      for (final role in const ['writer', 'producer', 'music'])
        if (d.crewWithRole(role).isNotEmpty)
          _people('${role[0].toUpperCase()}${role.substring(1)}', d.crewWithRole(role).toList()),
      if (d.categories.isNotEmpty) ...[
        const SizedBox(height: 10),
        Wrap(
          spacing: Gap.s,
          runSpacing: Gap.s,
          children: [
            for (final c in d.categories)
              PillChip(
                label: c.name,
                onTap: () => openBrowse(
                  context,
                  title: c.name,
                  filter: BrowseFilter(category: c.slug),
                ),
              ),
          ],
        ),
      ],
    ];
  }

  Widget _people(String label, List<CastMember> people) => Padding(
    padding: const EdgeInsets.only(top: 2),
    child: Wrap(
      children: [
        Text('$label: ', style: AppText.caption),
        for (final (i, p) in people.indexed)
          GestureDetector(
            onTap: () => openPerson(context, p.personId, name: p.name),
            child: Text(
              '${p.name}${i == people.length - 1 ? '' : ', '}',
              style: AppText.caption.copyWith(color: AppColors.text, decoration: TextDecoration.underline),
            ),
          ),
      ],
    ),
  );

  Widget _episode(Media m, Episode e) {
    final art = e.thumbnailUrl;
    final ep = Media(
      id: '${m.id}-${e.id}',
      title: m.title,
      type: m.type,
      seed: m.seed + e.episodeNumber,
      landscapeArt: art ?? m.landscapeArt,
    );
    final progress = e.progress?.fraction ?? 0;
    return Pressable(
      onTap: () => playTitle(context, m, episode: e),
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
                        if (progress > 0)
                          Positioned(
                            left: 0,
                            right: 0,
                            bottom: 0,
                            child: LinearProgressIndicator(
                              value: progress,
                              minHeight: 3,
                              backgroundColor: Colors.white24,
                              color: AppColors.gold,
                            ),
                          ),
                      ],
                    ),
                  ),
                ),
                const SizedBox(width: 12),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text('${e.episodeNumber}. ${e.title}', style: AppText.bodyStrong),
                      const SizedBox(height: 2),
                      Row(
                        children: [
                          if (e.durationSeconds != null)
                            Text(formatRuntime(e.durationSeconds!), style: AppText.caption),
                          if (e.isFree) ...[const SizedBox(width: 8), const GoldBadge('FREE')],
                        ],
                      ),
                    ],
                  ),
                ),
                if (_view.detail?.downloadsAllowed ?? false)
                  ListenableBuilder(
                    listenable: downloads,
                    builder: (context, _) => IconButton(
                      tooltip: 'Download',
                      onPressed: () => _download(e),
                      icon: DownloadIcon(
                        downloads.find(m.titleId, episodeId: e.id),
                        readyIcon: Icons.download_done_rounded,
                      ),
                    ),
                  ),
              ],
            ),
            if (e.synopsis != null && e.synopsis!.isNotEmpty) ...[
              const SizedBox(height: 8),
              Text(e.synopsis!, style: AppText.body.copyWith(fontSize: 13)),
            ],
          ],
        ),
      ),
    );
  }

  Widget _trailer(Media m, Extra x) {
    final t = Media(
      id: '${m.id}-${x.videoId}',
      title: m.title,
      type: m.type,
      seed: m.seed,
      landscapeArt: x.videoId.isEmpty ? (m.bannerArt ?? m.landscapeArt) : x.thumb,
    );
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
