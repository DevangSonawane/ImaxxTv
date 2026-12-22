import 'dart:async';
import 'dart:convert';
import 'dart:io';

import 'package:flutter/foundation.dart';
import 'package:http/http.dart' as http;
import 'package:path_provider/path_provider.dart';

import '../../data/mock_data.dart';
import '../api/api_client.dart';
import '../auth/session.dart';
import '../catalogue/catalogue_api.dart';
import '../catalogue/catalogue_repository.dart';

enum DownloadState { queued, downloading, paused, failed, ready }

/// One title or episode kept on this phone: its licence, its file and where it was left.
class DownloadItem {
  DownloadItem({
    required this.id,
    required this.titleId,
    required this.title,
    required this.profileId,
    this.isSeries = false,
    this.slug,
    this.posterUrl,
    this.episode,
    this.quality = '',
    this.expiresAt,
    this.state = DownloadState.queued,
    this.received = 0,
    this.total = 0,
    this.positionSeconds = 0,
    this.durationSeconds = 0,
    this.unsynced = false,
  });

  /// The licence id; it changes if the server hands out a new licence.
  String id;
  final String titleId, title, profileId;
  final bool isSeries;
  final String? slug, posterUrl;
  final EpisodeRef? episode;
  String quality;
  DateTime? expiresAt;
  DownloadState state;
  int received, total;

  /// Where the viewer stopped, also while offline; [unsynced] until the server has it.
  int positionSeconds, durationSeconds;
  bool unsynced;

  /// The signed file link (6 h); never saved.
  String? url;
  String? error;

  bool get isReady => state == DownloadState.ready;
  bool get isExpired => expiresAt != null && DateTime.now().isAfter(expiresAt!);
  double get fraction => total <= 0 ? 0 : (received / total).clamp(0, 1).toDouble();
  String get label => episode == null ? title : '$title · ${episode!.label}';

  /// For artwork and for opening the title page.
  Media get media => mediaFromCard(
    TitleCard(
      id: titleId,
      type: isSeries ? TitleType.series : TitleType.movie,
      title: title,
      slug: slug ?? titleId,
      posterUrl: posterUrl,
    ),
  );

  factory DownloadItem.fromLicence(DownloadLicence l, String profileId) => DownloadItem(
    id: l.id,
    titleId: l.titleId,
    title: l.title,
    profileId: profileId,
    isSeries: l.isSeries,
    slug: l.slug,
    posterUrl: l.posterUrl,
    episode: l.episode,
    quality: l.quality,
    expiresAt: l.expiresAt,
  )..url = l.downloadUrl;

  Map<String, dynamic> toJson() => {
    'id': id,
    'titleId': titleId,
    'title': title,
    'profileId': profileId,
    'isSeries': isSeries,
    'slug': slug,
    'posterUrl': posterUrl,
    'episode': episode?.toJson(),
    'quality': quality,
    'expiresAt': expiresAt?.toUtc().toIso8601String(),
    'state': state.name,
    'total': total,
    'positionSeconds': positionSeconds,
    'durationSeconds': durationSeconds,
    'unsynced': unsynced,
  };

  factory DownloadItem.fromJson(Map<String, dynamic> j) => DownloadItem(
    id: j['id'] as String,
    titleId: j['titleId'] as String,
    title: j['title'] as String,
    profileId: j['profileId'] as String,
    isSeries: j['isSeries'] == true,
    slug: j['slug'] as String?,
    posterUrl: j['posterUrl'] as String?,
    episode: EpisodeRef.parse(j['episode']),
    quality: (j['quality'] as String?) ?? '',
    expiresAt: DateTime.tryParse('${j['expiresAt']}')?.toLocal(),
    state: DownloadState.values.asNameMap()[j['state']] ?? DownloadState.queued,
    total: (j['total'] as num?)?.toInt() ?? 0,
    positionSeconds: (j['positionSeconds'] as num?)?.toInt() ?? 0,
    durationSeconds: (j['durationSeconds'] as num?)?.toInt() ?? 0,
    unsynced: j['unsynced'] == true,
  );
}

/// Downloads on phones (`/me/downloads`): asks for a licence, saves the MP4 inside the
/// app's private storage, renews licences while online, and deletes files whose licence
/// ended. Files belong to the signed-in account and show only for the profile that made
/// them. One file downloads at a time, while the app is open; a stopped one goes on from
/// where it was. Not on televisions.
class Downloads extends ChangeNotifier {
  Downloads({this.root, http.Client? client, CatalogueApi? api}) : _http = client ?? http.Client(), _ownApi = api;

  /// The app's private folder; tests pass a temporary one.
  Directory? root;
  final http.Client _http;
  final CatalogueApi? _ownApi;
  CatalogueApi get _api => _ownApi ?? catalogue.api;

  /// Licences with less time left than this are renewed on every [sync].
  static const renewBefore = Duration(days: 3);

  String? _userId, _lastProfileId;

  /// The last profile has a PIN: offline it can't be checked, so its downloads stay hidden.
  bool _lastLocked = false;
  Directory? _dir;
  List<DownloadItem> _items = [];
  List<DownloadLicence> _elsewhere = const [];
  final _pendingDeletes = <String>{};
  DownloadItem? _active;
  bool _pumping = false;

  /// The account's licences on its other devices; each one uses a download slot.
  List<DownloadLicence> get elsewhere => _elsewhere;

  /// This profile's downloads, newest first (the last profile's while offline).
  List<DownloadItem> get items {
    final p = session.activeProfile?.id ?? (_lastLocked ? null : _lastProfileId);
    return [
      for (final i in _items)
        if (i.profileId == p) i,
    ];
  }

  DownloadItem? find(String titleId, {String? episodeId}) =>
      items.where((i) => i.titleId == titleId && i.episode?.id == episodeId).firstOrNull;

  int get readyCount => items.where((i) => i.isReady).length;
  int get bytes => items.fold(0, (n, i) => n + (i.isReady ? i.total : i.received));

  /// "2 titles · 1.4 GB".
  String get summary {
    final n = items.length;
    return n == 0 ? 'Watch without internet' : '$n ${n == 1 ? 'title' : 'titles'} · ${formatBytes(bytes)}';
  }

  static String formatBytes(int b) => b >= 1 << 30
      ? '${(b / (1 << 30)).toStringAsFixed(1)} GB'
      : '${(b / (1 << 20)).toStringAsFixed(b < 10 << 20 ? 1 : 0)} MB';

  // ---------------------------------------------------------------- account

  /// Follows the session: opens the account's downloads, and syncs them once a profile
  /// is watching. Signing out hides them; the same account finds them again.
  void attach(Session s) {
    SessionStage? last;
    void follow() {
      if (s.stage == last) return;
      last = s.stage;
      switch (s.stage) {
        case SessionStage.loading:
          break;
        case SessionStage.signedOut:
          close();
        case SessionStage.choosingProfile:
          unawaited(_openFor(s));
        case SessionStage.watching:
          unawaited(_openFor(s).then((_) => sync()));
      }
    }

    s.addListener(follow);
    follow();
  }

  Future<void> _openFor(Session s) async {
    final user = s.user?.id ?? await s.tokens.lastUserId();
    _lastProfileId = s.activeProfile?.id ?? await s.tokens.lastProfileId();
    if (user != null) await open(user);
    final active = s.activeProfile;
    if (active != null && active.isLocked != _lastLocked) {
      _lastLocked = active.isLocked;
      await _save();
    }
    notifyListeners();
  }

  Future<void> open(String userId) async {
    if (_userId == userId) return;
    close();
    _userId = userId;
    try {
      final base = root ??= await getApplicationSupportDirectory();
      final dir = Directory('${base.path}/downloads/$userId');
      await dir.create(recursive: true);
      if (_userId != userId) return;
      _dir = dir;
      final index = File('${dir.path}/index.json');
      if (await index.exists()) {
        final j = jsonDecode(await index.readAsString()) as Map<String, dynamic>;
        _items = [for (final i in j['items'] as List) DownloadItem.fromJson(i as Map<String, dynamic>)];
        _lastLocked = j['locked'] == true;
        _pendingDeletes.addAll([for (final id in (j['pendingDeletes'] as List? ?? const [])) '$id']);
        for (final i in _items) {
          if (i.state == DownloadState.downloading) i.state = DownloadState.queued;
          if (i.isReady) {
            if (!await _file(i).exists()) i.state = DownloadState.queued;
          } else if (await _part(i).exists()) {
            i.received = await _part(i).length();
          }
        }
      }
    } catch (e) {
      debugPrint('Downloads: could not open the saved list: $e');
    }
    notifyListeners();
  }

  /// Signed out: nothing is shown or downloaded any more. The files stay for this account.
  void close() {
    _userId = null;
    _dir = null;
    _items = [];
    _elsewhere = const [];
    _pendingDeletes.clear();
    _lastLocked = false;
    _active = null;
    notifyListeners();
  }

  File _file(DownloadItem i) => File('${_dir!.path}/${i.titleId}${i.episode == null ? '' : '-${i.episode!.id}'}.mp4');
  File _part(DownloadItem i) => File('${_file(i).path}.part');

  Future<void> _saving = Future.value();

  /// Writes are queued, and the list is replaced in one step, so a crash can't leave half of it.
  Future<void> _save() {
    final dir = _dir;
    if (dir == null) return Future.value();
    final text = jsonEncode({
      'items': [for (final i in _items) i.toJson()],
      'pendingDeletes': [..._pendingDeletes],
      'locked': _lastLocked,
    });
    return _saving = _saving.then((_) async {
      try {
        final tmp = File('${dir.path}/index.json.tmp');
        await tmp.writeAsString(text, flush: true);
        await tmp.rename('${dir.path}/index.json');
      } catch (e) {
        debugPrint('Downloads: could not save the list: $e');
      }
    });
  }

  // ---------------------------------------------------------------- downloading

  /// Gets a licence and starts. Throws the API's reasons: `402`, `DOWNLOADS_NOT_ALLOWED`,
  /// `DOWNLOADS_REQUIRE_PLAN`, `DOWNLOAD_LIMIT_REACHED`, `VIDEO_NOT_AVAILABLE`.
  Future<DownloadItem> start(Media m, {Episode? episode, String? quality}) async {
    final profile = session.activeProfile?.id ?? _lastProfileId;
    if (_dir == null || profile == null) {
      throw ApiException(CatalogueRepository.signInRequired, 'Sign in to download.', status: 401);
    }
    final existing = find(m.titleId, episodeId: episode?.id);
    if (existing != null) {
      if (!existing.isReady) resume(existing);
      return existing;
    }
    final l = await _api.createDownload(m.titleId, episodeId: episode?.id, quality: quality);
    _pendingDeletes.remove(l.id);
    final item = DownloadItem.fromLicence(l, profile);
    _items.insert(0, item);
    await _save();
    notifyListeners();
    unawaited(_pump());
    return item;
  }

  void pause(DownloadItem i) {
    if (i.isReady) return;
    i.state = DownloadState.paused;
    if (_active == i) _active = null;
    _save();
    notifyListeners();
  }

  void resume(DownloadItem i) {
    if (i.isReady || i.state == DownloadState.downloading) return;
    i.state = DownloadState.queued;
    i.error = null;
    _save();
    notifyListeners();
    unawaited(_pump());
  }

  Future<void> _pump() async {
    if (_pumping) return;
    _pumping = true;
    try {
      while (_dir != null) {
        final next = _items.reversed.where((i) => i.state == DownloadState.queued).firstOrNull;
        if (next == null) break;
        await _download(next);
      }
    } finally {
      _pumping = false;
    }
  }

  Future<void> _download(DownloadItem i) async {
    final part = _part(i), file = _file(i);
    _active = i;
    i.state = DownloadState.downloading;
    notifyListeners();
    bool stopped() => _active != i || i.state != DownloadState.downloading;
    IOSink? sink;
    try {
      http.StreamedResponse? res;
      var from = 0;
      // Second round: the link had expired, or the half file doesn't fit any more.
      for (var attempt = 0; attempt < 2; attempt++) {
        if (i.url == null) await _newLink(i);
        if (stopped()) return;
        from = await part.exists() ? await part.length() : 0;
        final req = http.Request('GET', Uri.parse(i.url!));
        if (from > 0) req.headers['Range'] = 'bytes=$from-';
        res = await _http.send(req).timeout(const Duration(seconds: 30));
        if (res.statusCode == 200 || res.statusCode == 206) break;
        unawaited(res.stream.drain<void>().catchError((_) {}));
        if (res.statusCode == 416) await part.delete();
        i.url = null;
        res = null;
      }
      if (res == null) throw const HttpException('the file link was refused');
      if (res.statusCode == 200) from = 0; // the server sent the whole file
      i.received = from;
      if (res.contentLength != null) i.total = from + res.contentLength!;
      sink = part.openWrite(mode: from > 0 ? FileMode.append : FileMode.write);
      var shown = DateTime.now();
      await for (final chunk in res.stream.timeout(const Duration(seconds: 60))) {
        if (stopped()) return;
        sink.add(chunk);
        i.received += chunk.length;
        if (DateTime.now().difference(shown) > const Duration(milliseconds: 500)) {
          shown = DateTime.now();
          await sink.flush(); // a full disk shows up here, not at the end
          notifyListeners();
        }
      }
      await sink.close();
      sink = null;
      if (stopped()) return;
      if (i.total > 0 && i.received < i.total) throw const HttpException('the connection was cut');
      i.total = i.received;
      await part.rename(file.path);
      i.state = DownloadState.ready;
    } on ApiException catch (e) {
      if (!stopped()) _failed(i, e.message);
    } on FileSystemException catch (_) {
      if (!stopped()) _failed(i, 'Not enough space on this phone.');
    } catch (_) {
      if (!stopped()) _failed(i, 'The download stopped. Check your connection and try again.');
    } finally {
      try {
        await sink?.close();
      } catch (_) {}
      if (_active == i) _active = null;
      if (_items.contains(i)) await _save();
      notifyListeners();
    }
  }

  void _failed(DownloadItem i, String message) {
    i.state = DownloadState.failed;
    i.error = message;
  }

  /// Asking again for the same title on this device renews the licence and its link.
  Future<void> _newLink(DownloadItem i) async {
    final l = await _api.createDownload(
      i.titleId,
      episodeId: i.episode?.id,
      quality: i.quality.isEmpty ? null : i.quality,
    );
    i
      ..id = l.id
      ..url = l.downloadUrl
      ..expiresAt = l.expiresAt;
    if (l.downloadUrl == null) throw ApiException('VIDEO_NOT_AVAILABLE', 'This title can\'t be downloaded right now.');
  }

  // ---------------------------------------------------------------- deleting

  Future<void> _deleteLocal(DownloadItem i) async {
    if (_active == i) _active = null;
    _items.remove(i);
    if (_dir != null) {
      for (final f in [_file(i), _part(i)]) {
        try {
          if (await f.exists()) await f.delete();
        } catch (_) {}
      }
    }
  }

  /// Deletes the file and frees the slot (later, when offline).
  Future<void> remove(DownloadItem i) async {
    await _deleteLocal(i);
    _pendingDeletes.add(i.id);
    await _save();
    notifyListeners();
    await _flushDeletes();
  }

  Future<void> _flushDeletes() async {
    for (final id in [..._pendingDeletes]) {
      try {
        await _api.deleteDownload(id);
      } on ApiException catch (e) {
        if (e.isTemporary) return;
      }
      _pendingDeletes.remove(id);
      await _save();
    }
  }

  /// Frees a slot used by another device.
  Future<void> removeElsewhere(DownloadLicence l) async {
    try {
      await _api.deleteDownload(l.id);
    } on ApiException catch (e) {
      if (e.status != 404) rethrow;
    }
    _elsewhere = [
      for (final x in _elsewhere)
        if (x.id != l.id) x,
    ];
    notifyListeners();
  }

  // ---------------------------------------------------------------- licences

  /// While online: files whose licence is gone or can't be extended are deleted, licences
  /// close to their end are renewed, and positions watched offline are sent.
  Future<void> sync() async {
    if (_dir == null) return;
    final before = [..._items];
    try {
      await _flushDeletes();
      final licences = {for (final l in await _api.downloads()) l.id: l};
      for (final i in before) {
        if (!_items.contains(i)) continue;
        final l = licences[i.id];
        if (l == null) {
          await _deleteLocal(i);
          continue;
        }
        i.expiresAt = l.expiresAt ?? i.expiresAt;
        final soon = i.expiresAt != null && i.expiresAt!.difference(DateTime.now()) < renewBefore;
        if (l.isExpired || soon) await _renew(i, wasExpired: l.isExpired || i.isExpired);
      }
      final here = {for (final i in _items) i.id};
      _elsewhere = [
        for (final l in licences.values)
          if (!here.contains(l.id) && !_pendingDeletes.contains(l.id)) l,
      ];
      for (final i in _items.where((i) => i.unsynced)) {
        await _send(i);
      }
    } on ApiException catch (_) {
      // Offline: what is on the phone stays until its licence ends.
    }
    await _save();
    notifyListeners();
    unawaited(_pump());
  }

  Future<void> _renew(DownloadItem i, {required bool wasExpired}) async {
    try {
      i.expiresAt = await _api.renewDownload(i.id) ?? i.expiresAt;
    } on ApiException catch (e) {
      if (e.isTemporary) return;
      // Access ended (402), or the licence is gone: the file goes too. A licence that still
      // has time left is kept when it only couldn't be extended.
      if (e.status == 402 || e.status == 404 || wasExpired) await _deleteLocal(i);
    }
  }

  // ---------------------------------------------------------------- watching

  /// Opens the file. An expired licence is renewed first, which needs a connection.
  Future<PlaySource> source(DownloadItem i) async {
    if (i.isExpired) {
      await _renew(i, wasExpired: true);
      await _save();
      notifyListeners();
      if (i.isExpired || !_items.contains(i)) {
        throw ApiException(
          'DOWNLOAD_EXPIRED',
          'This download has expired. Connect to the internet and download it again.',
        );
      }
    }
    final done = i.durationSeconds > 0 && i.positionSeconds > i.durationSeconds * 0.95;
    return PlaySource(
      source: _file(i).path,
      label: i.label,
      isTrailer: false,
      localId: i.id,
      startAt: done || i.positionSeconds == 0 ? null : Duration(seconds: i.positionSeconds),
    );
  }

  /// Keeps the position on the phone and sends it when there is a connection.
  ProgressReporter? progressReporter(String id) {
    final i = _items.where((x) => x.id == id).firstOrNull;
    return i == null ? null : _DownloadProgress(this, i);
  }

  Future<ProgressResult> _send(DownloadItem i) async {
    final r = await _api.saveProgress(
      titleId: i.titleId,
      episodeId: i.episode?.id,
      positionSeconds: i.positionSeconds,
      durationSeconds: i.durationSeconds,
    );
    i.unsynced = false;
    return r;
  }
}

class _DownloadProgress extends ProgressReporter {
  _DownloadProgress(this._d, this._i) : super(_d._api, ProgressTarget(titleId: _i.titleId, episodeId: _i.episode?.id));
  final Downloads _d;
  final DownloadItem _i;

  @override
  Future<ProgressResult> save(int positionSeconds, int durationSeconds) async {
    _i
      ..positionSeconds = positionSeconds
      ..durationSeconds = durationSeconds
      ..unsynced = true;
    await _d._save();
    final r = await _d._send(_i);
    await _d._save();
    return r;
  }
}

/// The phone's downloads.
Downloads downloads = Downloads();
