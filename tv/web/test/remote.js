/* Remote-control test of the web TV app with a made-up API. In a desktop browser:
     cd tv/web && python3 -m http.server 8792, open http://localhost:8792, then in the console:
     document.body.appendChild(Object.assign(document.createElement('script'), { src: 'test/remote.js' }))
   Results: window.testResults (all lines should start with "ok"). Not part of the packages. */
(async function () {
  IMAXX_CATALOG.menus = null; // staging may have answered already
  const calls = [], mode = {}, out = [];
  const card = i => ({ id: 't' + i, type: 'movie', title: 'Film ' + i, slug: 'film-' + i, shortSynopsis: 'Story ' + i, ageRating: 'UA13', releaseYear: 2024 });
  // From memory: Python's web server can't seek.
  const video = URL.createObjectURL(await (await fetch('media/' + Object.values(IMAXX_CATALOG.titles).find(t => t.trailer).trailer)).blob());
  function answer(m, path) {
    const q = path.split('?')[0], fixed = mode[m + ' ' + q];
    if (fixed) return fixed();
    if (q === '/auth/device/code') return { deviceCode: 'd', userCode: 'ABCD-1234', interval: 0.05, expiresIn: 600, verificationUrl: 'http://localhost' };
    if (q === '/auth/device/token') return { status: 'approved', accessToken: 'a', refreshToken: 'r', user: { name: 'Test' } };
    if (q === '/profiles') return { profiles: [{ id: 'p1', name: 'One' }] };
    if (q === '/profiles/p1') return { id: 'p1', name: 'One' };
    if (q === '/home') return { rows: [{ id: 'r', type: 'row', title: 'Hits', subtitle: 'This week', cardStyle: 'poster', items: [1, 2, 3, 4, 5].map(card) }] };
    if (q === '/categories') return [{ name: 'Kannada', slug: 'kannada' }];
    if (q === '/genres') return [{ name: 'Drama', slug: 'drama' }];
    if (q === '/browse') {
      const page = Number((/page=(\d+)/.exec(path) || [0, 1])[1]);
      return { items: Array.from({ length: page === 3 ? 4 : 28 }, (_, i) => card(100 * page + i)), page: page, limit: 28, total: 60 };
    }
    if (/^\/titles\/[^/]+$/.test(q)) {
      return Object.assign(card(1), {
        synopsis: 'Long', genres: [{ name: 'Drama' }], categories: [{ name: 'Kannada', slug: 'kannada' }], isComingSoon: false,
        cast: [{ personId: 'x1', name: 'Asha' }], crew: [{ personId: 'x1', name: 'Asha', role: 'director' }, { personId: 'x2', name: 'Ravi', role: 'writer' }],
        rating: { average: 4.25, count: 8 }, viewer: { inWatchlist: false, resume: null, myReview: { rating: 4, body: 'nice' } }
      });
    }
    if (/similar$/.test(q)) return [card(8)];
    if (q === '/people/x1') return { id: 'x1', name: 'Asha', bio: 'Actor', titles: [card(1), card(9)] };
    if (/review$/.test(q)) return { review: { rating: 2 }, summary: { average: 4, count: 9 } };
    if (q === '/me/notifications') return { items: [{ id: 'n1', title: 'New', body: 'Watch', read: false, deepLink: { type: 'title', value: 'film-1' } },
      { id: 'n2', title: 'Paid', body: 'ok', read: false, deepLink: { type: 'screen', value: 'plans' } }], total: 2, unread: 2 };
    if (q === '/faqs') return [{ category: 'G', items: [{ id: 'f', question: 'How?', answer: 'Like this' }] }];
    if (q === '/pages/terms') return { title: 'Terms', body: '# Terms\n\nFirst **bold** text.\n\n- a\n- b\n\nLast' };
    if (/play$/.test(q)) return { sessionId: 's' + calls.length, heartbeatIntervalSeconds: 1, stream: { hlsUrl: video }, markers: { introStartSeconds: 0, introEndSeconds: 6 }, resume: null };
    return {};
  }
  window.XMLHttpRequest = function () {
    const x = this, h = {};
    x.open = (m, u) => { x.m = m; x.u = u.replace(/^.*\/api\/v1/, ''); };
    x.setRequestHeader = (k, v) => { h[k] = v; };
    x.send = body => {
      calls.push([x.m, x.u, body, h['X-Profile-Id']]);
      setTimeout(() => {
        const a = answer(x.m, x.u);
        x.status = (a && a.fail) || 200;
        x.responseText = JSON.stringify(a && a.fail ? { success: false, error: a } : { success: true, data: a });
        x.onload();
      }, 5);
    };
  };
  const LEFT = 37, UP = 38, DOWN = 40, OK = 13, BACK = 27;
  const wait = ms => new Promise(r => setTimeout(r, ms || 120));
  const key = async (code, ms) => { const e = new Event('keydown', { bubbles: true, cancelable: true }); e.keyCode = code; document.dispatchEvent(e); await wait(ms); };
  const press = async (sel, ms) => { Focus.set(document.querySelector(sel)); await key(OK, ms); };
  const at = () => { const f = Focus.get(); return f ? f.getAttribute('data-action') + ':' + f.textContent.trim() : 'nothing'; };
  const text = sel => { const e = document.querySelector(sel); return e ? e.textContent : null; };
  const last = re => calls.filter(c => re.test(c[1])).pop() || [];
  const count = re => calls.filter(c => re.test(c[1])).length;
  const check = (name, ok, got) => out.push((ok ? 'ok   ' : 'FAIL ') + name + (ok ? '' : '  → ' + JSON.stringify(got)));

  try {
    Focus.set(document.querySelector('[data-tab=account]')); await wait(700);
    check('sign-in opens the profiles', at().indexOf('profile:') === 0, at());
    await key(OK, 500);
    check('home row subtitle', text('.rail small') === 'This week', text('.rail small'));
    check('browse buttons on home', document.querySelectorAll('.chips .btn').length === 2, text('.chips'));

    await press('#page [data-action=browse]');
    check('browse grid', document.querySelectorAll('#sheet .card').length === 28 && at().indexOf('Movies & shows') > 0, at());
    for (let i = 0; i < 9; i++) await key(DOWN);
    check('browse loads every page', document.querySelectorAll('#sheet .card').length === 60, document.querySelectorAll('#sheet .card').length);
    const on = at();
    await key(OK, 250);
    check('title over the grid', !Sheets.isOpen() && !!document.querySelector('.details'), at());
    await key(BACK);
    check('back to the same card', Sheets.isOpen() && at() === on, [on, at()]);
    await press('#sheet [data-value=sort]');
    check('sort', /sort=release/.test(last(/^\/browse/)[1]) && at().indexOf('Release date') > 0, [last(/^\/browse/), at()]);
    await key(BACK);
    check('back on home', !Sheets.isOpen() && at() === 'browse:Kannada', at());

    await press('#page .card', 250);
    check('rating line', text('.score') === '★ 4.3', text('.score'));
    check('cast once each', text('.chips .buttons') === 'AshaRavi', text('.chips .buttons'));
    await press('[data-action=rate]');
    await key(LEFT); await key(LEFT); await key(OK, 200);
    check('rating keeps the written text', last(/review$/)[2] === '{"rating":2,"body":"nice"}' && last(/review$/)[3] === 'p1', last(/review$/));
    check('rated label', at() === 'rate:★Rated 2/5', at());
    await press('[data-action=report]');
    await key(DOWN); await key(OK);
    check('report', last(/^\/reports/)[2] === '{"titleId":"t1","reason":"buffering"}' && !Sheets.isOpen(), last(/^\/reports/));
    await press('[data-action=person]');
    check('person', text('#sheet .display') === 'Asha' && document.querySelectorAll('#sheet .card').length === 2, text('#sheet'));
    await key(BACK);

    mode['GET /titles/t1/play'] = () => ({ fail: 409, code: 'SCREEN_LIMIT_REACHED', message: 'limit', details: { activeDevices: [{ deviceId: 'd9', deviceName: 'Pixel', title: { title: 'X' } }] } });
    await press('.details [data-action=play]');
    check('screen limit', text('#sheet .display') === 'Too many screens' && at().indexOf('Pixel') > 0, at());
    delete mode['GET /titles/t1/play'];
    await key(OK, 700);
    check('stopping a device plays', last(/devices/)[0] === 'DELETE' && Player.isOpen(), last(/devices/));
    const v = document.querySelector('video');
    for (let i = 0; i < 20 && !v.duration; i++) await wait(200);
    v.currentTime = 1; await wait(400);
    check('skip intro shows', text('.offer') === 'OK  Skip intro', text('.offer'));
    await key(OK, 300);
    check('skip intro', v.currentTime >= 6, v.currentTime);
    const plays = count(/play$/);
    mode['POST ' + (last(/heartbeat/)[1] || '')] = () => ({ fail: 410, code: 'SESSION_ENDED', message: 'x' });
    await wait(2300);
    check('410 plays again', count(/play$/) > plays, last(/heartbeat/));
    await key(DOWN); await key(OK);
    check('report in the player', text('#sheet .display') === 'Report a problem' && Player.isOpen(), text('#sheet'));
    await key(BACK);
    check('back to the video', Player.isOpen() && !Sheets.isOpen(), at());
    await key(BACK, 300);
    check('back to the title', !Player.isOpen() && !!document.querySelector('.details'), at());
    await key(BACK, 300);

    // Paying on the phone (TV_QR_PAYMENTS_API.md).
    const film = { id: 't1', title: 'Film 1', price: 49, rentHours: 48 }, plan = (id, name, price) => ({ id, name, price, period: 'monthly' });
    let made = 0, state = 'pending', bought = null, item = { kind: 'rent', title: film }, site = 'https://imaxx.example';
    mode['POST /checkout/qr'] = () => { made++; state = 'pending'; return { code: 'K7QM-3XP' + made, payUrl: site + '/pay', payUrlComplete: site + '/pay?code=K7QM3XP' + made, expiresIn: 900, interval: 0.1, item }; };
    for (let i = 1; i < 9; i++) mode['GET /checkout/qr/K7QM-3XP' + i] = () => ({ status: state });
    mode['GET /me/entitlements'] = () => ({ subscription: bought });
    mode['GET /plans'] = () => [plan('basic', 'Basic', 99), plan('premium', 'Premium', 199)];
    mode['GET /titles/t1/play'] = () => ({ fail: 402, code: 'PAYMENT_REQUIRED', message: 'Pay', details: { options: { subscription: true, rent: { price: 49, windowHours: 48 }, buy: { price: 149 } } } });
    await press('#page .card', 250);
    await press('.details [data-action=play]', 200);
    check('paywall buttons', text('.paywall .buttons') === '★Subscribe⏱Rent for ₹49 · 48 h✓Buy for ₹149✕Not now', text('.paywall'));
    await key(39); await key(OK, 60);
    check('rent asks for a code', last(/^\/checkout\/qr$/)[2] === '{"kind":"rent","titleId":"t1"}', last(/^\/checkout\/qr$/));
    check('code, QR and price', text('.paycode') === 'K7QM-3XP1' && !!document.querySelector('.qr svg') && /Rent Film 1 for ₹49 · 48 hours/.test(text('.paywall')) && /imaxx.example\/pay/.test(text('.paywall')), text('.paywall'));
    state = 'opened'; await wait(200);
    check('opened', text('#paystatus') === 'Continue on your phone…' && at() === 'closepay:✕Cancel', text('#paystatus'));
    state = 'expired'; await wait(200);
    check('expired code is replaced', text('.paycode') === 'K7QM-3XP2', text('.paycode'));
    await key(BACK);
    check('Back cancels the code', last(/^\/checkout\/qr\//)[0] === 'DELETE' && last(/^\/checkout\/qr\//)[1] === '/checkout/qr/K7QM-3XP2' && /^pay:/.test(at()), [last(/^\/checkout\/qr\//), at()]);
    const polls = count(/^\/checkout\/qr\/K/); await wait(400);
    check('and stops polling', count(/^\/checkout\/qr\/K/) === polls, count(/^\/checkout\/qr\/K/));
    await key(39); await key(OK, 60);
    delete mode['GET /titles/t1/play'];
    state = 'paying'; await wait(200);
    check('paying', text('#paystatus') === 'Waiting for payment…', text('#paystatus'));
    state = 'paid'; await wait(200);
    check('paid', text('#paystatus') === 'Payment received ✔', text('#paystatus'));
    await wait(2300);
    check('paid plays the title', Player.isOpen(), at());
    await key(BACK, 300); await key(BACK, 300);

    site = 'http://localhost:3000'; item = { kind: 'change' };
    Focus.set(document.querySelector('[data-tab=account]')); await wait(300);
    await press('#page [data-action=plans]', 200);
    check('plans', text('#sheet .display') === 'Choose a plan' && document.querySelectorAll('#sheet .row').length === 3 && /₹199 \/ month/.test(text('#sheet')), text('#sheet'));
    await key(DOWN); await key(OK, 60);
    check('a plan picked here', last(/^\/checkout\/qr$/)[2] === '{"kind":"subscription","planId":"basic"}', last(/^\/checkout\/qr$/));
    check('no QR for a localhost page', !document.querySelector('.qr') && /Pay for a TV/.test(text('.paywall')), text('.paywall'));
    bought = { plan: { id: 'basic', name: 'Basic' }, source: 'razorpay', autoRenew: true };
    state = 'paid'; await wait(2600);
    check('back on the account with the plan', /Basic plan/.test(text('.plan')) && /Change plan/.test(text('.plan')), text('#page'));
    await press('#page [data-action=plans]', 200);
    await key(DOWN); await key(OK);
    check('own plan', /already on this plan/.test(text('.toast')) && Sheets.isOpen(), text('.toast'));
    await key(UP); await key(OK, 60);
    check('change, chosen on the phone', last(/^\/checkout\/qr$/)[2] === '{"kind":"change"}', last(/^\/checkout\/qr$/));
    await key(BACK);
    mode['POST /checkout/qr'] = () => ({ fail: 409, code: 'NO_SUBSCRIPTION', message: 'No plan' });
    await press('#page [data-action=plans]', 200); await key(OK, 60);
    check('an error offers Try again', at() === 'retrypay:↻Try again' && /No plan/.test(text('.paywall')), at());
    await key(BACK, 200);
    Focus.set(document.querySelector('[data-tab=home]')); await wait(300);

    Focus.set(document.querySelector('[data-tab=account]')); await wait(300);
    check('unread count', /Notifications \(2\)/.test(text('#page')), text('#page'));
    await press('#page [data-action=inbox]');
    await key(DOWN); await key(OK);
    check('plan link says phone', /on your phone/.test(text('.toast')), text('.toast'));
    await key(UP); await key(OK, 300);
    check('title link', !Sheets.isOpen() && text('.details .display') === 'Film 1', text('.details .display'));
    await key(BACK);
    check('back to the inbox', Sheets.isOpen() && document.querySelectorAll('#sheet .dot').length === 0, at());
    await key(BACK);
    Api.settings = { support: { email: 'help@example.com' }, pages: [{ slug: 'terms', title: 'Terms' }], update: { available: true, latestVersion: '2.0' } };
    await press('#page [data-action=help]');
    await key(OK);
    check('help', /help@example.com/.test(text('#sheet')) && /Like this/.test(text('#sheet')) && /version 2.0/.test(text('#sheet')), text('#sheet'));
    await key(DOWN); await key(OK);
    check('legal page', document.querySelectorAll('#sheet .para').length === 3 && text('#sheet .para b') === 'bold', text('#sheet'));
    await key(BACK); await key(BACK);
    check('back to the account', at() === 'help:?Help', at());

    mode['GET /me/entitlements'] = () => ({ fail: 503, code: 'MAINTENANCE', message: 'Back at 5' });
    mode['GET /app/config'] = () => ({ maintenance: { enabled: true, message: 'Back at 5' } });
    Api.entitlements(() => {}); await wait();
    check('maintenance cover', /Back at 5/.test(text('#sheet')) && at() === 'sheet:Try again', text('#sheet'));
    mode['GET /app/config'] = () => ({ maintenance: { enabled: false }, update: { required: true } });
    await key(OK);
    check('forced update cover', /Update IMAXX TV/.test(text('#sheet')), text('#sheet'));
    mode['GET /app/config'] = () => ({});
    await key(OK);
    check('cover goes away', !Sheets.isOpen() && !!Focus.get(), at());
    mode['GET /me/entitlements'] = () => ({ fail: 403, code: 'ACCOUNT_BLOCKED', message: 'b' });
    Api.entitlements(() => {}); await wait();
    check('blocked account signs out', /blocked/.test(text('.toast')) && !Api.user(), text('.toast'));
  } catch (e) { out.push('FAIL ' + e.stack); }
  window.localStorage.removeItem('imaxx.session');
  window.testResults = out;
})();
