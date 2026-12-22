import 'dart:convert';
import 'dart:io';

import 'package:flutter_secure_storage/flutter_secure_storage.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:imaxxtv/core/api/api_client.dart';
import 'package:imaxxtv/core/auth/session.dart';
import 'package:imaxxtv/core/auth/token_store.dart';
import 'package:imaxxtv/core/catalogue/catalogue_repository.dart';
import 'package:imaxxtv/core/downloads/downloads.dart';

http.Response _ok(Object? data) => http.Response(jsonEncode({'success': true, 'data': data}), 200);
http.Response _err(int status, String code) => http.Response(
  jsonEncode({
    'success': false,
    'error': {'code': code, 'message': code},
  }),
  status,
);

/// Licences, resuming half a file, renewal and clean-up (`/me/downloads`).
void main() {
  late Directory dir;
  late Map<String, http.Response Function(http.Request)> routes;
  late List<String> calls;
  late Session s;
  late Downloads d;

  Map<String, dynamic> licence({String id = 'l1', Duration left = const Duration(days: 20), bool link = false}) => {
    'id': id,
    'title': {'id': 't1', 'type': 'movie', 'title': 'Steel City', 'slug': 'steel-city', 'posterUrl': null},
    'episode': null,
    'quality': '720p',
    'expiresAt': DateTime.now().add(left).toUtc().toIso8601String(),
    'isExpired': left.isNegative,
    'deviceId': 'd1',
    'createdAt': '2026-12-20T10:00:00.000Z',
    if (link) 'downloadUrl': 'https://cdn.test/file.mp4',
  };
  final media = mediaFromCard(
    TitleCard.fromJson({'id': 't1', 'type': 'movie', 'title': 'Steel City', 'slug': 'steel-city'}),
  );

  setUp(() async {
    FlutterSecureStorage.setMockInitialValues({'auth.accessToken': 'tok', 'auth.refreshToken': 'r' * 20});
    dir = await Directory.systemTemp.createTemp('imaxx_dl');
    calls = [];
    routes = {
      'GET /me': (_) => _ok({'id': 'u1', 'name': 'Rahul'}),
      'GET /profiles': (_) => _ok({
        'accountHasPin': false,
        'profiles': [
          {'id': 'p1', 'name': 'Rahul', 'avatar': 'avatar_01'},
        ],
      }),
      'GET /profiles/p1': (_) => _ok({'id': 'p1', 'name': 'Rahul', 'avatar': 'avatar_01'}),
      'POST /me/downloads': (_) => _ok(licence(link: true)),
      'DELETE /me/downloads/l1': (_) => _ok({}),
      'GET /file.mp4': (_) => http.Response.bytes(utf8.encode('0123456789'), 200),
    };
    final client = MockClient((req) async {
      final path = req.url.path.replaceFirst('/api/v1', '');
      calls.add('${req.method} $path');
      return (routes['${req.method} $path'] ?? (_) => _err(404, 'NOT_FOUND'))(req);
    });
    final tokens = TokenStore();
    session = s = Session(
      tokens: tokens,
      api: ApiClient(tokens, client: client),
    );
    await s.restore();
    await s.selectProfile('p1');
    final repo = CatalogueRepository();
    d = Downloads(root: dir, client: client, api: repo.api);
    await d.open('u1');
  });
  tearDown(() async {
    d.close();
    await dir.delete(recursive: true);
  });

  Future<void> until(bool Function() done) async {
    for (var i = 0; i < 200 && !done(); i++) {
      await Future<void>.delayed(const Duration(milliseconds: 5));
    }
    expect(done(), isTrue);
  }

  test('download, reopen, play, delete', () async {
    final i = await d.start(media);
    await until(() => i.isReady);
    expect(d.summary, startsWith('1 title'));
    final src = await d.source(i);
    expect(await File(src.source).readAsString(), '0123456789');
    expect(src.isNetwork, isFalse);

    final again = Downloads(root: dir, client: MockClient((_) async => _err(500, 'X')), api: catalogue.api);
    await again.open('u1');
    expect(again.items.single.isReady, isTrue);
    await again.open('someone-else');
    expect(again.items, isEmpty);

    await d.remove(i);
    expect(d.items, isEmpty);
    expect(await File(src.source).exists(), isFalse);
    expect(calls, contains('DELETE /me/downloads/l1'));
  });

  test('a cut download goes on from where it was', () async {
    routes['GET /file.mp4'] = (_) =>
        http.Response.bytes(utf8.encode('01234'), 200, headers: {'content-length': '10'});
    final i = await d.start(media);
    await until(() => i.state == DownloadState.failed || i.isReady);
    // The mock client reports the short length, so make the half file by hand.
    if (i.isReady) {
      await d.remove(i);
      await Directory('${dir.path}/downloads/u1').create(recursive: true);
      await File('${dir.path}/downloads/u1/t1.mp4.part').writeAsString('01234');
    }
    String? range;
    routes['GET /file.mp4'] = (r) {
      range = r.headers['Range'] ?? r.headers['range'];
      return http.Response.bytes(utf8.encode('56789'), 206);
    };
    final j = await d.start(media);
    d.resume(j);
    await until(() => j.isReady);
    expect(range, 'bytes=5-');
    expect(await File((await d.source(j)).source).readAsString(), '0123456789');
  });

  test('sync: licence gone → file deleted; about to end → renewed; refused → deleted', () async {
    final i = await d.start(media);
    await until(() => i.isReady);
    routes['GET /me/downloads'] = (_) => _ok([licence(left: const Duration(days: 1)), licence(id: 'l2')]);
    routes['POST /me/downloads/l1/renew'] = (_) => _ok({
      'id': 'l1',
      'expiresAt': DateTime.now().add(const Duration(days: 30)).toUtc().toIso8601String(),
    });
    await d.sync();
    expect(i.expiresAt!.difference(DateTime.now()).inDays, greaterThan(20));
    expect(d.elsewhere.single.id, 'l2');

    routes['GET /me/downloads'] = (_) => _err(500, 'INTERNAL');
    await d.sync();
    expect(d.items, hasLength(1), reason: 'kept while the server can\'t be reached');

    routes['GET /me/downloads'] = (_) => _ok([licence(left: const Duration(days: 1))]);
    routes['POST /me/downloads/l1/renew'] = (_) => _err(402, 'PAYMENT_REQUIRED');
    await d.sync();
    expect(d.items, isEmpty);
  });

  test('refusals reach the screen', () async {
    routes['POST /me/downloads'] = (_) => _err(409, 'DOWNLOAD_LIMIT_REACHED');
    await expectLater(d.start(media), throwsA(isA<ApiException>()));
    expect(d.items, isEmpty);
  });
}
