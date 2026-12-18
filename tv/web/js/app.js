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

  function render(view, id) {
    detailsId = view === 'details' ? id : null;
    nav.style.display = view === 'details' ? 'none' : '';
    page.style.top = view === 'details' ? '0' : '130px';
    if (view === 'home') { page.innerHTML = Views.home(); setBackdrop(Views.title(C.hero[0])); }
    else if (view === 'details') { page.innerHTML = Views.details(id); setBackdrop(Views.title(id)); }
    else if (view === 'search') { page.innerHTML = Views.search(query); setBackdrop(null); }
    else if (view === 'mylist') { page.innerHTML = Views.myList(); setBackdrop(null); }
    else { page.innerHTML = Views.account(); setBackdrop(null); }
  }

  function showTab(name, keepFocus) {
    tab = name;
    history = [];
    setTabUI();
    render(name);
    if (!keepFocus) Focus.first(name === 'home' ? '.hero .btn' : name === 'search' ? '.key' : '#page .focusable');
  }

  function openDetails(id) {
    var f = Focus.get();
    history.push({ view: tab, focusId: f && f.getAttribute('data-id'), focusAction: f && f.getAttribute('data-action') });
    render('details', id);
    Focus.reset();
    Focus.first('.details .btn');
    var t = Views.title(id);
    if (!t.fromApi) return;
    // Fill in the title page (GET /titles/{slug}, episodes, similar) and redraw.
    function redraw() {
      if (detailsId !== id || Player.isOpen()) return;
      render('details', id);
      Focus.reset();
      Focus.first('.details .btn');
    }
    Api.loadTitle(t, function (err) {
      t.error = err ? (err.code === 'TITLE_NOT_FOUND' ? 'This title isn\'t available.' : err.message) : null;
      redraw();
    });
    Api.similar(t, function (list) { t.similarList = list; redraw(); });
  }

  function play(t, trailerOnly) {
    if (!t.fromApi) { Player.open(t); return; }
    // The main video needs the playback API (Part 8); Play opens the trailer until then.
    Api.trailer(t, function (err, url) {
      if (err || !url) { toast(err && err.code !== 'TRAILER_NOT_FOUND' ? err.message : t.title + ' is coming soon to IMAXX TV'); return; }
      Player.open({ title: t.title + ' · Trailer', src: url });
    });
  }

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
    if (history.length) {
      var prev = history.pop();
      render(prev.view);
      Focus.reset();
      var sel = prev.focusId ? '#page .focusable[data-id="' + prev.focusId + '"][data-action="' + prev.focusAction + '"]' : '#page .focusable';
      Focus.first(document.querySelector(sel) ? sel : '#page .focusable');
      return;
    }
    if (tab !== 'home') { showTab('home'); return; }
    Platform.exitApp();
  }

  function activate(el) {
    var action = el.getAttribute('data-action');
    var id = el.getAttribute('data-id');
    if (action === 'open') openDetails(id);
    else if (action === 'play' || action === 'trailer') play(Views.title(id));
    else if (action === 'mylist') toast('Added ' + Views.title(id).title + ' to My List'); // TODO(api): /me/watchlist needs TV sign-in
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
    setTimeout(function () { o.innerHTML = ''; }, 2500);
  }

  // Focusing a tab switches the page (like the Flutter TV app).
  // Focusing a card on Home updates the hero + backdrop.
  Focus.onChange(function (el) {
    var t = el.getAttribute('data-tab');
    if (t && t !== tab) { showTab(t, true); return; }
    if (tab === 'home' && !history.length && el.classList.contains('card')) {
      var title = Views.title(el.getAttribute('data-id'));
      setBackdrop(title);
      document.getElementById('hero-info').innerHTML = Views.heroInfo(title);
    }
  });

  document.addEventListener('keydown', function (e) {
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

  showTab('home');

  // Swap in the API catalogue once it has published titles (bundled until then).
  Api.loadHome(function (live) {
    if (!live || tab !== 'home' || history.length || Player.isOpen()) return;
    render('home');
    Focus.reset();
    Focus.first('.hero .btn');
  });
})();
