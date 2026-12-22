/* Platform layer: remote key codes and exit/back behaviour for each TV OS.
   Everything platform-specific lives here so the rest of the app is shared. */
(function () {
  'use strict';

  var ua = navigator.userAgent || '';
  var platform =
    typeof window.tizen !== 'undefined' || /Tizen/i.test(ua) ? 'tizen' :
    typeof window.webOS !== 'undefined' || typeof window.PalmSystem !== 'undefined' || /Web0S|webOS/i.test(ua) ? 'webos' :
    /VIDAA|Hisense/i.test(ua) ? 'vidaa' :
    'browser';

  // Logical key → key codes on the different remotes (plus a PC keyboard for testing).
  var KEYS = {
    left: [37], up: [38], right: [39], down: [40],
    ok: [13, 32],
    back: [10009 /* Tizen */, 461 /* webOS */, 8 /* VIDAA, browser Backspace */, 27 /* Esc */],
    playPause: [10252 /* Tizen */, 179 /* media key */],
    play: [415],
    pause: [19],
    stop: [413],
    rewind: [412],
    forward: [417],
    next: [10233 /* Tizen */, 176 /* media key */]
  };

  var byCode = {};
  Object.keys(KEYS).forEach(function (name) {
    KEYS[name].forEach(function (code) { byCode[code] = name; });
  });

  // Samsung only delivers media keys to apps that register them.
  if (platform === 'tizen') {
    try {
      ['MediaPlayPause', 'MediaPlay', 'MediaPause', 'MediaStop', 'MediaRewind', 'MediaFastForward', 'MediaTrackNext'].forEach(function (k) {
        window.tizen.tvinputdevice.registerKey(k);
      });
    } catch (e) { /* not available in the emulator / browser */ }
  }

  function exitApp() {
    try {
      if (platform === 'tizen') { window.tizen.application.getCurrentApplication().exit(); return; }
      if (platform === 'webos' && window.webOS && window.webOS.platformBack) { window.webOS.platformBack(); return; }
      window.close();
    } catch (e) { window.close(); }
  }

  window.Platform = {
    name: platform,
    keyName: function (e) { return byCode[e.keyCode] || null; },
    exitApp: exitApp
  };
})();
