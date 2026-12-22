import 'dart:io' show File;

import 'package:video_player/video_player.dart';

import '../catalogue/catalogue_repository.dart';

/// Player for a [PlaySource]: signed HLS links from the API (ExoPlayer on
/// Android / Android TV / Fire TV, AVPlayer on iOS), a downloaded MP4 or a bundled asset.
/// No DRM at launch: streams are protected by signed, expiring URLs (docs/platform-parity.md §4).
VideoPlayerController videoControllerFor(PlaySource s) {
  if (s.localId != null) return VideoPlayerController.file(File(s.source));
  if (!s.isNetwork) return VideoPlayerController.asset(s.source);
  final uri = Uri.parse(s.source);
  return VideoPlayerController.networkUrl(uri, formatHint: uri.path.endsWith('.m3u8') ? VideoFormat.hls : null);
}
