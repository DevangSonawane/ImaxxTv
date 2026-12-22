import 'dart:async';

import 'package:flutter/foundation.dart';

import '../api/api_client.dart';
import '../auth/session.dart';
import '../links/app_link.dart';

/// One in-app notification.
class InboxItem {
  const InboxItem({
    required this.id,
    required this.type,
    required this.title,
    this.body = '',
    this.imageUrl,
    this.link,
    this.read = false,
    this.createdAt,
  });

  /// [type]: `campaign`, `content`, `payment`, `account`, `support`.
  final String id, type, title, body;
  final String? imageUrl;
  final AppLink? link;
  final bool read;
  final DateTime? createdAt;

  InboxItem asRead() => InboxItem(
    id: id,
    type: type,
    title: title,
    body: body,
    imageUrl: imageUrl,
    link: link,
    read: true,
    createdAt: createdAt,
  );

  factory InboxItem.fromJson(Map<String, dynamic> j) => InboxItem(
    id: '${j['id']}',
    type: '${j['type']}',
    title: (j['title'] as String?) ?? '',
    body: (j['body'] as String?) ?? '',
    imageUrl: j['imageUrl'] as String?,
    link: AppLink.parse(j['deepLink']),
    read: j['read'] == true,
    createdAt: DateTime.tryParse('${j['createdAt']}')?.toLocal(),
  );
}

/// The account's notifications (`/me/notifications`) and the bell badge.
class Inbox extends ChangeNotifier {
  Inbox({ApiClient? api}) : _own = api;
  final ApiClient? _own;
  ApiClient get _api => _own ?? session.api;

  List<InboxItem>? _items;
  int _unread = 0, _page = 0, _account = 0;
  bool _hasMore = false, _loading = false;

  /// Null until loaded.
  List<InboxItem>? get items => _items;
  int get unread => _unread;
  bool get hasMore => _hasMore;

  /// Loads with the profile (for the badge) and forgets everything on sign-out.
  void attach(Session s) {
    var last = s.stage;
    s.addListener(() {
      if (s.stage == last) return;
      last = s.stage;
      if (last == SessionStage.watching) unawaited(tryRefresh());
      if (last == SessionStage.signedOut) {
        _account++;
        _items = null;
        _unread = _page = 0;
        _hasMore = _loading = false;
        notifyListeners();
      }
    });
  }

  Future<void> _load(int page) async {
    final account = _account;
    final d = await _api.get('/me/notifications?page=$page&limit=20') as Map<String, dynamic>;
    if (account != _account) return;
    final got = [
      for (final i in (d['items'] as List? ?? const []).whereType<Map<String, dynamic>>()) InboxItem.fromJson(i),
    ];
    final seen = {if (page > 1) ...?_items?.map((i) => i.id)};
    // A new notification shifts the pages: don't show one twice.
    _items = [if (page > 1) ...?_items, ...got.where((i) => !seen.contains(i.id))];
    _page = page;
    _unread = (d['unread'] as num?)?.toInt() ?? _items!.where((i) => !i.read).length;
    final total = (d['total'] as num?)?.toInt() ?? 0, limit = (d['limit'] as num?)?.toInt() ?? 20;
    _hasMore = got.isNotEmpty && page * limit < total;
    notifyListeners();
  }

  Future<void> refresh() => _load(1);

  Future<void> tryRefresh() async {
    try {
      await refresh();
    } on ApiException catch (_) {}
  }

  Future<void> more() async {
    if (_loading || !_hasMore) return;
    _loading = true;
    try {
      await _load(_page + 1);
    } on ApiException catch (_) {
      _hasMore = false; // pull to refresh tries again
      notifyListeners();
    } finally {
      _loading = false;
    }
  }

  /// Marks one as read: on screen at once, then on the server.
  Future<void> markRead(InboxItem item) async {
    if (item.read) return;
    _items = [for (final i in _items ?? const <InboxItem>[]) i.id == item.id ? i.asRead() : i];
    if (_unread > 0) _unread--;
    notifyListeners();
    try {
      await _api.post('/me/notifications/${Uri.encodeComponent(item.id)}/read', auth: true);
    } on ApiException catch (_) {}
  }

  Future<void> markAllRead() async {
    await _api.post('/me/notifications/read-all', auth: true);
    _items = [for (final i in _items ?? const <InboxItem>[]) i.asRead()];
    _unread = 0;
    notifyListeners();
  }
}

/// The one inbox.
Inbox inbox = Inbox();
