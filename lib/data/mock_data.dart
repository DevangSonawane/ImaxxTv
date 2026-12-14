// Placeholder catalogue. Will be replaced by the real API layer later.
import 'package:flutter/material.dart';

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

  bool get isShow => type == MediaType.show;

  String get description =>
      'Placeholder synopsis for $title. A gripping story of ambition, loyalty and '
      'secrets that unfold across one unforgettable season. Real copy will come from the API.';

  List<String> get cast => const ['Actor ABC', 'Actor XYZ', 'Actor 123', 'Actor PQR'];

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

const _tvTitles = [
  ('Project XYZ', MediaType.show, ['Thriller', 'Spy', 'Gritty']),
  ('The ABC Files', MediaType.show, ['Crime', 'Mystery']),
  ('Code 123', MediaType.movie, ['Action', 'Heist']),
  ('Neon Monsoon', MediaType.movie, ['Romance', 'Drama']),
  ('Kingdom of Dust', MediaType.show, ['Epic', 'Historical']),
  ('Silent Frequency', MediaType.movie, ['Sci-Fi', 'Mind-Bending']),
  ('The Last Monarch', MediaType.show, ['Drama', 'Royal']),
  ('Iron Lotus', MediaType.movie, ['Martial Arts', 'Action']),
  ('Paper Tigers', MediaType.show, ['Comedy', 'Workplace']),
  ('Zero Hour', MediaType.movie, ['Thriller', 'Survival']),
  ('Black Gold', MediaType.show, ['Crime', 'Power']),
  ('Station 9', MediaType.show, ['Sci-Fi', 'Space']),
  ('Ashes & Embers', MediaType.movie, ['Drama', 'Family']),
  ('The Quiet Room', MediaType.movie, ['Horror', 'Psychological']),
  ('Rogue Signal', MediaType.show, ['Cyber', 'Thriller']),
  ('Monsoon Diaries', MediaType.show, ['Romance', 'Feel-Good']),
  ('Goldrush Lane', MediaType.movie, ['Western', 'Adventure']),
  ('Shadow Line', MediaType.show, ['Crime', 'Police']),
  ('Wildcard', MediaType.movie, ['Sports', 'Underdog']),
  ('Night Shift 24', MediaType.show, ['Medical', 'Drama']),
  ('Beyond Horizon', MediaType.movie, ['Adventure', 'Epic World']),
  ('Dust Runner', MediaType.movie, ['Action', 'Dystopian']),
  ('Glass Hearts', MediaType.show, ['Romance', 'Youth']),
  ('Alpha Unit', MediaType.show, ['Military', 'Action']),
  ('Ember Falls', MediaType.movie, ['Mystery', 'Small Town']),
  ('Studio 456', MediaType.show, ['Comedy', 'Satire']),
];

const _biteTitles = [
  ('Her Secret CEO', ['Romance', 'Hidden Identity']),
  ('Revenge of the Bride', ['Revenge', 'Drama']),
  ('Love After Midnight', ['Romance', 'Opposites']),
  ('The Fake Fiancé', ['Romance', 'Comedy']),
  ('Billionaire Next Door', ['Billionaire', 'Romance']),
  ('Twisted Vows', ['Betrayal', 'Thriller']),
  ('My Bodyguard Husband', ['Hidden Identity', 'Action']),
  ('Reborn to Rule', ['Revenge', 'Fantasy']),
  ('Contract Hearts', ['Romance', 'Opposites']),
  ('The Lost Heiress', ['Hidden Identity', 'Family']),
  ('Inspector XYZ Returns', ['Thriller', 'Mystery']),
  ('Second Chance 123', ['Betrayal', 'Drama']),
];

final List<Media> tvCatalog = [
  for (var i = 0; i < _tvTitles.length; i++)
    Media(
      id: 'tv$i',
      title: _tvTitles[i].$1,
      type: _tvTitles[i].$2,
      genres: _tvTitles[i].$3,
      seed: i * 7 + 3,
      year: 2022 + i % 5,
      rating: ['U/A 13+', 'A', 'U/A 16+', 'U/A 7+'][i % 4],
      duration: _tvTitles[i].$2 == MediaType.show ? (i % 3 == 0 ? '1 Season' : '${1 + i % 3} Seasons') : '${1 + i % 2}h ${10 + i * 3 % 50}m',
      language: ['Hindi', 'English', 'Tamil', 'Telugu', 'Marathi'][i % 5],
      original: i % 3 == 0,
      progress: i % 4 == 1 ? 0.2 + (i % 7) / 10 : 0,
      badge: i % 6 == 2 ? 'New Episode' : (i % 5 == 4 ? 'Recently Added' : null),
      seasons: 1 + i % 3,
      episodes: 6 + i % 5,
    ),
];

final List<Media> bitesCatalog = [
  for (var i = 0; i < _biteTitles.length; i++)
    Media(
      id: 'b$i',
      title: _biteTitles[i].$1,
      type: MediaType.bite,
      genres: _biteTitles[i].$2,
      seed: i * 5 + 1,
      duration: '${40 + i * 7} Episodes',
      episodes: 40 + i * 7,
      badge: i % 4 == 0 ? 'New Release' : null,
      rank: i + 1,
    ),
];

List<Media> tvSlice(int start, int count, {MediaType? only}) {
  final src = only == null ? tvCatalog : tvCatalog.where((m) => m.type == only).toList();
  return [for (var i = 0; i < count; i++) src[(start + i) % src.length]];
}

const tvCategories = [
  'Home', 'My List', 'Available for Download', 'Hindi', 'English', 'Tamil', 'Telugu',
  'Action', 'Anime', 'Award-Winning', 'Comedies', 'Documentaries', 'Dramas',
  'Fantasy', 'Horror', 'Kids & Family', 'Romance', 'Sci-Fi', 'Sports', 'Thrillers',
];

const biteMoods = ['All', 'Hidden Identity', 'Revenge', 'Romance', 'Betrayal', 'Billionaire', 'Opposites'];
