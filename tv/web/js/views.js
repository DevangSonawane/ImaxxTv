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
    return '<section class="rail"><h2>' + esc(r.title) + (r.subtitle ? '<small>' + esc(r.subtitle) + '</small>' : '') + '</h2>' +
      '<div class="track-wrap"><div class="track">' + html + '</div></div></section>';
  }

  function join(parts) { return parts.filter(function (p) { return p; }).map(esc).join('&nbsp;&nbsp;&nbsp;'); }
  function metaLine(t) { return join([t.year, t.rating, t.duration, (t.genres || []).slice(0, 3).join(' · ')]); }
  function canPlay(t) { return !!(t.trailer || (t.fromApi && !t.comingSoon)); }
  /* "Resume S1 E3" / "Resume" / "Play" */
  function playLabel(t) {
    var r = t.resume, ep = r && r.episodeNumber ? ' S' + r.seasonNumber + ' E' + r.episodeNumber : '';
    return (r && r.positionSeconds > 0 ? 'Resume' : 'Play') + ep;
  }
  function button(action, icon, label, attrs) {
    return '<div class="btn focusable" data-action="' + action + '"' + (attrs || '') + '><span class="icon">' + icon + '</span>' + esc(label) + '</div>';
  }

  function heroInfo(t) {
    return (t.original ? '<div class="kicker">IMAXX ORIGINAL</div>' : '') +
      '<div class="display">' + esc(t.title) + '</div>' +
      '<div class="meta">' + metaLine(t) + '</div>' +
      '<div class="body">' + esc(t.synopsis) + '</div>' +
      '<div class="buttons">' +
      (canPlay(t) ? '<div class="btn focusable" data-action="play" data-id="' + esc(t.id) + '"><span class="icon">▶</span>' + (t.fromApi ? playLabel(t) : 'Play Trailer') + '</div>' : '') +
      '<div class="btn focusable" data-action="open" data-id="' + esc(t.id) + '"><span class="icon">ⓘ</span>More Info</div>' +
      '</div>';
  }

  function home() {
    var hero = title(C.hero[0]);
    return '<div class="scroller">' +
      '<div class="hero"><div class="inner" id="hero-info">' + heroInfo(hero) + '</div></div>' +
      C.rails.map(rail).join('') +
      browseChips() +
      '</div>';
  }

  function browseChips() { return chips('Browse', (C.menus || []).map(function (m, i) { return ['browse', i, m.name]; })); }

  /* Buttons that open another page: [[action, id, label]]. */
  function chips(name, list) {
    if (!list.length) return '';
    return '<div class="chips vrow"><h2>' + esc(name) + '</h2><div class="buttons">' + list.map(function (c) {
      return '<div class="btn focusable" data-action="' + c[0] + '" data-id="' + esc(c[1]) + '">' + esc(c[2]) + '</div>';
    }).join('') + '</div></div>';
  }

  function episodesRail(t) {
    var eps = t.episodeList || [];
    if (!eps.length) return '';
    var html = eps.map(function (e) {
      var img = e.thumbnailUrl || art(t, false);
      return '<div class="card focusable wide" data-id="' + esc(t.id) + '" data-action="play" data-episode="' + esc(e.id) + '" data-label="S' + t.season + ' E' + e.episodeNumber + '">' +
        '<div class="img" style="background-image:' + (img ? 'url(\'' + img + '\'),' : '') +
        'linear-gradient(135deg,' + t.palette.a + ',' + t.palette.b + ')">' +
        '<div class="title">' + esc(e.episodeNumber + '. ' + e.title) + (e.isFree ? ' · FREE' : '') + '</div>' +
        (e.progress ? '<div class="progress"><i style="width:' + Math.round((e.progress.completed ? 1 : e.progress.positionSeconds / (e.progress.durationSeconds || 1)) * 100) + '%"></i></div>' : '') +
        '</div></div>';
    }).join('');
    var seasons = (t.seasonList || []).length < 2 ? '' : '<div class="vrow seasons">' + t.seasonList.map(function (x) {
      return '<div class="btn focusable' + (x.seasonNumber === t.season ? ' current' : '') + '" data-action="season" data-id="' + esc(t.id) +
        '" data-season="' + x.seasonNumber + '">Season ' + x.seasonNumber + '</div>';
    }).join('') + '</div>';
    return seasons + '<section class="rail"><h2>Episodes</h2><div class="track-wrap"><div class="track">' + html + '</div></div></section>';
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
      '<div class="caption">' + (t.score && t.score.count ? '<b class="score">★ ' + Number(t.score.average).toFixed(1) + '</b> (' + t.score.count + ')&nbsp;&nbsp; ' : '') +
      esc((t.genres || []).join(' · ')) + '</div>' +
      (t.comingSoon ? '<div class="caption" style="color:var(--gold)">Coming soon</div>' : '') +
      (t.error ? '<div class="caption" style="color:#ff5a5a">' + esc(t.error) + '</div>' : '') +
      '<div class="body" style="-webkit-line-clamp:5">' + esc(t.synopsis) + '</div>' +
      '<div class="caption">' + people.join('<br>') + '</div>' +
      '<div class="buttons">' +
      (canPlay(t) ? '<div class="btn focusable" data-action="play" data-id="' + esc(t.id) + '"><span class="icon">▶</span>' + (t.fromApi ? playLabel(t) : (t.progress > 0 ? 'Resume' : 'Play Trailer')) + '</div>' : '') +
      (t.fromApi && t.hasTrailer ? '<div class="btn focusable" data-action="trailer" data-id="' + esc(t.id) + '"><span class="icon">🎬</span>Trailer</div>' : '') +
      '<div class="btn focusable" data-action="mylist" data-id="' + esc(t.id) + '"><span class="icon">' + (t.inList ? '✓' : '＋') + '</span>My List</div>' +
      (t.fromApi ? button('rate', t.myReview ? '★' : '☆', t.myReview ? 'Rated ' + t.myReview.rating + '/5' : 'Rate', ' data-id="' + esc(t.id) + '"') +
        button('report', '⚑', 'Report', ' data-id="' + esc(t.id) + '"') : '') +
      '</div></div></div>' +
      '<div style="height:120px"></div>' +
      episodesRail(t) +
      chips('Cast & crew', (t.people || []).slice(0, 12).map(function (p) { return ['person', p.personId, p.name]; })) +
      chips('Categories', (t.categories || []).map(function (c) { return ['category', c.slug, c.name]; })) +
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

  function heading(text) { return '<div class="display" style="font-size:40px">' + esc(text) + '</div>'; }

  /* [d]: { resume, list, history } from Api.mySpace; undefined while it loads. */
  function myList(d) {
    if (window.Api && Api.live) {
      var note = !Api.profile() ? 'Sign in on the Account tab to see your list and continue watching.'
        : !d ? 'Loading…'
        : !(d.resume.length + d.list.length + d.history.length) ? 'Titles you save or start watching show up here.' : '';
      var ids = function (list) { return (list || []).map(function (t) { return t.id; }); };
      d = d || {};
      return '<div class="scroller"><div class="vrow" style="padding:40px 96px 0">' + heading('My Space') +
        (note ? '<div class="body" style="margin-top:24px">' + note + '</div>' : '') + '</div>' +
        rail({ title: 'Continue Watching', style: 'continue', items: ids(d.resume) }) +
        rail({ title: 'My List', style: 'poster', items: ids(d.list) }) +
        rail({ title: 'Watch History', style: 'poster', items: ids(d.history) }) + '</div>';
    }
    var all = Object.keys(C.titles).map(title).filter(function (t) { return !t.fromApi; });
    return '<div class="scroller"><div class="vrow" style="padding:40px 96px 0">' + heading('My Space') + '</div>' +
      rail({ title: 'Continue Watching', style: 'continue', items: all.filter(function (t) { return t.progress > 0; }).map(function (t) { return t.id; }) }) +
      rail({ title: 'My List', style: 'poster', items: all.filter(function (t) { return t.original; }).map(function (t) { return t.id; }) }) +
      '</div>';
  }

  /* "₹99", "₹1,499", "₹15.10" (Indian digit grouping). */
  function rupees(n) {
    var p = (n === Math.round(n) ? String(n) : n.toFixed(2)).split('.'), d = p[0];
    if (d.length > 3) d = d.slice(0, -3).replace(/\B(?=(\d{2})+$)/g, ',') + ',' + d.slice(-3);
    return '₹' + d + (p[1] ? '.' + p[1] : '');
  }
  var MONTHS = ['Jan', 'Feb', 'Mar', 'Apr', 'May', 'Jun', 'Jul', 'Aug', 'Sep', 'Oct', 'Nov', 'Dec'];
  function date(iso) { var d = new Date(iso); return d.getDate() + ' ' + MONTHS[d.getMonth()] + ' ' + d.getFullYear(); }

  /* The account's plan ([e] from Api.entitlements). Buying and changing open the plans; the phone pays. */
  function planCard(e) {
    if (!e) return '';
    var s = e.subscription, u = e.upcoming;
    var mine = s && (s.source === 'razorpay' || s.source === 'trial');
    return '<div class="plan"><div class="step">' + esc(s ? ((s.plan || {}).name || '') + ' plan' : 'No active plan') + '</div>' +
      (s && s.endsAt ? '<div class="body">' + (s.autoRenew ? 'Renews on ' : 'Watch until ') + date(s.endsAt) + '</div>' : '') +
      (u && u.plan ? '<div class="body next">' + esc(u.plan.name) + (u.startsAt ? ' starts on ' + date(u.startsAt) : ' starts next') + '</div>' : '') +
      '<div class="body">' + (s && !mine ? 'This plan was given by support. Contact support to change it.'
        : s ? 'To cancel it, open the IMAXX app on your phone: My Space → Subscription' : 'Choose a plan here and pay on your phone.') + '</div>' +
      // Nothing to change while a change is waiting, or on a plan from support.
      (!s || (mine && !u) ? '<div class="buttons" style="margin-top:20px">' + button('plans', '★', s ? 'Change plan' : 'Choose a plan') + '</div>' : '') + '</div>';
  }

  /* The QR code of the activate or pay page, or the logo until the backend has a public one. */
  function qr(url, caption) {
    var code = url && Qr.svg(url);
    return code ? '<div class="qr">' + code + '<div class="caption">' + esc(caption) + '</div></div>'
      : '<img class="logo" src="media/brand/logo.png" alt="">';
  }

  /* 402 PAYMENT_REQUIRED. [w] = { title, message, options }. Each way to watch opens the pay page. */
  function paywall(w) {
    var o = w.options || {}, ways = [], buttons = [];
    var rent = o.rent && o.rent.price != null, buy = o.buy && o.buy.price != null;
    if (o.subscription) ways.push('subscribe');
    if (o.subscription || !(rent || buy)) buttons.push(button('pay', '★', 'Subscribe', ' data-kind="subscription"'));
    if (rent) {
      ways.push('rent for ' + rupees(o.rent.price) + (o.rent.windowHours ? ' (' + o.rent.windowHours + ' h)' : ''));
      buttons.push(button('pay', '⏱', 'Rent for ' + rupees(o.rent.price) + (o.rent.windowHours ? ' · ' + o.rent.windowHours + ' h' : ''), ' data-kind="rent"'));
    }
    if (buy) {
      ways.push('buy for ' + rupees(o.buy.price));
      buttons.push(button('pay', '✓', 'Buy for ' + rupees(o.buy.price), ' data-kind="buy"'));
    }
    var text = ways.length > 1 ? ways.slice(0, -1).join(', ') + ' or ' + ways[ways.length - 1] : ways.join('');
    return '<div class="signin paywall"><div class="steps">' +
      '<div class="display" style="font-size:56px">Watch ' + esc(w.title) + '</div>' +
      '<div class="body">' + esc(text ? text.charAt(0).toUpperCase() + text.slice(1) + ' to watch ' + w.title + '.' : w.message) + '</div>' +
      '<div class="body">You pay on your phone, and it starts here by itself.</div>' +
      '<div class="buttons">' + buttons.join('') + button('closepaywall', '✕', 'Not now') + '</div></div></div>';
  }

  /* "Rent Demo Film for ₹49 · 48 hours", "Premium plan · ₹199 / month" */
  var UNITS = { monthly: 'month', quarterly: '3 months', yearly: 'year' };
  function planPrice(p) { return rupees(p.price || 0) + ' / ' + (UNITS[p.period] || 'month'); }
  function itemLine(i) {
    var t = i.title || {}, p = i.plan, cost = t.price == null ? '' : ' for ' + rupees(t.price);
    if (i.kind === 'rent') return 'Rent ' + (t.title || 'this title') + cost + (t.rentHours ? ' · ' + t.rentHours + ' hours' : '');
    if (i.kind === 'buy') return 'Buy ' + (t.title || 'this title') + cost;
    if (i.kind === 'change') return p ? 'Change to ' + p.name + ' · ' + planPrice(p) : 'Choose your new plan on your phone';
    return p ? p.name + ' plan · ' + planPrice(p) : 'Choose a plan on your phone';
  }
  var STATUS = { opened: 'Continue on your phone…', paying: 'Waiting for payment…', paid: 'Payment received ✔' };

  /* "Pay on your phone": [s] is the last answer of Api.startPay, null while it asks for a code.
     A TV never opens Razorpay. */
  function pay(s) {
    s = s || {};
    var user = Api.user() || {}, who = user.email || user.phone || user.name, paid = s.status === 'paid';
    return '<div class="signin paywall"><div class="steps">' +
      '<div class="display" style="font-size:56px">Pay on your phone</div>' +
      (s.item ? '<div class="step item">' + esc(itemLine(s.item)) + '</div>' : '') +
      (s.error ? '<div class="body error">' + esc(s.error) + '</div>'
        : !s.code ? '<div class="body">Getting a code…</div>'
        : '<div class="step">' + (s.page ? 'Scan the QR code, or open ' + esc(s.page) + ' and enter this code'
            : 'In the IMAXX app on your phone, go to My Space → Pay for a TV and enter this code') + '</div>' +
          '<div class="paycode">' + esc(s.code) + '</div>' +
          '<div class="step' + (paid ? ' item' : '') + '" id="paystatus">' + (STATUS[s.status] || 'Scan with your phone to pay') + '</div>') +
      '<div class="body">' + (who ? 'Paying for ' + esc(who) : 'The payment is for the account this TV is signed in with.') + '</div>' +
      (paid ? '' : '<div class="buttons">' + (s.error ? button('retrypay', '↻', 'Try again') : '') + button('closepay', '✕', 'Cancel') + '</div>') +
      '</div>' + qr(paid ? null : s.url, 'Scan to pay') + '</div>';
  }

  /* Signed in: who, the plan, switch profile, sign out. Signed out: the device code ([s] from
     Api.startSignIn), with a QR code once verificationUrlComplete is public. */
  function account(s) {
    var user = Api.user();
    if (user) {
      return '<div class="scroller"><div class="vrow" style="padding:40px 96px 0">' + heading('Account') +
        '<div class="step" style="margin:24px 0 12px;font-size:30px">Signed in as ' + esc(user.name || user.email || user.phone || 'you') + '</div>' +
        (Api.profile() ? '<div class="body">Watching as ' + esc(Api.profile().name) + '</div>' : '') +
        planCard(Api.plan) +
        '<div class="buttons" style="margin-top:40px">' + button('profiles', '👤', 'Switch profile') +
        (Api.profile() ? button('inbox', '🔔', 'Notifications' + (Api.unread ? ' (' + Api.unread + ')' : '')) : '') + button('help', '?', 'Help') + button('signout', '⎋', 'Sign out') + '</div>' +
        '<div class="step" style="margin:48px 0 8px;font-size:30px">Playback</div>' +
        '<div class="buttons">' + button('setaudio', '🔊', 'Audio language: ' + PlaySettings.audio()) +
        button('setsubs', '💬', 'Subtitles: ' + PlaySettings.subtitles()) +
        button('setnext', '⏭', 'Autoplay next episode: ' + (PlaySettings.autoplay() ? 'On' : 'Off')) + '</div>' +
        '<div class="caption" style="margin-top:12px">OK changes a setting. Dolby audio is played when a title has it and your TV supports it.</div></div></div>';
    }
    s = s || {};
    var code = s.error ? '<div class="caption" style="margin-top:40px;color:#ff5a5a">' + esc(s.error) + '</div>'
      : s.userCode ? '<div class="code">' + s.userCode.split('').map(function (c) { return c === '-' ? '<b>–</b>' : '<span>' + esc(c) + '</span>'; }).join('') + '</div>'
      : '<div class="caption" style="margin-top:40px">Getting a code…</div>';
    return '<div class="signin"><div class="steps">' +
      '<div class="display" style="font-size:56px">Sign in with your phone</div>' +
      (Api.reason ? '<div class="caption" style="color:#ff5a5a">' + esc(Api.reason) + '</div>' : '') +
      '<div class="step" style="margin-top:32px">1.&nbsp; Open the IMAXX app on your phone' + (s.url ? ', or go to ' + esc(s.url) : '') + '</div>' +
      '<div class="step">2.&nbsp; Go to My Space → Sign in on TV</div>' +
      '<div class="step">3.&nbsp; Enter this code</div>' + code +
      '<div class="buttons" style="margin-top:40px">' + button('newcode', '↻', s.error ? 'Try again' : 'Get a new code') + button('help', '?', 'Help') + '</div>' +
      '</div>' + qr(s.qr, 'Scan to sign in') + '</div>';
  }

  var AVATARS = [['#F2C14E', '#C08A1E'], ['#3D7BF7', '#1C4FC2'], ['#E5484D', '#A61F2A'], ['#30A46C', '#18794E'],
    ['#8E4EC6', '#5B2A8C'], ['#F76B15', '#BD4B07'], ['#12A594', '#0D6F64'], ['#D6409F', '#9E1F70'],
    ['#8D8D93', '#55555B'], ['#5EB1EF', '#2B7BBF'], ['#A18072', '#6E5246'], ['#BDEE63', '#7DA62F']];

  /* "Who's watching?" Profiles are created and edited on the phone. */
  function profiles(list, error) {
    return '<div class="who"><div class="display">Who\'s watching?</div><div class="people">' +
      (list || []).map(function (p) {
        var c = AVATARS[((parseInt(String(p.avatar).replace(/\D/g, ''), 10) || 1) - 1) % 12];
        return '<div class="person"><div class="face focusable" data-action="profile" data-id="' + esc(p.id) + '" style="background:linear-gradient(135deg,' + c[0] + ',' + c[1] + ')">' +
          esc(p.isKids ? 'KIDS' : (p.name || '?').charAt(0).toUpperCase()) + '</div><div>' + (p.requiresPin ? '🔒 ' : '') + esc(p.name) + '</div></div>';
      }).join('') + '</div>' +
      (error ? '<div class="body">' + esc(error) + '</div><div class="buttons" style="margin-top:32px">' + button('profiles', '↻', 'Try again') + '</div>'
        : list ? '' : '<div class="body">Loading…</div>') + '</div>';
  }

  function pin(name, typed, error) {
    var dots = '';
    for (var i = 0; i < 4; i++) dots += '<i' + (i < typed ? ' class="on"' : '') + '></i>';
    return '<div class="who pin"><div class="display" style="font-size:40px">Enter the PIN for ' + esc(name) + '</div>' +
      '<div class="dots">' + dots + '</div><div class="error">' + esc(error || '') + '</div><div class="pad">' +
      ['1', '2', '3', '4', '5', '6', '7', '8', '9', '', '0', '⌫'].map(function (k) {
        return k ? '<div class="key focusable" data-action="digit" data-key="' + k + '">' + k + '</div>' : '<div class="key blank"></div>';
      }).join('') + '</div></div>';
  }

  window.Views = {
    title: title,
    card: card,
    art: art,
    heroInfo: heroInfo,
    home: home,
    browseChips: browseChips,
    details: details,
    search: search,
    searchResults: searchResults,
    myList: myList,
    account: account,
    paywall: paywall,
    pay: pay,
    planPrice: planPrice,
    profiles: profiles,
    pin: pin
  };
})();
