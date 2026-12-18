/* Full-screen player. OK / Play-Pause toggles, ← → seek 10 s, Back closes.
   Plays bundled MP4s or the API's signed HLS trailer links ({ title, src }): Tizen and
   webOS <video> play HLS natively. TODO(video): DRM — Tizen AVPlay / webOS + VIDAA via
   Shaka Player (docs/platform-parity.md §4). */
(function () {
  'use strict';

  var el, video, chrome, fill, timeLeft, timeRight, state, hideTimer;

  function fmt(s) {
    if (!isFinite(s)) s = 0;
    s = Math.floor(s);
    var m = Math.floor(s / 60), r = s % 60;
    return (m < 10 ? '0' : '') + m + ':' + (r < 10 ? '0' : '') + r;
  }

  function build() {
    el = document.createElement('div');
    el.id = 'player';
    el.innerHTML = '<video playsinline></video>' +
      '<div class="chrome"><div class="ptitle"></div>' +
      '<div class="bar"><span class="state">❚❚</span><span class="t0">00:00</span>' +
      '<div class="track"><i></i></div><span class="t1">00:00</span></div>' +
      '<div class="hint">OK&nbsp; play / pause &nbsp;&nbsp;&nbsp; ◀ ▶&nbsp; 10 s &nbsp;&nbsp;&nbsp; BACK&nbsp; exit</div></div>';
    document.getElementById('stage').appendChild(el);
    video = el.querySelector('video');
    chrome = el.querySelector('.chrome');
    fill = el.querySelector('.track i');
    timeLeft = el.querySelector('.t0');
    timeRight = el.querySelector('.t1');
    state = el.querySelector('.state');
    video.addEventListener('timeupdate', update);
    video.addEventListener('play', update);
    video.addEventListener('pause', function () { update(); showChrome(); });
    video.addEventListener('ended', showChrome);
  }

  function update() {
    var d = video.duration || 0;
    fill.style.width = (d ? (video.currentTime / d) * 100 : 0) + '%';
    timeLeft.textContent = fmt(video.currentTime);
    timeRight.textContent = fmt(d);
    state.textContent = video.paused ? '▶' : '❚❚';
  }

  function showChrome() {
    chrome.classList.remove('hidden');
    clearTimeout(hideTimer);
    hideTimer = setTimeout(function () { if (!video.paused) chrome.classList.add('hidden'); }, 4000);
  }

  function toggle() { if (video.paused) video.play(); else video.pause(); showChrome(); }
  function seek(sec) {
    var t = video.currentTime + sec;
    video.currentTime = Math.max(0, Math.min(video.duration || 0, t));
    showChrome();
  }

  window.Player = {
    isOpen: function () { return !!el && el.classList.contains('open'); },
    open: function (t) {
      if (!el) build();
      el.querySelector('.ptitle').textContent = t.title;
      video.src = t.src || ('media/' + t.trailer);
      el.classList.add('open');
      var p = video.play();
      if (p && p.catch) p.catch(function () { /* autoplay blocked in a desktop browser — OK starts it */ });
      showChrome();
    },
    close: function () {
      video.pause();
      video.removeAttribute('src');
      video.load();
      el.classList.remove('open');
    },
    // Returns true when the key was handled.
    key: function (name) {
      if (name === 'ok' || name === 'playPause') toggle();
      else if (name === 'play') { video.play(); showChrome(); }
      else if (name === 'pause') { video.pause(); showChrome(); }
      else if (name === 'left' || name === 'rewind') seek(-10);
      else if (name === 'right' || name === 'forward') seek(10);
      else if (name === 'up' || name === 'down') showChrome();
      else if (name === 'back' || name === 'stop') { this.close(); return 'closed'; }
      else return false;
      return true;
    }
  };
})();
