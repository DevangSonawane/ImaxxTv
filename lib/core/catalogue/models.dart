/// Data shapes returned by the IMAXX Catalogue API (docs: CATALOGUE_API.md).
library;

// ---------------------------------------------------------------- helpers

List<Map<String, dynamic>> _maps(Object? v) => [for (final e in (v as List? ?? const [])) e as Map<String, dynamic>];
List<String> _strings(Object? v) => [for (final e in (v as List? ?? const [])) '$e'];
int? _int(Object? v) => (v as num?)?.toInt();
DateTime? _date(Object? v) => v == null ? null : DateTime.tryParse('$v');

/// Image URLs point at the largest size; smaller ones swap the file name
/// (`…/720.webp` → `…/240.webp`).
class ImageSizes {
  static const poster = [240, 480, 720];
  static const thumbnail = [320, 640, 1280];
  static const banner = [640, 1280, 1920];
  static const logo = [320, 640];

  /// Smallest size in [sizes] that is at least [width] physical pixels wide.
  static String? pick(String? url, List<int> sizes, double width) {
    if (url == null) return null;
    final m = RegExp(r'/(\d+)\.(webp|jpg|jpeg|png)$').firstMatch(url);
    if (m == null) return url;
    final want = sizes.firstWhere((s) => s >= width, orElse: () => sizes.last);
    return url.replaceRange(m.start, m.end, '/$want.${m.group(2)}');
  }
}

enum TitleType {
  movie,
  series;

  static TitleType parse(Object? v) => v == 'series' ? series : movie;
}

// ---------------------------------------------------------------- cards

/// Where to resume a title (continue watching / title page `viewer.resume`).
class Resume {
  const Resume({
    this.episodeId,
    this.seasonNumber,
    this.episodeNumber,
    this.episodeTitle,
    this.positionSeconds = 0,
    this.durationSeconds = 0,
    this.progressPercent,
  });

  final String? episodeId, episodeTitle;
  final int? seasonNumber, episodeNumber, progressPercent;
  final int positionSeconds, durationSeconds;

  double get fraction {
    if (progressPercent != null) return (progressPercent! / 100).clamp(0, 1);
    return durationSeconds <= 0 ? 0 : (positionSeconds / durationSeconds).clamp(0, 1);
  }

  /// "S1 E3" for series, null for movies.
  String? get episodeLabel => seasonNumber == null || episodeNumber == null ? null : 'S$seasonNumber E$episodeNumber';

  factory Resume.fromJson(Map<String, dynamic> j) => Resume(
    episodeId: j['episodeId'] as String?,
    seasonNumber: _int(j['seasonNumber']),
    episodeNumber: _int(j['episodeNumber']),
    episodeTitle: j['episodeTitle'] as String?,
    positionSeconds: _int(j['positionSeconds']) ?? 0,
    durationSeconds: _int(j['durationSeconds']) ?? 0,
    progressPercent: _int(j['progressPercent']),
  );
}

/// The title card used by rows, grids, search, my list and history, plus the
/// optional per-list extras (rank, resume, addedAt, …).
class TitleCard {
  const TitleCard({
    required this.id,
    required this.type,
    required this.title,
    required this.slug,
    this.shortSynopsis,
    this.ageRating,
    this.releaseYear,
    this.accessTypes = const [],
    this.posterUrl,
    this.thumbnailUrl,
    this.bannerUrl,
    this.logoUrl,
    this.rank,
    this.publishAt,
    this.resume,
    this.lastWatchedAt,
    this.addedAt,
    this.completed,
    this.imageUrl,
    this.headline,
    this.ctaLabel,
    this.role,
    this.characterName,
  });

  final String id, title, slug;
  final TitleType type;
  final String? shortSynopsis, ageRating;
  final int? releaseYear;

  /// `free`, `subscription`, `rent`, `buy`: for badges only (playback API decides access).
  final List<String> accessTypes;
  final String? posterUrl, thumbnailUrl, bannerUrl, logoUrl;

  // Row / list extras.
  final int? rank;
  final DateTime? publishAt, lastWatchedAt, addedAt;
  final Resume? resume;
  final bool? completed;

  // hero_banner extras.
  final String? imageUrl, headline, ctaLabel;

  // People page extras.
  final String? role, characterName;

  bool get isSeries => type == TitleType.series;

  factory TitleCard.fromJson(Map<String, dynamic> j) => TitleCard(
    id: j['id'] as String,
    type: TitleType.parse(j['type']),
    title: (j['title'] as String?) ?? '',
    slug: (j['slug'] as String?) ?? j['id'] as String,
    shortSynopsis: j['shortSynopsis'] as String?,
    ageRating: j['ageRating'] as String?,
    releaseYear: _int(j['releaseYear']),
    accessTypes: _strings(j['accessTypes']),
    posterUrl: j['posterUrl'] as String?,
    thumbnailUrl: j['thumbnailUrl'] as String?,
    bannerUrl: j['bannerUrl'] as String?,
    logoUrl: j['logoUrl'] as String?,
    rank: _int(j['rank']),
    publishAt: _date(j['publishAt']),
    resume: j['resume'] is Map ? Resume.fromJson(j['resume'] as Map<String, dynamic>) : null,
    lastWatchedAt: _date(j['lastWatchedAt']),
    addedAt: _date(j['addedAt']),
    completed: j['completed'] as bool?,
    imageUrl: j['imageUrl'] as String?,
    headline: j['headline'] as String?,
    ctaLabel: j['ctaLabel'] as String?,
    role: j['role'] as String?,
    characterName: j['characterName'] as String?,
  );
}

/// `{ items, page, limit, total }` lists (my list, history, browse, search).
class CardPage {
  const CardPage({this.items = const [], this.page = 1, this.limit = 20, this.total = 0});
  final List<TitleCard> items;
  final int page, limit, total;

  bool get hasMore => page * limit < total;

  factory CardPage.fromJson(Map<String, dynamic> j) => CardPage(
    items: [for (final c in _maps(j['items'])) TitleCard.fromJson(c)],
    page: _int(j['page']) ?? 1,
    limit: _int(j['limit']) ?? 20,
    total: _int(j['total']) ?? 0,
  );
}

// ---------------------------------------------------------------- home

enum HomeRowType {
  heroBanner('hero_banner'),
  top10('top10'),
  comingSoon('coming_soon'),
  continueWatching('continue_watching'),
  watchlist('watchlist'),
  other('');

  const HomeRowType(this.code);
  final String code;

  static HomeRowType parse(Object? v) => values.firstWhere((t) => t.code == v, orElse: () => other);
}

enum CardStyle {
  poster,
  landscape,
  numbered;

  static CardStyle parse(Object? v) => values.firstWhere((s) => s.name == v, orElse: () => poster);
}

class HomeRow {
  const HomeRow({
    required this.id,
    required this.type,
    required this.typeCode,
    this.title,
    this.subtitle,
    this.cardStyle = CardStyle.poster,
    this.personal = false,
    this.items = const [],
  });

  final String id;
  final HomeRowType type;

  /// The raw `type` string (e.g. `category`, `genre`), kept for rows the app draws generically.
  final String typeCode;
  final String? title, subtitle;
  final CardStyle cardStyle;
  final bool personal;
  final List<TitleCard> items;

  factory HomeRow.fromJson(Map<String, dynamic> j) => HomeRow(
    id: '${j['id']}',
    type: HomeRowType.parse(j['type']),
    typeCode: '${j['type']}',
    title: j['title'] as String?,
    subtitle: j['subtitle'] as String?,
    cardStyle: CardStyle.parse(j['cardStyle']),
    personal: j['personal'] == true,
    items: [for (final c in _maps(j['items'])) TitleCard.fromJson(c)],
  );
}

/// `page` values of `GET /home`.
enum HomePageKind { home, movies, series, kids }

class HomeFeed {
  const HomeFeed({required this.page, required this.platform, this.rows = const []});
  final String page, platform;
  final List<HomeRow> rows;

  factory HomeFeed.fromJson(Map<String, dynamic> j) => HomeFeed(
    page: '${j['page']}',
    platform: '${j['platform']}',
    rows: [for (final r in _maps(j['rows'])) HomeRow.fromJson(r)],
  );
}

// ---------------------------------------------------------------- title page

class NamedRef {
  const NamedRef({required this.id, required this.name, required this.slug});
  final String id, name, slug;
  factory NamedRef.fromJson(Map<String, dynamic> j) =>
      NamedRef(id: '${j['id']}', name: (j['name'] as String?) ?? '', slug: (j['slug'] as String?) ?? '');
}

class LanguageRef {
  const LanguageRef({required this.code, required this.name, this.nativeName});
  final String code, name;
  final String? nativeName;
  factory LanguageRef.fromJson(Map<String, dynamic> j) => LanguageRef(
    code: (j['code'] as String?) ?? '',
    name: (j['name'] as String?) ?? '',
    nativeName: j['nativeName'] as String?,
  );
}

class CastMember {
  const CastMember({required this.personId, required this.name, this.photoUrl, this.characterName, this.role});
  final String personId, name;
  final String? photoUrl, characterName;

  /// Crew only: `director`, `writer`, `producer`, `music`.
  final String? role;

  factory CastMember.fromJson(Map<String, dynamic> j) => CastMember(
    personId: '${j['personId']}',
    name: (j['name'] as String?) ?? '',
    photoUrl: j['photoUrl'] as String?,
    characterName: j['characterName'] as String?,
    role: j['role'] as String?,
  );
}

/// Prices are in rupees.
class AccessInfo {
  const AccessInfo({this.types = const [], this.rentPrice, this.rentWindowHours, this.buyPrice});
  final List<String> types;
  final num? rentPrice, buyPrice;
  final int? rentWindowHours;

  factory AccessInfo.fromJson(Map<String, dynamic> j) => AccessInfo(
    types: _strings(j['types']),
    rentPrice: j['rentPrice'] as num?,
    rentWindowHours: _int(j['rentWindowHours']),
    buyPrice: j['buyPrice'] as num?,
  );
}

class PlaybackInfo {
  const PlaybackInfo({this.audioTracks = const [], this.subtitles = const [], this.resolutions = const []});
  final List<({String language, String name, bool isDefault})> audioTracks;
  final List<({String languageCode, String label})> subtitles;
  final List<String> resolutions;

  factory PlaybackInfo.fromJson(Map<String, dynamic> j) => PlaybackInfo(
    audioTracks: [
      for (final a in _maps(j['audioTracks']))
        (language: '${a['language']}', name: '${a['name']}', isDefault: a['isDefault'] == true),
    ],
    subtitles: [for (final s in _maps(j['subtitles'])) (languageCode: '${s['languageCode']}', label: '${s['label']}')],
    resolutions: _strings(j['resolutions']),
  );
}

class SeasonSummary {
  const SeasonSummary({required this.seasonNumber, this.name, this.posterUrl, this.releaseYear, this.episodeCount = 0});
  final int seasonNumber, episodeCount;
  final String? name, posterUrl;
  final int? releaseYear;

  String get label => name ?? 'Season $seasonNumber';

  factory SeasonSummary.fromJson(Map<String, dynamic> j) => SeasonSummary(
    seasonNumber: _int(j['seasonNumber']) ?? 1,
    name: j['name'] as String?,
    posterUrl: j['posterUrl'] as String?,
    releaseYear: _int(j['releaseYear']),
    episodeCount: _int(j['episodeCount']) ?? 0,
  );
}

class TitleDetail {
  const TitleDetail({
    required this.card,
    this.synopsis,
    this.releaseDate,
    this.durationSeconds,
    this.contentWarnings = const [],
    this.originalLanguage,
    this.genres = const [],
    this.categories = const [],
    this.languages = const [],
    this.audioLanguages = const [],
    this.cast = const [],
    this.crew = const [],
    this.access = const AccessInfo(),
    this.downloadsAllowed = false,
    this.isComingSoon = false,
    this.hasTrailer = false,
    this.playback,
    this.seasons = const [],
    this.metaTitle,
    this.metaDescription,
    this.publishedAt,
    this.inWatchlist,
    this.resume,
    this.hasViewer = false,
    this.rating = const RatingSummary(),
    this.myReview,
  });

  final TitleCard card;
  final String? synopsis, releaseDate, metaTitle, metaDescription;
  final int? durationSeconds;
  final List<String> contentWarnings;
  final LanguageRef? originalLanguage;
  final List<NamedRef> genres, categories;
  final List<LanguageRef> languages, audioLanguages;
  final List<CastMember> cast, crew;
  final AccessInfo access;
  final bool downloadsAllowed, isComingSoon, hasTrailer;

  /// Movies with a ready video only (series: per episode).
  final PlaybackInfo? playback;

  /// Series only: seasons with published episodes.
  final List<SeasonSummary> seasons;
  final DateTime? publishedAt;

  /// `viewer` block: null without a profile ([hasViewer] false).
  final bool hasViewer;
  final bool? inWatchlist;
  final Resume? resume;
  final RatingSummary rating;
  final MyReview? myReview;

  Iterable<CastMember> crewWithRole(String role) => crew.where((c) => c.role == role);

  factory TitleDetail.fromJson(Map<String, dynamic> j) {
    final viewer = j['viewer'] as Map<String, dynamic>?;
    final seo = j['seo'] as Map<String, dynamic>?;
    return TitleDetail(
      card: TitleCard.fromJson(j),
      synopsis: j['synopsis'] as String?,
      releaseDate: j['releaseDate'] as String?,
      durationSeconds: _int(j['durationSeconds']),
      contentWarnings: _strings(j['contentWarnings']),
      originalLanguage: j['originalLanguage'] is Map
          ? LanguageRef.fromJson(j['originalLanguage'] as Map<String, dynamic>)
          : null,
      genres: [for (final g in _maps(j['genres'])) NamedRef.fromJson(g)],
      categories: [for (final c in _maps(j['categories'])) NamedRef.fromJson(c)],
      languages: [for (final l in _maps(j['languages'])) LanguageRef.fromJson(l)],
      audioLanguages: [for (final l in _maps(j['audioLanguages'])) LanguageRef.fromJson(l)],
      cast: [for (final c in _maps(j['cast'])) CastMember.fromJson(c)],
      crew: [for (final c in _maps(j['crew'])) CastMember.fromJson(c)],
      access: j['access'] is Map ? AccessInfo.fromJson(j['access'] as Map<String, dynamic>) : const AccessInfo(),
      downloadsAllowed: j['downloadsAllowed'] == true,
      isComingSoon: j['isComingSoon'] == true,
      hasTrailer: j['hasTrailer'] == true,
      playback: j['playback'] is Map ? PlaybackInfo.fromJson(j['playback'] as Map<String, dynamic>) : null,
      seasons: [for (final s in _maps(j['seasons'])) SeasonSummary.fromJson(s)],
      metaTitle: seo?['metaTitle'] as String?,
      metaDescription: seo?['metaDescription'] as String?,
      publishedAt: _date(j['publishedAt']),
      hasViewer: viewer != null,
      rating: RatingSummary.fromJson(j['rating']),
      myReview: MyReview.parse(viewer?['myReview']),
      inWatchlist: viewer?['inWatchlist'] as bool?,
      resume: viewer?['resume'] is Map ? Resume.fromJson(viewer!['resume'] as Map<String, dynamic>) : null,
    );
  }
}

// ---------------------------------------------------------------- episodes

class EpisodeProgress {
  const EpisodeProgress({this.positionSeconds = 0, this.durationSeconds = 0, this.completed = false});
  final int positionSeconds, durationSeconds;
  final bool completed;

  double get fraction =>
      completed ? 1 : (durationSeconds <= 0 ? 0 : (positionSeconds / durationSeconds).clamp(0, 1).toDouble());

  factory EpisodeProgress.fromJson(Map<String, dynamic> j) => EpisodeProgress(
    positionSeconds: _int(j['positionSeconds']) ?? 0,
    durationSeconds: _int(j['durationSeconds']) ?? 0,
    completed: j['completed'] == true,
  );
}

class Episode {
  const Episode({
    required this.id,
    required this.episodeNumber,
    required this.title,
    this.synopsis,
    this.durationSeconds,
    this.thumbnailUrl,
    this.releaseDate,
    this.isFree = false,
    this.publishedAt,
    this.progress,
  });

  final String id, title;
  final int episodeNumber;
  final String? synopsis, thumbnailUrl, releaseDate;
  final int? durationSeconds;

  /// Free preview episode.
  final bool isFree;
  final DateTime? publishedAt;

  /// Null if not started (or without a profile).
  final EpisodeProgress? progress;

  factory Episode.fromJson(Map<String, dynamic> j) => Episode(
    id: '${j['id']}',
    episodeNumber: _int(j['episodeNumber']) ?? 0,
    title: (j['title'] as String?) ?? '',
    synopsis: j['synopsis'] as String?,
    durationSeconds: _int(j['durationSeconds']),
    thumbnailUrl: j['thumbnailUrl'] as String?,
    releaseDate: j['releaseDate'] as String?,
    isFree: j['isFree'] == true,
    publishedAt: _date(j['publishedAt']),
    progress: j['progress'] is Map ? EpisodeProgress.fromJson(j['progress'] as Map<String, dynamic>) : null,
  );
}

class SeasonEpisodes {
  const SeasonEpisodes({required this.titleId, required this.seasonNumber, this.name, this.episodes = const []});
  final String titleId;
  final int seasonNumber;
  final String? name;
  final List<Episode> episodes;

  factory SeasonEpisodes.fromJson(Map<String, dynamic> j) => SeasonEpisodes(
    titleId: '${j['titleId']}',
    seasonNumber: _int(j['seasonNumber']) ?? 1,
    name: j['name'] as String?,
    episodes: [for (final e in _maps(j['episodes'])) Episode.fromJson(e)],
  );
}

// ---------------------------------------------------------------- trailer, people

/// Signed HLS link, valid ~4 hours: fetch again once [expiresAt] passes.
class TrailerLink {
  const TrailerLink({
    required this.hlsUrl,
    this.thumbnailUrl,
    this.durationSeconds,
    this.expiresAt,
    this.subtitles = const [],
  });
  final List<SubtitleTrack> subtitles;
  final String hlsUrl;
  final String? thumbnailUrl;
  final int? durationSeconds;
  final DateTime? expiresAt;

  bool get isExpired => expiresAt != null && DateTime.now().isAfter(expiresAt!.subtract(const Duration(minutes: 1)));

  factory TrailerLink.fromJson(Map<String, dynamic> j) => TrailerLink(
    hlsUrl: j['hlsUrl'] as String,
    thumbnailUrl: j['thumbnailUrl'] as String?,
    durationSeconds: _int(j['durationSeconds']),
    expiresAt: _date(j['expiresAt']),
    subtitles: SubtitleTrack.listFrom(j['subtitles']),
  );
}

/// One subtitle track: the same tracks are in the HLS manifest, [url] is the
/// WebVTT file for players that load it separately.
class SubtitleTrack {
  const SubtitleTrack({required this.label, required this.url, this.languageCode});
  final String label, url;
  final String? languageCode;

  static List<SubtitleTrack> listFrom(Object? json) => [
    for (final s in (json is List ? json : const []).whereType<Map<String, dynamic>>())
      if (s['url'] is String)
        SubtitleTrack(
          label: '${s['label'] ?? s['name'] ?? s['languageCode'] ?? 'Subtitles'}',
          url: s['url'] as String,
          languageCode: s['languageCode'] as String?,
        ),
  ];
}

/// The episode being played, or the one after it.
class EpisodeRef {
  const EpisodeRef({required this.id, this.seasonNumber, this.episodeNumber, this.title = ''});
  final String id, title;
  final int? seasonNumber, episodeNumber;

  /// "S1 E3".
  String get label => 'S$seasonNumber E$episodeNumber';

  static EpisodeRef? parse(Object? v) => v is Map<String, dynamic> && v['id'] is String
      ? EpisodeRef(
          id: v['id'] as String,
          seasonNumber: _int(v['seasonNumber']),
          episodeNumber: _int(v['episodeNumber']),
          title: (v['title'] as String?) ?? '',
        )
      : null;

  Map<String, dynamic> toJson() => {
    'id': id,
    'seasonNumber': seasonNumber,
    'episodeNumber': episodeNumber,
    'title': title,
  };
}

/// Where the intro and the credits are, for "Skip intro" and "Next episode".
class PlaybackMarkers {
  const PlaybackMarkers({this.introStart, this.introEnd, this.creditsStart});
  final int? introStart, introEnd, creditsStart;

  bool inIntro(int seconds) => introEnd != null && seconds >= (introStart ?? 0) && seconds < introEnd! - 1;
  bool inCredits(int seconds) => creditsStart != null && creditsStart! > 0 && seconds >= creditsStart!;

  factory PlaybackMarkers.fromJson(Object? v) {
    final j = v is Map ? v : const {};
    return PlaybackMarkers(
      introStart: _int(j['introStartSeconds']),
      introEnd: _int(j['introEndSeconds']),
      creditsStart: _int(j['creditsStartSeconds']),
    );
  }
}

/// `ads` of a play answer, or `GET /ads/config`: whether this viewer sees ads, and the
/// admin's settings for the platform.
class AdSettings {
  const AdSettings({this.enabled = false, this.reason, this.config = const {}});
  final bool enabled;

  /// `plan_without_ads`, `disabled`, `unknown_platform`.
  final String? reason;
  final Map<String, dynamic> config;

  factory AdSettings.fromJson(Object? v) {
    final j = v is Map ? v : const {};
    return AdSettings(
      enabled: j['enabled'] == true,
      reason: j['reason'] as String?,
      config: j['config'] is Map<String, dynamic> ? j['config'] as Map<String, dynamic> : const {},
    );
  }
}

/// `GET /titles/{id}/play` / `GET /episodes/{id}/play`: the main video's signed HLS
/// link (6 h) and the playback session the player keeps alive.
class PlayInfo {
  const PlayInfo({
    required this.hlsUrl,
    this.sessionId,
    this.heartbeatSeconds = 60,
    this.expiresAt,
    this.maxQuality,
    this.subtitles = const [],
    this.resumeSeconds,
    this.episode,
    this.nextEpisode,
    this.markers = const PlaybackMarkers(),
    this.ads = const AdSettings(),
    this.accessVia,
    this.rentalExpiresAt,
  });

  final String hlsUrl;
  final String? sessionId;

  /// The best quality the plan allows. The HLS manifest already leaves out better ones.
  final String? maxQuality;
  final int heartbeatSeconds;
  final DateTime? expiresAt;
  final List<SubtitleTrack> subtitles;

  /// Where to start; null when the response has no resume point.
  final int? resumeSeconds;
  final EpisodeRef? episode, nextEpisode;
  final PlaybackMarkers markers;
  final AdSettings ads;

  /// `free`, `subscription`, `rental` or `purchase`.
  final String? accessVia;
  final DateTime? rentalExpiresAt;

  factory PlayInfo.fromJson(Map<String, dynamic> j) {
    final stream = j['stream'] is Map<String, dynamic> ? j['stream'] as Map<String, dynamic> : j;
    final session = j['session'] is Map<String, dynamic> ? j['session'] as Map<String, dynamic> : const {};
    final access = j['access'] is Map ? j['access'] as Map : const {};
    final resume = j['resume'];
    return PlayInfo(
      hlsUrl: stream['hlsUrl'] as String,
      sessionId: (j['sessionId'] ?? session['id'] ?? session['sessionId'] ?? stream['sessionId']) as String?,
      heartbeatSeconds: _int(j['heartbeatIntervalSeconds']) ?? 60,
      expiresAt: _date(stream['expiresAt'] ?? j['expiresAt']),
      maxQuality: stream['maxQuality']?.toString(),
      subtitles: SubtitleTrack.listFrom(j['subtitles'] ?? stream['subtitles']),
      resumeSeconds: _int(resume is Map ? resume['positionSeconds'] : j['resumePositionSeconds'] ?? resume),
      episode: EpisodeRef.parse(j['episode']),
      nextEpisode: EpisodeRef.parse(j['nextEpisode']),
      markers: PlaybackMarkers.fromJson(j['markers']),
      ads: AdSettings.fromJson(j['ads']),
      accessVia: access['via'] as String?,
      rentalExpiresAt: _date(access['rentalExpiresAt']),
    );
  }
}

/// One entry of `409 SCREEN_LIMIT_REACHED` `details.activeDevices`.
class ActiveDevice {
  const ActiveDevice({required this.deviceId, required this.name, this.watching});
  final String deviceId, name;

  /// What plays there, when the server says.
  final String? watching;

  static List<ActiveDevice> listFrom(Map<String, dynamic>? details) => [
    for (final d in _maps(details?['activeDevices']))
      if ((d['deviceId'] ?? d['id']) != null)
        ActiveDevice(
          deviceId: '${d['deviceId'] ?? d['id']}',
          name: '${d['deviceName'] ?? d['name'] ?? platformName('${d['platform'] ?? ''}')}',
          watching: switch (d['title'] ?? d['titleName']) {
            final Map t => t['title'] as String?,
            final String t => t,
            _ => null,
          },
        ),
  ];

  static String platformName(String platform) => switch (platform) {
    'android' => 'Android phone',
    'ios' => 'iPhone or iPad',
    'web' => 'Web browser',
    'android_tv' => 'Android TV',
    'fire_tv' => 'Fire TV',
    'jio_stb' => 'Jio set-top box',
    'tizen' => 'Samsung TV',
    'webos' => 'LG TV',
    'vidaa' => 'VIDAA TV',
    'tvos' => 'Apple TV',
    'roku' => 'Roku',
    _ => 'Another device',
  };
}

// ---------------------------------------------------------------- ratings & reviews

/// Average, count and stars → count.
class RatingSummary {
  const RatingSummary({this.average, this.count = 0, this.distribution = const {}});
  final double? average;
  final int count;
  final Map<int, int> distribution;

  bool get isEmpty => count == 0 || average == null;

  /// "4.3", or empty before the first rating.
  String get label => isEmpty ? '' : average!.toStringAsFixed(1);

  factory RatingSummary.fromJson(Object? v) {
    final j = v is Map ? v : const {};
    final dist = j['distribution'];
    return RatingSummary(
      average: (j['average'] as num?)?.toDouble(),
      count: _int(j['count']) ?? 0,
      distribution: {
        if (dist is Map)
          for (final e in dist.entries)
            if (int.tryParse('${e.key}') != null) int.parse('${e.key}'): _int(e.value) ?? 0,
      },
    );
  }
}

/// My rating on a title (`viewer.myReview`, `PUT /titles/{id}/review`).
class MyReview {
  const MyReview({required this.rating, this.body, this.status = 'published'});
  final int rating;
  final String? body;

  /// `hidden`: taken down after reports, until staff check it.
  final String status;

  static MyReview? parse(Object? v) => v is Map && v['rating'] is num
      ? MyReview(
          rating: _int(v['rating'])!,
          body: v['body'] as String?,
          status: (v['status'] as String?) ?? 'published',
        )
      : null;
}

class Review {
  const Review({
    required this.id,
    required this.rating,
    this.body,
    this.createdAt,
    this.edited = false,
    this.author = 'IMAXX viewer',
    this.isMine = false,
  });
  final String id, author;
  final int rating;
  final String? body;
  final DateTime? createdAt;
  final bool edited, isMine;

  factory Review.fromJson(Map<String, dynamic> j) {
    final author = j['author'];
    final name = author is Map ? author['name'] : author;
    return Review(
      id: '${j['id']}',
      rating: _int(j['rating']) ?? 0,
      body: j['body'] as String?,
      createdAt: _date(j['createdAt']),
      edited: j['edited'] == true,
      author: name is String && name.isNotEmpty ? name : 'IMAXX viewer',
      isMine: j['isMine'] == true,
    );
  }
}

class ReviewPage {
  const ReviewPage({this.items = const [], this.page = 1, this.hasMore = false, this.summary = const RatingSummary()});
  final List<Review> items;
  final int page;
  final bool hasMore;
  final RatingSummary summary;

  factory ReviewPage.fromJson(Map<String, dynamic> j) {
    final page = _int(j['page']) ?? 1, limit = _int(j['limit']) ?? 20;
    return ReviewPage(
      items: [for (final r in _maps(j['items'])) Review.fromJson(r)],
      page: page,
      hasMore: page * limit < (_int(j['total']) ?? 0),
      summary: RatingSummary.fromJson(j['summary']),
    );
  }
}

/// `sort` of `GET /titles/{id}/reviews`.
enum ReviewSort {
  recent('Newest'),
  highest('Highest rated'),
  lowest('Lowest rated');

  const ReviewSort(this.label);
  final String label;
}

// ---------------------------------------------------------------- downloads

/// A download licence (`GET /me/downloads`); the answer to `POST` also has the file link.
class DownloadLicence {
  const DownloadLicence({
    required this.id,
    required this.titleId,
    required this.title,
    this.isSeries = false,
    this.slug,
    this.posterUrl,
    this.episode,
    this.quality = '',
    this.expiresAt,
    this.isExpired = false,
    this.createdAt,
    this.downloadUrl,
  });
  final String id, titleId, title, quality;
  final bool isSeries, isExpired;
  final String? slug, posterUrl, downloadUrl;
  final EpisodeRef? episode;
  final DateTime? expiresAt, createdAt;

  factory DownloadLicence.fromJson(Map<String, dynamic> j) {
    final t = j['title'] is Map ? j['title'] as Map : const {};
    return DownloadLicence(
      id: '${j['id']}',
      titleId: '${t['id']}',
      title: (t['title'] as String?) ?? '',
      isSeries: t['type'] == 'series',
      slug: t['slug'] as String?,
      posterUrl: t['posterUrl'] as String?,
      episode: EpisodeRef.parse(j['episode']),
      quality: '${j['quality'] ?? ''}',
      expiresAt: _date(j['expiresAt']),
      isExpired: j['isExpired'] == true,
      createdAt: _date(j['createdAt']),
      downloadUrl: j['downloadUrl'] as String?,
    );
  }
}

class PersonRef {
  const PersonRef({required this.id, required this.name, this.photoUrl});
  final String id, name;
  final String? photoUrl;
  factory PersonRef.fromJson(Map<String, dynamic> j) =>
      PersonRef(id: '${j['id']}', name: (j['name'] as String?) ?? '', photoUrl: j['photoUrl'] as String?);
}

class Person {
  const Person({required this.id, required this.name, this.photoUrl, this.bio, this.titles = const []});
  final String id, name;
  final String? photoUrl, bio;

  /// Newest first; each card carries `role` and `characterName`.
  final List<TitleCard> titles;

  factory Person.fromJson(Map<String, dynamic> j) => Person(
    id: '${j['id']}',
    name: (j['name'] as String?) ?? '',
    photoUrl: j['photoUrl'] as String?,
    bio: j['bio'] as String?,
    titles: [for (final c in _maps(j['titles'])) TitleCard.fromJson(c)],
  );
}

// ---------------------------------------------------------------- browse menus

class ContentCategory {
  const ContentCategory({
    required this.id,
    required this.name,
    required this.slug,
    this.description,
    this.posterUrl,
    this.bannerUrl,
    this.thumbnailUrl,
  });
  final String id, name, slug;
  final String? description, posterUrl, bannerUrl, thumbnailUrl;

  factory ContentCategory.fromJson(Map<String, dynamic> j) => ContentCategory(
    id: '${j['id']}',
    name: (j['name'] as String?) ?? '',
    slug: (j['slug'] as String?) ?? '',
    description: j['description'] as String?,
    posterUrl: j['posterUrl'] as String?,
    bannerUrl: j['bannerUrl'] as String?,
    thumbnailUrl: j['thumbnailUrl'] as String?,
  );
}

/// Filters for `GET /browse` (and the same ones on `GET /search`).
class BrowseFilter {
  const BrowseFilter({this.category, this.genre, this.language, this.type, this.year, this.sort});

  /// Slugs from `/categories`, `/genres`.
  final String? category, genre;

  /// Language code, e.g. `hi`.
  final String? language;
  final TitleType? type;
  final int? year;

  /// `newest` (default), `title`, `release`.
  final String? sort;

  bool get isEmpty => genre == null && language == null && type == null && year == null;

  /// Pass `clear: {'genre'}` etc. to drop a field (null in an argument means "keep").
  BrowseFilter copyWith({
    String? category,
    String? genre,
    String? language,
    TitleType? type,
    int? year,
    String? sort,
    Set<String> clear = const {},
  }) => BrowseFilter(
    category: clear.contains('category') ? null : category ?? this.category,
    genre: clear.contains('genre') ? null : genre ?? this.genre,
    language: clear.contains('language') ? null : language ?? this.language,
    type: clear.contains('type') ? null : type ?? this.type,
    year: clear.contains('year') ? null : year ?? this.year,
    sort: clear.contains('sort') ? null : sort ?? this.sort,
  );

  Map<String, String> toQuery() => {
    'category': ?category,
    'genre': ?genre,
    'language': ?language,
    'type': ?type?.name,
    if (year != null) 'year': '$year',
    'sort': ?sort,
  };
}

class BrowseResult {
  const BrowseResult({
    required this.page,
    this.categoryName,
    this.categoryBannerUrl,
    this.genreName,
    this.languageName,
  });
  final CardPage page;
  final String? categoryName, categoryBannerUrl, genreName, languageName;

  /// Page header: the chosen category, else genre, else language.
  String? get heading => categoryName ?? genreName ?? languageName;

  factory BrowseResult.fromJson(Map<String, dynamic> j) {
    final f = (j['filter'] as Map<String, dynamic>?) ?? const {};
    Map<String, dynamic>? m(String k) => f[k] is Map ? f[k] as Map<String, dynamic> : null;
    return BrowseResult(
      page: CardPage.fromJson(j),
      categoryName: m('category')?['name'] as String?,
      categoryBannerUrl: m('category')?['bannerUrl'] as String?,
      genreName: m('genre')?['name'] as String?,
      languageName: m('language')?['name'] as String?,
    );
  }
}

// ---------------------------------------------------------------- search

class SearchResult {
  const SearchResult({required this.query, required this.page, this.people = const []});
  final String query;
  final CardPage page;

  /// Up to 5, page 1 only: "Cast & crew".
  final List<PersonRef> people;

  factory SearchResult.fromJson(Map<String, dynamic> j) => SearchResult(
    query: '${j['query']}',
    page: CardPage.fromJson(j),
    people: [for (final p in _maps(j['people'])) PersonRef.fromJson(p)],
  );
}

class Suggestions {
  const Suggestions({this.titles = const [], this.people = const []});
  final List<TitleCard> titles;
  final List<PersonRef> people;

  factory Suggestions.fromJson(Map<String, dynamic> j) => Suggestions(
    titles: [for (final c in _maps(j['titles'])) TitleCard.fromJson(c)],
    people: [for (final p in _maps(j['people'])) PersonRef.fromJson(p)],
  );
}

// ---------------------------------------------------------------- me

class ProgressResult {
  const ProgressResult({required this.saved, required this.completed});
  final bool saved, completed;
}

class Recommendations {
  const Recommendations({required this.basedOn, this.items = const []});

  /// `history` or `newest` (new profiles).
  final String basedOn;
  final List<TitleCard> items;

  factory Recommendations.fromJson(Map<String, dynamic> j) => Recommendations(
    basedOn: (j['basedOn'] as String?) ?? 'newest',
    items: [for (final c in _maps(j['items'])) TitleCard.fromJson(c)],
  );
}
