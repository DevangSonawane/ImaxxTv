import 'package:flutter/material.dart';

import '../core/api/api_client.dart';
import '../core/catalogue/catalogue_repository.dart';
import '../core/downloads/downloads.dart';
import '../core/payments/models.dart' show shortDate;
import '../core/settings/playback_settings.dart';
import '../data/mock_data.dart';
import '../theme/app_theme.dart';
import '../widgets/common.dart';
import '../widgets/poster_art.dart';
import 'auth/auth_widgets.dart';
import 'payments/paywall_sheet.dart';
import 'payments/plans_screen.dart';
import 'trailer_player_screen.dart';

/// Every Download button: gets the licence and starts, or explains why it can't.
/// True when the download was started (or was already there).
Future<bool> startDownload(BuildContext context, Media m, {Episode? episode, bool quiet = false}) async {
  if (!m.fromApi) {
    showToast(context, '${m.title} can\'t be downloaded yet.');
    return false;
  }
  try {
    await downloads.start(m, episode: episode, quality: playbackSettings.downloadQuality);
    if (context.mounted && !quiet) showToast(context, 'Downloading. See My Space → Downloads.');
    return true;
  } on ApiException catch (e) {
    if (!context.mounted) return false;
    if (e.status == 402) {
      final unlocked = await showPaywall(context, m, e);
      return unlocked && context.mounted ? startDownload(context, m, episode: episode, quiet: quiet) : false;
    }
    final (label, page) = switch (e.code) {
      'DOWNLOADS_REQUIRE_PLAN' => ('See plans', const PlansScreen() as Widget),
      'DOWNLOAD_LIMIT_REACHED' => ('Downloads', const DownloadsScreen()),
      _ => (null, null),
    };
    ScaffoldMessenger.of(context)
      ..hideCurrentSnackBar()
      ..showSnackBar(
        SnackBar(
          content: Text(friendlyError(e)),
          action: page == null
              ? null
              : SnackBarAction(label: label!, onPressed: () => Navigator.of(context).push(SmoothRoute<void>(page))),
        ),
      );
    return false;
  }
}

/// Plays a file on this phone; no connection needed while its licence lasts.
Future<void> playDownload(BuildContext context, DownloadItem i) async {
  try {
    final src = await downloads.source(i);
    if (!context.mounted) return;
    await Navigator.of(context).push(
      MaterialPageRoute<void>(
        builder: (_) => TrailerPlayerScreen(media: i.media, source: src),
      ),
    );
  } on ApiException catch (e) {
    if (context.mounted) showToast(context, friendlyError(e));
  }
}

/// My downloads on this phone, and the ones other devices hold.
class DownloadsScreen extends StatefulWidget {
  const DownloadsScreen({super.key});

  @override
  State<DownloadsScreen> createState() => _DownloadsScreenState();
}

class _DownloadsScreenState extends State<DownloadsScreen> {
  @override
  void initState() {
    super.initState();
    downloads.sync();
  }

  Future<bool> _confirm(String title, String text) async =>
      await showDialog<bool>(
        context: context,
        builder: (ctx) => AlertDialog(
          backgroundColor: AppColors.surface,
          title: Text(title, style: AppText.h2),
          content: Text(text, style: AppText.body),
          actions: [
            TextButton(onPressed: () => Navigator.pop(ctx, false), child: const Text('Cancel')),
            TextButton(onPressed: () => Navigator.pop(ctx, true), child: const Text('Delete')),
          ],
        ),
      ) ??
      false;

  Future<void> _remove(DownloadItem i) async {
    if (await _confirm('Delete this download?', '${i.label} will be removed from this phone.')) {
      await downloads.remove(i);
    }
  }

  Future<void> _removeElsewhere(DownloadLicence l) async {
    if (!await _confirm('Delete this download?', '${l.title} will stop working on the other device.')) return;
    try {
      await downloads.removeElsewhere(l);
    } catch (e) {
      if (mounted) showToast(context, friendlyError(e));
    }
  }

  void _tap(DownloadItem i) => switch (i.state) {
    DownloadState.ready => playDownload(context, i),
    DownloadState.downloading || DownloadState.queued => downloads.pause(i),
    DownloadState.paused || DownloadState.failed => downloads.resume(i),
  };

  static String _status(DownloadItem i) => switch (i.state) {
    DownloadState.queued => 'Waiting',
    DownloadState.downloading =>
      '${Downloads.formatBytes(i.received)}${i.total > 0 ? ' of ${Downloads.formatBytes(i.total)}' : ''}',
    DownloadState.paused => 'Paused',
    DownloadState.failed => i.error ?? 'The download stopped.',
    DownloadState.ready => [
      if (i.quality.isNotEmpty) i.quality,
      Downloads.formatBytes(i.total),
      if (i.isExpired) 'Expired' else if (i.expiresAt != null) 'Watch by ${shortDate(i.expiresAt!)}',
    ].join(' · '),
  };

  @override
  Widget build(BuildContext context) => Scaffold(
    backgroundColor: Colors.black,
    appBar: AppBar(
      backgroundColor: Colors.black,
      title: Text('Downloads', style: AppText.h2),
    ),
    body: ListenableBuilder(
      listenable: downloads,
      builder: (context, _) {
        final items = downloads.items, others = downloads.elsewhere;
        return RefreshIndicator(
          color: AppColors.gold,
          onRefresh: downloads.sync,
          child: ListView(
            padding: const EdgeInsets.fromLTRB(16, 8, 16, 40),
            children: [
              if (items.isEmpty) ...[
                const SizedBox(height: 100),
                const Icon(Icons.download_for_offline_outlined, size: 64, color: AppColors.textDim),
                const SizedBox(height: 12),
                Text(
                  'Movies and episodes you download appear here, ready to watch without internet.',
                  style: AppText.body,
                  textAlign: TextAlign.center,
                ),
              ] else ...[
                Text(downloads.summary, style: AppText.caption),
                const SizedBox(height: 8),
                for (final i in items) _row(i),
              ],
              if (others.isNotEmpty) ...[
                const SizedBox(height: 24),
                Text('On your other devices', style: AppText.railTitle),
                Text('These count towards your plan\'s download limit.', style: AppText.caption),
                const SizedBox(height: 4),
                for (final l in others)
                  ListTile(
                    contentPadding: EdgeInsets.zero,
                    title: Text(
                      l.episode == null ? l.title : '${l.title} · ${l.episode!.label}',
                      style: AppText.bodyStrong,
                    ),
                    subtitle: Text(l.quality, style: AppText.caption),
                    trailing: IconButton(
                      tooltip: 'Delete',
                      icon: const Icon(Icons.delete_outline_rounded, color: AppColors.textMuted),
                      onPressed: () => _removeElsewhere(l),
                    ),
                  ),
              ],
            ],
          ),
        );
      },
    ),
  );

  Widget _row(DownloadItem i) => ListTile(
    contentPadding: const EdgeInsets.symmetric(vertical: 4),
    onTap: () => _tap(i),
    leading: ClipRRect(
      borderRadius: BorderRadius.circular(5),
      child: SizedBox(width: 44, height: 62, child: PosterArt(media: i.media, showTitle: false)),
    ),
    title: Text(i.label, style: AppText.bodyStrong, maxLines: 2, overflow: TextOverflow.ellipsis),
    subtitle: Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(
          _status(i),
          style: AppText.caption.copyWith(
            color: i.state == DownloadState.failed || i.isExpired ? AppColors.live : AppColors.textMuted,
          ),
        ),
        if (!i.isReady)
          Padding(
            padding: const EdgeInsets.only(top: 6),
            child: LinearProgressIndicator(
              value: i.fraction,
              minHeight: 3,
              backgroundColor: AppColors.surfaceHigh,
              color: AppColors.gold,
            ),
          ),
      ],
    ),
    trailing: Row(
      mainAxisSize: MainAxisSize.min,
      children: [
        IconButton(
          tooltip: switch (i.state) {
            DownloadState.ready => 'Play',
            DownloadState.downloading || DownloadState.queued => 'Pause',
            _ => 'Resume',
          },
          onPressed: () => _tap(i),
          icon: DownloadIcon(i),
        ),
        IconButton(
          tooltip: 'Delete',
          icon: const Icon(Icons.delete_outline_rounded, color: AppColors.textMuted),
          onPressed: () => _remove(i),
        ),
      ],
    ),
  );
}

/// The state of a download as an icon: arrow (none), ring while running, play when ready.
class DownloadIcon extends StatelessWidget {
  const DownloadIcon(this.item, {super.key, this.readyIcon = Icons.play_arrow_rounded});
  final DownloadItem? item;
  final IconData readyIcon;

  @override
  Widget build(BuildContext context) {
    final i = item;
    return switch (i?.state) {
      null => const Icon(Icons.download_rounded, color: AppColors.textMuted),
      DownloadState.ready => Icon(readyIcon, color: AppColors.gold),
      DownloadState.failed => const Icon(Icons.refresh_rounded, color: AppColors.live),
      DownloadState.paused => const Icon(Icons.play_arrow_outlined, color: AppColors.textMuted),
      _ => SizedBox(
        width: 22,
        height: 22,
        child: CircularProgressIndicator(
          value: i!.fraction == 0 ? null : i.fraction,
          strokeWidth: 2.5,
          color: AppColors.gold,
          backgroundColor: AppColors.surfaceHigh,
        ),
      ),
    };
  }
}
