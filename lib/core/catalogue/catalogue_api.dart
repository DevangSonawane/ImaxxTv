import '../api/api_client.dart';
import 'models.dart';

/// Every Catalogue API call (CATALOGUE_API.md). Screens never call this directly:
/// they go through `CatalogueRepository`, which adds the bundled-catalogue fallback.
///
/// Auth: the access token is attached when there is one (logged out = general
/// catalogue). [profileId] is sent as `X-Profile-Id` on every call once a profile
/// is picked, so the age limit and personal data apply.
class CatalogueApi {
  CatalogueApi(this._api, {required this.profileId});

  final ApiClient _api;

  /// Reads the active profile id (null before "Who's watching" / on TVs without profiles).
  final String? Function() profileId;

  /// Called on `403 PROFILE_LOCKED` (the profile's unlock on this device ran out):
  /// ask for the PIN and `POST /profiles/{id}/verify-pin`. Return true when unlocked,
  /// and the call is retried once. Concurrent calls share one prompt.
  Future<bool> Function()? onProfileLocked;
  Future<bool>? _unlocking;

  Future<T> _guard<T>(Future<T> Function() call) async {
    try {
      return await call();
    } on ApiException catch (e) {
      final hook = onProfileLocked;
      if (e.code != 'PROFILE_LOCKED' || hook == null) rethrow;
      final unlocked = await (_unlocking ??= hook().whenComplete(() => _unlocking = null));
      if (!unlocked) rethrow;
      return call();
    }
  }

  Future<dynamic> _rawGet(String path) => _guard(() => _api.get(path, headers: _headers));
  Future<dynamic> _rawPut(String path, {Object? body}) => _guard(() => _api.put(path, body: body, headers: _headers));
  Future<dynamic> _rawPost(String path, {Object? body}) =>
      _guard(() => _api.post(path, body: body, auth: true, headers: _headers));
  Future<dynamic> _rawDelete(String path) => _guard(() => _api.delete(path, headers: _headers));

  Map<String, String> get _headers {
    final id = profileId();
    return {'X-Profile-Id': ?id};
  }

  static String _path(String path, [Map<String, String?> query = const {}]) {
    final q = {
      for (final e in query.entries)
        if (e.value != null && e.value!.isNotEmpty) e.key: e.value!,
    };
    return q.isEmpty ? path : '$path?${Uri(queryParameters: q).query}';
  }

  Future<Map<String, dynamic>> _get(String path, [Map<String, String?> query = const {}]) async =>
      await _rawGet(_path(path, query)) as Map<String, dynamic>;

  static String _seg(String s) => Uri.encodeComponent(s);

  // ---------------------------------------------------------------- browsing

  /// `platform`: `mobile`, `tv` or `web`. Kids profiles get `kids` when asking for `home`.
  Future<HomeFeed> home({HomePageKind page = HomePageKind.home, required String platform}) async =>
      HomeFeed.fromJson(await _get('/home', {'page': page.name, 'platform': platform}));

  /// [slugOrId]: slug or id. `404 TITLE_NOT_FOUND` if hidden (age limit, unpublished).
  Future<TitleDetail> title(String slugOrId) async => TitleDetail.fromJson(await _get('/titles/${_seg(slugOrId)}'));

  /// Series only (`400 NOT_A_SERIES`; `404 SEASON_NOT_FOUND`).
  Future<SeasonEpisodes> episodes(String slugOrId, int seasonNumber) async =>
      SeasonEpisodes.fromJson(await _get('/titles/${_seg(slugOrId)}/seasons/$seasonNumber/episodes'));

  Future<List<TitleCard>> similar(String titleId) async {
    final data = await _rawGet('/titles/${_seg(titleId)}/similar');
    final list = data is Map ? data['items'] : data;
    return [for (final c in (list as List? ?? const [])) TitleCard.fromJson(c as Map<String, dynamic>)];
  }

  /// Signed HLS link (4 h). `404 TRAILER_NOT_FOUND`, `503 VIDEO_NOT_CONFIGURED`.
  Future<TrailerLink> trailer(String titleId) async =>
      TrailerLink.fromJson(await _get('/titles/${_seg(titleId)}/trailer'));

  // ---------------------------------------------------------------- playback (login + X-Profile-Id)

  /// The main video. `402` when the plan / purchase doesn't cover it.
  Future<PlayInfo> playTitle(String titleId) async => PlayInfo.fromJson(await _get('/titles/${_seg(titleId)}/play'));

  Future<PlayInfo> playEpisode(String episodeId) async =>
      PlayInfo.fromJson(await _get('/episodes/${_seg(episodeId)}/play'));

  /// While the player is open. Returns the seconds until the next one.
  /// `410 SESSION_ENDED`: call play again.
  Future<int?> playbackHeartbeat(String sessionId) async {
    final d = await _rawPost('/playback/sessions/${_seg(sessionId)}/heartbeat');
    return (d is Map ? d['nextHeartbeatSeconds'] as num? : null)?.toInt();
  }

  /// When the player closes.
  Future<void> endPlayback(String sessionId) => _rawDelete('/playback/sessions/${_seg(sessionId)}');

  /// Stops playback on another device of the account (a `deviceId` from
  /// `409 SCREEN_LIMIT_REACHED`), which frees its screen.
  Future<void> releaseDevice(String deviceId) => _rawDelete('/playback/devices/${_seg(deviceId)}');

  /// Whether this viewer sees ads on [platform], and the admin's settings. No login needed.
  Future<AdSettings> adSettings(String platform) async =>
      AdSettings.fromJson(await _get('/ads/config', {'platform': platform}));

  // ---------------------------------------------------------------- ratings & reviews

  Future<ReviewPage> reviews(
    String titleId, {
    ReviewSort sort = ReviewSort.recent,
    bool withText = true,
    int page = 1,
    int limit = 20,
  }) async => ReviewPage.fromJson(
    await _get('/titles/${_seg(titleId)}/reviews', {
      'sort': sort.name,
      'withText': '$withText',
      'page': '$page',
      'limit': '$limit',
    }),
  );

  /// Kids profiles may only rate: `400 REVIEW_TEXT_NOT_ALLOWED` with a [body].
  Future<({MyReview? review, RatingSummary summary})> saveReview(
    String titleId,
    int rating, {
    String? body,
    bool starsOnly = false,
  }) async {
    final d = await _rawPut(
      '/titles/${_seg(titleId)}/review',
      // A null body takes earlier text away; kids profiles must not send one at all.
      body: {'rating': rating, if (!starsOnly) 'body': body},
    ) as Map;
    return (review: MyReview.parse(d['review']), summary: RatingSummary.fromJson(d['summary']));
  }

  Future<RatingSummary> deleteReview(String titleId) async =>
      RatingSummary.fromJson((await _rawDelete('/titles/${_seg(titleId)}/review') as Map)['summary']);

  /// [reason]: `spam`, `offensive`, `spoiler`, `other`.
  Future<void> reportReview(String reviewId, String reason, {String? note}) =>
      _rawPost('/reviews/${_seg(reviewId)}/report', body: {'reason': reason, 'note': ?note});

  // ---------------------------------------------------------------- downloads (phones)

  Future<List<DownloadLicence>> downloads() async => [
    for (final d in (await _rawGet('/me/downloads') as List).whereType<Map<String, dynamic>>())
      DownloadLicence.fromJson(d),
  ];

  /// Asking again for a title already on this device renews its licence and link.
  Future<DownloadLicence> createDownload(String titleId, {String? episodeId, String? quality}) async =>
      DownloadLicence.fromJson(
        await _rawPost('/me/downloads', body: {'titleId': titleId, 'episodeId': ?episodeId, 'quality': ?quality})
            as Map<String, dynamic>,
      );

  Future<void> deleteDownload(String id) => _rawDelete('/me/downloads/${_seg(id)}');

  /// Returns the new expiry. `402 PAYMENT_REQUIRED`: access ended, delete the file.
  Future<DateTime?> renewDownload(String id) async {
    final d = await _rawPost('/me/downloads/${_seg(id)}/renew');
    return d is Map && d['expiresAt'] is String ? DateTime.tryParse(d['expiresAt'] as String)?.toLocal() : null;
  }

  Future<Person> person(String personId) async => Person.fromJson(await _get('/people/${_seg(personId)}'));

  Future<BrowseResult> browse(BrowseFilter filter, {int page = 1, int limit = 24}) async => BrowseResult.fromJson(
    await _get('/browse', {...filter.toQuery(), 'page': '$page', 'limit': '${limit.clamp(1, 60)}'}),
  );

  Future<List<ContentCategory>> categories() async => [
    for (final c in await _rawGet('/categories') as List) ContentCategory.fromJson(c as Map<String, dynamic>),
  ];

  Future<List<NamedRef>> genres() async => [
    for (final g in await _rawGet('/genres') as List) NamedRef.fromJson(g as Map<String, dynamic>),
  ];

  /// [type]: `content` (browse by) or `audio` (audio-track languages).
  Future<List<LanguageRef>> languages({String type = 'content'}) async => [
    for (final l in await _rawGet(_path('/languages', {'type': type})) as List)
      LanguageRef.fromJson(l as Map<String, dynamic>),
  ];

  // ---------------------------------------------------------------- search

  /// [q]: 2–100 characters. `429 RATE_LIMITED` past 120/min per IP.
  Future<SearchResult> search(
    String q, {
    BrowseFilter filter = const BrowseFilter(),
    int page = 1,
    int limit = 20,
  }) async {
    final f = filter.toQuery()
      ..remove('category')
      ..remove('sort');
    return SearchResult.fromJson(await _get('/search', {'q': q, ...f, 'page': '$page', 'limit': '$limit'}));
  }

  Future<Suggestions> suggest(String q) async => Suggestions.fromJson(await _get('/search/suggest', {'q': q}));

  // ---------------------------------------------------------------- me (login + X-Profile-Id)

  Future<CardPage> watchlist({int page = 1, int limit = 20}) async =>
      CardPage.fromJson(await _get('/me/watchlist', {'page': '$page', 'limit': '$limit'}));

  /// Returns `inWatchlist`.
  Future<bool> setInWatchlist(String titleId, bool inList) async {
    final path = '/me/watchlist/${_seg(titleId)}';
    final d = (inList ? await _rawPut(path) : await _rawDelete(path)) as Map;
    return d['inWatchlist'] == true;
  }

  /// Player heartbeat. Series need [episodeId]; movies must not send one.
  Future<ProgressResult> saveProgress({
    required String titleId,
    String? episodeId,
    required int positionSeconds,
    required int durationSeconds,
  }) async {
    final d = await _rawPut(
      '/me/progress',
      body: {
        'titleId': titleId,
        'episodeId': ?episodeId,
        'positionSeconds': positionSeconds,
        'durationSeconds': durationSeconds,
      },
    ) as Map<String, dynamic>;
    return ProgressResult(saved: d['saved'] == true, completed: d['completed'] == true);
  }

  Future<List<TitleCard>> continueWatching({int limit = 20}) async {
    final data = await _rawGet(_path('/me/continue-watching', {'limit': '$limit'}));
    final list = data is Map ? data['items'] : data;
    return [for (final c in (list as List? ?? const [])) TitleCard.fromJson(c as Map<String, dynamic>)];
  }

  Future<CardPage> history({int page = 1, int limit = 20}) async =>
      CardPage.fromJson(await _get('/me/history', {'page': '$page', 'limit': '$limit'}));

  /// Also removes it from continue watching. `404 NOT_IN_HISTORY`.
  Future<void> removeFromHistory(String titleId) => _rawDelete('/me/history/${_seg(titleId)}');

  Future<Recommendations> recommendations({int limit = 20}) async =>
      Recommendations.fromJson(await _get('/me/recommendations', {'limit': '$limit'}));
}
