/* Catalogue API client (CATALOGUE_API.md) for the web TV app. Plain ES5 + XHR so
   Tizen 3 / webOS 3 browsers run it.

   The app starts on the bundled catalogue (media/catalog.js). Api.loadHome() asks
   the API; once it has published titles, the API data is written into the same
   window.IMAXX_CATALOG object (same shape) and Api.live becomes true, so views.js
   draws either source unchanged.

   Browsing works signed out. Signing in (device code, approved on the phone) and picking
   a profile adds playback, my list, continue watching, history and the age limit. */
(function () {
  'use strict';

  var VERSION = '1.0.0'; // sent with every sign-in and to /app/config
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

  /* ---- session: tokens + this TV's id, kept in localStorage ---- */

  var KEY = 'imaxx.session';
  var memory = null; // used when the TV blocks localStorage
  var S = load(); // { deviceId, accessToken, refreshToken, user, profile }

  function load() {
    try { return JSON.parse(window.localStorage.getItem(KEY)) || {}; } catch (e) { return memory || {}; }
  }
  function store() {
    memory = S;
    try { window.localStorage.setItem(KEY, JSON.stringify(S)); } catch (e) { /* kept in memory */ }
  }
  function signedOut() {
    S = { deviceId: S.deviceId };
    if (window.Api) Api.plan = null;
    store();
  }

  var NAMES = { tizen: 'Samsung TV', webos: 'LG TV', vidaa: 'VIDAA TV' };
  // The API only takes TV platforms: a desktop browser (testing) counts as VIDAA.
  function platform() { return NAMES[window.Platform.name] ? window.Platform.name : 'vidaa'; }
  function device() {
    if (!S.deviceId) {
      S.deviceId = 'xxxxxxxx-xxxx-4xxx-8xxx-xxxxxxxxxxxx'.replace(/x/g, function () {
        return Math.floor(Math.random() * 16).toString(16);
      });
      store();
    }
    var p = platform();
    return { deviceId: S.deviceId, platform: p, deviceName: NAMES[p], appVersion: VERSION };
  }

  /* ---- requests: cb(err, data), err = { code, message, status, details } ---- */

  function send(method, path, body, cb) {
    var x = new XMLHttpRequest();
    var done = false;
    function finish(err, data) { if (!done) { done = true; cb(err, data); } }
    x.open(method, BASE + path, true);
    x.setRequestHeader('Accept', 'application/json');
    if (body) x.setRequestHeader('Content-Type', 'application/json');
    if (S.accessToken) x.setRequestHeader('Authorization', 'Bearer ' + S.accessToken);
    if (S.accessToken && S.profile) x.setRequestHeader('X-Profile-Id', S.profile.id);
    x.timeout = 15000;
    x.onload = function () {
      var json = null;
      try { json = JSON.parse(x.responseText); } catch (e) { /* not JSON */ }
      if (json && json.success === true) return finish(null, json.data);
      var e = (json && json.error) || {};
      if (e.code === 'MAINTENANCE' && Api.onMaintenance) Api.onMaintenance(e.message);
      finish({ code: e.code || 'INTERNAL_ERROR', message: e.message || 'Something went wrong.', status: x.status, details: e.details });
    };
    x.onerror = function () { finish({ code: 'NETWORK_ERROR', message: 'Could not reach IMAXX TV.', status: 0 }); };
    x.ontimeout = function () { finish({ code: 'NETWORK_ERROR', message: 'The server took too long to respond.', status: 0 }); };
    x.send(body ? JSON.stringify(body) : null);
  }

  var DEAD = ['UNAUTHORIZED', 'INVALID_TOKEN', 'SESSION_REVOKED', 'REFRESH_TOKEN_EXPIRED', 'INVALID_REFRESH_TOKEN'];
  var waiting = null; // callbacks sharing one refresh: refresh tokens are single-use

  function refresh(cb) {
    if (waiting) { waiting.push(cb); return; }
    waiting = [cb];
    send('POST', '/auth/refresh', { refreshToken: S.refreshToken }, function (err, d) {
      if (!err) { S.accessToken = d.accessToken; S.refreshToken = d.refreshToken || S.refreshToken; store(); }
      var all = waiting;
      waiting = null;
      all.forEach(function (fn) { fn(err); });
    });
  }

  /* send() plus: refresh once on TOKEN_EXPIRED, and tell the app when the sign-in is
     gone or blocked (Api.onSignedOut) or the profile needs its PIN again (Api.onLocked). */
  function request(method, path, body, cb) {
    var token = S.accessToken;
    function dead(err) {
      if (token && S.accessToken) {
        signedOut();
        Api.reason = err.code === 'ACCOUNT_BLOCKED' ? 'This account is blocked. Please contact support.' : 'You were signed out. Please sign in again.';
        if (Api.onSignedOut) Api.onSignedOut(Api.reason);
      }
      cb(err);
    }
    send(method, path, body, function (err, d) {
      if (!err) return cb(null, d);
      if (token && err.status === 401 && err.code === 'TOKEN_EXPIRED') {
        refresh(function (e2) {
          if (e2) return e2.status === 0 || e2.status === 429 || e2.status >= 500 ? cb(e2) : dead(e2);
          send(method, path, body, cb);
        });
        return;
      }
      if (token && err.status === 401 && DEAD.indexOf(err.code) >= 0) return dead(err);
      if (token && err.code === 'ACCOUNT_BLOCKED') return dead(err);
      if (err.code === 'PROFILE_LOCKED' && Api.onLocked && path.indexOf('/profiles') !== 0) Api.onLocked();
      cb(err);
    });
  }

  function get(path, cb) { request('GET', path, null, cb); }

  /* ---- TV sign-in (device code) + profiles ---- */

  var signTimer = null, signRun = 0;

  /* on({ userCode, url }) with each new code, on({ error }), then on({ approved: true }). */
  function startSignIn(on) {
    stopSignIn();
    var run = signRun;
    send('POST', '/auth/device/code', { device: device() }, function (err, c) {
      if (run !== signRun) return;
      if (err) return on({ error: err.message });
      on({ userCode: c.userCode, url: publicUrl(c.verificationUrl), qr: publicUrl(c.verificationUrlComplete) });
      var until = new Date().getTime() + (c.expiresIn || 600) * 1000;
      var every = (c.interval || 5) * 1000;
      function next(ms) { signTimer = setTimeout(poll, ms); }
      function poll() {
        if (new Date().getTime() > until) return startSignIn(on);
        send('POST', '/auth/device/token', { deviceCode: c.deviceCode }, function (e2, d) {
          if (run !== signRun) return;
          if (e2) {
            if (e2.status === 429) return next((e2.details && e2.details.retryAfter * 1000) || every * 2);
            if (e2.status === 0 || e2.status >= 500) return next(every);
            return on({ error: e2.message });
          }
          if (d.status === 'expired') return startSignIn(on);
          if (d.status !== 'approved') return next(every);
          approved(d, on);
        });
      }
      next(every);
    });
  }
  /* Null while the backend still points its activate page at localhost. */
  function publicUrl(url) { return !url || /\/\/(localhost|127\.0\.0\.1)/.test(url) ? null : url; }

  function stopSignIn() { signRun++; clearTimeout(signTimer); }

  function approved(d, on) {
    // The tokens sit next to `status`, or in a nested object.
    var t = d;
    if (!t.accessToken) for (var k in d) if (d[k] && d[k].accessToken) t = d[k];
    if (!t.accessToken) return on({ error: 'Sign-in failed. Please try again.' });
    S.accessToken = t.accessToken;
    S.refreshToken = t.refreshToken;
    S.user = t.user || d.user || null;
    S.profile = null;
    Api.reason = null;
    store();
    if (S.user) return on({ approved: true });
    get('/me', function (err, u) { if (!err) { S.user = u; store(); } on({ approved: true }); });
  }

  function profiles(cb) { get('/profiles', function (err, d) { cb(err, err ? [] : d.profiles || []); }); }
  function unlock(id, pin, cb) { request('POST', '/profiles/' + encodeURIComponent(id) + '/verify-pin', { pin: pin }, cb); }
  /* Opens a profile (PROFILE_LOCKED if it needs the PIN first); every call then carries its id. */
  function selectProfile(id, cb) {
    get('/profiles/' + encodeURIComponent(id), function (err, p) {
      if (!err) { S.profile = { id: p.id, name: p.name }; store(); }
      cb(err);
    });
  }
  function signOut(cb) { request('POST', '/auth/logout', null, function () { signedOut(); cb(); }); }

  /* ---- my space ---- */

  function cards(path, cb) {
    get(path, function (err, d) { cb(err ? [] : ((d && d.items) || d || []).map(fromCard)); });
  }
  /* cb({ resume, list, history }) */
  function mySpace(cb) {
    var out = {}, left = 3;
    function part(key) { return function (list) { out[key] = list; if (!--left) cb(out); }; }
    cards('/me/continue-watching?limit=20', part('resume'));
    cards('/me/watchlist?limit=40', part('list'));
    cards('/me/history?limit=40', part('history'));
  }
  function toggleList(t, cb) {
    request(t.inList ? 'DELETE' : 'PUT', '/me/watchlist/' + encodeURIComponent(t.id), null, function (err, d) {
      if (!err) t.inList = !!d.inWatchlist;
      cb(err, t.inList);
    });
  }

  /* ---- plans (PAYMENTS_API_v2.md) and paying on the phone (TV_QR_PAYMENTS_API.md) ---- */

  /* GET /me/entitlements → cb(err, { subscription, upcoming, rentals, purchases }). */
  function entitlements(cb) {
    get('/me/entitlements', function (err, d) {
      if (!err) Api.plan = d || {};
      cb(err, d || {});
    });
  }
  /* Changes when anything was bought, changed, extended or ended. */
  function fingerprint(e) {
    var s = e.subscription || {}, u = e.upcoming || {};
    function id(x) { return x && x.id; }
    return JSON.stringify([id(s.plan), s.endsAt, id(u.plan), (e.rentals || []).concat(e.purchases || []).map(function (r) {
      return [id(r.title), r.expiresAt];
    })]);
  }

  var payTimer = null, payRun = 0, payCode = null;
  var RENEW_MS = 30000; // an unscanned code this close to its end is replaced

  /* Shows a code for [order] = { kind, titleId?, planId?, couponCode? } and polls it until the
     phone has paid. on({ code, url, page, item, status }) with each change, on({ error }), and
     last on({ status: 'paid' }), once the entitlements are fresh. A code that runs out is replaced. */
  function startPay(order, on) {
    stopPay();
    var run = payRun, cur = null, status = 'pending', until = 0;
    function changed(done) {
      on({ code: cur.code, url: publicUrl(cur.payUrlComplete), page: pageName(cur.payUrl), item: cur.item || {}, status: status, done: !!done });
    }
    function next() { payTimer = setTimeout(poll, (cur.interval || 3) * 1000); }
    function create() {
      request('POST', '/checkout/qr', order, function (err, c) {
        if (run !== payRun) { if (!err) cancelPay(c.code); return; } // left meanwhile
        if (err) {
          if (cur) next(); else on({ error: err.message }); // the code on screen still works
          return;
        }
        if (cur) cancelPay(cur.code);
        cur = c;
        payCode = c.code;
        status = 'pending';
        until = new Date().getTime() + (c.expiresIn || 900) * 1000;
        changed();
        next();
      });
    }
    function poll() {
      get('/checkout/qr/' + encodeURIComponent(cur.code), function (err, d) {
        if (run !== payRun) return;
        if (err && (err.status === 0 || err.status === 429 || err.status >= 500)) return next();
        if (err && err.code !== 'PAY_CODE_INVALID') return on({ error: err.message });
        var now = err ? 'expired' : d.status;
        if (now === 'expired') { cur = payCode = null; return create(); }
        if (now !== status) { status = now; changed(); }
        if (now === 'paid') {
          payCode = null;
          entitlements(function () { if (run === payRun) changed(true); });
          return;
        }
        // Checked a moment ago, so nobody is on the page of the code that goes.
        if (now === 'pending' && new Date().getTime() > until - RENEW_MS) return create();
        next();
      });
    }
    create();
  }
  /* Stops polling, and cancels a code that wasn't paid. */
  function stopPay() {
    payRun++;
    clearTimeout(payTimer);
    if (payCode && S.accessToken) cancelPay(payCode);
    payCode = null;
  }
  function cancelPay(code) { request('DELETE', '/checkout/qr/' + encodeURIComponent(code), null, nothing); }
  /* "imaxxtv.in/pay", or null while the backend has no public page. */
  function pageName(url) { url = publicUrl(url); return url && url.replace(/^https?:\/\/(www\.)?/, ''); }

  /* What OK on a plan does for this account: the order to pay for, or { note } when there is
     nothing to buy. Without [plan], the plan is chosen on the phone. */
  function planOrder(plan) {
    var e = Api.plan || {}, s = e.subscription, order = { kind: 'subscription' };
    if (s) {
      var mine = s.source === 'razorpay' || s.source === 'trial', same = plan && s.plan && s.plan.id === plan.id;
      if (!mine) return { note: 'Your plan was given by support. Contact support to change it.' };
      if (same && (s.autoRenew || e.upcoming)) return { note: 'You\'re already on this plan.' };
      if (!same && e.upcoming) return { note: 'A plan change is already scheduled.' };
      if (!same) order.kind = 'change';
    }
    if (plan) order.planId = plan.id;
    return order;
  }

  /* ---- playback ---- */

  /* GET …/play → cb(err, source) for Player.open. [ep] = { id, label } for series; without
     one a series plays the episode to resume, else its first. source null = nothing to play. */
  function play(t, ep, cb) {
    if (t.type === 'show' && !ep) {
      loadTitle(t, function (err) {
        if (err) return cb(err);
        var r = t.resume, first = (t.episodeList || [])[0];
        if (r && r.episodeId) ep = { id: r.episodeId, label: epLabel(r.seasonNumber, r.episodeNumber) };
        else if (first) ep = { id: first.id, label: epLabel(t.season, first.episodeNumber) };
        if (!ep) return cb(null, null);
        play(t, ep, cb);
      });
      return;
    }
    var path = ep ? '/episodes/' + encodeURIComponent(ep.id) : '/titles/' + encodeURIComponent(t.id);
    get(path + '/play', function (err, d) {
      if (err) return cb(err);
      var s = d.stream || d;
      var next = d.nextEpisode, marks = d.markers || {};
      var at = d.resume ? d.resume.positionSeconds : d.resumePositionSeconds;
      cb(null, {
        title: t.title + (ep ? ' · ' + ep.label : ''),
        src: s.hlsUrl,
        startAt: at || 0,
        titleId: t.id,
        episodeId: ep ? ep.id : null,
        sessionId: d.sessionId || (d.session && d.session.id) || s.sessionId || null,
        subtitles: (d.subtitles || s.subtitles || []).filter(function (x) { return x.url; }),
        reload: function (again) { play(t, ep, again); },
        ref: t,
        episode: ep || null,
        beatSeconds: d.heartbeatIntervalSeconds || 60,
        introStart: marks.introStartSeconds || 0,
        introEnd: marks.introEndSeconds || 0,
        creditsStart: marks.creditsStartSeconds || 0,
        nextEpisode: next ? { id: next.id, label: epLabel(next.seasonNumber, next.episodeNumber) } : null,
        next: next ? function (cb2) { play(t, { id: next.id, label: epLabel(next.seasonNumber, next.episodeNumber) }, cb2); } : null
      });
    });
  }

  function epLabel(s, e) { return 'S' + s + ' E' + e; }
  function nothing() { /* the next beat tries again */ }

  /* Every ~15 s while playing, and on pause, seek and exit. */
  function saveProgress(src, position, duration, cb) {
    if (!src.titleId || !S.profile || !(duration > 0)) return cb && cb();
    var body = { titleId: src.titleId, positionSeconds: Math.floor(position), durationSeconds: Math.floor(duration) };
    if (src.episodeId) body.episodeId = src.episodeId;
    request('PUT', '/me/progress', body, cb || nothing);
  }
  function sessionPath(src) { return '/playback/sessions/' + encodeURIComponent(src.sessionId); }
  /* 410 SESSION_ENDED reaches [cb]: play again. */
  function heartbeat(src, cb) { if (src.sessionId) request('POST', sessionPath(src) + '/heartbeat', null, cb || nothing); }
  function endSession(src) { if (src && src.sessionId) request('DELETE', sessionPath(src), null, nothing); }

  /* A WebVTT file → cb([{ from, to, text }]). Drawn by player.js: old TV browsers are
     unreliable with cross-origin <track> files. */
  function subtitles(url, cb) {
    var x = new XMLHttpRequest();
    x.open('GET', url, true);
    x.onload = function () { cb(x.status === 200 ? parseVtt(x.responseText) : []); };
    x.onerror = function () { cb([]); };
    x.send();
  }
  function seconds(s) {
    return s.trim().replace(',', '.').split(':').reduce(function (a, p) { return a * 60 + parseFloat(p); }, 0);
  }
  function parseVtt(text) {
    var cues = [];
    text.replace(/\r\n?/g, '\n').split(/\n\n+/).forEach(function (block) {
      var lines = block.split('\n');
      for (var i = 0; i < lines.length; i++) {
        var m = /^\s*([\d:.,]+)\s*-->\s*([\d:.,]+)/.exec(lines[i]);
        if (!m) continue;
        cues.push({ from: seconds(m[1]), to: seconds(m[2]), text: lines.slice(i + 1).join('\n').replace(/<[^>]+>/g, '').trim() });
        break;
      }
    });
    return cues;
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
    t.resume = c.resume || null;
    t.comingSoon = !!c.isComingSoon || (c.publishAt ? new Date(c.publishAt).getTime() > new Date().getTime() : false);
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
          else rails.push({ id: r.id, title: r.title || '', subtitle: r.subtitle || '', style: railStyle(r), items: ids });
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
      t.categories = d.categories || [];
      t.people = (d.cast || []).concat(d.crew || []).filter(function (c, i, all) {
        return c.personId && all.map(function (x) { return x.personId; }).indexOf(c.personId) === i;
      });
      t.score = d.rating || null;
      t.myReview = (d.viewer && d.viewer.myReview) || null;
      t.starring = (d.cast || []).map(function (c) { return c.name; });
      var directors = (d.crew || []).filter(function (c) { return c.role === 'director'; }).map(function (c) { return c.name; });
      t.director = directors.length ? directors.join(', ') : null;
      t.language = d.originalLanguage ? d.originalLanguage.name : '';
      t.hasTrailer = !!d.hasTrailer;
      if (d.viewer) {
        t.inList = !!d.viewer.inWatchlist;
        t.resume = d.viewer.resume || null;
      }
      t.seasonList = d.seasons || [];
      t.duration = t.type === 'show'
        ? (t.seasonList.length ? t.seasonList.length + (t.seasonList.length === 1 ? ' Season' : ' Seasons') : '')
        : (d.durationSeconds ? runtime(d.durationSeconds) : '');
      if (d.bannerUrl) t.landscapeArt = t.bannerArt = d.bannerUrl;
      if (t.type !== 'show' || !t.seasonList.length) return cb(null, t);
      loadSeason(t, (t.resume && t.resume.seasonNumber) || t.seasonList[0].seasonNumber, function () { cb(null, t); });
    });
  }

  function loadSeason(t, n, cb) {
    t.season = n;
    get('/titles/' + encodeURIComponent(t.slug) + '/seasons/' + n + '/episodes', function (err, s) {
      if (t.season === n) t.episodeList = err ? [] : (s.episodes || []);
      cb();
    });
  }

  /* GET /titles/{id}/similar → cb(list of titles). */
  function similar(t, cb) {
    get('/titles/' + encodeURIComponent(t.id) + '/similar', function (err, d) {
      var list = err ? [] : (d && d.items) || d || [];
      cb(list.map(fromCard));
    });
  }

  /* GET /titles/{id}/trailer → cb(err, source). Signed for 4 h: fetched fresh on each play. */
  function trailer(t, cb) {
    get('/titles/' + encodeURIComponent(t.id) + '/trailer', function (err, d) {
      if (err) return cb(err);
      cb(null, {
        title: t.title + ' · Trailer',
        src: d.hlsUrl,
        subtitles: (d.subtitles || []).filter(function (x) { return x.url; }),
        reload: function (again) { trailer(t, again); }
      });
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

  /* ---- app status, help, notifications, ratings, browse (APP_API.md) ---- */

  function seg(s) { return encodeURIComponent(s); }
  function config(cb) {
    get('/app/config' + qs({ platform: platform(), version: VERSION }), function (err, d) {
      if (!err) Api.settings = d || {};
      cb(err, Api.settings);
    });
  }
  function report(titleId, episodeId, reason, cb) {
    var body = { titleId: titleId, reason: reason };
    if (episodeId) body.episodeId = episodeId;
    request('POST', '/reports', body, cb);
  }
  function inbox(page, cb) {
    get('/me/notifications' + qs({ page: page, limit: 20 }), function (err, d) {
      if (!err) Api.unread = d.unread || 0;
      cb(err, d);
    });
  }
  function markRead(id) {
    Api.unread = Math.max(0, Api.unread - 1);
    request('POST', '/me/notifications/' + seg(id) + '/read', null, nothing);
  }
  function readAll(cb) { request('POST', '/me/notifications/read-all', null, function (err) { if (!err) Api.unread = 0; cb(err); }); }
  /* [stars] 1–5, 0 removes. The text of a review written on the phone is sent along, so it stays. */
  function rate(t, stars, cb) {
    var body = stars ? { rating: stars } : null;
    if (body && t.myReview && t.myReview.body) body.body = t.myReview.body;
    request(stars ? 'PUT' : 'DELETE', '/titles/' + seg(t.id) + '/review', body, function (err, d) {
      if (!err) { t.myReview = stars ? d.review || body : null; t.score = d.summary || t.score; }
      cb(err);
    });
  }
  /* cb(err, { titles, more }) */
  function browse(q, cb) {
    get('/browse' + qs(q), function (err, d) {
      if (err) return cb(err);
      cb(null, { titles: (d.items || []).map(fromCard), more: (d.page || q.page) * (d.limit || q.limit) < (d.total || 0) });
    });
  }
  /* cb([{ name, filter }]): categories, then genres. */
  function menus(cb) {
    var out = [[], []], left = 2;
    function part(i, key) {
      return function (err, d) {
        out[i] = (err ? [] : d || []).map(function (x) { var f = {}; f[key] = x.slug; return { name: x.name, filter: f }; });
        if (!--left) cb(out[0].concat(out[1]));
      };
    }
    get('/categories', part(0, 'category'));
    get('/genres', part(1, 'genre'));
  }
  /* cb(err, { name, photoUrl, bio, titles }). When the answer has no titles, a search for the name finds them. */
  function person(id, name, cb) {
    get('/people/' + seg(id), function (err, d) {
      if (err) return cb(err);
      var p = d.items ? d.items.filter(function (x) { return x.id === id; })[0] || d.items[0] || {} : d.person || d;
      var list = d.titles || p.titles;
      var out = { name: p.name || name, photoUrl: p.photoUrl, bio: p.bio, titles: [] };
      if (list) {
        out.titles = list.map(function (c) { return fromCard(c.title && c.title.id ? c.title : c); });
        return cb(null, out);
      }
      search(out.name, function (e2, found) { out.titles = found || []; cb(null, out); });
    });
  }
  /* A title by id or slug (notification links): cb(err, t). */
  function resolve(idOrSlug, cb) {
    get('/titles/' + seg(idOrSlug), function (err, d) { cb(err, err ? null : fromCard(d)); });
  }

  var Api = window.Api = {
    live: false,
    version: VERSION,
    settings: null, // the last /app/config
    unread: 0,
    reason: null, // why the sign-in ended, shown with the next code
    onMaintenance: null,
    config: config,
    faqs: function (cb) { get('/faqs', cb); },
    page: function (slug, cb) { get('/pages/' + seg(slug), cb); },
    report: report,
    inbox: inbox,
    markRead: markRead,
    readAll: readAll,
    rate: rate,
    release: function (id, cb) { request('DELETE', '/playback/devices/' + seg(id), null, cb); },
    browse: browse,
    menus: menus,
    person: person,
    resolve: resolve,
    plan: null, // the last entitlements
    onSignedOut: null,
    onLocked: null,
    user: function () { return S.accessToken ? S.user || {} : null; },
    profile: function () { return S.accessToken ? S.profile || null : null; },
    leaveProfile: function () { S.profile = null; store(); },
    startSignIn: startSignIn,
    stopSignIn: stopSignIn,
    plans: function (cb) { get('/plans', cb); },
    planOrder: planOrder,
    startPay: startPay,
    stopPay: stopPay,
    entitlements: entitlements,
    fingerprint: fingerprint,
    signOut: signOut,
    profiles: profiles,
    unlock: unlock,
    selectProfile: selectProfile,
    mySpace: mySpace,
    toggleList: toggleList,
    loadHome: loadHome,
    loadTitle: loadTitle,
    loadSeason: loadSeason,
    similar: similar,
    play: play,
    trailer: trailer,
    saveProgress: saveProgress,
    heartbeat: heartbeat,
    endSession: endSession,
    subtitles: subtitles,
    search: search
  };
})();
