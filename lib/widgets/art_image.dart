import 'package:flutter/material.dart';

import '../core/catalogue/models.dart' show ImageSizes;

/// Key art from either source: an https URL from the Catalogue API (resized to
/// the smallest published size that covers [width]) or a bundled asset path.
class ArtImage extends StatelessWidget {
  const ArtImage(
    this.path, {
    super.key,
    this.fit = BoxFit.cover,
    this.width,
    this.fallback,
    this.filterQuality = FilterQuality.low,
    this.alignment = Alignment.center,
  });

  final String path;
  final BoxFit fit;

  /// Logical width the image is drawn at, if known (picks the image size).
  final double? width;
  final Widget? fallback;
  final FilterQuality filterQuality;
  final Alignment alignment;

  static bool isNetwork(String path) => path.startsWith('http');

  /// The published sizes for an API image URL, from its folder.
  static List<int> sizesFor(String url) {
    if (url.contains('/poster/')) return ImageSizes.poster;
    if (url.contains('/banner/')) return ImageSizes.banner;
    if (url.contains('/logo/')) return ImageSizes.logo;
    return ImageSizes.thumbnail;
  }

  @override
  Widget build(BuildContext context) {
    Widget onError(BuildContext _, Object _, StackTrace? _) => fallback ?? const SizedBox.shrink();
    if (!isNetwork(path)) {
      return Image.asset(
        path,
        fit: fit,
        alignment: alignment,
        gaplessPlayback: true,
        filterQuality: filterQuality,
        errorBuilder: onError,
      );
    }
    return LayoutBuilder(
      builder: (context, c) {
        final w = width ?? (c.hasBoundedWidth ? c.maxWidth : 640);
        final url = ImageSizes.pick(path, sizesFor(path), w * MediaQuery.devicePixelRatioOf(context))!;
        return Image.network(
          url,
          fit: fit,
          alignment: alignment,
          gaplessPlayback: true,
          filterQuality: filterQuality,
          errorBuilder: onError,
          frameBuilder: (_, child, frame, sync) => sync || frame != null ? child : (fallback ?? child),
        );
      },
    );
  }
}
