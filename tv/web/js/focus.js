/* Spatial navigation: arrow keys move focus to the nearest .focusable element
   in that direction. Rails and the page scroll so the focused item stays in view. */
(function () {
  'use strict';

  var current = null;
  var listeners = [];

  function rect(el) { return el.getBoundingClientRect(); }

  function visible(el) {
    if (!el.offsetParent && el.style.position !== 'fixed') return false;
    return !el.closest('[data-hidden]');
  }

  function candidates() {
    // An open sheet (sheets.js) keeps the focus to itself.
    var all = (document.querySelector('#sheet.open') || document).querySelectorAll('.focusable');
    var out = [];
    for (var i = 0; i < all.length; i++) if (visible(all[i])) out.push(all[i]);
    return out;
  }

  function set(el) {
    if (!el || el === current) return;
    if (current) current.classList.remove('focused');
    current = el;
    el.classList.add('focused');
    scrollIntoView(el);
    listeners.forEach(function (fn) { fn(el); });
  }

  // Keep the focused card inside its rail and the rail inside the page.
  function scrollIntoView(el) {
    var track = el.closest('.track');
    if (track) {
      var wrap = track.parentNode;
      var x = parseFloat(track.getAttribute('data-x') || '0');
      var itemLeft = el.offsetLeft;
      var view = wrap.clientWidth;
      var pad = 96;
      if (itemLeft + x < pad) x = pad - itemLeft;
      if (itemLeft + el.offsetWidth + x > view - pad) x = view - pad - itemLeft - el.offsetWidth;
      if (x > 0) x = 0;
      track.setAttribute('data-x', x);
      track.style.transform = 'translateX(' + x + 'px)';
    }
    var scroller = el.closest('.scroller');
    if (scroller) {
      var page = scroller.parentNode;
      var y = parseFloat(scroller.getAttribute('data-y') || '0');
      var top = offsetTopWithin(el.closest('.rail, .hero, .details, .vrow') || el, scroller);
      var h = page.clientHeight;
      var target = -(top - h * 0.25);
      var maxScroll = Math.max(0, scroller.scrollHeight - h);
      if (target > 0) target = 0;
      if (target < -maxScroll) target = -maxScroll;
      if (target !== y) {
        scroller.setAttribute('data-y', target);
        scroller.style.transform = 'translateY(' + target + 'px)';
      }
    }
  }

  function offsetTopWithin(el, ancestor) {
    var y = 0;
    while (el && el !== ancestor) { y += el.offsetTop; el = el.offsetParent; }
    return y;
  }

  function move(dir) {
    if (!current) { set(candidates()[0]); return; }
    var from = rect(current);
    var cx = from.left + from.width / 2, cy = from.top + from.height / 2;
    var best = null, bestScore = Infinity;
    candidates().forEach(function (el) {
      if (el === current) return;
      var r = rect(el);
      var x = r.left + r.width / 2, y = r.top + r.height / 2;
      var primary, secondary;
      if (dir === 'left') { if (r.right > from.left + 1) return; primary = from.left - r.right; secondary = Math.abs(y - cy); }
      else if (dir === 'right') { if (r.left < from.right - 1) return; primary = r.left - from.right; secondary = Math.abs(y - cy); }
      else if (dir === 'up') { if (r.bottom > from.top + 1) return; primary = from.top - r.bottom; secondary = Math.abs(x - cx); }
      else { if (r.top < from.bottom - 1) return; primary = r.top - from.bottom; secondary = Math.abs(x - cx); }
      // Vertical moves prefer the item nearest horizontally (next rail, same column).
      var score = dir === 'up' || dir === 'down' ? primary * 3 + secondary : primary + secondary * 3;
      if (score < bestScore) { bestScore = score; best = el; }
    });
    if (best) set(best);
  }

  window.Focus = {
    get: function () { return current; },
    set: set,
    move: move,
    reset: function () { current = null; },
    first: function (selector) {
      var el = document.querySelector(selector), sheet = document.querySelector('#sheet.open');
      if (sheet && !sheet.contains(el)) el = sheet.querySelector('.focused') || sheet.querySelector('.focusable');
      if (el) set(el); else { current = null; set(candidates()[0]); }
    },
    onChange: function (fn) { listeners.push(fn); }
  };
})();
