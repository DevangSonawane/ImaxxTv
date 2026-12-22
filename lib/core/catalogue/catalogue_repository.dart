import 'dart:async';

import 'package:flutter/foundation.dart';

import '../../data/mock_data.dart';
import '../api/api_client.dart';
import '../auth/models.dart' show AgeRating;
import '../auth/session.dart';
import 'catalogue_api.dart';
import 'models.dart';

export 'models.dart';

/// Where the catalogue on screen comes from.
///
/// [api] once the backend has published titles; until then (staging is empty,
/// or the device is offline on first launch) the app shows the [bundled]
/// catalogue from `lib/data/` so every screen still works.
enum CatalogueSource { api, bundled }

/// A home row ready to draw: API rows and bundled rows have the same shape,
/// so the phone and big-screen home render one code path.
class HomeSection {
  const HomeSection({
    required this.id,
    required this.type,
    this.title,
    this.style = CardStyle.poster,
    this.items = const [],
    this.personal = false,
    this.large = false,
    this.subtitle,
  });

  final String id;
  final HomeRowType type;
  final String? title, subtitle;
  final CardStyle style;
  final List<Media> items;
  final bool personal;

  /// Bundled "Only on IMAXX": bigger poster cards.
  final bool large;
}

class HomeView {
  const HomeView({required this.source, required this.sections});
  final CatalogueSource source;
  final List<HomeSection> sections;

  HomeSection? get hero => sections.where((s) => s.type == HomeRowType.heroBanner).firstOrNull;
  Iterable<HomeSection> get rows => sections.where((s) => s.type != HomeRowType.heroBanner);
}

/// Everything the title page needs.
class TitleView {
  const TitleView({required this.media, this.detail, this.seasons = const [], this.inWatchlist = false});
  final Media media;

  /// Null for bundled titles.
  final TitleDetail? detail;
  final List<SeasonSummary> seasons;
  final bool inWatchlist;

  Resume? get resume => detail?.resume ?? media.resume;

  /// Scheduled titles (only reachable from "Coming soon" rows): no Play yet.
  bool get isComingSoon =>
      detail?.isComingSoon ?? (media.publishAt != null && media.publishAt!.isAfter(DateTime.now()));

  /// "Resume S1 E3" / "Play S1 E1" / "Play".
  String get playLabel {
    if (isComingSoon) return media.badge?.startsWith('Coming') == true ? media.badge! : 'Coming soon';
    final r = resume;
    if (r != null && r.positionSeconds > 0) return 'Resume${r.episodeLabel == null ? '' : ' ${r.episodeLabel}'}';
    if (r?.episodeLabel != null) return 'Play ${r!.episodeLabel}';
    return media.isShow ? 'Play S1 E1' : 'Play';
  }
}

class SearchView {
  const SearchView({required this.items, this.people = const [], this.total = 0, this.page = 1, this.hasMore = false});
  final List<Media> items;
  final List<PersonRef> people;
  final int total, page;
  final bool hasMore;
}

class SuggestView {
  const SuggestView({this.titles = const [], this.people = const []});
  final List<Media> titles;
  final List<PersonRef> people;
}

class BrowseView {
  const BrowseView({
    required this.items,
    this.heading,
    this.bannerUrl,
    this.total = 0,
    this.page = 1,
    this.hasMore = false,
  });
  final List<Media> items;
  final String? heading, bannerUrl;
  final int total, page;
  final bool hasMore;
}

class PersonView {
  const PersonView({required this.person, required this.titles});
  final Person person;
  final List<Media> titles;
}

/// What a Play button opens. `source` is an https HLS URL or a bundled asset path.
class PlaySource {
  const PlaySource({
    required this.source,
    required this.label,
    this.isTrailer = true,
    this.progress,
    this.startAt,
    this.sessionId,
    this.subtitles = const [],
    this.reload,
    this.info,
    this.next,
    this.localId,
  });
  final String source;
  final String label;
  final bool isTrailer;

  /// Set only for the main video: the player then sends the progress heartbeat.
  final ProgressTarget? progress;
  final Duration? startAt;

  /// Main video only: the playback session to keep alive and close.
  final String? sessionId;
  final List<SubtitleTrack> subtitles;

  /// Asks for a new signed link (the old one answers `403 STREAM_LINK_EXPIRED`).
  final Future<PlaySource?> Function()? reload;

  /// Main video only: markers, heartbeat interval, link expiry, ads.
  final PlayInfo? info;

  /// The episode after this one, when there is one.
  final Future<PlaySource?> Function()? next;

  /// Set for a downloaded file: its record in `Downloads`.
  final String? localId;

  /// "S1 E4 · The Return", for the Next episode button.
  String? get nextLabel {
    final n = info?.nextEpisode;
    return n == null ? null : [n.label, if (n.title.isNotEmpty) n.title].join(' · ');
  }

  bool get isNetwork => source.startsWith('http');
}

/// The title / episode a main-video player reports progress for.
class ProgressTarget {
  const ProgressTarget({required this.titleId, this.episodeId});
  final String titleId;

  /// Series only.
  final String? episodeId;
}

/// The catalogue for every screen (phone and big screen): API first, bundled
/// catalogue as the fallback, plus my list / progress / history for the profile.
class CatalogueRepository extends ChangeNotifier {
  CatalogueRepository({CatalogueApi? api, this.platform = 'mobile', bool Function()? hasProfile})
    : api = api ?? CatalogueApi(session.api, profileId: () => session.activeProfile?.id),
      _hasProfile = hasProfile ?? (() => session.activeProfile != null);

  final CatalogueApi api;

  /// `mobile`, `tv` or `web`; the big-screen app sets `tv`.
  String platform;

  CatalogueSource _source = CatalogueSource.bundled;
  CatalogueSource get source => _source;
  bool get isLive => _source == CatalogueSource.api;

  /// Null until the API has been asked whether it has any published titles.
  bool? _apiHasTitles;

  /// `/me/…` calls need login + a picked profile.
  bool get hasProfile => _hasProfile();
  final bool Function() _hasProfile;

  void _setSource(CatalogueSource s) {
    if (_source == s) return;
    _source = s;
    notifyListeners();
  }

  /// Asks the API once whether it has published titles; decides [source].
  Future<CatalogueSource> ensureSource({bool recheck = false}) async {
    if (_apiHasTitles == null || recheck) {
      try {
        final r = await api.browse(const BrowseFilter(), limit: 1);
        _apiHasTitles = r.page.total > 0 || r.page.items.isNotEmpty;
      } on ApiException catch (_) {
        // Offline / unreachable: keep what we had (bundled on first launch).
      }
    }
    _setSource(_apiHasTitles == true ? CatalogueSource.api : CatalogueSource.bundled);
    return _source;
  }

  // ---------------------------------------------------------------- home

  /// The bundled home, available instantly (first frame, offline, tests).
  HomeView bundledHome([HomePageKind page = HomePageKind.home]) {
    final only = switch (page) {
      HomePageKind.movies => MediaType.movie,
      HomePageKind.series => MediaType.show,
      _ => null,
    };
    final cw = tvCatalog.where((m) => m.progress > 0 && (only == null || m.type == only)).toList();
    HomeSection row(
      String id,
      String title,
      List<Media> items, {
      CardStyle style = CardStyle.poster,
      bool large = false,
    }) => HomeSection(id: id, type: HomeRowType.other, title: title, items: items, style: style, large: large);
    return HomeView(
      source: CatalogueSource.bundled,
      sections: [
        HomeSection(
          id: 'hero',
          type: HomeRowType.heroBanner,
          items: tvSlice(0, 5, only: only),
          style: CardStyle.landscape,
        ),
        if (cw.isNotEmpty)
          HomeSection(
            id: 'cw',
            type: HomeRowType.continueWatching,
            title: 'Continue Watching',
            items: _localResumeRemoved(cw).toList(),
            personal: true,
          ),
        HomeSection(
          id: 'top10',
          type: HomeRowType.top10,
          style: CardStyle.numbered,
          title: only == MediaType.movie
              ? 'Top 10 Movies in India Today'
              : only == MediaType.show
              ? 'Top 10 Shows in India Today'
              : 'Top 10 in India Today',
          items: tvSlice(3, 10, only: only),
        ),
        row(
          'originals',
          'Only on IMAXX',
          tvCatalog.where((m) => m.original && (only == null || m.type == only)).toList(),
          large: true,
        ),
        row('trending', 'Trending Now', tvSlice(5, 12, only: only)),
        row('thrillers', 'Gripping Thrillers', tvSlice(9, 12, only: only)),
        row('romance', 'Feel-Good Romance', tvSlice(15, 12, only: only)),
      ],
    );
  }

  /// `GET /home`, falling back to [bundledHome] while the API has no titles.
  Future<HomeView> home([HomePageKind page = HomePageKind.home]) async {
    HomeFeed feed;
    try {
      feed = await api.home(page: page, platform: platform);
    } on ApiException catch (e) {
      if (e.code == ApiException.network && !isLive) return bundledHome(page);
      if (!isLive) return bundledHome(page);
      rethrow;
    }
    if (feed.rows.isEmpty) {
      // No home rows set up: fall back to the newest titles if any are published.
      if (await ensureSource(recheck: true) == CatalogueSource.bundled) return bundledHome(page);
      final type = switch (page) {
        HomePageKind.movies => TitleType.movie,
        HomePageKind.series => TitleType.series,
        _ => null,
      };
      final newest = await api.browse(BrowseFilter(type: type), limit: 24);
      final items = newest.page.items.map(mediaFromCard).toList();
      return HomeView(
        source: CatalogueSource.api,
        sections: [
          if (items.isNotEmpty) HomeSection(id: 'hero', type: HomeRowType.heroBanner, items: items.take(5).toList()),
          HomeSection(id: 'newest', type: HomeRowType.other, title: 'New on IMAXX', items: items),
        ],
      );
    }
    _apiHasTitles = true;
    _setSource(CatalogueSource.api);
    return HomeView(
      source: CatalogueSource.api,
      sections: [
        for (final r in feed.rows)
          HomeSection(
            id: r.id,
            type: r.type,
            title: r.title,
            subtitle: r.subtitle,
            style: r.type == HomeRowType.top10 ? CardStyle.numbered : r.cardStyle,
            personal: r.personal,
            items: r.items.map(mediaFromCard).toList(),
          ),
      ],
    );
  }

  // ---------------------------------------------------------------- title page

  Future<TitleView> title(Media m) async {
    if (!m.fromApi) {
      return TitleView(
        media: m,
        seasons: m.isShow ? [SeasonSummary(seasonNumber: 1, episodeCount: m.episodes)] : const [],
        inWatchlist: _localList.contains(m.titleId),
      );
    }
    final d = await api.title(m.slug ?? m.id);
    final media = mediaFromDetail(d, base: m);
    if (d.inWatchlist != null) _listOverrides[m.id] = d.inWatchlist!;
    return TitleView(media: media, detail: d, seasons: d.seasons, inWatchlist: d.inWatchlist ?? isInWatchlist(m));
  }

  /// A title from a link or notification: its id or slug is all that is known.
  Future<Media> resolve(String idOrSlug) async => mediaFromDetail(await api.title(idOrSlug));

  Future<List<Episode>> episodes(Media m, int season) async {
    if (!m.fromApi) {
      return [
        for (var i = 1; i <= m.episodes; i++)
          Episode(id: '${m.titleId}-s${season}e$i', episodeNumber: i, title: 'Episode $i'),
      ];
    }
    return (await api.episodes(m.slug ?? m.id, season)).episodes;
  }

  Future<List<Media>> similar(Media m) async {
    if (!m.fromApi) {
      final base = tvCatalog.where((x) => x.id != m.titleId);
      final close = base.where((x) => x.genres.any(m.genres.contains)).toList();
      return close.isEmpty ? base.toList() : [...close, ...base.where((x) => !close.contains(x))];
    }
    return (await api.similar(m.id)).map(mediaFromCard).toList();
  }

  Future<PersonView> person(String personId) async {
    final p = await api.person(personId);
    return PersonView(person: p, titles: p.titles.map(mediaFromCard).toList());
  }

  // ---------------------------------------------------------------- play

  final _trailers = <String, TrailerLink>{};

  /// The trailer: bundled asset, or a fresh signed HLS link (re-fetched once expired).
  /// Null when the title has none.
  Future<PlaySource?> trailer(Media m) async {
    if (!m.fromApi) {
      final t = m.trailer ?? titleByIdOrNull(m.titleId)?.trailer;
      return t == null ? null : PlaySource(source: t, label: '${m.title} · Trailer');
    }
    if (m.hasTrailer == false) return null;
    var link = _trailers[m.id];
    if (link == null || link.isExpired) {
      try {
        link = _trailers[m.id] = await api.trailer(m.id);
      } on ApiException catch (e) {
        if (e.code == 'TRAILER_NOT_FOUND') return null;
        rethrow;
      }
    }
    return PlaySource(
      source: link.hlsUrl,
      label: '${m.title} · Trailer',
      subtitles: link.subtitles,
      reload: () {
        _trailers.remove(m.id);
        return trailer(m);
      },
    );
  }

  /// Thrown by [play] when nobody is signed in: even free titles need a login.
  static const signInRequired = 'SIGN_IN_REQUIRED';

  /// What "Play" opens: the main video, starting at the resume point. A series without
  /// an [episode] plays the one to resume, else its first. Bundled titles only have
  /// trailers. Null when there is nothing to play yet (coming soon, no episodes).
  Future<PlaySource?> play(Media m, {Episode? episode}) async {
    if (!m.fromApi) return trailer(m);
    if (m.publishAt != null && m.publishAt!.isAfter(DateTime.now())) return null;
    if (!hasProfile) throw ApiException(signInRequired, 'Sign in to watch ${m.title}.', status: 401);

    var episodeId = episode?.id;
    var label = episode == null ? m.title : '${m.title} · ${episode.title}';
    if (m.isShow && episodeId == null) {
      final d = await api.title(m.slug ?? m.id);
      final r = d.resume;
      if (r?.episodeId != null) {
        episodeId = r!.episodeId;
        if (r.episodeLabel != null) label = '${m.title} · ${r.episodeLabel}';
      } else {
        for (final s in d.seasons) {
          final first = (await api.episodes(m.slug ?? m.id, s.seasonNumber)).episodes.firstOrNull;
          if (first == null) continue;
          episodeId = first.id;
          label = '${m.title} · S${s.seasonNumber} E${first.episodeNumber}';
          break;
        }
      }
      if (episodeId == null) return null;
    }
    return _playSource(m, episodeId, label);
  }

  Future<PlaySource> _playSource(Media m, String? episodeId, String label) async {
    final p = episodeId == null ? await api.playTitle(m.id) : await api.playEpisode(episodeId);
    final next = p.nextEpisode;
    return PlaySource(
      source: p.hlsUrl,
      label: label,
      isTrailer: false,
      info: p,
      next: next == null ? null : () => _playSource(m, next.id, '${m.title} · ${next.label}'),
      progress: ProgressTarget(titleId: m.id, episodeId: episodeId),
      startAt: p.resumeSeconds == null ? null : Duration(seconds: p.resumeSeconds!),
      sessionId: p.sessionId,
      subtitles: p.subtitles,
      reload: () => _playSource(m, episodeId, label),
    );
  }

  /// Keeps a main-video session alive; null for trailers. [onEnded]: the server closed it.
  PlaybackSession? playbackSession(PlaySource s, {VoidCallback? onEnded}) => s.sessionId == null
      ? null
      : PlaybackSession(
          api,
          s.sessionId!,
          interval: Duration(seconds: s.info?.heartbeatSeconds ?? 60),
          onEnded: onEnded,
        );

  // ---------------------------------------------------------------- ratings

  /// Rates (1–5) and, when [body] isn't empty, reviews a title; sending again edits it.
  /// Kids profiles only send stars.
  Future<({MyReview? review, RatingSummary summary})> rate(Media m, int rating, {String? body}) {
    final text = body?.trim() ?? '';
    final kids = session.activeProfile?.isKids ?? false;
    return api.saveReview(m.id, rating, body: text.isEmpty ? null : text, starsOnly: kids);
  }

  Future<RatingSummary> removeRating(Media m) => api.deleteReview(m.id);

  Future<ReviewPage> reviews(Media m, {ReviewSort sort = ReviewSort.recent, bool withText = true, int page = 1}) =>
      api.reviews(m.id, sort: sort, withText: withText, page: page);

  /// For a link that was fetched but never opened (the user left the screen meanwhile).
  void discard(PlaySource? s) {
    if (s?.sessionId != null) api.endPlayback(s!.sessionId!).catchError((_) {});
  }

  /// Heartbeat for a main-video player (every ~15 s, and on pause / seek / exit).
  ProgressReporter? progressReporter(ProgressTarget? target) =>
      target == null || !hasProfile ? null : ProgressReporter(api, target, onCompleted: _invalidatePersonal);

  void _invalidatePersonal() => notifyListeners();

  /// Ticks when a main video closed and its position is saved, so an open title page
  /// can refresh its Resume label and episode progress.
  final watched = ValueNotifier<int>(0);

  /// A different profile is watching: forget the last one's my-list state.
  void onProfileChanged() {
    _listOverrides.clear();
    notifyListeners();
  }

  // ---------------------------------------------------------------- browse

  Future<List<ContentCategory>> categories() async => isLive ? api.categories() : const [];

  List<NamedRef>? _genres;
  List<LanguageRef>? _languages;

  static String _slug(String name) => name.toLowerCase().replaceAll(RegExp(r'[^a-z0-9]+'), '-');

  /// Genres for the filter menus: `/genres` (cached), or the bundled titles' genres.
  Future<List<NamedRef>> genres() async {
    if (!isLive) {
      final names = {for (final m in tvCatalog) ...m.genres}.toList()..sort();
      return [for (final n in names) NamedRef(id: n, name: n, slug: _slug(n))];
    }
    return _genres ??= await api.genres();
  }

  /// Content languages for the filter menus: `/languages?type=content` (cached).
  Future<List<LanguageRef>> languages() async {
    if (!isLive) {
      final names = {for (final m in tvCatalog) m.language}.toList()..sort();
      return [for (final n in names) LanguageRef(code: n.toLowerCase(), name: n)];
    }
    return _languages ??= await api.languages();
  }

  /// The bundled catalogue filtered like `/browse` (genre slug, language, type, year).
  bool _matchesLocal(Media m, BrowseFilter f) {
    if (f.type == TitleType.movie && m.type != MediaType.movie) return false;
    if (f.type == TitleType.series && m.type != MediaType.show) return false;
    if (f.genre != null && !m.genres.any((x) => _slug(x) == f.genre)) return false;
    if (f.language != null && m.language.toLowerCase() != f.language) return false;
    if (f.year != null && m.year != f.year) return false;
    return true;
  }

  Future<BrowseView> browse(BrowseFilter filter, {int page = 1, int limit = 24}) async {
    if (!isLive) {
      final items = tvCatalog.where((m) => _matchesLocal(m, filter)).toList();
      if (filter.sort == 'title') items.sort((a, b) => a.title.compareTo(b.title));
      if (filter.sort == 'release') items.sort((a, b) => b.year.compareTo(a.year));
      return BrowseView(items: items, total: items.length);
    }
    final r = await api.browse(filter, page: page, limit: limit);
    return BrowseView(
      items: r.page.items.map(mediaFromCard).toList(),
      heading: r.heading,
      bannerUrl: r.categoryBannerUrl,
      total: r.page.total,
      page: r.page.page,
      hasMore: r.page.hasMore,
    );
  }

  // ---------------------------------------------------------------- search

  /// Bundled search: title, genre and cast, like the API's.
  List<Media> _localSearch(String q) {
    final s = q.trim().toLowerCase();
    if (s.isEmpty) return tvCatalog;
    return tvCatalog
        .where(
          (m) =>
              m.title.toLowerCase().contains(s) ||
              m.genres.any((g) => g.toLowerCase().contains(s)) ||
              m.cast.any((c) => c.toLowerCase().contains(s)) ||
              m.language.toLowerCase().contains(s),
        )
        .toList();
  }

  /// `GET /search` (q: 2–100 chars). Throws `RATE_LIMITED` (see `retryAfter`).
  Future<SearchView> search(String q, {int page = 1, BrowseFilter filter = const BrowseFilter()}) async {
    final query = q.trim();
    if (!isLive) {
      final r = _localSearch(query).where((m) => _matchesLocal(m, filter)).toList();
      return SearchView(items: r, total: r.length);
    }
    if (query.length < 2) return const SearchView(items: []);
    final r = await api.search(query.length > 100 ? query.substring(0, 100) : query, page: page, filter: filter);
    return SearchView(
      items: r.page.items.map(mediaFromCard).toList(),
      people: r.people,
      total: r.page.total,
      page: r.page.page,
      hasMore: r.page.hasMore,
    );
  }

  /// Type-ahead (call after ~250 ms pause).
  Future<SuggestView> suggest(String q) async {
    final query = q.trim();
    if (!isLive) return SuggestView(titles: _localSearch(query).take(6).toList());
    if (query.length < 2) return const SuggestView();
    final s = await api.suggest(query);
    return SuggestView(titles: s.titles.map(mediaFromCard).toList(), people: s.people);
  }

  // ---------------------------------------------------------------- my list

  /// Bundled mode keeps my list on the device (bundled ids don't exist on the API).
  final _localList = <String>{'v3', 'bba', 'candid', 'prankster'};

  /// API titles toggled this session (or read from a title page), until the list reloads.
  final _listOverrides = <String, bool>{};

  bool isInWatchlist(Media m) => m.fromApi ? (_listOverrides[m.id] ?? false) : _localList.contains(m.titleId);

  /// Adds / removes; returns the new state. Throws [ApiException] (e.g. `PROFILE_REQUIRED`).
  Future<bool> setInWatchlist(Media m, bool inList) async {
    if (!m.fromApi) {
      inList ? _localList.add(m.titleId) : _localList.remove(m.titleId);
      notifyListeners();
      return inList;
    }
    _listOverrides[m.id] = inList;
    notifyListeners();
    try {
      final now = await api.setInWatchlist(m.id, inList);
      _listOverrides[m.id] = now;
      notifyListeners();
      return now;
    } catch (_) {
      _listOverrides[m.id] = !inList;
      notifyListeners();
      rethrow;
    }
  }

  Future<bool> toggleWatchlist(Media m) => setInWatchlist(m, !isInWatchlist(m));

  /// The device-side list used in bundled mode.
  List<Media> get bundledWatchlist => [for (final id in _localList) ?titleByIdOrNull(id)];

  Future<List<Media>> watchlist({int limit = 20}) async => (await watchlistPage(limit: limit)).items;

  /// One page of my list, newest first (`GET /me/watchlist?page=&limit=`).
  Future<BrowseView> watchlistPage({int page = 1, int limit = 20}) async {
    if (!isLive) {
      final l = bundledWatchlist;
      return BrowseView(items: l, total: l.length);
    }
    if (!hasProfile) return const BrowseView(items: []);
    final r = await api.watchlist(page: page, limit: limit);
    for (final c in r.items) {
      _listOverrides[c.id] = true;
    }
    return BrowseView(items: r.items.map(mediaFromCard).toList(), total: r.total, page: r.page, hasMore: r.hasMore);
  }

  // ---------------------------------------------------------------- watching

  /// Bundled titles removed from continue watching on this device.
  final _localRemoved = <String>{};
  Iterable<Media> _localResumeRemoved(Iterable<Media> l) => l.where((m) => !_localRemoved.contains(m.titleId));

  Future<List<Media>> continueWatching({int limit = 20}) async {
    if (!isLive) return _localResumeRemoved(tvCatalog.where((m) => m.progress > 0)).toList();
    if (!hasProfile) return const [];
    return (await api.continueWatching(limit: limit)).map(mediaFromCard).toList();
  }

  Future<List<Media>> history({int limit = 20}) async => (await historyPage(limit: limit)).items;

  /// One page of watch history, latest first (`GET /me/history?page=&limit=`).
  /// Finished titles carry the "Watched" badge.
  Future<BrowseView> historyPage({int page = 1, int limit = 20}) async {
    if (!isLive) {
      final l = _localResumeRemoved(tvCatalog.where((m) => m.progress > 0)).toList();
      return BrowseView(items: l, total: l.length);
    }
    if (!hasProfile) return const BrowseView(items: []);
    final r = await api.history(page: page, limit: limit);
    return BrowseView(items: r.items.map(mediaFromCard).toList(), total: r.total, page: r.page, hasMore: r.hasMore);
  }

  /// Removes from history and continue watching.
  Future<void> removeFromHistory(Media m) async {
    if (!m.fromApi) {
      _localRemoved.add(m.titleId);
    } else {
      try {
        await api.removeFromHistory(m.id);
      } on ApiException catch (e) {
        if (e.code != 'NOT_IN_HISTORY') rethrow;
      }
    }
    notifyListeners();
  }

  /// "Recommended for you" with its heading: `basedOn: history` → "Because of what you watch",
  /// `newest` (new profiles, no profile, bundled) → "New on IMAXX".
  Future<({String title, List<Media> items})> recommendedRow({int limit = 20}) async {
    if (isLive && hasProfile) {
      final r = await api.recommendations(limit: limit);
      return (
        title: r.basedOn == 'history' ? 'Recommended for you' : 'New on IMAXX',
        items: r.items.map(mediaFromCard).toList(),
      );
    }
    return (title: 'New on IMAXX', items: await recommendations(limit: limit));
  }

  /// "Recommended for you"; newest titles for new profiles (and without a profile).
  Future<List<Media>> recommendations({int limit = 20}) async {
    if (!isLive) return tvCatalog;
    if (!hasProfile) {
      return (await api.browse(const BrowseFilter(), limit: limit)).page.items.map(mediaFromCard).toList();
    }
    return (await api.recommendations(limit: limit)).items.map(mediaFromCard).toList();
  }
}

// ---------------------------------------------------------------- mapping

String _badge(TitleCard c) {
  if (c.completed == true) return 'Watched';
  if (c.publishAt != null && c.publishAt!.isAfter(DateTime.now())) {
    const months = ['Jan', 'Feb', 'Mar', 'Apr', 'May', 'Jun', 'Jul', 'Aug', 'Sep', 'Oct', 'Nov', 'Dec'];
    final d = c.publishAt!.toLocal();
    return 'Coming ${d.day} ${months[d.month - 1]}';
  }
  if (c.accessTypes.contains('free')) return 'Free';
  if (!c.accessTypes.contains('subscription') && c.accessTypes.contains('rent')) return 'Rent';
  if (!c.accessTypes.contains('subscription') && c.accessTypes.contains('buy')) return 'Buy';
  return '';
}

String _rating(String? code) => code == null ? '' : AgeRating.parse(code).label;

/// Maps an API title card onto the UI's [Media].
Media mediaFromCard(TitleCard c) {
  final badge = _badge(c);
  return Media(
    id: c.id,
    slug: c.slug,
    fromApi: true,
    title: c.title,
    type: c.isSeries ? MediaType.show : MediaType.movie,
    seed: c.id.hashCode.abs(),
    tagline: c.headline ?? '',
    year: c.releaseYear ?? 0,
    rating: _rating(c.ageRating),
    duration: '',
    language: '',
    progress: c.resume?.fraction ?? 0,
    badge: badge.isEmpty ? null : badge,
    rank: c.rank,
    landscapeArt: c.imageUrl ?? c.thumbnailUrl ?? c.bannerUrl,
    portraitArt: c.posterUrl,
    bannerArt: c.imageUrl ?? c.bannerUrl,
    logoArt: c.logoUrl,
    synopsis: c.shortSynopsis,
    starring: const [],
    resume: c.resume,
    accessTypes: c.accessTypes,
    publishAt: c.publishAt,
  );
}

String formatRuntime(int seconds) {
  final h = seconds ~/ 3600, m = (seconds % 3600) ~/ 60;
  return h > 0 ? '${h}h ${m}m' : '${m}m';
}

/// Fills a card's [Media] with the title page's detail.
Media mediaFromDetail(TitleDetail d, {Media? base}) {
  final m = base ?? mediaFromCard(d.card);
  final seasons = d.seasons.length;
  final director = d.crewWithRole('director').map((c) => c.name).join(', ');
  return m.copyWith(
    title: d.card.title,
    genres: [for (final g in d.genres) g.name],
    year: d.card.releaseYear ?? m.year,
    rating: _rating(d.card.ageRating),
    duration: d.card.isSeries
        ? (seasons == 0 ? '' : '$seasons Season${seasons == 1 ? '' : 's'}')
        : (d.durationSeconds == null ? '' : formatRuntime(d.durationSeconds!)),
    language: d.originalLanguage?.name ?? '',
    seasons: seasons == 0 ? 1 : seasons,
    episodes: d.seasons.isEmpty ? 0 : d.seasons.first.episodeCount,
    landscapeArt: d.card.bannerUrl ?? d.card.thumbnailUrl,
    portraitArt: d.card.posterUrl,
    bannerArt: d.card.bannerUrl,
    logoArt: d.card.logoUrl,
    synopsis: d.synopsis ?? d.card.shortSynopsis ?? '',
    starring: [for (final c in d.cast) c.name],
    director: director.isEmpty ? null : director,
    hasTrailer: d.hasTrailer,
    resume: d.resume,
    accessTypes: d.access.types,
    progress: d.resume?.fraction ?? m.progress,
  );
}

Media? titleByIdOrNull(String id) => tvCatalog.where((m) => m.id == id).firstOrNull;

// ---------------------------------------------------------------- progress heartbeat

/// Sends `PUT /me/progress` every ~15 s while playing, and on pause, seek and exit.
/// Players call [update] from their position listener, [seeked] after a seek and
/// [close] on exit. Failures are swallowed: the next beat carries the position.
class ProgressReporter {
  ProgressReporter(this._api, this.target, {this.interval = const Duration(seconds: 15), this.onCompleted});

  final CatalogueApi _api;
  final ProgressTarget target;
  final Duration interval;
  final VoidCallback? onCompleted;

  Duration _pos = Duration.zero, _dur = Duration.zero;
  bool _playing = false;
  DateTime? _lastSent;
  bool _completed = false;

  /// Call on every player tick.
  void update(Duration position, Duration duration, {required bool playing}) {
    _pos = position;
    _dur = duration;
    if (_playing && !playing) _send(); // paused
    _playing = playing;
    if (playing && (_lastSent == null || DateTime.now().difference(_lastSent!) >= interval)) _send();
  }

  void seeked() => _send();

  Future<void> close() => _send();

  Future<void> _send() async {
    if (_dur <= Duration.zero) return;
    _lastSent = DateTime.now();
    try {
      final r = await save(_pos.inSeconds, _dur.inSeconds);
      if (r.completed && !_completed) {
        _completed = true;
        onCompleted?.call();
      }
    } on ApiException catch (_) {}
  }

  /// Downloads override this to keep the position on the device too.
  @protected
  Future<ProgressResult> save(int positionSeconds, int durationSeconds) => _api.saveProgress(
    titleId: target.titleId,
    episodeId: target.episodeId,
    positionSeconds: positionSeconds,
    durationSeconds: durationSeconds,
  );
}

/// Keeps a playback session alive while the player is open: a heartbeat as often as the
/// server asks (60 s unless it says otherwise), then [close]. A failed beat is tried again
/// at the next one, except `410 SESSION_ENDED`, which calls [onEnded] once.
class PlaybackSession {
  PlaybackSession(this._api, this.id, {this.interval = const Duration(seconds: 60), this.onEnded}) {
    _schedule(interval);
  }

  final CatalogueApi _api;
  final String id;
  final Duration interval;
  final VoidCallback? onEnded;
  Timer? _timer;
  bool _closed = false;

  void _schedule(Duration after) {
    if (!_closed) _timer = Timer(after, _beat);
  }

  Future<void> _beat() async {
    var next = interval;
    try {
      final s = await _api.playbackHeartbeat(id);
      if (s != null && s > 0) next = Duration(seconds: s);
    } on ApiException catch (e) {
      if (e.code == 'SESSION_ENDED') {
        if (_closed) return;
        _closed = true;
        onEnded?.call();
        return;
      }
    }
    _schedule(next);
  }

  Future<void> close() async {
    if (_closed) return;
    _closed = true;
    _timer?.cancel();
    try {
      await _api.endPlayback(id);
    } on ApiException catch (_) {}
  }
}

/// The one catalogue for the app.
final CatalogueRepository catalogue = CatalogueRepository();
