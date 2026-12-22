import 'package:flutter/material.dart';

import '../core/account/inbox.dart';
import '../theme/app_theme.dart';
import '../widgets/art_image.dart';
import 'auth/auth_widgets.dart';
import 'links.dart';
import 'payments/payment_widgets.dart';

/// The inbox (`GET /me/notifications`): tap opens where it leads and marks it read.
class NotificationsScreen extends StatefulWidget {
  const NotificationsScreen({super.key});

  @override
  State<NotificationsScreen> createState() => _NotificationsScreenState();
}

class _NotificationsScreenState extends State<NotificationsScreen> {
  Object? _error;

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load() async {
    setState(() => _error = null);
    try {
      await inbox.refresh();
    } catch (e) {
      if (mounted) setState(() => _error = e);
    }
  }

  Future<void> _readAll() async {
    try {
      await inbox.markAllRead();
    } catch (e) {
      if (mounted) showToast(context, friendlyError(e));
    }
  }

  void _open(InboxItem i) {
    inbox.markRead(i);
    if (i.link != null) openAppLink(context, i.link!);
  }

  static IconData icon(String type) => switch (type) {
    'content' => Icons.movie_outlined,
    'payment' => Icons.receipt_long_outlined,
    'account' => Icons.person_outline_rounded,
    'support' => Icons.forum_outlined,
    _ => Icons.campaign_outlined,
  };

  static String ago(DateTime? t) {
    if (t == null) return '';
    final d = DateTime.now().difference(t);
    if (d.inMinutes < 1) return 'Now';
    if (d.inHours < 1) return '${d.inMinutes} min ago';
    if (d.inDays < 1) return '${d.inHours} h ago';
    return '${d.inDays} d ago';
  }

  @override
  Widget build(BuildContext context) => ListenableBuilder(
    listenable: inbox,
    builder: (context, _) {
      final items = inbox.items;
      return Scaffold(
        backgroundColor: Colors.black,
        appBar: AppBar(
          backgroundColor: Colors.black,
          title: Text('Notifications', style: AppText.h2),
          actions: [
            if (inbox.unread > 0)
              TextButton(
                onPressed: _readAll,
                child: Text('Mark all read', style: AppText.chip.copyWith(color: AppColors.gold)),
              ),
          ],
        ),
        body: items == null
            ? LoadingOrError(error: _error, onRetry: _load)
            : RefreshIndicator(
                color: AppColors.gold,
                onRefresh: _load,
                child: items.isEmpty
                    ? ListView(
                        children: [
                          const SizedBox(height: 160),
                          const Icon(Icons.notifications_none_rounded, size: 56, color: AppColors.textDim),
                          const SizedBox(height: 12),
                          Text('Nothing new', style: AppText.body, textAlign: TextAlign.center),
                        ],
                      )
                    : ListView.builder(
                        itemCount: items.length + (inbox.hasMore ? 1 : 0),
                        itemBuilder: (_, i) {
                          if (i == items.length) {
                            WidgetsBinding.instance.addPostFrameCallback((_) => inbox.more());
                            return const Padding(
                              padding: EdgeInsets.all(20),
                              child: Center(child: CircularProgressIndicator(color: AppColors.gold)),
                            );
                          }
                          return _row(items[i]);
                        },
                      ),
              ),
      );
    },
  );

  Widget _row(InboxItem i) => ListTile(
    onTap: () => _open(i),
    contentPadding: const EdgeInsets.symmetric(horizontal: 16, vertical: 6),
    leading: i.imageUrl != null
        ? ClipRRect(
            borderRadius: BorderRadius.circular(6),
            child: SizedBox(width: 72, height: 44, child: ArtImage(i.imageUrl!)),
          )
        : SizedBox(width: 44, child: Icon(icon(i.type), color: AppColors.textMuted)),
    title: Text(i.title, style: i.read ? AppText.body.copyWith(color: AppColors.text) : AppText.bodyStrong),
    subtitle: Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        if (i.body.isNotEmpty) Text(i.body, style: AppText.caption),
        Text(ago(i.createdAt), style: AppText.caption.copyWith(color: AppColors.textDim)),
      ],
    ),
    trailing: i.read ? null : const Icon(Icons.circle, size: 9, color: AppColors.gold),
  );
}
