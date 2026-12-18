import 'dart:convert';

import 'package:flutter_secure_storage/flutter_secure_storage.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:imaxxtv/core/api/api_client.dart';
import 'package:imaxxtv/core/auth/token_store.dart';
import 'package:imaxxtv/core/catalogue/catalogue_api.dart';
import 'package:imaxxtv/core/catalogue/catalogue_repository.dart';
import 'package:imaxxtv/data/mock_data.dart';

http.Response _ok(Object data) => http.Response(jsonEncode({'success': true, 'data': data}), 200);
http.Response _err(int status, String code) => http.Response(
  jsonEncode({
    'success': false,
    'error': {'code': code, 'message': code},
  }),
  status,
);

Map<String, dynamic> _card(String id, {String type = 'movie', Map<String, dynamic> extra = const {}}) => {
  'id': id,
  'type': type,
  'title': 'Title $id',
  'slug': 'title-$id',
  'shortSynopsis': 'Short $id',
  'ageRating': 'UA13',
  'releaseYear': 2015,
  'accessTypes': ['subscription', 'rent'],
  'posterUrl': 'https://cdn.example/poster/$id/720.webp',
  'thumbnailUrl': 'https://cdn.example/thumbnail/$id/1280.webp',
  'bannerUrl': 'https://cdn.example/banner/$id/1920.webp',
  'logoUrl': null,
  ...extra,
};

void main() {
  late List<http.BaseRequest> requests;
  late Map<String, http.Response Function(http.Request)> routes;
  String? profile;

  CatalogueRepository repo({bool withProfile = true}) {
    FlutterSecureStorage.setMockInitialValues({'auth.accessToken': 'tok', 'auth.refreshToken': 'r' * 20});
    final client = MockClient((req) async {
      requests.add(req);
      final key = '${req.method} ${req.url.path.replaceFirst('/api/v1', '')}';
      final h = routes[key];
      return h == null ? _err(404, 'NOT_FOUND') : h(req);
    });
    profile = withProfile ? 'p1' : null;
    final api = ApiClient(TokenStore(), client: client);
    return CatalogueRepository(
      api: CatalogueApi(api, profileId: () => profile),
      hasProfile: () => profile != null,
    );
  }

  setUp(() {
    requests = [];
    routes = {};
  });

  test('image URLs pick the smallest published size that covers the width', () {
    expect(ImageSizes.pick('https://x/poster/a/720.webp', ImageSizes.poster, 200), 'https://x/poster/a/240.webp');
    expect(ImageSizes.pick('https://x/poster/a/720.webp', ImageSizes.poster, 400), 'https://x/poster/a/480.webp');
    expect(ImageSizes.pick('https://x/banner/a/1920.webp', ImageSizes.banner, 5000), 'https://x/banner/a/1920.webp');
  });

  test('empty API (no published titles) falls back to the bundled catalogue', () async {
    routes['GET /home'] = (_) => _ok({'page': 'home', 'platform': 'mobile', 'rows': []});
    routes['GET /browse'] = (_) => _ok({'filter': {}, 'items': [], 'page': 1, 'limit': 1, 'total': 0});
    final r = repo();
    final home = await r.home();
    expect(home.source, CatalogueSource.bundled);
    expect(r.isLive, isFalse);
    expect(home.hero!.items, isNotEmpty);
    expect((await r.search('prank')).items.single.id, 'prankster');
  });

  test('home rows map to sections and send platform + X-Profile-Id', () async {
    routes['GET /home'] = (_) => _ok({
      'page': 'home',
      'platform': 'tv',
      'rows': [
        {
          'id': 'r1',
          'type': 'hero_banner',
          'title': null,
          'cardStyle': 'landscape',
          'personal': false,
          'items': [
            _card('a', extra: {'imageUrl': 'https://cdn.example/banner/hero/1920.webp', 'headline': 'Now streaming'}),
          ],
        },
        {
          'id': 'r2',
          'type': 'continue_watching',
          'title': 'Continue watching',
          'cardStyle': 'poster',
          'personal': true,
          'items': [
            _card(
              'b',
              type: 'series',
              extra: {
                'resume': {
                  'episodeId': 'e3',
                  'seasonNumber': 1,
                  'episodeNumber': 3,
                  'positionSeconds': 600,
                  'durationSeconds': 1800,
                  'progressPercent': 33,
                },
              },
            ),
          ],
        },
        {
          'id': 'r3',
          'type': 'top10',
          'title': 'Top 10 in India',
          'cardStyle': 'numbered',
          'personal': false,
          'items': [
            _card('c', extra: {'rank': 1}),
          ],
        },
      ],
    });
    final r = repo()..platform = 'tv';
    final home = await r.home();
    expect(home.source, CatalogueSource.api);
    expect(r.isLive, isTrue);
    final req = requests.single;
    expect(req.url.queryParameters, {'page': 'home', 'platform': 'tv'});
    expect(req.headers['X-Profile-Id'], 'p1');
    expect(req.headers['Authorization'], 'Bearer tok');

    final hero = home.hero!.items.single;
    expect(hero.fromApi, isTrue);
    expect(hero.landscapeArt, 'https://cdn.example/banner/hero/1920.webp');
    expect(hero.rating, 'U/A 13+');
    final cw = home.rows.firstWhere((s) => s.type == HomeRowType.continueWatching).items.single;
    expect(cw.isShow, isTrue);
    expect(cw.progress, closeTo(0.33, 0.001));
    expect(cw.resume!.episodeLabel, 'S1 E3');
    expect(home.rows.firstWhere((s) => s.type == HomeRowType.top10).items.single.rank, 1);
  });

  test('title page, episodes, watchlist toggle and heartbeat', () async {
    routes['GET /titles/title-s'] = (_) => _ok({
      ..._card('s', type: 'series'),
      'synopsis': 'Full synopsis',
      'genres': [
        {'id': 'g', 'name': 'Thriller', 'slug': 'thriller'},
      ],
      'originalLanguage': {'code': 'hi', 'name': 'Hindi'},
      'cast': [
        {'personId': 'p9', 'name': 'Ajay Devgn', 'photoUrl': null, 'characterName': 'Vijay'},
      ],
      'crew': [
        {'personId': 'p8', 'name': 'Nishikant Kamat', 'photoUrl': null, 'role': 'director'},
      ],
      'access': {
        'types': ['rent'],
        'rentPrice': 49,
        'rentWindowHours': 48,
        'buyPrice': null,
      },
      'hasTrailer': true,
      'seasons': [
        {'seasonNumber': 1, 'name': null, 'posterUrl': null, 'releaseYear': 2020, 'episodeCount': 2},
      ],
      'viewer': {
        'inWatchlist': false,
        'resume': {'episodeId': 'e2', 'positionSeconds': 0, 'durationSeconds': 1800},
      },
    });
    routes['GET /titles/title-s/seasons/1/episodes'] = (_) => _ok({
      'titleId': 's',
      'seasonNumber': 1,
      'name': null,
      'episodes': [
        {
          'id': 'e1',
          'episodeNumber': 1,
          'title': 'Pilot',
          'durationSeconds': 1800,
          'isFree': true,
          'progress': {'positionSeconds': 1720, 'durationSeconds': 1800, 'completed': true},
        },
        {'id': 'e2', 'episodeNumber': 2, 'title': 'The Well', 'durationSeconds': 1700, 'progress': null},
      ],
    });
    routes['PUT /me/watchlist/s'] = (_) => _ok({'inWatchlist': true});
    final bodies = <Map<String, dynamic>>[];
    routes['PUT /me/progress'] = (req) {
      bodies.add(jsonDecode(req.body) as Map<String, dynamic>);
      return _ok({'saved': true, 'completed': false});
    };

    final r = repo();
    final card = mediaFromCard(TitleCard.fromJson(_card('s', type: 'series')));
    final v = await r.title(card);
    expect(v.media.synopsis, 'Full synopsis');
    expect(v.media.genres, ['Thriller']);
    expect(v.media.duration, '1 Season');
    expect(v.media.director, 'Nishikant Kamat');
    expect(v.media.hasTrailer, isTrue);
    expect(v.detail!.access.rentPrice, 49);
    expect(v.inWatchlist, isFalse);

    final eps = await r.episodes(v.media, 1);
    expect(eps.map((e) => e.title), ['Pilot', 'The Well']);
    expect(eps.first.progress!.completed, isTrue);
    expect(eps.first.isFree, isTrue);

    expect(await r.toggleWatchlist(v.media), isTrue);
    expect(r.isInWatchlist(v.media), isTrue);
    expect(requests.last.headers['X-Profile-Id'], 'p1');

    final beat = r.progressReporter(const ProgressTarget(titleId: 's', episodeId: 'e2'))!;
    beat.update(const Duration(seconds: 30), const Duration(seconds: 1700), playing: true); // first beat
    beat.update(const Duration(seconds: 31), const Duration(seconds: 1700), playing: true); // < 15 s: skipped
    beat.update(const Duration(seconds: 32), const Duration(seconds: 1700), playing: false); // pause: sent
    await beat.close(); // exit: sent
    await Future<void>.delayed(Duration.zero);
    expect(bodies.length, 3);
    expect(bodies.first, {'titleId': 's', 'episodeId': 'e2', 'positionSeconds': 30, 'durationSeconds': 1700});
    expect(bodies[1]['positionSeconds'], 32);
  });

  test('without a profile, /me data is empty and no heartbeat is made', () async {
    routes['GET /browse'] = (_) => _ok({
      'filter': {},
      'items': [_card('a')],
      'page': 1,
      'limit': 1,
      'total': 1,
    });
    final r = repo(withProfile: false);
    await r.ensureSource();
    expect(r.isLive, isTrue);
    expect(await r.watchlist(), isEmpty);
    expect(await r.continueWatching(), isEmpty);
    expect(r.progressReporter(const ProgressTarget(titleId: 'a')), isNull);
    expect(requests.every((q) => !q.url.path.contains('/me/')), isTrue);
    expect(requests.first.headers.containsKey('X-Profile-Id'), isFalse);
  });

  test('hidden title surfaces TITLE_NOT_FOUND; missing trailer gives null', () async {
    routes['GET /titles/title-x'] = (_) => _err(404, 'TITLE_NOT_FOUND');
    routes['GET /titles/x/trailer'] = (_) => _err(404, 'TRAILER_NOT_FOUND');
    final r = repo();
    final m = mediaFromCard(TitleCard.fromJson(_card('x')));
    await expectLater(r.title(m), throwsA(isA<ApiException>().having((e) => e.code, 'code', 'TITLE_NOT_FOUND')));
    expect(await r.trailer(m), isNull);
  });

  test('bundled titles keep working without the API', () async {
    final r = repo();
    final v3 = tvCatalog.first;
    expect((await r.trailer(v3))!.source, v3.trailer);
    expect(r.isInWatchlist(v3), isTrue);
    await r.toggleWatchlist(v3);
    expect(r.isInWatchlist(v3), isFalse);
    expect(requests, isEmpty);
  });

  test('PROFILE_LOCKED asks once (shared by parallel calls), then retries', () async {
    var locked = true;
    routes['GET /me/watchlist'] = (_) =>
        locked ? _err(403, 'PROFILE_LOCKED') : _ok({'items': [], 'page': 1, 'limit': 20, 'total': 0});
    routes['GET /me/history'] = (_) =>
        locked ? _err(403, 'PROFILE_LOCKED') : _ok({'items': [], 'page': 1, 'limit': 20, 'total': 0});
    routes['GET /browse'] = (_) => _ok({
      'filter': {},
      'items': [_card('a')],
      'page': 1,
      'limit': 1,
      'total': 1,
    });
    final r = repo();
    var prompts = 0;
    r.api.onProfileLocked = () async {
      prompts++;
      locked = false; // the user typed the right PIN
      return true;
    };
    await r.ensureSource();
    await Future.wait([r.watchlist(), r.history()]);
    expect(prompts, 1);

    // Cancelled prompt: the error comes through.
    locked = true;
    r.api.onProfileLocked = () async => false;
    await expectLater(r.watchlist(), throwsA(isA<ApiException>().having((e) => e.code, 'code', 'PROFILE_LOCKED')));
  });

  test('filters go on the browse and search queries', () async {
    routes['GET /browse'] = (_) => _ok({
      'filter': {
        'genre': {'name': 'Thriller', 'slug': 'thriller'},
      },
      'items': [_card('a')],
      'page': 1,
      'limit': 24,
      'total': 30,
    });
    routes['GET /search'] = (_) => _ok({'query': 'dr', 'items': [], 'people': [], 'page': 1, 'limit': 20, 'total': 0});
    final r = repo();
    await r.ensureSource();
    const f = BrowseFilter(
      category: 'hindi-movies',
      genre: 'thriller',
      language: 'hi',
      type: TitleType.movie,
      year: 2015,
      sort: 'title',
    );
    final b = await r.browse(f);
    expect(b.heading, 'Thriller');
    expect(b.hasMore, isTrue);
    expect(requests.last.url.queryParameters, {
      'category': 'hindi-movies',
      'genre': 'thriller',
      'language': 'hi',
      'type': 'movie',
      'year': '2015',
      'sort': 'title',
      'page': '1',
      'limit': '24',
    });
    await r.search('dr', filter: f);
    // /search takes the same filters except category and sort.
    expect(requests.last.url.queryParameters, {
      'q': 'dr',
      'genre': 'thriller',
      'language': 'hi',
      'type': 'movie',
      'year': '2015',
      'page': '1',
      'limit': '20',
    });
    expect(f.copyWith(clear: {'genre'}).genre, isNull);
    expect(f.copyWith(clear: {'genre'}).language, 'hi');
  });

  test('history pages carry the Watched badge; recommendations heading follows basedOn', () async {
    routes['GET /browse'] = (_) => _ok({
      'filter': {},
      'items': [_card('a')],
      'page': 1,
      'limit': 1,
      'total': 1,
    });
    routes['GET /me/history'] = (req) => _ok({
      'items': [
        _card('h1', extra: {'completed': true, 'lastWatchedAt': '2026-12-01T10:00:00Z'}),
        _card('h2', extra: {'completed': false}),
      ],
      'page': int.parse(req.url.queryParameters['page']!),
      'limit': 2,
      'total': 5,
    });
    routes['GET /me/recommendations'] = (_) => _ok({
      'basedOn': 'history',
      'items': [_card('r')],
    });
    final r = repo();
    await r.ensureSource();
    final p2 = await r.historyPage(page: 2, limit: 2);
    expect(requests.last.url.queryParameters['page'], '2');
    expect(p2.items.first.badge, 'Watched');
    expect(p2.items.last.badge, isNot('Watched'));
    expect(p2.hasMore, isTrue);
    final rec = await r.recommendedRow();
    expect(rec.title, 'Recommended for you');
    expect(rec.items.single.id, 'r');
  });

  test('coming-soon titles have no Play', () async {
    routes['GET /titles/title-c'] = (_) => _ok({..._card('c'), 'isComingSoon': true, 'hasTrailer': true});
    final r = repo();
    final v = await r.title(mediaFromCard(TitleCard.fromJson(_card('c'))));
    expect(v.isComingSoon, isTrue);
    expect(v.playLabel, 'Coming soon');
    final soon = mediaFromCard(
      TitleCard.fromJson(
        _card('d', extra: {'publishAt': DateTime.now().add(const Duration(days: 3)).toIso8601String()}),
      ),
    );
    expect(TitleView(media: soon).isComingSoon, isTrue);
    expect(TitleView(media: soon).playLabel, startsWith('Coming '));
  });

  Map<String, dynamic> play(String session, {int? at}) => {
    'sessionId': session,
    'stream': {'hlsUrl': 'https://cdn.example/$session/master.m3u8', 'maxQuality': '480p'},
    'resume': at == null ? null : {'positionSeconds': at},
    'subtitles': [
      {'languageCode': 'hi', 'label': 'Hindi', 'url': 'https://cdn.example/hi.vtt'},
    ],
  };

  test('Play opens the main video at the resume point, then beats and closes the session', () async {
    routes['GET /titles/m1/play'] = (_) => _ok(play('s1', at: 125));
    routes['POST /playback/sessions/s1/heartbeat'] = (_) => _ok({});
    routes['DELETE /playback/sessions/s1'] = (_) => _ok({});
    final r = repo();
    final src = (await r.play(mediaFromCard(TitleCard.fromJson(_card('m1')))))!;
    expect(src.source, 'https://cdn.example/s1/master.m3u8');
    expect(src.isTrailer, isFalse);
    expect(src.startAt, const Duration(seconds: 125));
    expect(src.subtitles.single.label, 'Hindi');
    expect(src.progress!.titleId, 'm1');
    expect(src.progress!.episodeId, isNull);
    expect(requests.last.headers['X-Profile-Id'], 'p1');

    final session = PlaybackSession(r.api, src.sessionId!, interval: const Duration(milliseconds: 20));
    await Future<void>.delayed(const Duration(milliseconds: 50));
    await session.close();
    final seen = [for (final q in requests) '${q.method} ${q.url.path.replaceFirst('/api/v1', '')}'];
    expect(seen, contains('POST /playback/sessions/s1/heartbeat'));
    expect(seen.last, 'DELETE /playback/sessions/s1');

    // An expired link asks for a new one.
    routes['GET /titles/m1/play'] = (_) => _ok(play('s2'));
    expect((await src.reload!())!.sessionId, 's2');
  });

  test('a series plays the episode to resume, else its first', () async {
    Map<String, dynamic>? resume;
    routes['GET /titles/title-x'] = (_) => _ok({
      ..._card('x', type: 'series'),
      'seasons': [
        {'seasonNumber': 1, 'episodeCount': 2},
      ],
      'viewer': {'inWatchlist': false, 'resume': resume},
    });
    routes['GET /titles/title-x/seasons/1/episodes'] = (_) => _ok({
      'titleId': 'x',
      'seasonNumber': 1,
      'episodes': [
        {'id': 'e1', 'episodeNumber': 1, 'title': 'Arrival'},
      ],
    });
    routes['GET /episodes/e1/play'] = (_) => _ok(play('s1'));
    routes['GET /episodes/e2/play'] = (_) => _ok(play('s2'));
    final r = repo();
    final m = mediaFromCard(TitleCard.fromJson(_card('x', type: 'series')));
    expect((await r.play(m))!.progress!.episodeId, 'e1');
    resume = {'episodeId': 'e2', 'seasonNumber': 1, 'episodeNumber': 2, 'positionSeconds': 4};
    final src = (await r.play(m))!;
    expect(src.progress!.episodeId, 'e2');
    expect(src.label, 'Title x · S1 E2');
  });

  test('Play needs a sign-in, passes the paywall on, and has nothing for coming soon', () async {
    routes['GET /titles/m1/play'] = (_) => _err(402, 'PAYWALL');
    final m = mediaFromCard(TitleCard.fromJson(_card('m1')));
    await expectLater(repo().play(m), throwsA(isA<ApiException>().having((e) => e.status, 'status', 402)));
    final before = requests.length;
    await expectLater(
      repo(withProfile: false).play(m),
      throwsA(isA<ApiException>().having((e) => e.code, 'code', CatalogueRepository.signInRequired)),
    );
    final soon = DateTime.now().add(const Duration(days: 3)).toIso8601String();
    expect(await repo().play(mediaFromCard(TitleCard.fromJson(_card('d', extra: {'publishAt': soon})))), isNull);
    expect(requests.length, before);
  });
}
