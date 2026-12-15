// Catalogue. IMAXX TV titles come from catalog.dart (real data pulled from the
// IMAXX TV YouTube channel): long-form on IMAXX TV, Shorts on IMAXX MINI.
import 'package:flutter/material.dart';

import 'catalog.dart';

export 'catalog.dart';

enum MediaType { movie, show, bite }

class Media {
  const Media({
    required this.id,
    required this.title,
    required this.type,
    required this.seed,
    this.tagline = '',
    this.genres = const [],
    this.year = 2026,
    this.rating = 'U/A 13+',
    this.duration = '2h 4m',
    this.language = 'Hindi',
    this.original = false,
    this.progress = 0,
    this.badge,
    this.seasons = 1,
    this.episodes = 8,
    this.rank,
    this.landscapeArt,
    this.portraitArt,
    this.clip,
    this.trailer,
    this.youtubeId,
    this.synopsis,
    this.starring,
    this.director,
    this.views,
    this.clipStart = Duration.zero,
    this.posterHasTitle = false,
  });

  final String id;
  final String title;
  final MediaType type;
  final int seed;
  final String tagline;
  final List<String> genres;
  final int year;
  final String rating;
  final String duration;
  final String language;
  final bool original;
  final double progress;
  final String? badge;
  final int seasons;
  final int episodes;
  final int? rank;

  /// Bundled 16:9 key art (asset path), e.g. a YouTube trailer thumbnail.
  final String? landscapeArt;

  /// Bundled 9:16 key art (asset path), e.g. a YouTube Short cover.
  final String? portraitArt;

  /// Bundled vertical clip (asset path) played in the Clips feed.
  final String? clip;

  /// Bundled trailer (asset path) played from the details screen.
  final String? trailer;

  /// Source video on youtube.com, for reference / deep links.
  final String? youtubeId;

  final String? synopsis;
  final List<String>? starring;
  final String? director;
  final int? views;

  /// Where the clip starts (and loops back to) in the feed, to skip intro cards.
  final Duration clipStart;

  /// The portrait key art is an official poster with the title already on it,
  /// so no title text is drawn over it.
  final bool posterHasTitle;

  bool get isShow => type == MediaType.show;
  bool get hasArt => landscapeArt != null || portraitArt != null;

  String get description =>
      synopsis ??
      'Placeholder synopsis for $title. A gripping story of ambition, loyalty and '
          'secrets that unfold across one unforgettable season. Real copy will come from the API.';

  List<String> get cast => starring ?? const ['Actor ABC', 'Actor XYZ', 'Actor 123', 'Actor PQR'];

  Palette get palette => Palette.of(seed);
}

class Palette {
  const Palette(this.a, this.b, this.glow);
  final Color a, b, glow;

  static const _all = [
    Palette(Color(0xFF3A1C0E), Color(0xFF0E0806), Color(0xFFFFA642)),
    Palette(Color(0xFF0D2640), Color(0xFF05090F), Color(0xFF4FB3FF)),
    Palette(Color(0xFF3B0E1E), Color(0xFF0D0408), Color(0xFFFF4D6D)),
    Palette(Color(0xFF14321F), Color(0xFF040A06), Color(0xFF6BE39A)),
    Palette(Color(0xFF2B1846), Color(0xFF08050F), Color(0xFFB98CFF)),
    Palette(Color(0xFF3D3108), Color(0xFF0C0A02), Color(0xFFF2C14E)),
    Palette(Color(0xFF0E3437), Color(0xFF030B0C), Color(0xFF4FE0D6)),
    Palette(Color(0xFF402312), Color(0xFF0E0704), Color(0xFFFF7A3D)),
    Palette(Color(0xFF1F2430), Color(0xFF07080B), Color(0xFFCDD6E6)),
    Palette(Color(0xFF451229), Color(0xFF10040A), Color(0xFFFFB0C8)),
  ];

  static Palette of(int seed) => _all[seed % _all.length];
}

List<Media> tvSlice(int start, int count, {MediaType? only}) {
  final src = only == null ? tvCatalog : tvCatalog.where((m) => m.type == only).toList();
  return [for (var i = 0; i < count; i++) src[(start + i) % src.length]];
}

const tvCategories = [
  'Home',
  'My List',
  'Available for Download',
  'Hindi',
  'English',
  'Tamil',
  'Telugu',
  'Action',
  'Anime',
  'Award-Winning',
  'Comedies',
  'Documentaries',
  'Dramas',
  'Fantasy',
  'Horror',
  'Kids & Family',
  'Romance',
  'Sci-Fi',
  'Sports',
  'Thrillers',
];
