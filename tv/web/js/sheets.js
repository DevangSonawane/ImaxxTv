/* Sheets: full-screen pages on top of everything, the player too. Browse grid, person,
   rating, report, screen limit, notifications, help, legal text, maintenance / update.
   Mirrors lib/ui/tv/screens/tv_{browse,title_actions,help_screens}*.dart. */
(function () {
  'use strict';

  var box = document.getElementById('sheet');
  var stack = [];    // open sheets; the last one is on screen
  var gate = null;   // maintenance or a forced update: covers everything, Back leaves the app
  var before = null; // what had the focus under the sheets

  function esc(s) {
    return String(s == null ? '' : s).replace(/[&<>"']/g, function (c) {
      return { '&': '&amp;', '<': '&lt;', '>': '&gt;', '"': '&quot;', "'": '&#39;' }[c];
    });
  }
  function current() { return gate || stack[stack.length - 1] || null; }
  function items() { return Array.prototype.slice.call(box.querySelectorAll('.focusable')); }

  /* A sheet: { title, sub, body() → html, pick(value), near(index, count), at, loading, error, retry }. */
  function draw() {
    var s = current(), open = box.classList.contains('open');
    if (!s) {
      if (!open) return;
      box.classList.remove('open');
      box.innerHTML = '';
      Focus.reset();
      if (before && document.body.contains(before)) { before.classList.remove('focused'); Focus.set(before); }
      else Focus.first('#page .focusable');
      before = null;
      return;
    }
    if (!open) { before = Focus.get(); box.classList.add('open'); }
    box.innerHTML = '<div class="scroller' + (s === gate ? ' gate' : '') + '"><div class="vrow"><div class="display">' + esc(s.title) + '</div>' +
      (s.sub ? '<div class="body sub">' + esc(s.sub).replace(/\n/g, '<br>') + '</div>' : '') + '</div>' +
      (s.body ? s.body() : '') +
      (s.error ? '<div class="body">' + esc(s.error) + '</div>' + row('Try again', { value: '!retry' })
        : s.loading ? '<div class="body">Loading…</div>' : '') + '</div>';
    Focus.reset();
    var all = items();
    if (all.length) Focus.set(all[Math.min(s.at || 0, all.length - 1)]);
  }

  /* One line: OK calls the sheet's pick(value). */
  function row(label, o) {
    o = o || {};
    return '<div class="row focusable" data-action="sheet" data-value="' + esc(o.value) + '">' +
      (o.dot ? '<i class="dot"></i>' : '') + '<div class="what"><div>' + esc(label) + '</div>' +
      (o.note ? '<div class="note">' + esc(o.note) + '</div>' : '') + '</div>' + (o.end ? '<b>' + esc(o.end) + '</b>' : '') + '</div>';
  }
  function chip(label, value) {
    return '<div class="btn focusable" data-action="sheet" data-value="' + esc(value) + '">' + esc(label) + '</div>';
  }

  function open(s) { stack.push(s); draw(); return s; }
  function redraw(s) { if (current() === s) draw(); }
  function close(s) {
    var i = stack.indexOf(s);
    if (i < 0) return;
    stack.splice(i, 1);
    draw();
  }

  Focus.onChange(function (el) {
    var s = current();
    if (!s || !box.contains(el)) return;
    var all = items();
    s.at = all.indexOf(el);
    if (s.near) s.near(s.at, all.length);
  });

  /* Loads into [s]: call(cb), then done(data); shows the error with "Try again". */
  function load(s, call, done) {
    s.loading = true;
    s.error = null;
    s.retry = function () { load(s, call, done); };
    redraw(s);
    call(function (err, d) {
      s.loading = false;
      if (err) s.error = err.message; else done(d);
      redraw(s);
    });
  }

  /* ---- maintenance and forced update ---- */

  /* [cfg]: GET /app/config, or { maintenance } from a 503. Null = fine. */
  function status(cfg, retry) {
    var m = cfg && cfg.maintenance, u = cfg && cfg.update;
    gate = m && m.enabled ? { title: 'We\'ll be back soon', sub: m.message || 'IMAXX TV is being updated. Please try again in a little while.' }
      : u && u.required ? { title: 'Update IMAXX TV', sub: 'This version no longer works. Open the app store on this TV and update IMAXX TV to keep watching.' }
      : null;
    if (gate) {
      gate.body = function () { return '<div class="buttons">' + chip('Try again', '') + '</div>'; };
      gate.pick = retry;
    }
    draw();
  }

  /* ---- title actions ---- */

  /* 409 SCREEN_LIMIT_REACHED: stop another device, then retry(). */
  function screens(err, retry) {
    var list = ((err.details && err.details.activeDevices) || []).filter(function (d) { return d.deviceId || d.id; });
    var s = open({
      title: 'Too many screens', sub: 'Your plan\'s screens are all in use. Stop one to watch here.',
      body: function () {
        return list.map(function (d) {
          var t = d.title || d.titleName;
          return row(d.deviceName || d.name || d.platform || 'Device', { value: d.deviceId || d.id, note: t && (t.title || t), end: 'Stop' });
        }).join('') + row('Try again', { value: '!again' }) + row('Not now', { value: '!close' });
      },
      pick: function (v) {
        if (v === '!close') { close(s); return; }
        if (v === '!again') { close(s); retry(); return; }
        if (s.busy) return;
        s.busy = true;
        Api.release(v, function (e) {
          s.busy = false;
          if (e) { Toast(e.message); return; }
          close(s);
          retry();
        });
      }
    });
  }

  var REASONS = [['not_playing', 'It doesn\'t play'], ['buffering', 'It keeps buffering'], ['audio_out_of_sync', 'Sound is out of sync'],
    ['wrong_subtitles', 'Subtitles are wrong'], ['wrong_audio_language', 'Wrong audio language'], ['poor_quality', 'Poor picture quality'],
    ['inappropriate_content', 'Inappropriate content'], ['wrong_information', 'Wrong title information'], ['other', 'Something else']];

  function report(titleId, episodeId, name) {
    var s = open({
      title: 'Report a problem', sub: name,
      body: function () { return REASONS.map(function (r) { return row(r[1], { value: r[0] }); }).join(''); },
      pick: function (reason) {
        if (s.busy) return;
        s.busy = true;
        Api.report(titleId, episodeId, reason, function (e) {
          s.busy = false;
          Toast(e ? e.message : 'Thanks, we\'ll look into it.');
          if (!e) close(s);
        });
      }
    });
  }

  /* Stars only; written reviews are for the phone (their text is kept). */
  function rate(t, done) {
    var mine = t.myReview, stars = mine ? mine.rating : 0;
    var s = open({
      title: 'Rate ' + t.title, sub: 'To write a review, use the IMAXX app on your phone.', at: (stars || 5) - 1,
      body: function () {
        return '<div class="buttons">' + [1, 2, 3, 4, 5].map(function (n) { return chip((n <= stars ? '★ ' : '☆ ') + n, n); }).join('') + '</div>' +
          (mine ? row('Remove my rating', { value: '!remove' }) : '') + '<div class="caption">1 = didn\'t like it, 5 = loved it</div>';
      },
      pick: function (v) {
        if (s.busy) return;
        s.busy = true;
        Api.rate(t, v === '!remove' ? 0 : Number(v), function (e) {
          s.busy = false;
          if (e) { Toast(e.message); return; }
          close(s);
          done();
        });
      }
    });
  }

  /* ---- plans: pick one here, or choose on the phone; pay(order) opens the pay page ---- */

  function plans(pay) {
    var list = [], changing = !!(Api.plan && Api.plan.subscription);
    var s = open({
      title: changing ? 'Change plan' : 'Choose a plan', sub: 'You pay on your phone. One plan works on every device. Prices include GST.',
      body: function () {
        if (s && (s.loading || s.error)) return '';
        var mine = changing && Api.plan.subscription.plan || {};
        return row('Choose on my phone', { value: '!phone', note: 'Compare plans and enter a coupon there' }) + list.map(function (p, i) {
          var about = [p.maxQuality ? 'Up to ' + p.maxQuality + ' video' : '', p.maxScreens ? p.maxScreens + (p.maxScreens === 1 ? ' screen' : ' screens') + ' at a time' : '',
            p.hasAds ? 'With ads' : 'No ads'].concat(p.features || []).filter(Boolean).join(' · ');
          return row(p.name, { value: i, note: about, dot: p.id === mine.id, end: (p.id === mine.id ? 'Your plan · ' : '') + Views.planPrice(p) });
        }).join('');
      },
      pick: function (v) {
        var order = Api.planOrder(v === '!phone' ? null : list[Number(v)]);
        if (order.note) { Toast(order.note); return; }
        close(s);
        pay(order);
      }
    });
    load(s, Api.plans, function (d) { list = d || []; });
  }

  /* ---- browse grid and people ---- */

  var SORTS = [['newest', 'Newest'], ['release', 'Release date'], ['title', 'A to Z']];
  var TYPES = [['', 'Movies & shows'], ['movie', 'Movies'], ['series', 'Shows']];

  function cards(ids) {
    return '<div class="grid">' + ids.map(function (id) { return Views.card(Views.title(id), 'poster'); }).join('') + '</div>';
  }

  /* [filter]: { category } or { genre } or { language }. More loads near the end. */
  function browse(name, filter) {
    var sort = 0, type = 0, ids = [], page = 0, more = true, run = 0;
    var s = open({
      title: name,
      body: function () {
        return '<div class="buttons vrow">' + chip(TYPES[type][1], 'type') + chip('Sort: ' + SORTS[sort][1], 'sort') + '</div>' + cards(ids) +
          (!ids.length && !more ? '<div class="body">No titles here yet.</div>' : '');
      },
      pick: function (v) {
        if (v === 'type') type = (type + 1) % TYPES.length; else sort = (sort + 1) % SORTS.length;
        ids = []; page = 0; more = true; run++;
        next(true);
      },
      near: function (i, n) { if (s && ids.length && i >= n - 14 && !s.error) next(); }
    });
    function next(fresh) {
      if (!more || (s.loading && !fresh)) return;
      var mine = run, q = { sort: SORTS[sort][0], type: TYPES[type][0], page: page + 1, limit: 28 };
      for (var k in filter) q[k] = filter[k];
      load(s, function (cb) {
        Api.browse(q, function (err, d) { if (mine === run) cb(err, d); });
      }, function (d) {
        d.titles.forEach(function (t) { if (ids.indexOf(t.id) < 0) ids.push(t.id); });
        page = q.page;
        more = d.more;
      });
    }
    next();
  }

  function person(id, name) {
    var p = null;
    var s = open({
      title: name,
      body: function () {
        if (!p) return '';
        return '<div class="bio">' + (p.photoUrl ? '<div class="photo" style="background-image:url(\'' + esc(p.photoUrl) + '\')"></div>' : '') +
          '<div class="body">' + esc(p.bio || '') + '</div></div>' +
          (p.titles.length ? '<h2>Movies &amp; shows</h2>' + cards(p.titles.map(function (t) { return t.id; })) : '');
      }
    });
    load(s, function (cb) { Api.person(id, name, cb); }, function (d) { p = d; s.title = d.name || name; });
  }

  /* ---- notifications ---- */

  /* openTitle(id or slug): what a title link does. */
  function inbox(openTitle) {
    var list = [], page = 0, more = false, unread = 0;
    var s = open({
      title: 'Notifications',
      body: function () {
        if (!page) return '';
        if (!list.length) return '<div class="body">Nothing new</div>' + row('Close', { value: '!close' });
        return list.map(function (n, i) { return row(n.title, { value: i, note: n.body, dot: !n.read }); }).join('') +
          (more ? row('Show more', { value: '!more' }) : '') + (unread ? row('Mark all as read', { value: '!all' }) : '');
      },
      pick: function (v) {
        if (v === '!close') { close(s); return; }
        if (v === '!more') { next(); return; }
        if (v === '!all') {
          Api.readAll(function (e) {
            if (e) { Toast(e.message); return; }
            unread = 0;
            list.forEach(function (n) { n.read = true; });
            redraw(s);
          });
          return;
        }
        var n = list[Number(v)], link = n.deepLink;
        if (!n.read) { n.read = true; unread--; Api.markRead(n.id); redraw(s); }
        if (!link || !link.value) return;
        if (link.type === 'title') openTitle(link.value);
        else Toast('Open the IMAXX app on your phone to continue.');
      }
    });
    function next() {
      load(s, function (cb) { Api.inbox(page + 1, cb); }, function (d) {
        page++;
        list = list.concat(d.items || []);
        unread = d.unread || 0;
        more = list.length < (d.total || 0);
      });
    }
    next();
  }

  /* ---- help ---- */

  /* [cfg]: GET /app/config, if it answered. Writing to support happens on the phone. */
  function help(cfg) {
    var c = cfg || {}, sup = c.support || {}, up = c.update || {}, pages = c.pages || [], faqs = [], shown = null;
    var contact = [['Email', sup.email], ['Phone', sup.phone], ['WhatsApp', sup.whatsapp], ['Hours', sup.hours]]
      .filter(function (x) { return x[1]; }).map(function (x) { return x[0] + ': ' + x[1]; });
    var s = open({
      title: 'Help & Support',
      sub: contact.concat('To write to us, open the IMAXX app on your phone: My Space → Help & Support').join('\n'),
      body: function () {
        return faqs.map(function (f, i) { return row(f.question, { value: i, note: shown === i ? f.answer : '' }); }).join('') +
          pages.map(function (p) { return row(p.title, { value: 'page:' + p.slug }); }).join('') +
          row('Close', { value: '!close' }) +
          '<div class="caption">IMAXX TV ' + esc(Api.version) + (up.available ? ' · version ' + esc(up.latestVersion || '') + ' is in the app store' : '') + '</div>';
      },
      pick: function (v) {
        if (v === '!close') close(s);
        else if (v.indexOf('page:') === 0) page(v.slice(5), pages);
        else { shown = shown === Number(v) ? null : Number(v); redraw(s); }
      }
    });
    load(s, Api.faqs, function (groups) {
      (groups || []).forEach(function (g) { faqs = faqs.concat(g.items || []); });
    });
  }

  /* Terms, privacy…: each paragraph takes the focus, so ↑ / ↓ read through the text. */
  function page(slug, pages) {
    var text = '';
    var name = pages.filter(function (p) { return p.slug === slug; })[0];
    var s = open({ title: name ? name.title : slug, body: function () { return markdown(text); }, pick: function () { /* nothing to do */ } });
    load(s, function (cb) { Api.page(slug, cb); }, function (d) { s.title = d.title; text = d.body || ''; });
  }
  function markdown(text) {
    return text.replace(/\r/g, '').replace(/^(#{1,6} .*)$/gm, '\n$1\n').split(/\n\s*\n/).filter(function (b) { return b.trim(); }).map(function (b) {
      var head = /^\s*#{1,6}\s+/.test(b);
      var html = esc(b.trim().replace(/^#{1,6}\s+/, '').replace(/^\s*[-*+]\s+/gm, '• '))
        .replace(/\[([^\]]+)\]\(([^)]+)\)/g, '$1 ($2)').replace(/\*\*([^*]+)\*\*/g, '<b>$1</b>').replace(/[*_]{1}([^*_\n]+)[*_]{1}/g, '$1')
        .replace(/\n(?=• |\d+\. )/g, '<br>');
      return head ? '<h2>' + html + '</h2>' : '<div class="para focusable" data-action="sheet" data-value="">' + html + '</div>';
    }).join('');
  }

  window.Sheets = {
    isOpen: function () { return !!current(); },
    gated: function () { return !!gate; },
    back: function () { if (gate) return false; stack.pop(); draw(); return true; },
    pick: function (v) { var s = current(); if (!s) return; if (v === '!retry') s.retry(); else if (s.pick) s.pick(v); },
    /* A title opened from a sheet: put the sheets aside, and bring them back on Back. */
    stash: function () { var s = stack; stack = []; draw(); return s; },
    restore: function (s) { stack = s || []; draw(); },
    clear: function () { stack = []; draw(); },
    status: status, screens: screens, report: report, rate: rate, plans: plans, browse: browse, person: person, inbox: inbox, help: help
  };
})();
