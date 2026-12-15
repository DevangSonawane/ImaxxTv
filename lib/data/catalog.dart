// IMAXX TV catalogue, filled from the public IMAXX TV YouTube channel
// (youtube.com/@imaxxtvdigital): titles, synopses, cast and crew come from the
// trailer descriptions; key art is the video thumbnails; clips/trailers are
// bundled under assets/videos. Episode counts and runtimes are not published
// there, so those stay placeholder values until the API lands.
import 'mock_data.dart';

const _land = 'assets/images/land';
const _port = 'assets/images/port';
const _vid = 'assets/videos';

final List<Media> tvCatalog = [
  const Media(
    id: 'v3',
    title: 'V3: The Secrets Unfold',
    type: MediaType.show,
    seed: 2,
    genres: ['Dark Romance', 'Suspense', 'Drama'],
    year: 2025,
    rating: 'A',
    duration: '1 Season',
    original: true,
    progress: 0.42,
    badge: 'Top Pick',
    landscapeArt: '$_land/3NetthrfGLY.jpg',
    portraitArt: '$_port/poster_v3.jpg',
    posterHasTitle: true,
    trailer: '$_vid/tZ_5z5CqE48.mp4',
    youtubeId: 'tZ_5z5CqE48',
    views: 22171,
    synopsis:
        'What if the solution to your problems lies within love? The story of Vishal, Vidya and '
        'Virushka: a dark satirical romantic drama fuelled by raw emotions, unfulfilled lust and cold '
        'revenge, where every smile hides a motive and every tear conceals a truth.',
    starring: ['Navina Bole', 'Vishal Bhardwaj', 'Sharon Pandey', 'Shruti Bhavsar', 'Ekta Sejwal', 'Anupam Gahoi'],
    director: 'Nishant Pandey',
  ),
  const Media(
    id: 'bba',
    title: 'Band Baaja Aafat',
    type: MediaType.show,
    seed: 5,
    genres: ['Comedy', 'Family', 'Wedding'],
    year: 2025,
    rating: 'U/A 13+',
    duration: '1 Season',
    original: true,
    badge: 'Recently Added',
    landscapeArt: '$_land/46aWuocrN40.jpg',
    portraitArt: '$_port/poster_bba.jpg',
    posterHasTitle: true,
    trailer: '$_vid/YiSlv4cXQeg.mp4',
    youtubeId: 'YiSlv4cXQeg',
    views: 16155,
    synopsis:
        'Get ready for the madness, drama and full-on entertainment. A Kaccha Lemmon Productions '
        'series where one wedding turns into a riot of family chaos, misunderstandings and laughs.',
    starring: [
      'Abhik Banerjee',
      'Anupama Prakash',
      'Vijay Patkar',
      'Shravani Goswami',
      'Ankita Khare',
      'Shilpa Debnath',
      'Pallavi Debnath',
      'Shreyas Khare',
      'Shailendra Parmar',
    ],
    director: 'Abhishek J Sanghavi',
  ),
  const Media(
    id: 'candid',
    title: 'Candid Confessions with Navina Bole',
    type: MediaType.show,
    seed: 9,
    genres: ['Talk Show', 'Celebrity'],
    year: 2026,
    rating: 'U/A 16+',
    duration: '1 Season',
    original: true,
    badge: 'New Episode',
    landscapeArt: '$_land/HOoYrevC9NM.jpg',
    portraitArt: '$_port/lExU2snGSkQ.jpg',
    trailer: '$_vid/HOoYrevC9NM.mp4',
    youtubeId: 'HOoYrevC9NM',
    views: 5396,
    synopsis:
        'A celebrity talk show of honest, unfiltered conversations with actors, influencers and '
        'inspiring personalities. Host Navina Bole dives into personal struggles, career journeys, '
        'relationships and the untold truths behind fame. Bold chats, bolder truths.',
    starring: ['Navina Bole'],
    director: 'Abhishek J Sanghavi',
  ),
  const Media(
    id: 'capture',
    title: 'Capture',
    type: MediaType.show,
    seed: 1,
    genres: ['Crime', 'Thriller', 'Suspense'],
    year: 2026,
    rating: 'U/A 13+',
    duration: '1 Season',
    original: true,
    progress: 0.25,
    landscapeArt: '$_land/ueYUpAO8I2U.jpg',
    trailer: '$_vid/ueYUpAO8I2U.mp4',
    youtubeId: 'ueYUpAO8I2U',
    views: 486,
    synopsis:
        'Three inseparable friends see their lives shattered when one of them is suddenly '
        'kidnapped. The other two race against time, through dangerous obstacles and shocking secrets, '
        'to find the person behind it and save her before it is too late.',
    starring: ['Ankita Sahu', 'Tejas Mahajan', 'Sparsh Kotwal', 'Ashmita Pandey', 'Gyan Prakash'],
    director: 'Ankush Marode',
  ),
  const Media(
    id: 'vanished',
    title: 'Vanished: Gone Without a Trace',
    type: MediaType.show,
    seed: 8,
    genres: ['Crime', 'Dark Suspense', 'Thriller'],
    year: 2025,
    rating: 'A',
    duration: '1 Season',
    original: true,
    landscapeArt: '$_land/kro9dN9lcm8.jpg',
    trailer: '$_vid/kro9dN9lcm8.mp4',
    youtubeId: 'kro9dN9lcm8',
    views: 830,
    synopsis:
        'The deeper you dig, the darker it gets. A suspense crime thriller where every smile hides '
        'a motive and every tear conceals a truth.',
    starring: ['Ana Ilmi', 'Prashant Sethi', 'Parree Pande', 'Uday Bharti'],
    director: 'Rajesh Tibrewal',
  ),
  const Media(
    id: 'prankster',
    title: 'Prankster',
    type: MediaType.show,
    seed: 6,
    genres: ['Teen', 'Suspense', 'Thriller', 'Comedy'],
    year: 2024,
    rating: 'A',
    duration: '1 Season',
    original: true,
    progress: 0.7,
    landscapeArt: '$_land/EpRdorJrLTQ.jpg',
    portraitArt: '$_port/poster_prankster.jpg',
    posterHasTitle: true,
    trailer: '$_vid/EpRdorJrLTQ.mp4',
    youtubeId: 'EpRdorJrLTQ',
    views: 1311,
    synopsis:
        "A lighthearted tale of pranks takes a dark turn when a fake MMS leads to a tragic event, "
        "forcing three friends to face the consequences and unravel the mystery of Saumya's untimely "
        'death, questioning their roles and their futures.',
    starring: [
      'Mihir Ahuja',
      'Navika Kotia',
      'Isha Yadav',
      'Karan Singh Chabbra',
      'Jay Thakkar',
      'Ansh Pandit',
      'Kriti Verma',
    ],
    director: 'Pradeep Gupta',
  ),
  const Media(
    id: 'bayakegalu',
    title: 'Bayakegalu Berooridaga',
    type: MediaType.movie,
    seed: 3,
    genres: ['Emotional Drama', 'Award-Winning'],
    year: 2026,
    rating: 'U/A 13+',
    duration: 'Feature Film',
    language: 'Kannada',
    badge: 'Recently Added',
    landscapeArt: '$_land/sRIklkHVhxw.jpg',
    portraitArt: '$_port/uxT911n1L0g.jpg',
    trailer: '$_vid/sRIklkHVhxw.mp4',
    youtubeId: 'sRIklkHVhxw',
    views: 98,
    synopsis:
        'An award-winning Kannada emotional drama with over 21 national and international festival '
        "wins, including the Himachal Pradesh International Film Festival's Best Jury Special Mention for "
        'a regional feature. Produced by N. Sudarshan.',
    starring: ['Aakarsh Adithya', 'Sharanya Pattanashetty'],
    director: 'Jyothi Lakshmi N.',
  ),
  const Media(
    id: 'visit',
    title: 'The Visit',
    type: MediaType.movie,
    seed: 2,
    genres: ['Horror', 'Thriller', 'Survival'],
    year: 2025,
    rating: 'U/A 16+',
    duration: 'Web Film',
    landscapeArt: '$_land/2XAEUxejX-s.jpg',
    trailer: '$_vid/2XAEUxejX-s.mp4',
    youtubeId: '2XAEUxejX-s',
    views: 366,
    synopsis:
        'Five best friends plan a trip to watch the Chirbatti, paranormal ghost lights, and miss '
        'the news that a pandemic virus is turning humans into evil creatures. Now they must fight the '
        'infected to survive.',
    starring: ['Roshni Singh', 'Mukul Chauhan', 'Priya Thakur', 'Preeti Mishra', 'Abhishek Khandelwal'],
    director: 'Neha Giri',
  ),
  const Media(
    id: 'tmls',
    title: 'Teri Meri Love Story',
    type: MediaType.show,
    seed: 9,
    genres: ['Romance', 'Comedy', 'Feel-Good'],
    year: 2025,
    rating: 'U/A 7+',
    duration: '1 Season',
    original: true,
    landscapeArt: '$_land/tbxvaAG86N4.jpg',
    trailer: '$_vid/tbxvaAG86N4.mp4',
    youtubeId: 'tbxvaAG86N4',
    views: 2477,
    synopsis:
        "A young couple and an old couple each feel their own love story is unremarkable, but "
        "find the other's love story beautiful.",
    starring: ['Debashree Biswas', 'Alap Tyagi', 'Abhinav Sharma', 'Alina Khan'],
    director: 'Kunal Soni',
  ),
  const Media(
    id: 'tanned',
    title: 'Tanned Tales',
    type: MediaType.show,
    seed: 5,
    genres: ['Reality', 'Glamour', 'Competition'],
    year: 2026,
    rating: 'U/A 16+',
    duration: '1 Season',
    original: true,
    episodes: 24,
    badge: 'New Episode',
    landscapeArt: '$_land/4CDh4BDOYgc.jpg',
    portraitArt: '$_port/4_O-DqVFZps.jpg',
    youtubeId: '4CDh4BDOYgc',
    synopsis:
        '28 models. One calendar. Endless drama. Aspiring models compete across exotic locations '
        'over 24 episodes of bold challenges, photoshoots and eliminations for a spot in the exclusive '
        'Tanned Tales Calendar.',
    starring: ['28 Contestants'],
    director: 'Abhishek J Sanghavi',
  ),
  const Media(
    id: 'pisachni',
    title: 'Pisachni',
    type: MediaType.show,
    seed: 2,
    genres: ['Horror', 'Supernatural'],
    year: 2026,
    rating: 'A',
    duration: 'Coming Soon',
    original: true,
    badge: 'Coming Soon',
    landscapeArt: '$_land/0jXODrLs7E8.jpg',
    portraitArt: '$_port/0jXODrLs7E8.jpg',
    youtubeId: '0jXODrLs7E8',
    synopsis:
        'Inspired by true events: spine-chilling encounters, unexplained mysteries and terrifying '
        'legends straight from the shadows. Every whisper hides a truth, and every truth hides a demon.',
    starring: ['Unlimited Motion Pictures'],
  ),
  const Media(
    id: 'asuraa',
    title: 'Asuraa: Chapter I',
    type: MediaType.show,
    seed: 7,
    genres: ['Dark Action', 'Thriller', 'Mythic'],
    year: 2026,
    rating: 'A',
    duration: 'Coming Soon',
    original: true,
    badge: 'Coming Soon',
    landscapeArt: '$_land/6Rx8ulKCfJE.jpg',
    portraitArt: '$_port/6Rx8ulKCfJE.jpg',
    youtubeId: '6Rx8ulKCfJE',
    synopsis: 'The darkness has a new face. The battle between the divine and the damned begins here.',
    starring: ['Coming Soon'],
    director: 'Abhishek J Sanghavi',
  ),
  const Media(
    id: 'silence',
    title: 'Silence',
    type: MediaType.show,
    seed: 4,
    genres: ['Drama', 'Mystery'],
    year: 2026,
    rating: 'U/A 13+',
    duration: 'Coming Soon',
    badge: 'Coming Soon',
    landscapeArt: '$_land/G1COEr67xUY.jpg',
    portraitArt: '$_port/G1COEr67xUY.jpg',
    youtubeId: 'G1COEr67xUY',
    synopsis:
        'A new IMAXX TV series, now in production. Behind-the-scenes footage is out; the story is '
        'under wraps.',
    starring: ['Sneha Jain', 'Rishi Grover', 'Muskan Sharma', 'Aryan Prasson', 'Mamta Kanwar', 'Vivek Sharma'],
  ),
];

Media titleById(String id) => tvCatalog.firstWhere((m) => m.id == id);

/// IMAXX TV "Clips" feed: the horizontal trailers, one per title that has one.
/// (Vertical Shorts live in IMAXX MINI.)
final List<Media> tvClips = [
  for (final m in tvCatalog)
    if (m.trailer != null)
      _clip(
        m.id,
        m.trailer!.split('/').last.replaceAll('.mp4', ''),
        'Official trailer · ${m.year}',
        start: Duration(seconds: _trailerIntro[m.id] ?? 0),
      ),
];

/// Seconds of disclaimer / logo cards at the head of each trailer, skipped in Clips.
const _trailerIntro = {
  'v3': 16,
  'bba': 8,
  'prankster': 12,
  'capture': 8,
  'vanished': 12,
  'bayakegalu': 30,
  'visit': 4,
  'tmls': 4,
  'candid': 4,
};

/// IMAXX MINI: the vertical Shorts from the channel, most watched first.
final List<Media> bitesCatalog = [
  for (final (i, s) in _shorts.indexed)
    _clip(s.$1, s.$2, s.$3, genres: s.$4, duration: s.$5, rank: i + 1, portrait: true),
];

const _shorts = [
  ('candid', 'rfVmU5Txs8I', 'On the sets', ['Talk Show', 'Behind the Scenes'], '0:12'),
  ('candid', 'tb-8uyKtCj8', 'Promo 2: just confessions', ['Talk Show'], '0:41'),
  ('bba', 'DGca5KsM7d4', 'Musical trailer', ['Comedy'], '0:25'),
  ('pisachni', '0jXODrLs7E8', 'First look', ['Horror'], '0:35'),
  ('asuraa', '6Rx8ulKCfJE', 'Motion poster', ['Action', 'Drama'], '0:15'),
  ('candid', 'lExU2snGSkQ', 'Teaser', ['Talk Show'], '0:15'),
  ('v3', 'Tcpdn-k2l_s', 'Making of V3 · BTS 8', ['Drama', 'Behind the Scenes'], '1:11'),
  ('bba', 'hxEA4fByPxE', 'Humara ho nahi paara hai', ['Comedy'], '0:24'),
  ('bba', 'y2cWpmAjOMA', 'Karne ki umaar', ['Comedy'], '0:24'),
  ('tanned', 'WT3pyeQxtpI', 'Bengaluru auditions', ['Reality', 'Behind the Scenes'], '0:48'),
  ('bayakegalu', 'uxT911n1L0g', 'Meet Aakarsh Adithya', ['Drama'], '0:33'),
  ('tanned', '4CDh4BDOYgc', 'Season 1 promo', ['Reality'], '0:55'),
  ('tanned', 'kwgM9fTppog', 'Teaser', ['Reality'], '0:27'),
  ('silence', 'G1COEr67xUY', 'Behind the scenes', ['Drama', 'Behind the Scenes'], '0:59'),
];

const biteMoods = ['All', 'Drama', 'Comedy', 'Talk Show', 'Reality', 'Horror', 'Behind the Scenes'];

Media _clip(
  String titleId,
  String videoId,
  String hook, {
  List<String>? genres,
  String? duration,
  int? rank,
  bool portrait = false,
  Duration start = Duration.zero,
}) {
  final m = titleById(titleId);
  return Media(
    id: '${m.id}-clip-$videoId',
    title: m.title,
    type: portrait ? MediaType.bite : m.type,
    rank: rank,
    clipStart: start,
    seed: m.seed,
    genres: genres ?? m.genres,
    year: m.year,
    rating: m.rating,
    duration: duration ?? m.duration,
    language: m.language,
    original: m.original,
    badge: m.badge,
    seasons: m.seasons,
    episodes: m.episodes,
    landscapeArt: m.landscapeArt,
    portraitArt: portrait ? '$_port/$videoId.jpg' : m.portraitArt,
    posterHasTitle: !portrait && m.posterHasTitle,
    clip: '$_vid/$videoId.mp4',
    trailer: m.trailer,
    youtubeId: videoId,
    synopsis: m.synopsis,
    tagline: hook,
    starring: m.starring,
    director: m.director,
  );
}

/// A video from the channel shown under "Trailers & More".
class Extra {
  const Extra(this.videoId, this.label, {this.playable = false});
  final String videoId;
  final String label;

  /// True when the video itself is bundled (it is the title's `trailer`).
  final bool playable;

  String get thumb => '$_land/$videoId.jpg';
}

const Map<String, List<Extra>> extrasByTitle = {
  'v3': [
    Extra('tZ_5z5CqE48', 'Official Trailer', playable: true),
    Extra('3NetthrfGLY', 'Teaser'),
    Extra('I0EDQAyAsYs', 'Song: Forgotten Desires'),
  ],
  'bba': [Extra('YiSlv4cXQeg', 'Official Trailer', playable: true), Extra('46aWuocrN40', 'Teaser')],
  'candid': [
    Extra('HOoYrevC9NM', 'Official Trailer', playable: true),
    Extra('bSJQ7jqFgOg', 'Teaser 2'),
    Extra('CADG-YuqrEA', 'Teaser'),
  ],
  'prankster': [Extra('EpRdorJrLTQ', 'Official Trailer', playable: true), Extra('yQtwthKHiZI', 'Trailer')],
  'capture': [Extra('ueYUpAO8I2U', 'Official Trailer', playable: true)],
  'vanished': [Extra('kro9dN9lcm8', 'Teaser', playable: true)],
  'bayakegalu': [Extra('sRIklkHVhxw', 'Teaser', playable: true)],
  'visit': [Extra('2XAEUxejX-s', 'Official Trailer', playable: true)],
  'tmls': [Extra('tbxvaAG86N4', 'Official Trailer', playable: true)],
  'tanned': [Extra('4CDh4BDOYgc', 'Season 1 Promo')],
  'pisachni': [Extra('0jXODrLs7E8', 'First Look')],
  'asuraa': [Extra('6Rx8ulKCfJE', 'Motion Poster')],
  'silence': [Extra('G1COEr67xUY', 'Behind the Scenes')],
};
