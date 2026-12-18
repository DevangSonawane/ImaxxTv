/* Catalogue API client (CATALOGUE_API.md) for the web TV app. Plain ES5 + XHR so
   Tizen 3 / webOS 3 browsers run it.

   The app starts on the bundled catalogue (media/catalog.js). Api.loadHome() asks
   the API; once it has published titles, the API data is written into the same
   window.IMAXX_CATALOG object (same shape) and Api.live becomes true, so views.js
   draws either source unchanged.

   No sign-in on the web TV app yet, so only the logged-out calls are used
   (general catalogue: home, title, episodes, similar, trailer, search). */
(function () {
  'use strict';

  var BASE = window.IMAXX_API_BASE || 'https://imaxx-api-746079734000.asia-south1.run.app/api/v1';
  var C = window.IMAXX_CATALOG;

  var RATINGS = { U: 'U', UA7: 'U/A 7+', UA13: 'U/A 13+', UA16: 'U/A 16+', A: 'A' };
  var PALETTES = [
    { a: '#3A1C0E', b: '#0E0806', glow: '#FFA642' }, { a: '#0D2640', b: '#05090F', glow: '#4FB3FF' },
    { a: '#3B0E1E', b: '#0D0408', glow: '#FF4D6D' }, { a: '#14321F', b: '#040A06', glow: '#6BE39A' },
    { a: '#2B1846', b: '#08050F', glow: '#B98CFF' }, { a: '#3D3108', b: '#0C0A02', glow: '#F2C14E' }
  ];

  function hash(s) {
    var h = 0;
    for (var i = 0; i < s.length; i++) h = (h * 31 + s.charCodeAt(i)) | 0;
    return Math.abs(h);
  }

  function qs(o) {
    var out = [];
    for (var k in o) if (o.hasOwnProperty(k) && o[k] != null && o[k] !== '') out.push(encodeURIComponent(k) + '=' + encodeURIComponent(o[k]));
    return out.length ? '?' + out.join('&') : '';
  }

  /* GET path → cb(err, data). err = { code, message, status }. */
  function get(path, cb) {
    var x = new XMLHttpRequest();
    var done = false;
    function finish(err, data) { if (!done) { done = true; cb(err, data); } }
    x.open('GET', BASE + path, true);
    x.setRequestHeader('Accept', 'application/json');
    x.timeout = 15000;
    x.onload = function () {
      var json = null;
      try { json = JSON.parse(x.responseText); } catch (e) { /* not JSON */ }
      if (json && json.success === true) return finish(null, json.data);
      var e = (json && json.error) || {};
      finish({ code: e.code || 'INTERNAL_ERROR', message: e.message || 'Something went wrong.', status: x.status, details: e.details });
    };
    x.onerror = function () { finish({ code: 'NETWORK_ERROR', message: 'Could not reach IMAXX TV.', status: 0 }); };
    x.ontimeout = function () { finish({ code: 'NETWORK_ERROR', message: 'The server took too long to respond.', status: 0 }); };
    x.send();
  }

  function runtime(sec) {
    var h = Math.floor(sec / 3600), m = Math.floor((sec % 3600) / 60);
    return h ? h + 'h ' + m + 'm' : m + 'm';
  }

  /* API title card → the catalogue's title shape. */
  function fromCard(c) {
    var t = C.titles[c.id] || {};
    t.id = c.id;
    t.slug = c.slug || c.id;
    t.fromApi = true;
    t.title = c.title || '';
    t.type = c.type === 'series' ? 'show' : 'movie';
    t.year = c.releaseYear || '';
    t.rating = RATINGS[c.ageRating] || '';
    t.duration = t.duration || '';
    t.language = t.language || '';
    t.genres = t.genres || [];
    t.synopsis = t.synopsis || c.shortSynopsis || '';
    t.starring = t.starring || [];
    t.director = t.director || null;
    t.original = false;
    t.landscapeArt = c.imageUrl || c.thumbnailUrl || c.bannerUrl || null;
    t.portraitArt = c.posterUrl || null;
    t.bannerArt = c.imageUrl || c.bannerUrl || null;
    t.posterHasTitle = false;
    t.progress = c.resume ? (c.resume.progressPercent || 0) / 100 : 0;
    t.rank = c.rank || null;
    t.trailer = null;
    t.palette = t.palette || PALETTES[hash(c.id) % PALETTES.length];
    C.titles[c.id] = t;
    return t;
  }

  function railStyle(row) {
    if (row.type === 'continue_watching') return 'continue';
    if (row.type === 'top10' || row.cardStyle === 'numbered') return 'top10';
    if (row.cardStyle === 'landscape') return 'wide';
    return 'poster';
  }

  function apply(hero, rails) {
    C.hero = hero;
    C.rails = rails;
    Api.live = true;
  }

  /* GET /home?platform=tv → cb(true) when the API catalogue replaced the bundled one. */
  function loadHome(cb) {
    get('/home' + qs({ page: 'home', platform: 'tv' }), function (err, data) {
      if (err) return cb(false);
      var rows = data.rows || [];
      if (rows.length) {
        var hero = [], rails = [];
        rows.forEach(function (r) {
          var ids = (r.items || []).map(function (c) { return fromCard(c).id; });
          if (!ids.length) return;
          if (r.type === 'hero_banner') hero = hero.concat(ids);
          else rails.push({ id: r.id, title: r.title || '', style: railStyle(r), items: ids });
        });
        if (!hero.length && rails.length) hero = rails[0].items.slice(0, 5);
        apply(hero, rails);
        return cb(true);
      }
      // No home rows yet: newest published titles, if any.
      get('/browse' + qs({ limit: 24 }), function (err2, b) {
        if (err2 || !b.items || !b.items.length) return cb(false);
        var ids = b.items.map(function (c) { return fromCard(c).id; });
        apply(ids.slice(0, 5), [{ id: 'newest', title: 'New on IMAXX', style: 'poster', items: ids }]);
        cb(true);
      });
    });
  }

  /* GET /titles/{slug}, then episodes of the first season for series. cb(err, t). */
  function loadTitle(t, cb) {
    get('/titles/' + encodeURIComponent(t.slug || t.id), function (err, d) {
      if (err) return cb(err, t);
      fromCard(d);
      t.synopsis = d.synopsis || d.shortSynopsis || '';
      t.genres = (d.genres || []).map(function (g) { return g.name; });
      t.starring = (d.cast || []).map(function (c) { return c.name; });
      var directors = (d.crew || []).filter(function (c) { return c.role === 'director'; }).map(function (c) { return c.name; });
      t.director = directors.length ? directors.join(', ') : null;
      t.language = d.originalLanguage ? d.originalLanguage.name : '';
      t.hasTrailer = !!d.hasTrailer;
      t.seasonList = d.seasons || [];
      t.duration = t.type === 'show'
        ? (t.seasonList.length ? t.seasonList.length + (t.seasonList.length === 1 ? ' Season' : ' Seasons') : '')
        : (d.durationSeconds ? runtime(d.durationSeconds) : '');
      if (d.bannerUrl) t.landscapeArt = t.bannerArt = d.bannerUrl;
      if (t.type !== 'show' || !t.seasonList.length) return cb(null, t);
      var n = t.seasonList[0].seasonNumber;
      get('/titles/' + encodeURIComponent(t.slug) + '/seasons/' + n + '/episodes', function (e2, s) {
        t.episodeList = e2 ? [] : (s.episodes || []);
        cb(null, t);
      });
    });
  }

  /* GET /titles/{id}/similar → cb(list of titles). */
  function similar(t, cb) {
    get('/titles/' + encodeURIComponent(t.id) + '/similar', function (err, d) {
      var list = err ? [] : (d && d.items) || d || [];
      cb(list.map(fromCard));
    });
  }

  /* GET /titles/{id}/trailer → cb(err, hlsUrl). Signed for 4 h: fetched fresh on each play. */
  function trailer(t, cb) {
    get('/titles/' + encodeURIComponent(t.id) + '/trailer', function (err, d) {
      cb(err, d && d.hlsUrl);
    });
  }

  /* GET /search (2–100 chars) → cb(err, titles). */
  function search(q, cb) {
    q = q.trim();
    if (q.length < 2) return cb(null, []);
    get('/search' + qs({ q: q.slice(0, 100), limit: 40 }), function (err, d) {
      cb(err, err ? [] : (d.items || []).map(fromCard));
    });
  }

  window.Api = {
    live: false,
    loadHome: loadHome,
    loadTitle: loadTitle,
    similar: similar,
    trailer: trailer,
    search: search
  };
})();
