import 'package:flutter/material.dart';
import 'package:video_player/video_player.dart';

import '../theme/app_theme.dart';

/// Player gestures shared by the vertical feeds and the full-screen player:
/// - tap: [onTap] (pause/resume or show controls)
/// - double-tap right / left half: skip forward / back [skipSeconds]
/// - press and hold anywhere: play at 2x until released (Instagram-style)
class ClipGestures extends StatefulWidget {
  const ClipGestures({
    super.key,
    required this.child,
    required this.onTap,
    required this.onSkip,
    this.onHold,
    this.skipSeconds = 10,
  });

  final Widget child;
  final VoidCallback onTap;

  /// Called with +seconds or -seconds.
  final ValueChanged<int> onSkip;

  /// true when a hold starts, false when it ends. Null disables hold-to-speed.
  final ValueChanged<bool>? onHold;
  final int skipSeconds;

  @override
  State<ClipGestures> createState() => _ClipGesturesState();
}

class _ClipGesturesState extends State<ClipGestures> {
  Offset? _down;
  int _skipSide = 0; // -1 left, 1 right
  int _skipCount = 0;
  int _skipToken = 0;
  bool _holding = false;

  void _skip(Offset pos, double width) {
    final side = pos.dx < width / 2 ? -1 : 1;
    widget.onSkip(side * widget.skipSeconds);
    final token = ++_skipToken;
    setState(() {
      _skipCount = side == _skipSide ? _skipCount + 1 : 1;
      _skipSide = side;
    });
    Future.delayed(const Duration(milliseconds: 700), () {
      if (mounted && token == _skipToken) setState(() => _skipSide = 0);
    });
  }

  void _hold(bool on) {
    if (widget.onHold == null || _holding == on) return;
    setState(() => _holding = on);
    widget.onHold!(on);
  }

  @override
  Widget build(BuildContext context) {
    return LayoutBuilder(
      builder: (context, c) {
        return GestureDetector(
          behavior: HitTestBehavior.opaque,
          onTap: widget.onTap,
          onDoubleTapDown: (d) => _down = d.localPosition,
          onDoubleTap: () => _skip(_down ?? Offset(c.maxWidth / 2, 0), c.maxWidth),
          onLongPressStart: (_) => _hold(true),
          onLongPressEnd: (_) => _hold(false),
          onLongPressCancel: () => _hold(false),
          child: Stack(
            fit: StackFit.expand,
            children: [
              widget.child,
              // Skip ripple on the tapped side.
              for (final side in const [-1, 1])
                Positioned(
                  top: 0,
                  bottom: 0,
                  left: side < 0 ? 0 : null,
                  right: side > 0 ? 0 : null,
                  width: c.maxWidth * 0.38,
                  child: IgnorePointer(
                    child: AnimatedOpacity(
                      opacity: _skipSide == side ? 1 : 0,
                      duration: const Duration(milliseconds: 160),
                      child: DecoratedBox(
                        decoration: BoxDecoration(
                          color: Colors.white.withValues(alpha: 0.10),
                          borderRadius: BorderRadius.horizontal(
                            left: side > 0 ? Radius.circular(c.maxHeight) : Radius.zero,
                            right: side < 0 ? Radius.circular(c.maxHeight) : Radius.zero,
                          ),
                        ),
                        child: Center(
                          child: Column(
                            mainAxisSize: MainAxisSize.min,
                            children: [
                              Icon(side > 0 ? Icons.fast_forward_rounded : Icons.fast_rewind_rounded, size: 34),
                              const SizedBox(height: 4),
                              Text('${_skipCount * widget.skipSeconds} seconds', style: AppText.bodyStrong),
                            ],
                          ),
                        ),
                      ),
                    ),
                  ),
                ),
              // Hold-to-speed badge.
              Positioned(
                top: MediaQuery.paddingOf(context).top + 56,
                left: 0,
                right: 0,
                child: IgnorePointer(
                  child: AnimatedOpacity(
                    opacity: _holding ? 1 : 0,
                    duration: const Duration(milliseconds: 150),
                    child: Center(
                      child: Container(
                        padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 6),
                        decoration: BoxDecoration(color: Colors.black54, borderRadius: BorderRadius.circular(20)),
                        child: Row(
                          mainAxisSize: MainAxisSize.min,
                          children: [
                            Text('2x', style: AppText.bodyStrong),
                            const SizedBox(width: 4),
                            const Icon(Icons.fast_forward_rounded, size: 18),
                          ],
                        ),
                      ),
                    ),
                  ),
                ),
              ),
            ],
          ),
        );
      },
    );
  }
}

/// Lazily-created looping asset video for a feed page, so pages that are never
/// shown don't hold a decoder.
mixin LazyClipPlayback<T extends StatefulWidget> on State<T> {
  VideoPlayerController? clipVideo;

  /// Creates (once) and returns the controller; [onReady] runs after it initializes.
  /// [start] skips intro cards; the clip loops back to it rather than to 0.
  VideoPlayerController ensureClip(
    String asset, {
    required bool muted,
    VoidCallback? onReady,
    Duration start = Duration.zero,
  }) {
    final existing = clipVideo;
    if (existing != null) return existing;
    final v = clipVideo = VideoPlayerController.asset(asset)..setLooping(start == Duration.zero);
    if (start > Duration.zero) {
      v.addListener(() {
        if (v.value.isInitialized && v.value.isCompleted) {
          v.seekTo(start);
          v.play();
        }
      });
    }
    v
        .initialize()
        .then((_) async {
          if (!mounted) return;
          v.setVolume(muted ? 0 : 1);
          if (start > Duration.zero && start < v.value.duration) await v.seekTo(start);
          if (!mounted) return;
          setState(() {});
          onReady?.call();
        })
        .catchError((Object e) {
          debugPrint('Clip failed to load: $asset ($e)');
        });
    return v;
  }

  void skipClip(int seconds) {
    final v = clipVideo;
    if (v == null || !v.value.isInitialized) return;
    final d = v.value.duration;
    var to = v.value.position + Duration(seconds: seconds);
    if (to < Duration.zero) to = Duration.zero;
    if (to > d) to = d;
    v.seekTo(to);
  }

  void holdClip(bool on) => clipVideo?.setPlaybackSpeed(on ? 2 : 1);

  void disposeClip() {
    clipVideo?.dispose();
    clipVideo = null;
  }

  /// Video filling the box Reels-style: any aspect ratio is centre-cropped to cover it
  /// (horizontal trailers become vertical clips). [backdrop] shows until the video is ready.
  Widget clipView(Widget backdrop) {
    final v = clipVideo;
    if (v == null || !v.value.isInitialized) return backdrop;
    final size = v.value.size;
    return FittedBox(
      fit: BoxFit.cover,
      clipBehavior: Clip.hardEdge,
      child: SizedBox(width: size.width, height: size.height, child: VideoPlayer(v)),
    );
  }
}

/// Thin, draggable progress bar bound to a video: tap or drag to seek.
class ClipSeekBar extends StatefulWidget {
  const ClipSeekBar({super.key, required this.video, this.color = AppColors.gold, this.thumb = 12});
  final VideoPlayerController? video;
  final Color color;
  final double thumb;

  @override
  State<ClipSeekBar> createState() => _ClipSeekBarState();
}

class _ClipSeekBarState extends State<ClipSeekBar> {
  double? _drag; // 0..1 while the user is dragging

  @override
  Widget build(BuildContext context) {
    final v = widget.video;
    if (v == null) return SizedBox(height: widget.thumb + 12);
    return LayoutBuilder(
      builder: (context, c) {
        double frac(double dx) => (dx / c.maxWidth).clamp(0.0, 1.0);
        void seekTo(double f) {
          final d = v.value.duration;
          if (d > Duration.zero) v.seekTo(d * f);
        }

        return GestureDetector(
          behavior: HitTestBehavior.opaque,
          onTapUp: (d) => seekTo(frac(d.localPosition.dx)),
          onHorizontalDragStart: (d) => setState(() => _drag = frac(d.localPosition.dx)),
          onHorizontalDragUpdate: (d) => setState(() => _drag = frac(d.localPosition.dx)),
          onHorizontalDragEnd: (_) {
            if (_drag != null) seekTo(_drag!);
            setState(() => _drag = null);
          },
          child: SizedBox(
            height: widget.thumb + 12,
            child: ValueListenableBuilder<VideoPlayerValue>(
              valueListenable: v,
              builder: (_, val, _) {
                final total = val.duration.inMilliseconds;
                final f = _drag ?? (total == 0 ? 0.0 : (val.position.inMilliseconds / total).clamp(0.0, 1.0));
                final x = c.maxWidth * f;
                final dragging = _drag != null;
                return Stack(
                  alignment: Alignment.centerLeft,
                  clipBehavior: Clip.none,
                  children: [
                    Container(
                      height: dragging ? 5 : 3,
                      decoration: BoxDecoration(color: Colors.white24, borderRadius: BorderRadius.circular(3)),
                    ),
                    Container(
                      width: x,
                      height: dragging ? 5 : 3,
                      decoration: BoxDecoration(color: widget.color, borderRadius: BorderRadius.circular(3)),
                    ),
                    Positioned(
                      left: x - widget.thumb / 2,
                      child: Container(
                        width: widget.thumb,
                        height: widget.thumb,
                        decoration: const BoxDecoration(color: Colors.white, shape: BoxShape.circle),
                      ),
                    ),
                  ],
                );
              },
            ),
          ),
        );
      },
    );
  }
}
