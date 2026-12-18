/* Views: build the HTML for each page from the catalogue (bundled, or the
   Catalogue API once it has titles — see api.js). Mirrors lib/ui/tv/screens/*. */
(function () {
  'use strict';

  var C = window.IMAXX_CATALOG;
  var MEDIA = 'media/';

  function esc(s) {
    return String(s == null ? '' : s).replace(/[&<>"']/g, function (c) {
      return { '&': '&amp;', '<': '&lt;', '>': '&gt;', '"': '&quot;', "'": '&#39;' }[c];
    });
  }
  function title(id) { return C.titles[id]; }
  function art(t, portrait) {
    var p = portrait ? (t.portraitArt || t.landscapeArt) : (t.bannerArt || t.landscapeArt || t.portraitArt);
    if (!p) return null;
    return /^https?:/.test(p) ? p : MEDIA + p;
  }
  function bg(t, portrait) {
    var a = art(t, portrait);
    var grad = 'linear-gradient(135deg,' + t.palette.a + ',' + t.palette.b + ')';
    return 'background-image:' + (a ? 'url(\'' + a + '\'),' : '') + grad;
  }

  function card(t, style) {
    var portrait = style !== 'wide';
    var showTitle = !(portrait && t.posterHasTitle && t.portraitArt);
    var progress = style === 'wide' && t.progress > 0
      ? '<div class="progress"><i style="width:' + Math.round(t.progress * 100) + '%"></i></div>' : '';
    return '<div class="card focusable ' + (style === 'top10' ? 'poster' : style) + '" data-id="' + esc(t.id) + '" data-action="open">' +
      '<div class="img" style="' + bg(t, portrait) + '">' +
      (showTitle ? '<div class="title">' + esc(t.title) + '</div>' : '') + progress +
      '</div></div>';
  }

  function rail(r) {
    var items = r.items.map(title).filter(Boolean);
    if (!items.length) return '';
    var html = items.map(function (t, i) {
      var c = card(t, r.style === 'continue' ? 'wide' : r.style);
      return r.style === 'top10' ? '<div class="rank">' + (t.rank || i + 1) + '</div>' + c : c;
    }).join('');
    return '<section class="rail"><h2>' + esc(r.title) + '</h2>' +
      '<div class="track-wrap"><div class="track">' + html + '</div></div></section>';
  }

  function join(parts) { return parts.filter(function (p) { return p; }).map(esc).join('&nbsp;&nbsp;&nbsp;'); }
  function metaLine(t) { return join([t.year, t.rating, t.duration, (t.genres || []).slice(0, 3).join(' · ')]); }
  function canPlay(t) { return !!(t.trailer || t.fromApi); }

  function heroInfo(t) {
    return (t.original ? '<div class="kicker">IMAXX ORIGINAL</div>' : '') +
      '<div class="display">' + esc(t.title) + '</div>' +
      '<div class="meta">' + metaLine(t) + '</div>' +
      '<div class="body">' + esc(t.synopsis) + '</div>' +
      '<div class="buttons">' +
      (canPlay(t) ? '<div class="btn focusable" data-action="play" data-id="' + esc(t.id) + '"><span class="icon">▶</span>' + (t.fromApi ? 'Play' : 'Play Trailer') + '</div>' : '') +
      '<div class="btn focusable" data-action="open" data-id="' + esc(t.id) + '"><span class="icon">ⓘ</span>More Info</div>' +
      '</div>';
  }

  function home() {
    var hero = title(C.hero[0]);
    return '<div class="scroller">' +
      '<div class="hero"><div class="inner" id="hero-info">' + heroInfo(hero) + '</div></div>' +
      C.rails.map(rail).join('') +
      '</div>';
  }

  function episodesRail(t) {
    var eps = t.episodeList || [];
    if (!eps.length) return '';
    var html = eps.map(function (e) {
      var img = e.thumbnailUrl || art(t, false);
      return '<div class="card focusable wide" data-id="' + esc(t.id) + '" data-action="play" data-episode="' + esc(e.id) + '">' +
        '<div class="img" style="background-image:' + (img ? 'url(\'' + img + '\'),' : '') +
        'linear-gradient(135deg,' + t.palette.a + ',' + t.palette.b + ')">' +
        '<div class="title">' + esc(e.episodeNumber + '. ' + e.title) + (e.isFree ? ' · FREE' : '') + '</div>' +
        (e.progress ? '<div class="progress"><i style="width:' + Math.round((e.progress.completed ? 1 : e.progress.positionSeconds / (e.progress.durationSeconds || 1)) * 100) + '%"></i></div>' : '') +
        '</div></div>';
    }).join('');
    return '<section class="rail"><h2>Episodes</h2><div class="track-wrap"><div class="track">' + html + '</div></div></section>';
  }

  function details(id) {
    var t = title(id);
    var more;
    if (t.fromApi) more = t.similarList || [];
    else {
      more = Object.keys(C.titles).map(title).filter(function (x) {
        return !x.fromApi && x.id !== t.id && x.genres.some(function (g) { return t.genres.indexOf(g) >= 0; });
      });
      if (!more.length) more = Object.keys(C.titles).map(title).filter(function (x) { return !x.fromApi && x.id !== t.id; });
    }
    var people = [];
    if (t.starring && t.starring.length) people.push('Starring: ' + esc(t.starring.join(', ')));
    if (t.director) people.push('Director: ' + esc(t.director));
    return '<div class="scroller"><div class="details"><div class="inner">' +
      (t.original ? '<div class="kicker">IMAXX ORIGINAL</div>' : '') +
      '<div class="display">' + esc(t.title) + '</div>' +
      '<div class="meta">' + join([t.year, t.rating, t.duration, t.language]) + '</div>' +
      '<div class="caption">' + esc((t.genres || []).join(' · ')) + '</div>' +
      (t.error ? '<div class="caption" style="color:#ff5a5a">' + esc(t.error) + '</div>' : '') +
      '<div class="body" style="-webkit-line-clamp:5">' + esc(t.synopsis) + '</div>' +
      '<div class="caption">' + people.join('<br>') + '</div>' +
      '<div class="buttons">' +
      (canPlay(t) ? '<div class="btn focusable" data-action="play" data-id="' + esc(t.id) + '"><span class="icon">▶</span>' + (t.fromApi ? 'Play' : (t.progress > 0 ? 'Resume' : 'Play Trailer')) + '</div>' : '') +
      (t.fromApi && t.hasTrailer ? '<div class="btn focusable" data-action="trailer" data-id="' + esc(t.id) + '"><span class="icon">🎬</span>Trailer</div>' : '') +
      '<div class="btn focusable" data-action="mylist" data-id="' + esc(t.id) + '"><span class="icon">＋</span>My List</div>' +
      '</div></div></div>' +
      '<div style="height:120px"></div>' +
      episodesRail(t) +
      rail({ title: 'More Like This', style: 'poster', items: more.map(function (x) { return x.id; }) }) +
      '</div>';
  }

  var KEYS = 'ABCDEFGHIJKLMNOPQRSTUVWXYZ1234567890'.split('');

  /* [list]: API results; without it the bundled catalogue is filtered here. */
  function searchResults(q, list) {
    q = q.trim().toLowerCase();
    if (list) {
      if (!list.length) return q ? '<div class="empty-msg">No titles match "' + esc(q) + '".</div>' : '';
      return list.map(function (t) { return card(t, 'poster'); }).join('');
    }
    list = Object.keys(C.titles).map(title).filter(function (t) {
      if (t.fromApi) return false;
      if (!q) return true;
      return t.title.toLowerCase().indexOf(q) >= 0 ||
        t.genres.some(function (g) { return g.toLowerCase().indexOf(q) >= 0; }) ||
        t.starring.some(function (s) { return s.toLowerCase().indexOf(q) >= 0; });
    });
    if (!list.length) return '<div class="empty-msg">No titles match "' + esc(q) + '".</div>';
    return list.map(function (t) { return card(t, 'poster'); }).join('');
  }

  function search(q) {
    return '<div class="search"><div class="kb">' +
      '<div class="query' + (q ? '' : ' empty') + '" id="query">' + (q ? esc(q) : 'Search titles, genres, cast') + '</div>' +
      '<div class="keys">' + KEYS.map(function (k) { return '<div class="key focusable" data-action="type" data-key="' + k + '">' + k + '</div>'; }).join('') + '</div>' +
      '<div class="keys">' +
      '<div class="key wide focusable" data-action="type" data-key=" ">Space</div>' +
      '<div class="key mid focusable" data-action="backspace">⌫</div>' +
      '<div class="key small focusable" data-action="clear">Clear</div>' +
      '</div></div>' +
      '<div class="results-page"><div class="scroller" id="results">' + searchResults(q) + '</div></div></div>';
  }

  function myList() {
    if (window.Api && Api.live) {
      // TODO(api): /me/watchlist, /me/continue-watching, /me/history need sign-in on the TV (code login).
      return '<div class="scroller"><div class="vrow" style="padding:40px 96px 0"><div class="display" style="font-size:40px">My Space</div>' +
        '<div class="body" style="margin-top:24px">Sign in to see your list and continue watching.</div></div></div>';
    }
    var all = Object.keys(C.titles).map(title).filter(function (t) { return !t.fromApi; });
    return '<div class="scroller"><div class="vrow" style="padding:40px 96px 0"><div class="display" style="font-size:40px">My Space</div></div>' +
      rail({ title: 'Continue Watching', style: 'continue', items: all.filter(function (t) { return t.progress > 0; }).map(function (t) { return t.id; }) }) +
      rail({ title: 'My List', style: 'poster', items: all.filter(function (t) { return t.original; }).map(function (t) { return t.id; }) }) +
      '</div>';
  }

  // TODO(api): POST /auth/tv/code + poll GET /auth/tv/code/{code}; phone approves via /auth/tv/approve.
  function account() {
    var alphabet = 'ABCDEFGHJKLMNPQRSTUVWXYZ23456789';
    var code = '';
    for (var i = 0; i < 6; i++) code += alphabet.charAt(Math.floor(Math.random() * alphabet.length));
    return '<div class="signin"><div class="steps">' +
      '<div class="display" style="font-size:56px">Sign in with your phone</div>' +
      '<div class="step" style="margin-top:32px">1.&nbsp; Open the IMAXX app on your phone</div>' +
      '<div class="step">2.&nbsp; Go to Account → Sign in on TV</div>' +
      '<div class="step">3.&nbsp; Enter this code</div>' +
      '<div class="code">' + code.split('').map(function (c) { return '<span>' + c + '</span>'; }).join('') + '</div>' +
      '<div class="caption" style="margin-top:32px">Placeholder code — waiting for the TV sign-in API.</div>' +
      '</div><img class="logo" src="media/brand/logo.png" alt=""></div>';
  }

  window.Views = {
    title: title,
    art: art,
    heroInfo: heroInfo,
    home: home,
    details: details,
    search: search,
    searchResults: searchResults,
    myList: myList,
    account: account
  };
})();
