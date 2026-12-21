/* Full-screen player. OK / Play-Pause toggles, ← → seek 10 s, ↓ audio & subtitles, Back closes.
   Plays bundled MP4s or a source from Api.play / Api.trailer (signed HLS): Tizen and webOS
   <video> play HLS natively. Main videos report progress (15 s) and keep their playback
   session alive (60 s). No DRM at launch (docs/platform-parity.md §4). */
(function () {
  'use strict';

  var el, video, chrome, fill, timeLeft, timeRight, state, caption, panel, message, hideTimer, beatTimer;
  var source = null, cues = [], subtitle = null, options = [], cursor = 0, applied = false;
  var savedAt = 0, reloadedAt = 0, startAt = 0, onClosed = null;

  function now() { return new Date().getTime(); }
  function esc(s) { return String(s).replace(/&/g, '&amp;').replace(/</g, '&lt;'); }

  function fmt(s) {
    if (!isFinite(s)) s = 0;
    s = Math.floor(s);
    var m = Math.floor(s / 60), r = s % 60;
    return (m < 10 ? '0' : '') + m + ':' + (r < 10 ? '0' : '') + r;
  }

  function build() {
    el = document.createElement('div');
    el.id = 'player';
    el.innerHTML = '<video playsinline></video><div class="caption-line"></div><div class="message"></div>' +
      '<div class="chrome"><div class="ptitle"></div>' +
      '<div class="bar"><span class="state">❚❚</span><span class="t0">00:00</span>' +
      '<div class="track"><i></i></div><span class="t1">00:00</span></div>' +
      '<div class="hint">OK&nbsp; play / pause &nbsp;&nbsp;&nbsp; ◀ ▶&nbsp; 10 s &nbsp;&nbsp;&nbsp; ▼&nbsp; audio &amp; subtitles &nbsp;&nbsp;&nbsp; BACK&nbsp; exit</div></div>' +
      '<div class="tracks"></div>';
    document.getElementById('stage').appendChild(el);
    video = el.querySelector('video');
    chrome = el.querySelector('.chrome');
    fill = el.querySelector('.track i');
    timeLeft = el.querySelector('.t0');
    timeRight = el.querySelector('.t1');
    state = el.querySelector('.state');
    caption = el.querySelector('.caption-line');
    panel = el.querySelector('.tracks');
    message = el.querySelector('.message');
    video.addEventListener('loadedmetadata', function () {
      if (startAt > 0 && startAt < (video.duration || Infinity)) video.currentTime = startAt;
      startAt = 0;
      if (!applied) { applied = true; applyPrefs(); }
    });
    video.addEventListener('timeupdate', function () {
      update();
      if (source && !video.paused && now() - savedAt > 15000) save();
    });
    video.addEventListener('play', update);
    video.addEventListener('pause', function () { update(); showChrome(); save(); });
    video.addEventListener('ended', showChrome);
    video.addEventListener('error', failed);
  }

  function save(cb) {
    savedAt = now();
    if (source) Api.saveProgress(source, video.currentTime, video.duration, cb);
    else if (cb) cb();
  }

  function update() {
    var d = video.duration || 0;
    fill.style.width = (d ? (video.currentTime / d) * 100 : 0) + '%';
    timeLeft.textContent = fmt(video.currentTime);
    timeRight.textContent = fmt(d);
    state.textContent = video.paused ? '▶' : '❚❚';
    var t = video.currentTime, text = '';
    for (var i = 0; i < cues.length; i++) if (t >= cues[i].from && t < cues[i].to) text = cues[i].text;
    caption.innerHTML = text ? '<span>' + esc(text).replace(/\n/g, '<br>') + '</span>' : '';
  }

  function showChrome() {
    chrome.classList.remove('hidden');
    clearTimeout(hideTimer);
    hideTimer = setTimeout(function () { if (!video.paused) chrome.classList.add('hidden'); }, 4000);
  }

  function toggle() { if (video.paused) start(); else video.pause(); showChrome(); }
  function start() {
    var p = video.play();
    if (p && p.catch) p.catch(function () { /* autoplay blocked in a desktop browser — OK starts it */ });
  }
  function seek(sec) {
    var t = video.currentTime + sec;
    video.currentTime = Math.max(0, Math.min(video.duration || 0, t));
    save();
    showChrome();
  }

  function attach(t) {
    source = t.src ? t : null;
    message.textContent = '';
    el.querySelector('.ptitle').textContent = t.title;
    // The API only allows cross-origin reads in CORS mode; bundled files must not ask for it.
    if (t.src) video.setAttribute('crossorigin', 'anonymous'); else video.removeAttribute('crossorigin');
    startAt = t.startAt || 0;
    savedAt = now();
    video.src = t.src || ('media/' + t.trailer);
    clearInterval(beatTimer);
    if (source && source.sessionId) beatTimer = setInterval(function () { Api.heartbeat(source); }, 60000);
    start();
  }

  /* Signed links expire (403 STREAM_LINK_EXPIRED) and <video> doesn't say why it failed:
     ask for one new link, at most once a minute, and carry on from the same second. */
  function failed() {
    if (!video.getAttribute('src')) return;
    var old = source;
    if (!old || !old.reload || now() - reloadedAt < 60000) { message.textContent = 'This video could not be played.'; return; }
    reloadedAt = now();
    var at = video.currentTime || startAt;
    Api.endSession(old);
    old.sessionId = null;
    old.reload(function (err, next) {
      if (source !== old) { Api.endSession(next); return; } // closed meanwhile
      if (err || !next) { message.textContent = err ? err.message : 'This video could not be played.'; return; }
      next.startAt = at;
      attach(next);
    });
  }

  /* ---- audio & subtitles ---- */

  /* Account → audio language and subtitles, applied once when a video starts. Dolby is up to the
     TV: Tizen / webOS / VIDAA pass it to the speakers by themselves when a stream has it. */
  var LANGS = [['en', 'English'], ['hi', 'हिन्दी'], ['mr', 'मराठी'], ['ta', 'தமிழ்'], ['te', 'తెలుగు'],
    ['bn', 'বাংলা'], ['kn', 'ಕನ್ನಡ'], ['ml', 'മലയാളം'], ['gu', 'ગુજરાતી']];
  var prefs = (function () {
    try { return JSON.parse(window.localStorage.getItem('imaxx.settings')) || {}; } catch (e) { return {}; }
  })();
  function sameLang(a, b) { return !!a && !!b && String(a).toLowerCase().split(/[-_]/)[0] === String(b).toLowerCase().split(/[-_]/)[0]; }
  function cycle(key) {
    var codes = [null], i;
    for (i = 0; i < LANGS.length; i++) codes.push(LANGS[i][0]);
    prefs[key] = codes[(codes.indexOf(prefs[key] || null) + 1) % codes.length];
    try { window.localStorage.setItem('imaxx.settings', JSON.stringify(prefs)); } catch (e) { /* kept in memory */ }
  }
  function langName(code, none) {
    for (var i = 0; i < LANGS.length; i++) if (LANGS[i][0] === code) return LANGS[i][1];
    return none;
  }
  window.PlaySettings = {
    audio: function () { return langName(prefs.audio, 'Original'); },
    subtitles: function () { return langName(prefs.subtitles, 'Off'); },
    nextAudio: function () { cycle('audio'); },
    nextSubtitles: function () { cycle('subtitles'); }
  };
  function applyPrefs() {
    var subs = (source && source.subtitles) || [], audio = video.audioTracks || [], i, k;
    if (prefs.subtitles) for (i = 0; i < subs.length; i++) if (sameLang(subs[i].languageCode, prefs.subtitles)) { setSubtitle(subs[i].url); break; }
    if (prefs.audio && audio.length > 1) for (i = 0; i < audio.length; i++) if (sameLang(audio[i].language, prefs.audio)) {
      for (k = 0; k < audio.length; k++) audio[k].enabled = k === i;
      break;
    }
  }

  function openTracks() {
    options = [];
    var audio = video.audioTracks || [], i;
    function addAudio(track, n) {
      options.push({ group: 'Audio', label: track.label || track.language || 'Audio ' + (n + 1), on: !!track.enabled, pick: function () {
        for (var k = 0; k < audio.length; k++) audio[k].enabled = k === n;
      } });
    }
    if (audio.length > 1) for (i = 0; i < audio.length; i++) addAudio(audio[i], i);
    var subs = (source && source.subtitles) || [];
    if (subs.length) options.push({ group: 'Subtitles', label: 'Off', on: !subtitle, pick: function () { setSubtitle(null); } });
    subs.forEach(function (s) {
      options.push({ group: 'Subtitles', label: s.label || s.languageCode, on: subtitle === s.url, pick: function () { setSubtitle(s.url); } });
    });
    if (!options.length) return false;
    cursor = 0;
    options.forEach(function (o, n) { if (o.on && o.group === options[0].group) cursor = n; });
    drawTracks();
    return true;
  }
  function drawTracks() {
    var group = '';
    panel.innerHTML = options.map(function (o, n) {
      var head = o.group !== group ? '<h2>' + o.group + '</h2>' : '';
      group = o.group;
      return head + '<div class="opt' + (n === cursor ? ' focused' : '') + '">' + esc(o.label) + (o.on ? ' ✓' : '') + '</div>';
    }).join('');
    panel.classList.add('open');
  }
  function closeTracks() { panel.classList.remove('open'); }
  function setSubtitle(url) {
    subtitle = url;
    cues = [];
    if (url) Api.subtitles(url, function (list) { if (subtitle === url) cues = list; });
    update();
  }

  window.Player = {
    isOpen: function () { return !!el && el.classList.contains('open'); },
    /* [closed] runs after the player closed and the last position is saved. */
    open: function (t, closed) {
      if (!el) build();
      onClosed = closed || null;
      reloadedAt = 0;
      applied = false;
      setSubtitle(null);
      closeTracks();
      el.classList.add('open');
      attach(t);
      showChrome();
    },
    close: function () {
      var done = onClosed, old = source;
      onClosed = null;
      save(function () { if (done) done(); });
      source = null;
      clearInterval(beatTimer);
      Api.endSession(old);
      video.pause();
      video.removeAttribute('src');
      video.load();
      el.classList.remove('open');
    },
    // Returns true when the key was handled.
    key: function (name) {
      if (panel.classList.contains('open')) {
        if (name === 'up' || name === 'down') { cursor = Math.max(0, Math.min(options.length - 1, cursor + (name === 'up' ? -1 : 1))); drawTracks(); }
        else if (name === 'ok') { options[cursor].pick(); closeTracks(); }
        else if (name === 'back' || name === 'left') closeTracks();
        return true;
      }
      if (name === 'ok' || name === 'playPause') toggle();
      else if (name === 'play') { start(); showChrome(); }
      else if (name === 'pause') { video.pause(); showChrome(); }
      else if (name === 'left' || name === 'rewind') seek(-10);
      else if (name === 'right' || name === 'forward') seek(10);
      else if (name === 'down') { if (!openTracks()) showChrome(); }
      else if (name === 'up') showChrome();
      else if (name === 'back' || name === 'stop') { this.close(); return 'closed'; }
      else return false;
      return true;
    }
  };
})();
