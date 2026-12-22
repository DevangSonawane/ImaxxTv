/* App shell: scaling, tabs, page history, remote keys. */
(function () {
  'use strict';

  var C = window.IMAXX_CATALOG;
  var stage = document.getElementById('stage');
  var page = document.getElementById('page');
  var nav = document.getElementById('nav');
  var backdropArt = document.querySelector('#backdrop .art');

  var tab = 'home';
  var history = []; // stack of { view, id, focusId }
  var query = '';
  var detailsId = null;
  var searchTimer = null, searchSeq = 0;
  var view = 'home';          // what is on screen: a tab, details, profiles, pin, paywall or pay
  var signIn = {};            // the current device code (Account tab)
  var people = [], pin = null; // "Who's watching" list; { profile, typed } on the PIN pad
  var wall = null;            // the open paywall: { title, options, from, retry, known, timer, … }
  var bill = null;            // the open pay page: { order, wall, state }

  // Lay out at 1920×1080 and scale to whatever the TV reports (720p, 1080p, 4K).
  function fit() {
    var s = Math.min(window.innerWidth / 1920, window.innerHeight / 1080);
    stage.style.transform = 'scale(' + s + ')';
  }
  window.addEventListener('resize', fit);
  fit();

  function setBackdrop(t) {
    var a = t && Views.art(t, false);
    backdropArt.style.backgroundImage = a ? 'url(\'' + a + '\')' : 'none';
    backdropArt.style.backgroundColor = t ? t.palette.a : 'transparent';
  }

  function setTabUI() {
    var tabs = nav.querySelectorAll('.tab');
    for (var i = 0; i < tabs.length; i++) tabs[i].classList.toggle('active', tabs[i].getAttribute('data-tab') === tab);
  }

  function render(name, id, data) {
    if (view === 'account' && name !== 'account') Api.stopSignIn();
    if (name !== 'paywall') stopPaywall();
    if (name !== 'pay') stopPay();
    view = name;
    var full = view === 'details' || view === 'profiles' || view === 'pin' || view === 'paywall' || view === 'pay';
    detailsId = view === 'details' ? id : null;
    nav.style.display = full ? 'none' : '';
    page.style.top = full ? '0' : '130px';
    if (view === 'profiles') { page.innerHTML = Views.profiles(data && data.list, data && data.error); setBackdrop(null); }
    else if (view === 'pin') { page.innerHTML = Views.pin(pin.profile.name, pin.typed.length, pin.error); setBackdrop(null); }
    else if (view === 'paywall') { page.innerHTML = Views.paywall(wall); setBackdrop(null); }
    else if (view === 'pay') { page.innerHTML = Views.pay(bill.state); setBackdrop(null); }
    else if (view === 'home') { page.innerHTML = Views.home(); setBackdrop(Views.title(C.hero[0])); }
    else if (view === 'details') { page.innerHTML = Views.details(id); setBackdrop(Views.title(id)); }
    else if (view === 'search') { page.innerHTML = Views.search(query); setBackdrop(null); }
    else if (view === 'mylist') { page.innerHTML = Views.myList(data); setBackdrop(null); if (!data) loadMySpace(); }
    else { page.innerHTML = Views.account(signIn); setBackdrop(null); }
  }

  function showTab(name, keepFocus) {
    Sheets.clear();
    tab = name;
    history = [];
    setTabUI();
    render(name);
    if (name === 'account') { if (Api.user()) { loadPlan(); loadUnread(); } else startSignIn(); }
    if (!keepFocus) Focus.first(name === 'home' ? '.hero .btn' : name === 'search' ? '.key' : '#page .focusable');
  }

  /* Redraws the page on screen without losing the remote's place. */
  function redraw(name, data) {
    var f = Focus.get();
    var inNav = f && nav.contains(f);
    var action = f && f.getAttribute('data-action');
    render(name, null, data);
    if (inNav) return;
    Focus.reset();
    Focus.first(action && document.querySelector('#page [data-action="' + action + '"]') ? '#page [data-action="' + action + '"]'
      : document.querySelector('#page .focusable') ? '#page .focusable' : '#nav .tab.active');
  }

  function loadMySpace() {
    if (!Api.live || !Api.profile()) return;
    Api.mySpace(function (d) { if (view === 'mylist' && !Player.isOpen()) redraw('mylist', d); });
  }

  function loadPlan() {
    Api.entitlements(function (err) { if (!err && view === 'account') redraw('account'); });
  }

  function loadUnread() {
    if (!Api.profile()) return;
    Api.inbox(1, function (err) { if (!err && view === 'account' && !Sheets.isOpen()) redraw('account'); });
  }

  /* ---- paywall (402) and the pay page: the phone pays, this notices and plays ---- */

  /* [err]: the 402; [retry]: plays the title again. */
  function openPaywall(t, err, retry) {
    Sheets.clear();
    var f = Focus.get();
    showPaywall({
      id: t.id, title: t.title, message: err.message, options: (err.details && err.details.options) || {},
      from: view, retry: retry, known: Api.plan && Api.fingerprint(Api.plan),
      episode: f && f.getAttribute('data-episode')
    });
  }

  function showPaywall(w) {
    wall = w;
    render('paywall');
    Focus.reset();
    Focus.first('#page .btn');
    w.timer = setInterval(function () { checkPaid(w); }, 10000);
    checkPaid(w);
  }

  /* Bought in the phone app or on another TV meanwhile? */
  function checkPaid(w) {
    Api.entitlements(function (err, e) {
      if (wall !== w || err) return;
      var now = Api.fingerprint(e);
      if (w.known != null && now !== w.known) { closePaywall(); w.retry(); return; }
      w.known = now;
    });
  }

  /* "Subscribe", "Rent" or "Buy" on the paywall. */
  function payFromPaywall(kind) {
    var order = kind === 'subscription' ? Api.planOrder(null) : { kind: kind, titleId: wall.id };
    if (order.note) toast(order.note); else openPay(order);
  }

  /* Shows the code for [order] (Api.startPay). Paid: back to the title, which plays, or to the account. */
  function openPay(order) {
    var b = { order: order, wall: wall, state: null };
    bill = b;
    render('pay');
    Focus.reset();
    Focus.first('#page .btn');
    Api.startPay(order, function (s) {
      if (bill !== b) return;
      var was = b.state;
      b.state = s;
      if (s.done) { b.timer = setTimeout(function () { paid(b); }, 2000); return; }
      redraw('pay');
      if (s.error || (was && was.error)) { Focus.reset(); Focus.first('#page .btn'); }
    });
  }
  function paid(b) {
    if (b.wall) { leavePaywall(b.wall); b.wall.retry(); }
    else { showTab('account'); toast('Payment received'); }
  }
  /* Back or Cancel: the code is cancelled too (render → stopPay). */
  function closePay() {
    var w = bill.wall;
    if (bill.timer) { clearTimeout(bill.timer); paid(bill); return; } // paid already
    if (w) showPaywall(w); else showTab('account');
  }
  function stopPay() {
    if (!bill) return;
    clearTimeout(bill.timer);
    bill = null;
    Api.stopPay();
  }

  function stopPaywall() {
    if (!wall) return;
    clearInterval(wall.timer);
    wall = null;
  }

  function closePaywall() {
    var w = wall;
    stopPaywall();
    leavePaywall(w);
  }
  function leavePaywall(w) {
    if (w.from !== 'details') { showTab(tab); return; }
    render('details', w.id);
    Focus.reset();
    var sel = w.episode ? '#page [data-episode="' + w.episode + '"]' : '.details .btn';
    Focus.first(document.querySelector(sel) ? sel : '.details .btn');
  }

  /* ---- sign-in, profiles, PIN ---- */

  function startSignIn() {
    signIn = {};
    Api.startSignIn(function (s) {
      if (s.approved) { openProfiles(); return; }
      signIn = s;
      if (view === 'account') redraw('account');
    });
  }

  function openProfiles(message) {
    Sheets.clear();
    history = [];
    render('profiles');
    Focus.reset();
    Api.profiles(function (err, list) {
      if (view !== 'profiles') return;
      people = list;
      render('profiles', null, { list: list, error: err && err.message });
      Focus.reset();
      Focus.first('#page .focusable');
      if (message) toast(message);
    });
  }

  function openProfile(p) {
    if (p.requiresPin) { openPin(p); return; }
    Api.selectProfile(p.id, function (err) {
      if (err && err.code === 'PROFILE_LOCKED') { openPin(p); return; }
      if (err) { toast(err.message); return; }
      profileReady();
    });
  }

  function openPin(p) {
    pin = { profile: p, typed: '', error: '' };
    render('pin');
    Focus.reset();
    Focus.first('#page .key');
  }

  function digit(k) {
    if (!pin || pin.busy) return;
    pin.error = '';
    if (k === '⌫') pin.typed = pin.typed.slice(0, -1);
    else if (pin.typed.length < 4) pin.typed += k;
    drawPin();
    if (pin.typed.length < 4) return;
    var p = pin.profile;
    pin.busy = true;
    Api.unlock(p.id, pin.typed, function (err) {
      if (view !== 'pin' || pin.profile !== p) return;
      pin.busy = false;
      if (!err) {
        Api.selectProfile(p.id, function (e2) { if (e2) toast(e2.message); else profileReady(); });
        return;
      }
      var left = err.details && err.details.attemptsLeft;
      pin.typed = '';
      pin.error = err.code === 'PIN_INVALID' ? 'Wrong PIN.' + (left == null ? '' : ' Tries left: ' + left) : err.message;
      drawPin();
    });
  }
  function drawPin() {
    var f = Focus.get(), k = f && f.getAttribute('data-key');
    render('pin');
    Focus.reset();
    Focus.first(k ? '#page .key[data-key="' + k + '"]' : '#page .key');
  }

  // The home rows, age limit and kids home all follow the profile.
  function profileReady() {
    pin = null;
    showTab('home');
    refreshHome();
  }

  Api.onSignedOut = function (reason) {
    if (Player.isOpen()) Player.close();
    showTab('home');
    toast(reason);
  };
  // The 12-hour unlock ran out: back to the profiles, where the PIN pad is.
  Api.onLocked = function () {
    if (view === 'profiles' || view === 'pin') return;
    if (Player.isOpen()) Player.close();
    Api.leaveProfile();
    openProfiles('This profile is locked. Enter its PIN again.');
  };

  function openDetails(id) {
    var sheets = Sheets.stash(), f = Focus.get(); // the focus is back under the sheets now
    history.push({ view: view, id: detailsId, sheets: sheets, focusId: f && f.getAttribute('data-id'), focusAction: f && f.getAttribute('data-action') });
    render('details', id);
    Focus.reset();
    Focus.first('.details .btn');
    var t = Views.title(id);
    if (!t.fromApi) return;
    // Fill in the title page (GET /titles/{slug}, episodes, similar) and redraw.
    loadDetails(t);
    Api.similar(t, function (list) { t.similarList = list; redrawDetails(id); });
  }

  function redrawDetails(id, selector) {
    if (detailsId !== id || Player.isOpen()) return;
    render('details', id);
    Focus.reset();
    Focus.first(selector && document.querySelector(selector) ? selector : '.details .btn');
  }

  function loadDetails(t) {
    Api.loadTitle(t, function (err) {
      t.error = err ? (err.code === 'TITLE_NOT_FOUND' ? 'This title isn\'t available.' : err.message) : null;
      redrawDetails(t.id);
    });
  }

  /* Rating and reporting need a profile. */
  function rate(t) {
    if (!Api.profile()) { needSignIn(); return; }
    Sheets.rate(t, function () { redrawDetails(t.id, '#page [data-action="rate"]'); });
  }
  function report(t) {
    if (!Api.profile()) { needSignIn(); return; }
    Sheets.report(t.id, null, t.title);
  }
  function openLink(idOrSlug) {
    Api.resolve(idOrSlug, function (err, t) {
      if (err) toast(err.code === 'TITLE_NOT_FOUND' ? 'This title isn\'t available.' : err.message); else openDetails(t.id);
    });
  }

  function toggleList(t) {
    if (!t.fromApi) { toast('Added ' + t.title + ' to My List'); return; }
    if (!Api.profile()) { needSignIn(); return; }
    Api.toggleList(t, function (err, inList) {
      toast(err ? err.message : (inList ? 'Added to My List' : 'Removed from My List'));
      redrawDetails(t.id, '#page [data-action="mylist"]');
    });
  }

  /* Playing needs a login, even for free titles. */
  function needSignIn() {
    if (Api.user()) { openProfiles(); return; }
    showTab('account');
    toast('Sign in to watch');
  }

  var opening = false;
  /* [ep] = { id, label } for an episode card. A 402 opens the paywall. */
  function play(t, trailerOnly, ep) {
    if (!t.fromApi) { Player.open(t); return; }
    if (!trailerOnly && !Api.profile()) { needSignIn(); return; }
    if (opening) return;
    opening = true;
    var from = view;
    function opened(err, src) {
      opening = false;
      if (view !== from) { Api.endSession(src); return; } // left the page meanwhile
      if (err && solve(err, t, trailerOnly, ep)) return;
      if (err || !src) { toast(err && err.code !== 'TRAILER_NOT_FOUND' ? err.message : t.title + ' is coming soon to IMAXX TV'); return; }
      Player.open(src, function () {
        // Fresh Resume label, episode progress and continue-watching row.
        if (trailerOnly) return;
        if (view === 'details' && detailsId === t.id) loadDetails(t);
        else if (view === 'home') refreshHome();
      });
    }
    if (trailerOnly) Api.trailer(t, opened); else Api.play(t, ep || null, opened);
  }

  /* Opens the page for a 402 (subscribe) or a 409 (too many screens); they play again after. */
  function solve(err, t, trailerOnly, ep) {
    function again() { play(t, trailerOnly, ep); }
    if (err.status === 402) openPaywall(t, err, again);
    else if (err.code === 'SCREEN_LIMIT_REACHED') Sheets.screens(err, again);
    else return false;
    return true;
  }
  Player.onProblem = function (err, t, ep) { Player.close(); solve(err, t, false, ep); };

  function runSearch() {
    var results = document.getElementById('results');
    if (!results) return;
    if (!Api.live) { results.innerHTML = Views.searchResults(query); return; }
    var seq = ++searchSeq;
    clearTimeout(searchTimer);
    searchTimer = setTimeout(function () {
      Api.search(query, function (err, list) {
        if (seq !== searchSeq || !document.getElementById('results')) return;
        document.getElementById('results').innerHTML = err
          ? '<div class="empty-msg">' + (err.code === 'RATE_LIMITED' ? 'Too many searches. Try again soon.' : err.message) + '</div>'
          : Views.searchResults(query, list);
      });
    }, 400);
  }

  function back() {
    if (Player.isOpen()) { Player.close(); return; }
    if (view === 'paywall') { closePaywall(); return; }
    if (view === 'pay') { closePay(); return; }
    if (view === 'pin') { openProfiles(); return; }
    if (view === 'profiles') { if (Api.profile() || !Api.user()) showTab('home'); else Platform.exitApp(); return; }
    if (history.length) {
      var prev = history.pop();
      render(prev.view, prev.id);
      Focus.reset();
      var sel = prev.focusAction ? '#page .focusable' + (prev.focusId ? '[data-id="' + prev.focusId + '"]' : '') + '[data-action="' + prev.focusAction + '"]' : '#page .focusable';
      Focus.first(document.querySelector(sel) ? sel : '#page .focusable');
      Sheets.restore(prev.sheets);
      return;
    }
    if (tab !== 'home') { showTab('home'); return; }
    Platform.exitApp();
  }

  function activate(el) {
    var action = el.getAttribute('data-action');
    var id = el.getAttribute('data-id');
    if (action === 'sheet') Sheets.pick(el.getAttribute('data-value'));
    else if (action === 'rate') rate(Views.title(id));
    else if (action === 'report') report(Views.title(id));
    else if (action === 'person') Sheets.person(id, el.textContent);
    else if (action === 'category') Sheets.browse(el.textContent, { category: id });
    else if (action === 'browse') Sheets.browse(C.menus[id].name, C.menus[id].filter);
    else if (action === 'inbox') Sheets.inbox(openLink);
    else if (action === 'help') Sheets.help(Api.settings);
    else if (action === 'open') openDetails(id);
    else if (action === 'play' || action === 'trailer') {
      var ep = el.getAttribute('data-episode');
      play(Views.title(id), action === 'trailer', ep && { id: ep, label: el.getAttribute('data-label') });
    }
    else if (action === 'mylist') toggleList(Views.title(id));
    else if (action === 'season') {
      var n = Number(el.getAttribute('data-season'));
      Api.loadSeason(Views.title(id), n, function () { redrawDetails(id, '#page [data-season="' + n + '"]'); });
    }
    else if (action === 'profiles') openProfiles();
    else if (action === 'profile') people.forEach(function (p) { if (p.id === id) openProfile(p); });
    else if (action === 'digit') digit(el.getAttribute('data-key'));
    else if (action === 'pay') payFromPaywall(el.getAttribute('data-kind'));
    else if (action === 'plans') Sheets.plans(openPay);
    else if (action === 'retrypay') { wall = bill.wall; openPay(bill.order); }
    else if (action === 'closepay') closePay();
    else if (action === 'closepaywall') closePaywall();
    else if (action === 'newcode') startSignIn();
    else if (action === 'setaudio' || action === 'setsubs' || action === 'setnext') {
      if (action === 'setaudio') PlaySettings.nextAudio(); else if (action === 'setsubs') PlaySettings.nextSubtitles(); else PlaySettings.toggleAutoplay();
      render('account');
      Focus.reset();
      Focus.first('[data-action="' + action + '"]');
    }
    else if (action === 'signout') Api.signOut(function () { showTab('home'); refreshHome(); });
    else if (action === 'type' || action === 'backspace' || action === 'clear') {
      if (action === 'type') query += el.getAttribute('data-key');
      else if (action === 'backspace') query = query.slice(0, -1);
      else query = '';
      var q = document.getElementById('query');
      q.textContent = query || 'Search titles, genres, cast';
      q.className = 'query' + (query ? '' : ' empty');
      runSearch();
    }
  }

  function toast(msg) {
    var o = document.getElementById('overlay');
    o.innerHTML = '<div class="toast">' + msg.replace(/</g, '&lt;') + '</div>';
    clearTimeout(toastTimer);
    toastTimer = setTimeout(function () { o.innerHTML = ''; }, 2500);
  }
  var toastTimer = null;
  window.Toast = toast;

  // Focusing a tab switches the page (like the Flutter TV app).
  // Focusing a card on Home updates the hero + backdrop.
  Focus.onChange(function (el) {
    if (Sheets.isOpen()) return;
    var t = el.getAttribute('data-tab');
    if (t && t !== tab) { showTab(t, true); return; }
    if (view === 'home' && el.classList.contains('card')) {
      var title = Views.title(el.getAttribute('data-id'));
      setBackdrop(title);
      document.getElementById('hero-info').innerHTML = Views.heroInfo(title);
    }
  });

  document.addEventListener('keydown', function (e) {
    if (Sheets.isOpen()) {
      var k = Platform.keyName(e), on = Focus.get();
      if (!k) return;
      e.preventDefault();
      if (k === 'back') { if (!Sheets.back()) Platform.exitApp(); }
      else if (k === 'ok') { if (on) activate(on); }
      else if (k === 'left' || k === 'right' || k === 'up' || k === 'down') Focus.move(k);
      return;
    }
    // Number keys on the remote type the PIN.
    if (view === 'pin' && e.keyCode >= 48 && e.keyCode <= 57) { digit(String(e.keyCode - 48)); e.preventDefault(); return; }
    var name = Platform.keyName(e);
    if (!name) return;
    e.preventDefault();
    if (Player.isOpen()) { Player.key(name); return; }
    if (name === 'back') back();
    else if (name === 'ok') { var f = Focus.get(); if (f) activate(f); }
    else if (name === 'left' || name === 'right' || name === 'up' || name === 'down') Focus.move(name);
  });

  // Pointer remotes (LG Magic Remote) and mouse testing.
  document.addEventListener('click', function (e) {
    var el = e.target.closest ? e.target.closest('.focusable') : null;
    if (!el) return;
    Focus.set(el);
    if (!el.getAttribute('data-tab')) activate(el);
  });

  // Swap in the API catalogue once it has published titles (bundled until then).
  function refreshHome() {
    Api.loadHome(function (live) {
      if (!live || view !== 'home' || Player.isOpen()) return;
      if (!C.menus) loadMenus();
      render('home');
      Focus.reset();
      Focus.first('.hero .btn');
    });
  }

  function loadMenus() {
    C.menus = [];
    Api.menus(function (list) {
      C.menus = list;
      if (!list.length || view !== 'home' || Player.isOpen()) return;
      var end = document.querySelector('#page .scroller'), box = document.createElement('div');
      box.innerHTML = Views.browseChips();
      end.appendChild(box.firstChild);
    });
  }

  /* Maintenance and forced updates cover the app; "Try again" asks again. */
  function checkStatus() {
    Api.config(function (err, cfg) { if (!err) cover(cfg); });
  }
  function cover(cfg) {
    var was = Sheets.gated();
    Sheets.status(cfg, checkStatus);
    if (Sheets.gated()) { if (Player.isOpen()) Player.close(); }
    else if (was) { if (Api.user() && !people.length) openProfiles(); else if (view === 'home') refreshHome(); }
  }
  Api.onMaintenance = function (message) {
    if (!Sheets.gated()) cover({ maintenance: { enabled: true, message: message } });
  };

  showTab('home');
  checkStatus();
  if (Api.user()) openProfiles(); // signed in on an earlier run
  else refreshHome();
})();
