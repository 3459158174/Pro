/* ProCraft web interface: the app's top bar, side bar, floating panels, gallery and touch input. */
(function () {
  'use strict';

  function $(id) { return document.getElementById(id); }
  function el(tag, cls, text) {
    var e = document.createElement(tag);
    if (cls) e.className = cls;
    if (text !== undefined && text !== null) e.textContent = text;
    return e;
  }
  function clamp(v, a, b) { return v < a ? a : (v > b ? b : v); }

  function svgIcon(name) {
    var ic = window.PC_ICONS[name];
    var NS = 'http://www.w3.org/2000/svg';
    var svg = document.createElementNS(NS, 'svg');
    svg.setAttribute('viewBox', '0 0 ' + ic.w + ' ' + ic.h);
    svg.setAttribute('aria-hidden', 'true');
    for (var i = 0; i < ic.parts.length; i++) {
      var p = ic.parts[i];
      var path = document.createElementNS(NS, 'path');
      path.setAttribute('d', p.d);
      path.setAttribute('fill', 'currentColor');
      if (p.evenOdd) path.setAttribute('fill-rule', 'evenodd');
      svg.appendChild(path);
    }
    return svg;
  }
  function catIcon(d) {
    var NS = 'http://www.w3.org/2000/svg';
    var svg = document.createElementNS(NS, 'svg');
    svg.setAttribute('viewBox', '0 0 24 24');
    var path = document.createElementNS(NS, 'path');
    path.setAttribute('d', d);
    path.setAttribute('fill', 'none');
    path.setAttribute('stroke', 'currentColor');
    path.setAttribute('stroke-width', '1.8');
    path.setAttribute('stroke-linecap', 'round');
    path.setAttribute('stroke-linejoin', 'round');
    svg.appendChild(path);
    return svg;
  }

  var state = {
    screen: 'gallery',
    panel: null,
    tool: 'paint',
    prevTool: 'paint',
    brush: null,
    cat: 'paint',
    adjustKind: null,
    artworkId: null,
    artworkName: '作品',
    modified: false,
    gallery: [],
    sat: 0,
    brushHsv: { h: 0.68, s: 0.12, v: 0.12 },
    bgHsv: { h: 0, s: 0, v: 1 },
    colorTarget: 'brush',
    standalone: false,
    sizeSlider: 0.25,
    opacitySlider: 1
  };

  var engine = null;
  var uiRefs = {};

  // ---------------------------------------------------------------- drag helper
  function bindDrag(node, onStart, onMove, onEnd) {
    var active = false, lastId = null;
    function begin(id, x, y) { active = true; lastId = id; if (onStart) onStart(x, y); }
    function move(id, x, y) { if (!active || id !== lastId) return; if (onMove) onMove(x, y); }
    function end(id) { if (!active || id !== lastId) return; active = false; lastId = null; if (onEnd) onEnd(); }
    if (window.PointerEvent) {
      node.addEventListener('pointerdown', function (e) {
        e.preventDefault(); e.stopPropagation();
        try { node.setPointerCapture(e.pointerId); } catch (err) { }
        begin(e.pointerId, e.clientX, e.clientY);
      }, false);
      node.addEventListener('pointermove', function (e) { move(e.pointerId, e.clientX, e.clientY); }, false);
      node.addEventListener('pointerup', function (e) { end(e.pointerId); }, false);
      node.addEventListener('pointercancel', function (e) { end(e.pointerId); }, false);
    } else {
      node.addEventListener('touchstart', function (e) {
        e.preventDefault(); e.stopPropagation();
        var t = e.changedTouches[0];
        begin(t.identifier, t.clientX, t.clientY);
      }, { passive: false });
      node.addEventListener('touchmove', function (e) {
        e.preventDefault();
        var t = e.changedTouches[0];
        move(t.identifier, t.clientX, t.clientY);
      }, { passive: false });
      node.addEventListener('touchend', function (e) {
        e.preventDefault();
        var t = e.changedTouches[0];
        end(t.identifier);
      }, { passive: false });
      node.addEventListener('touchcancel', function (e) {
        var t = e.changedTouches[0];
        end(t.identifier);
      }, { passive: false });
      node.addEventListener('mousedown', function (e) {
        if (e.button !== 0) return;
        e.preventDefault(); e.stopPropagation();
        begin('m', e.clientX, e.clientY);
        function mm(ev) { move('m', ev.clientX, ev.clientY); }
        function mu() { window.removeEventListener('mousemove', mm); window.removeEventListener('mouseup', mu); end('m'); }
        window.addEventListener('mousemove', mm, false);
        window.addEventListener('mouseup', mu, false);
      }, false);
    }
  }

  // ---------------------------------------------------------------- toast & modal
  var toastTimer = 0;
  function toast(msg) {
    var t = $('toast');
    t.textContent = msg;
    t.className = '';
    clearTimeout(toastTimer);
    toastTimer = setTimeout(function () { t.className = 'hidden'; }, 1600);
  }

  function closeModal() {
    var m = $('modalRoot');
    m.className = 'hidden';
    m.innerHTML = '';
  }
  function openModal(build) {
    var m = $('modalRoot');
    m.innerHTML = '';
    var box = el('div', 'modal');
    m.appendChild(box);
    m.className = '';
    build(box);
  }
  function confirmDialog(title, msg, okText, danger, onOk) {
    openModal(function (box) {
      box.appendChild(el('h3', null, title));
      if (msg) box.appendChild(el('p', null, msg));
      var bts = el('div', 'modal-btns');
      var cancel = el('button', 'btn dim', '取消'); cancel.type = 'button';
      cancel.addEventListener('click', closeModal);
      var ok = el('button', 'btn' + (danger ? ' danger' : ' accent'), okText || '确定'); ok.type = 'button';
      ok.addEventListener('click', function () { closeModal(); onOk(); });
      bts.appendChild(cancel); bts.appendChild(ok);
      box.appendChild(bts);
    });
  }
  function promptDialog(title, placeholder, initial, multiline, onOk) {
    openModal(function (box) {
      box.appendChild(el('h3', null, title));
      var input = document.createElement(multiline ? 'textarea' : 'input');
      if (!multiline) { input.type = 'text'; }
      input.placeholder = placeholder || '';
      input.value = initial || '';
      box.appendChild(input);
      var bts = el('div', 'modal-btns');
      var cancel = el('button', 'btn dim', '取消'); cancel.type = 'button';
      cancel.addEventListener('click', closeModal);
      var ok = el('button', 'btn accent', '确定'); ok.type = 'button';
      ok.addEventListener('click', function () {
        var v = input.value;
        closeModal();
        if (v && v.replace(/\s/g, '').length) onOk(v);
      });
      bts.appendChild(cancel); bts.appendChild(ok);
      box.appendChild(bts);
      setTimeout(function () { try { input.focus(); } catch (e) { } }, 60);
    });
  }

  // ---------------------------------------------------------------- storage
  var idb = null, idbFailed = false;
  function lsList() { try { return JSON.parse(localStorage.getItem('pc_art') || '[]'); } catch (e) { return []; } }
  function lsSave(rec) {
    try {
      var all = lsList(), found = false;
      for (var i = 0; i < all.length; i++) if (all[i].id === rec.id) { all[i] = rec; found = true; }
      if (!found) all.push(rec);
      localStorage.setItem('pc_art', JSON.stringify(all));
    } catch (e) { toast('存储空间不足'); }
  }
  function lsDelete(id) {
    try {
      var all = lsList().filter(function (r) { return r.id !== id; });
      localStorage.setItem('pc_art', JSON.stringify(all));
    } catch (e) { }
  }
  function withStore(mode, fn, cb) {
    if (!window.indexedDB || idbFailed) { cb(null); return; }
    if (idb) {
      var tx;
      try { tx = idb.transaction('art', mode); } catch (e) { idbFailed = true; cb(null); return; }
      fn(tx.objectStore('art'), tx, cb);
      return;
    }
    try {
      var req = window.indexedDB.open('procraft-web', 1);
      req.onupgradeneeded = function (e) {
        var db = e.target.result;
        if (!db.objectStoreNames.contains('art')) db.createObjectStore('art', { keyPath: 'id' });
      };
      req.onsuccess = function (e) { idb = e.target.result; withStore(mode, fn, cb); };
      req.onerror = function () { idbFailed = true; cb(null); };
    } catch (err) { idbFailed = true; cb(null); }
  }
  function listArt(cb) {
    withStore('readonly', function (store, tx, done) {
      var out = [];
      var rq = store.openCursor();
      rq.onsuccess = function (e) {
        var cur = e.target.result;
        if (cur) { out.push(cur.value); cur.continue(); }
        else { out.sort(function (a, b) { return a.date < b.date ? 1 : -1; }); done(out); }
      };
      rq.onerror = function () { done(null); };
    }, function (items) { cb(items || lsList()); });
  }
  function saveArt(rec, cb) {
    withStore('readwrite', function (store, tx, done) {
      try { store.put(rec); } catch (e) { done(false); return; }
      tx.oncomplete = function () { done(true); };
      tx.onerror = function () { done(false); };
    }, function (ok) { if (ok === false || ok === null) lsSave(rec); if (cb) cb(); });
  }
  function deleteArt(id, cb) {
    withStore('readwrite', function (store, tx, done) {
      store.delete(id);
      tx.oncomplete = function () { done(true); };
      tx.onerror = function () { done(false); };
    }, function (ok) { if (ok === false || ok === null) lsDelete(id); if (cb) cb(); });
  }

  // ---------------------------------------------------------------- colour helpers
  function hsvToRgb(h, s, v) { return window.PCEngine.hsvToRgb(h, s, v); }
  function rgbToHsv(r, g, b) { return window.PCEngine.rgbToHsv(r, g, b); }
  function currentHsv() { return state.colorTarget === 'bg' ? state.bgHsv : state.brushHsv; }
  function updateColorDot() {
    if (!uiRefs.dot) return;
    uiRefs.dot.style.background = window.PCEngine.hexOf(engine.color);
  }
  function applyColorFromHsv() {
    var hsv = currentHsv();
    var rgb = hsvToRgb(hsv.h, hsv.s, hsv.v);
    if (state.colorTarget === 'bg') {
      engine.setBgColor(window.PCEngine.hexOf({ r: rgb[0], g: rgb[1], b: rgb[2] }));
    } else {
      engine.setColor({ r: rgb[0], g: rgb[1], b: rgb[2] });
      updateColorDot();
    }
    if (state.panel === 'color') drawColorPanel();
  }

  // ---------------------------------------------------------------- gallery screen
  function fmtDate(iso) {
    var d = new Date(iso);
    if (isNaN(d.getTime())) return '';
    function p2(n) { return (n < 10 ? '0' : '') + n; }
    return d.getFullYear() + '/' + (d.getMonth() + 1) + '/' + d.getDate() + ' ' + p2(d.getHours()) + ':' + p2(d.getMinutes());
  }

  function refreshGallery() {
    listArt(function (items) {
      state.gallery = items || [];
      var grid = $('galGrid');
      grid.innerHTML = '';
      $('galEmpty').className = state.gallery.length ? 'hidden' : '';
      for (var i = 0; i < state.gallery.length; i++) {
        (function (rec) {
          var card = el('div', 'art-card');
          var th = el('div', 'art-thumb');
          var img = el('img');
          img.src = rec.thumb || rec.png;
          img.alt = rec.name;
          th.appendChild(img);
          card.appendChild(th);
          var meta = el('div', 'art-meta');
          meta.appendChild(el('div', 'art-name', rec.name));
          meta.appendChild(el('div', 'art-date', fmtDate(rec.date)));
          card.appendChild(meta);
          var more = el('button', 'art-more', '⋯');
          more.type = 'button';
          more.addEventListener('click', function (e) { e.stopPropagation(); artMenu(rec); }, false);
          card.appendChild(more);
          card.addEventListener('click', function () { openArtwork(rec); }, false);
          grid.appendChild(card);
        })(state.gallery[i]);
      }
    });
  }

  function artMenu(rec) {
    openModal(function (box) {
      box.appendChild(el('h3', null, rec.name));
      var b1 = el('button', 'btn', '重命名'); b1.type = 'button'; b1.style.marginBottom = '8px';
      b1.addEventListener('click', function () {
        closeModal();
        promptDialog('重命名作品', '作品名称', rec.name, false, function (name) {
          rec.name = name;
          saveArt(rec, function () { if (state.artworkId === rec.id) state.artworkName = name; refreshGallery(); });
        });
      });
      var b2 = el('button', 'btn danger', '删除'); b2.type = 'button'; b2.style.marginBottom = '8px';
      b2.addEventListener('click', function () {
        closeModal();
        confirmDialog('删除作品？', '“' + rec.name + '”将被删除，无法恢复。', '删除', true, function () {
          deleteArt(rec.id, function () { if (state.artworkId === rec.id) { state.artworkId = null; state.modified = false; } refreshGallery(); });
        });
      });
      var b3 = el('button', 'btn dim', '取消'); b3.type = 'button';
      b3.addEventListener('click', closeModal);
      box.appendChild(b1); box.appendChild(b2); box.appendChild(b3);
    });
  }

  function computeDocSize() {
    var w = window.innerWidth, h = window.innerHeight;
    var max = 1280;
    var s = max / Math.max(w, h);
    if (s > 1) s = 1;
    // Always cap to 1280 on the long side; keep screen aspect
    if (Math.max(w, h) <= max) { return { w: Math.round(w), h: Math.round(h) }; }
    return { w: Math.round(w * s), h: Math.round(h * s) };
  }

  function newArtwork() {
    var d = computeDocSize();
    engine.initDoc(d.w, d.h, '#ffffff');
    state.artworkId = null;
    state.artworkName = '作品';
    state.modified = false;
    if (state.tool === 'transform' || state.tool === 'select') setTool('paint');
    enterStudio();
  }

  function openArtwork(rec) {
    var img = new Image();
    img.onload = function () {
      var d = computeDocSize();
      engine.initDoc(d.w, d.h, '#ffffff');
      var L = engine.activeLayer();
      var fit = Math.min(d.w / img.naturalWidth, d.h / img.naturalHeight);
      var w = img.naturalWidth * fit, h = img.naturalHeight * fit;
      L.ctx.drawImage(img, (d.w - w) / 2, (d.h - h) / 2, w, h);
      L.thumbDirty = true;
      state.artworkId = rec.id;
      state.artworkName = rec.name;
      state.modified = false;
      enterStudio();
    };
    img.onerror = function () { toast('无法打开这幅作品'); };
    img.src = rec.png;
  }

  function importToNewArtwork(file) {
    var reader = new FileReader();
    reader.onload = function () {
      var img = new Image();
      img.onload = function () {
        var d = computeDocSize();
        engine.initDoc(d.w, d.h, '#ffffff');
        var L = engine.activeLayer();
        var fit = Math.min(d.w / img.naturalWidth, d.h / img.naturalHeight);
        var w = img.naturalWidth * fit, h = img.naturalHeight * fit;
        L.ctx.fillStyle = '#ffffff'; L.ctx.fillRect(0, 0, d.w, d.h);
        L.ctx.drawImage(img, (d.w - w) / 2, (d.h - h) / 2, w, h);
        L.thumbDirty = true;
        state.artworkId = null; state.artworkName = '照片'; state.modified = true;
        enterStudio();
      };
      img.onerror = function () { toast('无法读取这张图片'); };
      img.src = reader.result;
    };
    reader.readAsDataURL(file);
  }

  function saveCurrentToGallery(showToast) {
    if (!engine || !engine.docW) return;
    var c = engine.flatten();
    var tw = 480, th = Math.round(tw * engine.docH / engine.docW);
    var tc = document.createElement('canvas'); tc.width = tw; tc.height = th;
    tc.getContext('2d').drawImage(c, 0, 0, tw, th);
    var rec = {
      id: state.artworkId || ('a' + Date.now() + Math.floor(Math.random() * 1000)),
      name: state.artworkName || '作品',
      date: new Date().toISOString(),
      w: engine.docW, h: engine.docH,
      png: c.toDataURL('image/png'),
      thumb: tc.toDataURL('image/jpeg', 0.72)
    };
    saveArt(rec, function () {
      state.artworkId = rec.id;
      state.modified = false;
      if (showToast) toast('已保存到图库');
    });
  }

  function showGallery() {
    if (state.screen === 'studio') {
      if (state.tool === 'transform') { engine.commitTransform(); state.tool = 'paint'; engine.tool = 'paint'; }
      if (state.panel && state.panel === 'studio') { /* nothing */ }
      closePanel();
      hideSelbar();
      if (state.modified) saveCurrentToGallery(false);
    }
    state.screen = 'gallery';
    $('studio').className = 'screen hidden';
    $('gallery').className = 'screen';
    refreshGallery();
  }

  function enterStudio() {
    state.screen = 'studio';
    $('gallery').className = 'screen hidden';
    $('studio').className = 'screen';
    state.panel = null;
    state.adjustKind = null;
    renderPanel();
    layoutStudio();
    engine.fitView();
    updateColorDot();
    syncSideSliders();
    updateTopStates();
    hideSelbar();
  }

  // ---------------------------------------------------------------- studio DOM
  function safeAreaTop() {
    var probe = document.createElement('div');
    probe.style.cssText = 'position:fixed;left:-20px;top:-20px;width:1px;height:1px;padding-top:env(safe-area-inset-top,0px);visibility:hidden;pointer-events:none;';
    document.body.appendChild(probe);
    var v = parseFloat(getComputedStyle(probe).paddingTop) || 0;
    document.body.removeChild(probe);
    return v;
  }

  function buildStudio() {
    var inner = $('topbarInner');
    inner.innerHTML = '';

    var g = el('div', 'bar-gallery', '图库');
    g.id = 'btnGallery';
    g.addEventListener('click', function () { if (state.screen === 'studio') { showGallery(); } }, false);
    inner.appendChild(g);

    uiRefs.act = {};
    var acts = [['actions', 'actions', '操作', 36], ['adjustments', 'adjustments', '调整', 36], ['selection', 'selection', '选区', 33], ['transform', 'transform', '变换', 36]];
    for (var i = 0; i < acts.length; i++) {
      (function (a) {
        var b = el('button', 'abar'); b.type = 'button';
        b.setAttribute('aria-label', a[2]);
        var disc = el('div', 'disc');
        var svg = svgIcon(a[1]);
        svg.style.width = a[3] + 'px'; svg.style.height = a[3] + 'px';
        disc.appendChild(svg);
        b.appendChild(disc);
        b.addEventListener('click', function () { onActionButton(a[0]); }, false);
        inner.appendChild(b);
        uiRefs.act[a[0]] = b;
      })(acts[i]);
    }

    uiRefs.tool = {};
    var tools = [['paint', 'brush', '画笔'], ['smudge', 'smudge', '涂抹'], ['erase', 'erase', '橡皮'], ['layers', 'layers', '图层']];
    for (var j = 0; j < tools.length; j++) {
      (function (t) {
        var b = el('button', 'tbar'); b.type = 'button';
        b.setAttribute('aria-label', t[2]);
        b.appendChild(svgIcon(t[1]));
        b.addEventListener('click', function () {
          if (t[0] === 'layers') { hideKeyboard(); togglePanel('layers'); }
          else onToolButton(t[0]);
        }, false);
        inner.appendChild(b);
        uiRefs.tool[t[0]] = b;
      })(tools[j]);
    }

    var dot = el('button'); dot.id = 'colordot'; dot.type = 'button'; dot.setAttribute('aria-label', '颜色');
    dot.addEventListener('click', function () {
      state.colorTarget = 'brush';
      togglePanel('color');
    }, false);
    inner.appendChild(dot);
    uiRefs.dot = dot;

    buildSidebar();
  }

  function hideKeyboard() { try { if (document.activeElement && document.activeElement.blur) document.activeElement.blur(); } catch (e) { } }

  function buildSidebar() {
    var sb = $('sidebar');
    sb.innerHTML = '';
    function makeTrack(cls) {
      var s = el('div', 'side-slider ' + cls);
      var tr = el('div', 'ss-track');
      var kn = el('div', 'ss-knob');
      s.appendChild(tr); s.appendChild(kn);
      sb.appendChild(s);
      return { node: s, knob: kn };
    }
    var size = makeTrack('ss-size');
    var opac = makeTrack('ss-opacity');
    uiRefs.sizeTrack = size; uiRefs.opacTrack = opac;

    function bindSide(track, isSize) {
      function upd(clientY) {
        var r = track.node.getBoundingClientRect();
        var v = clamp((clientY - r.top) / Math.max(1, r.height), 0, 1);
        if (isSize) {
          state.sizeSlider = v; engine.sizeSlider = v;
          track.knob.style.top = ((r.height - 14) * v) + 'px';
        } else {
          state.opacitySlider = v; engine.opacitySlider = v;
          track.knob.style.top = ((r.height - 14) * v) + 'px';
        }
      }
      bindDrag(track.node, function (x, y) { upd(y); }, function (x, y) { upd(y); }, null);
    }
    bindSide(size, true);
    bindSide(opac, false);

    var undo = el('button', 'side-btn'); undo.type = 'button'; undo.setAttribute('aria-label', '撤销');
    undo.appendChild(svgIcon('undo'));
    undo.addEventListener('click', function () { if (engine.undo()) hideSelbarIfGone(); }, false);
    sb.appendChild(undo);
    uiRefs.undoBtn = undo;

    var redo = el('button', 'side-btn'); redo.type = 'button'; redo.setAttribute('aria-label', '重做');
    redo.appendChild(svgIcon('redo'));
    redo.addEventListener('click', function () { if (engine.redo()) hideSelbarIfGone(); }, false);
    sb.appendChild(redo);
    uiRefs.redoBtn = redo;
  }

  function layoutStudio() {
    if (state.screen !== 'studio') return;
    var w = window.innerWidth, h = window.innerHeight;
    state.sat = safeAreaTop();
    var sat = state.sat;

    // top bar positions: the app's metrics (40pt margins, 44pt buttons, 58pt gallery) on tablets,
    // compact tiers on phone-width screens so nothing overlaps.
    var compact = w < 640;
    var tight = w < 372;
    var pad = compact ? (tight ? 6 : 10) : 40;
    var galW = compact ? (tight ? 32 : 40) : 58;
    var actW = compact ? (tight ? 29 : 32) : 44;
    var toolW = compact ? (tight ? 31 : 34) : 44;
    var discS = compact ? (tight ? 24 : 27) : 32;
    var dotS = compact ? (tight ? 24 : 28) : 31;
    var gapA = compact ? (tight ? 1 : 2) : 14;
    var gBtn = $('btnGallery');
    gBtn.style.left = pad + 'px'; gBtn.style.width = galW + 'px';
    gBtn.style.fontSize = compact ? (tight ? 13 : 15) : '18px';
    var x = pad + galW + gapA;
    var orderA = ['actions', 'adjustments', 'selection', 'transform'];
    for (var i = 0; i < orderA.length; i++) {
      var ab = uiRefs.act[orderA[i]];
      ab.style.left = x + 'px'; ab.style.width = actW + 'px';
      var disc = ab.firstChild;
      disc.style.width = discS + 'px'; disc.style.height = discS + 'px';
      var asvg = disc.firstChild;
      var isz = Math.round(actW * 0.82);
      asvg.style.width = isz + 'px'; asvg.style.height = isz + 'px';
      x += actW + gapA;
    }
    var availT = w - 2 * pad - galW - 4 * actW - 4 * gapA - dotS - 4 * toolW;
    var gapT = clamp(Math.floor(availT / 4), 0, compact ? 8 : 26);
    var right = w - pad;
    var dot = uiRefs.dot;
    dot.style.width = dotS + 'px'; dot.style.height = dotS + 'px';
    dot.style.left = (right - dotS) + 'px';
    dot.style.top = ((44 - dotS) / 2) + 'px';
    right -= dotS + gapT;
    var orderT = ['layers', 'erase', 'smudge', 'paint'];
    for (var k = 0; k < orderT.length; k++) {
      var tb = uiRefs.tool[orderT[k]];
      right -= toolW;
      tb.style.left = right + 'px'; tb.style.width = toolW + 'px';
      var tsvg = tb.firstChild;
      if (tsvg && tsvg.style) {
        var tsz = compact ? Math.round(toolW * 0.9) : 44;
        tsvg.style.width = tsz + 'px'; tsvg.style.height = tsz + 'px';
      }
      right -= gapT;
    }

    // sidebar geometry
    var sbTop = sat + 44 + Math.max(0, (h - sat - 44 - 519) / 2);
    var sbH = Math.min(519, Math.max(160, h - sat - 44 - 8));
    var sb = $('sidebar');
    sb.style.top = sbTop + 'px';
    sb.style.height = sbH + 'px';

    var h1 = 240, h2 = Math.max(60, sbH - 248 - 62);
    uiRefs.sizeTrack.node.style.top = '6px';
    uiRefs.sizeTrack.node.style.height = h1 + 'px';
    uiRefs.opacTrack.node.style.top = '248px';
    uiRefs.opacTrack.node.style.height = h2 + 'px';
    uiRefs.sizeTrack.knob.style.top = ((h1 - 14) * state.sizeSlider) + 'px';
    uiRefs.opacTrack.knob.style.top = ((h2 - 14) * state.opacitySlider) + 'px';
    uiRefs.undoBtn.style.top = (sbH - 56) + 'px';
    uiRefs.redoBtn.style.top = (sbH - 28) + 'px';

    if (engine) {
      engine.resize(w, h);
      engine.insets = { left: 51, top: sat + 44, right: 0, bottom: 0 };
    }
  }

  function syncSideSliders() {
    if (!uiRefs.sizeTrack) return;
    var h1 = uiRefs.sizeTrack.node.offsetHeight || 240;
    var h2 = uiRefs.opacTrack.node.offsetHeight || 200;
    uiRefs.sizeTrack.knob.style.top = ((h1 - 14) * state.sizeSlider) + 'px';
    uiRefs.opacTrack.knob.style.top = ((h2 - 14) * state.opacitySlider) + 'px';
  }

  function updateHistoryButtons() {
    if (!uiRefs.undoBtn) return;
    if (engine.history.length) uiRefs.undoBtn.classList.remove('disabled');
    else uiRefs.undoBtn.classList.add('disabled');
    if (engine.redoStack.length) uiRefs.redoBtn.classList.remove('disabled');
    else uiRefs.redoBtn.classList.add('disabled');
  }

  function updateTopStates() {
    if (!uiRefs.act) return;
    function on(btn, v) { if (v) btn.classList.add('on'); else btn.classList.remove('on'); }
    on(uiRefs.act.actions, state.panel === 'actions');
    on(uiRefs.act.adjustments, state.panel === 'adjust');
    on(uiRefs.act.selection, state.tool === 'select' || !!(engine && engine.selection));
    on(uiRefs.act.transform, state.tool === 'transform');
    var open = !!state.panel;
    on(uiRefs.tool.paint, !open && state.tool === 'paint');
    on(uiRefs.tool.smudge, !open && state.tool === 'smudge');
    on(uiRefs.tool.erase, !open && state.tool === 'erase');
    on(uiRefs.tool.layers, state.panel === 'layers');
  }

  // ---------------------------------------------------------------- tool / mode switching
  function cancelAdjustIfAny() {
    if (engine.adjustState) {
      engine.cancelAdjust();
      state.adjustKind = null;
    }
  }
  function finishTransform(commit) {
    if (state.tool !== 'transform') return;
    if (commit) engine.commitTransform(); else engine.cancelTransform();
    state.tool = 'paint';
    engine.tool = 'paint';
    if (state.panel === 'transform') { state.panel = null; renderPanel(); }
    updateTopStates();
  }
  function setTool(tool) {
    cancelAdjustIfAny();
    state.tool = tool;
    engine.tool = tool;
    if (tool !== 'select') state.prevTool = tool;
    updateTopStates();
  }
  function onToolButton(tool) {
    if (state.panel === 'transform' && state.tool === 'transform') finishTransform(true);
    cancelAdjustIfAny();
    if (state.tool === 'transform') finishTransform(true);
    if (state.tool === 'select') exitSelectMode();
    var openBrush = (tool === 'paint' && state.panel !== 'brush');
    state.panel = null;
    state.adjustKind = null;
    renderPanel();
    setTool(tool);
    hideSelbar();
    if (engine.selection) showSelbar();
    if (openBrush) { state.panel = 'brush'; renderPanel(); updateTopStates(); }
  }
  function enterSelectMode() {
    if (state.tool !== 'select') state.prevTool = state.tool;
    if (state.tool === 'transform') finishTransform(true);
    cancelAdjustIfAny();
    state.panel = null; state.adjustKind = null; renderPanel();
    state.tool = 'select'; engine.tool = 'select';
    updateTopStates();
    showSelbar();
  }
  function exitSelectMode() {
    if (state.tool !== 'select') return;
    state.tool = state.prevTool || 'paint';
    engine.tool = state.tool;
    updateTopStates();
    if (engine.selection) showSelbar(); else hideSelbar();
  }
  function onActionButton(name) {
    if (name === 'actions') {
      if (state.tool === 'transform') finishTransform(true);
      if (state.tool === 'select') exitSelectMode();
      cancelAdjustIfAny();
      togglePanel('actions');
    } else if (name === 'adjustments') {
      if (state.tool === 'transform') finishTransform(true);
      if (state.tool === 'select') exitSelectMode();
      if (state.panel === 'adjust') { closePanel(); return; }
      cancelAdjustIfAny();
      state.adjustKind = null;
      state.panel = 'adjust'; renderPanel(); updateTopStates();
    } else if (name === 'selection') {
      if (state.tool === 'select') { exitSelectMode(); if (!engine.selection) { state.panel = null; renderPanel(); } }
      else { enterSelectMode(); }
    } else if (name === 'transform') {
      if (state.tool === 'transform') { finishTransform(true); hideSelbarIfGone(); }
      else {
        if (state.tool === 'select') exitSelectMode();
        cancelAdjustIfAny();
        engine.tool = 'transform';
        if (engine.beginTransform()) {
          state.tool = 'transform';
          state.panel = 'transform';
          renderPanel();
          updateTopStates();
        }
      }
    }
  }

  // ---------------------------------------------------------------- selection bar
  function showSelbar() {
    var bar = $('selbar');
    bar.innerHTML = '';
    var b1 = el('button', 'btn', '反选'); b1.type = 'button';
    b1.addEventListener('click', function () {
      if (!engine.selection) return;
      engine.selection.inv = !engine.selection.inv;
      engine.changed('view');
    });
    var b2 = el('button', 'btn', '清除选区内容'); b2.type = 'button';
    b2.addEventListener('click', function () {
      if (!engine.selection) return;
      engine.clearSelectionContent();
      toast('已清除选区内容');
    });
    var b3 = el('button', 'btn', '取消选区'); b3.type = 'button';
    b3.addEventListener('click', function () {
      engine.setSelection(null);
      if (state.tool === 'select') exitSelectMode();
      hideSelbar();
      updateTopStates();
    });
    bar.appendChild(b1); bar.appendChild(b2); bar.appendChild(b3);
    if (state.tool === 'select') {
      var b4 = el('button', 'btn accent', '完成'); b4.type = 'button';
      b4.addEventListener('click', function () { exitSelectMode(); if (!engine.selection) hideSelbar(); });
      bar.appendChild(b4);
    }
    bar.className = 'toolbar';
  }
  function hideSelbar() { $('selbar').className = 'toolbar hidden'; }
  function hideSelbarIfGone() {
    if (!engine.selection && state.tool !== 'select') hideSelbar();
    updateTopStates();
  }

  // ---------------------------------------------------------------- panels
  function closePanel() {
    if (!state.panel) return;
    if (state.panel === 'adjust') cancelAdjustIfAny();
    if (state.panel === 'transform' && state.tool === 'transform') { finishTransform(true); hideSelbarIfGone(); }
    state.panel = null;
    state.adjustKind = null;
    renderPanel();
    updateTopStates();
  }
  function togglePanel(name) {
    if (state.panel === name) { closePanel(); return; }
    if (state.panel === 'transform' && state.tool === 'transform' && name !== 'transform') finishTransform(true);
    cancelAdjustIfAny();
    state.panel = name;
    state.adjustKind = null;
    renderPanel();
    updateTopStates();
  }

  function renderPanel() {
    var layer = $('panelLayer');
    layer.innerHTML = '';
    if (!state.panel) return;
    var node = null;
    switch (state.panel) {
      case 'layers': node = buildLayersPanel(); break;
      case 'brush': node = buildBrushPanel(); break;
      case 'color': node = buildColorPanel(); break;
      case 'actions': node = buildActionsPanel(); break;
      case 'adjust': node = state.adjustKind ? buildAdjustEditor() : buildAdjustList(); break;
      case 'studio': node = buildStudioPanel(); break;
      case 'transform': node = buildTransformPanel(); break;
    }
    if (node) layer.appendChild(node);
  }

  function shellPanel(cls, title, onClose) {
    var p = el('div', 'panel ' + cls);
    var head = el('div', 'p-head');
    head.appendChild(el('div', 'p-title', title));
    var space = el('div', 'p-headspace');
    head.appendChild(space);
    var x = el('button', 'p-x', '✕'); x.type = 'button'; x.setAttribute('aria-label', '关闭');
    x.addEventListener('click', function () { if (onClose) onClose(); else closePanel(); });
    head.appendChild(x);
    p.appendChild(head);
    var body = el('div', 'p-body');
    p.appendChild(body);
    return { panel: p, head: head, body: body, closeBtn: x };
  }

  function makeSlider(o) {
    var wrap = el('div', 'sl');
    var head = el('div', 'sl-head');
    head.appendChild(el('span', 'sl-name', o.label));
    var val = el('span', 'sl-val', '');
    head.appendChild(val);
    wrap.appendChild(head);
    var tw = el('div', 'sl-trackwrap');
    var tr = el('div', 'sl-track');
    var fill = el('div', 'sl-fill');
    tr.appendChild(fill);
    tw.appendChild(tr);
    var kn = el('div', 'sl-knob');
    tw.appendChild(kn);
    wrap.appendChild(tw);

    var min = o.min, max = o.max, last = o.value;
    function paint(v) {
      var t = (v - min) / (max - min);
      t = clamp(t, 0, 1);
      val.textContent = o.fmt ? o.fmt(v) : '';
      kn.style.left = (t * 100) + '%';
      fill.style.width = (t * 100) + '%';
    }
    function setValue(v, silent) {
      v = clamp(v, min, max);
      if (o.step) v = Math.round(v / o.step) * o.step;
      last = v;
      paint(v);
      if (!silent && o.onInput) o.onInput(v);
    }
    setValue(o.value, true);
    function fromClient(x) {
      var r = tw.getBoundingClientRect();
      var t = clamp((x - r.left) / Math.max(1, r.width), 0, 1);
      setValue(min + (max - min) * t, false);
    }
    bindDrag(tw, function (x) { fromClient(x); }, function (x) { fromClient(x); }, function () { if (o.onEnd) o.onEnd(last); });
    wrap.setSliderValue = function (v) { setValue(v, true); };
    wrap.getSliderValue = function () { return last; };
    return wrap;
  }

  // ---------------------------------------------------------------- layers panel
  function buildLayersPanel() {
    var sh = shellPanel('p-layers', '图层');
    var menu = el('button', 'p-add', '⋯'); menu.type = 'button'; menu.style.fontSize = '22px'; menu.style.fontWeight = '700';
    menu.addEventListener('click', openLayerMenu);
    sh.head.insertBefore(menu, sh.closeBtn);
    var add = el('button', 'p-add'); add.type = 'button'; add.setAttribute('aria-label', '新建图层');
    add.appendChild(svgIcon('add'));
    add.addEventListener('click', function () { engine.addLayer(); });
    sh.head.insertBefore(add, sh.closeBtn);

    var body = sh.body;
    body.style.paddingLeft = '10px'; body.style.paddingRight = '10px';
    for (var i = engine.layers.length - 1; i >= 0; i--) {
      (function (idx) {
        var L = engine.layers[idx];
        var row = el('div', 'lrow' + (idx === engine.active ? ' sel' : ''));
        var th = el('div', 'lthumb');
        var tc = engine.getLayerThumb(L, 88);
        var cv = document.createElement('canvas');
        var dpr = Math.min(window.devicePixelRatio || 1, 2);
        cv.width = Math.round(44 * dpr); cv.height = Math.round(44 * dpr);
        cv.style.width = '44px'; cv.style.height = '44px';
        cv.getContext('2d').drawImage(tc, 0, 0, cv.width, cv.height);
        th.appendChild(cv);
        row.appendChild(th);
        row.appendChild(el('div', 'lname', L.name));
        var blendName = '正常';
        for (var b = 0; b < BLENDS_LEN(); b++) {
          var bm = window.PCEngine.BLENDS[b];
          if (bm.id === L.blend) { blendName = bm.name; break; }
        }
        row.appendChild(el('div', 'lblend', blendName === '正常' ? 'N' : blendName.charAt(0)));
        var chk = el('button', 'lcheck' + (L.visible ? ' on' : '')); chk.type = 'button'; chk.setAttribute('aria-label', '显示图层');
        chk.addEventListener('click', function (e) { e.stopPropagation(); engine.setLayerVisible(L.id, !L.visible); }, false);
        row.appendChild(chk);
        row.addEventListener('click', function () { engine.setActive(idx); if (state.colorTarget === 'bg') { state.colorTarget = 'brush'; } }, false);
        body.appendChild(row);
      })(i);
    }

    // background row
    var bgRow = el('div', 'lrow');
    var bth = el('div', 'lthumb'); bth.style.background = engine.bgColor;
    bgRow.appendChild(bth);
    bgRow.appendChild(el('div', 'lname lbg', '背景颜色'));
    var sw = el('div', 'lcheck on'); sw.style.background = engine.bgColor; sw.style.borderColor = '#777';
    bgRow.appendChild(sw);
    bgRow.addEventListener('click', function () {
      var hsv = rgbToHsv(parseInt(engine.bgColor.substr(1, 2), 16), parseInt(engine.bgColor.substr(3, 2), 16), parseInt(engine.bgColor.substr(5, 2), 16));
      state.bgHsv = { h: hsv[0], s: hsv[1], v: hsv[2] };
      state.colorTarget = 'bg';
      state.panel = 'color';
      renderPanel(); updateTopStates();
    });
    body.appendChild(bgRow);

    // current layer opacity
    var cur = engine.activeLayer();
    if (cur) {
      var holder = el('div'); holder.style.marginTop = '10px';
      var sl = makeSlider({
        label: '图层不透明度', min: 0, max: 1, value: cur.opacity, step: 0.01,
        fmt: function (v) { return Math.round(v * 100) + '%'; },
        onInput: function (v) { engine.setLayerOpacity(cur.id, v); }
      });
      holder.appendChild(sl);
      var blendBtn = el('button', 'btn'); blendBtn.type = 'button';
      var bn = '正常';
      for (var q = 0; q < window.PCEngine.BLENDS.length; q++) if (window.PCEngine.BLENDS[q].id === cur.blend) bn = window.PCEngine.BLENDS[q].name;
      blendBtn.textContent = '混合：' + bn;
      blendBtn.style.marginTop = '4px';
      blendBtn.addEventListener('click', function () { openBlendMenu(cur); });
      holder.appendChild(blendBtn);
      body.appendChild(holder);
    }
    return sh.panel;
  }
  function BLENDS_LEN() { return window.PCEngine.BLENDS.length; }

  function openLayerMenu() {
    var cur = engine.activeLayer();
    openModal(function (box) {
      box.appendChild(el('h3', null, '图层'));
      function addBtn(text, fn, danger) {
        var b = el('button', 'btn' + (danger ? ' danger' : ''), text); b.type = 'button'; b.style.marginBottom = '8px';
        b.addEventListener('click', function () { closeModal(); fn(); });
        box.appendChild(b);
      }
      addBtn('重命名', function () {
        if (!cur) return;
        promptDialog('重命名图层', '图层名称', cur.name, false, function (name) { engine.renameLayer(cur.id, name); });
      });
      addBtn('复制图层', function () { engine.duplicateLayer(engine.active); });
      addBtn('向下合并', function () { if (!engine.mergeDown(engine.active)) toast('下面没有图层'); });
      addBtn('清空图层', function () { engine.clearLayer(); });
      addBtn('删除图层', function () {
        if (engine.layers.length <= 1) { toast('至少保留一个图层'); return; }
        engine.deleteLayer(engine.active);
      }, true);
      var c = el('button', 'btn dim', '取消'); c.type = 'button'; c.addEventListener('click', closeModal);
      box.appendChild(c);
    });
  }

  function openBlendMenu(layer) {
    openModal(function (box) {
      box.appendChild(el('h3', null, '混合模式'));
      var list = el('div'); list.style.maxHeight = '52vh'; list.style.overflowY = 'auto'; list.style.marginBottom = '10px';
      for (var i = 0; i < window.PCEngine.BLENDS.length; i++) {
        (function (bm) {
          var b = el('button', 'btn' + (layer.blend === bm.id ? ' accent' : ''), bm.name);
          b.type = 'button'; b.style.marginBottom = '6px'; b.style.height = '40px'; b.style.lineHeight = '40px'; b.style.fontSize = '14px';
          b.addEventListener('click', function () { engine.setLayerBlend(layer.id, bm.id); closeModal(); });
          list.appendChild(b);
        })(window.PCEngine.BLENDS[i]);
      }
      box.appendChild(list);
      var c = el('button', 'btn dim', '取消'); c.type = 'button'; c.addEventListener('click', closeModal);
      box.appendChild(c);
    });
  }

  // ---------------------------------------------------------------- brush previews & library
  function drawPreview(canvas, brush) {
    var w = canvas.clientWidth || 180, h = 44;
    if (w < 10) w = 180;
    var dpr = Math.min(window.devicePixelRatio || 1, 2);
    canvas.width = Math.round(w * dpr); canvas.height = Math.round(h * dpr);
    var g = canvas.getContext('2d');
    g.setTransform(dpr, 0, 0, dpr, 0, 0);
    g.clearRect(0, 0, w, h);
    var tip = window.PCEngine.coloredTip(brush, { r: 222, g: 222, b: 222 });
    var x0 = 8, x1 = w - 10, midY = h / 2, amp = 9;
    var radiusBase = 5.4 * (brush.sizeScale || 1);
    var lastX = x0, lastY = midY, acc = 0;
    var samples = 220;
    for (var i = 1; i <= samples; i++) {
      var t = i / samples;
      var x = x0 + (x1 - x0) * t;
      var y = midY + Math.sin(t * Math.PI * 2.3 - 0.5) * amp * Math.sin(Math.PI * t);
      var dx = x - lastX, dy = y - lastY;
      var d = Math.sqrt(dx * dx + dy * dy);
      if (d <= 0) continue;
      acc += d;
      var ux = dx / d, uy = dy / d;
      var step = Math.max(0.9, radiusBase * 2 * brush.spacing);
      while (acc >= step) {
        acc -= step;
        var back = step;
        var px = x - ux * back, py = y - uy * back;
        var pressure = Math.pow(Math.sin(Math.PI * clamp(t, 0.03, 0.97)), 0.55);
        var dyn = brush.pressureSize ? (0.32 + 0.68 * pressure) : 1;
        var r = radiusBase * dyn;
        if (brush.taper > 0) {
          var tp = Math.min(1, (t * (x1 - x0)) / (radiusBase * 2.2 * brush.taper + 2));
          r *= (0.35 + 0.65 * Math.pow(tp, 0.7));
        }
        var a = brush.flow * (brush.pressureFlow ? (0.35 + 0.65 * pressure) : 1);
        a = clamp(a, 0.03, 1);
        g.globalAlpha = a;
        g.drawImage(tip, px - r, py - r, r * 2, r * 2);
      }
      lastX = x; lastY = y;
    }
    g.globalAlpha = 1;
  }

  function refreshBrushPreviews() {
    var list = document.querySelectorAll('canvas.bprev');
    for (var i = 0; i < list.length; i++) {
      var c = list[i];
      if (c._brush) drawPreview(c, c._brush);
    }
    var big = document.querySelector('canvas.sprev');
    if (big && big._brush) drawBigPreview(big, big._brush);
  }

  function drawBigPreview(canvas, brush) {
    var w = canvas.clientWidth || 280, h = 64;
    if (w < 10) w = 280;
    var dpr = Math.min(window.devicePixelRatio || 1, 2);
    canvas.width = Math.round(w * dpr); canvas.height = Math.round(h * dpr);
    var g = canvas.getContext('2d');
    g.setTransform(dpr, 0, 0, dpr, 0, 0);
    g.clearRect(0, 0, w, h);
    var tip = window.PCEngine.coloredTip(brush, { r: 222, g: 222, b: 222 });
    var x0 = 12, x1 = w - 12, midY = h / 2, amp = 13;
    var radiusBase = 8.5 * (brush.sizeScale || 1);
    var lastX = x0, lastY = midY, acc = 0;
    var samples = 240;
    for (var i = 1; i <= samples; i++) {
      var t = i / samples;
      var x = x0 + (x1 - x0) * t;
      var y = midY + Math.sin(t * Math.PI * 2.4 - 0.5) * amp * Math.sin(Math.PI * t);
      var dx = x - lastX, dy = y - lastY;
      var d = Math.sqrt(dx * dx + dy * dy);
      if (d <= 0) continue;
      acc += d;
      var ux = dx / d, uy = dy / d;
      var step = Math.max(0.9, radiusBase * 2 * brush.spacing);
      while (acc >= step) {
        acc -= step;
        var px = x - ux * step, py = y - uy * step;
        var pressure = Math.pow(Math.sin(Math.PI * clamp(t, 0.03, 0.97)), 0.55);
        var dyn = brush.pressureSize ? (0.32 + 0.68 * pressure) : 1;
        var r = radiusBase * dyn;
        if (brush.taper > 0) {
          var tp = Math.min(1, (t * (x1 - x0)) / (radiusBase * 2.2 * brush.taper + 2));
          r *= (0.35 + 0.65 * Math.pow(tp, 0.7));
        }
        var a = brush.flow * (brush.pressureFlow ? (0.35 + 0.65 * pressure) : 1);
        g.globalAlpha = clamp(a, 0.03, 1);
        g.drawImage(tip, px - r, py - r, r * 2, r * 2);
      }
      lastX = x; lastY = y;
    }
    g.globalAlpha = 1;
  }

  function buildBrushPanel() {
    var p = el('div', 'panel p-brush');
    var head = el('div', 'p-head');
    head.appendChild(el('div', 'p-title', '画笔库'));
    head.appendChild(el('div', 'p-headspace'));
    var studio = el('button', 'p-textbtn', '画笔工作室'); studio.type = 'button';
    studio.addEventListener('click', function () { state.panel = 'studio'; renderPanel(); updateTopStates(); });
    head.appendChild(studio);
    var x = el('button', 'p-x', '✕'); x.type = 'button'; x.addEventListener('click', closePanel);
    head.appendChild(x);
    p.appendChild(head);

    var body = el('div', 'bp-body');
    var cats = el('div', 'bp-cats');
    for (var i = 0; i < window.PC_BRUSH_CATS.length; i++) {
      (function (cat) {
        var b = el('button', 'cat' + (state.cat === cat.id ? ' on' : ''));
        b.type = 'button';
        b.appendChild(catIcon(cat.icon));
        b.appendChild(el('span', null, cat.name));
        b.addEventListener('click', function () { state.cat = cat.id; renderPanel(); });
        cats.appendChild(b);
      })(window.PC_BRUSH_CATS[i]);
    }
    body.appendChild(cats);

    var list = el('div', 'bp-list');
    var brushes = window.PC_BRUSHES;
    var first = null;
    for (var j = 0; j < brushes.length; j++) {
      (function (br) {
        if (br.cat !== state.cat) return;
        var item = el('div', 'bitem' + (state.brush === br ? ' on' : ''));
        item.appendChild(el('div', 'bname', br.name));
        var cv = el('canvas', 'bprev');
        cv._brush = br;
        item.appendChild(cv);
        item.addEventListener('click', function () {
          state.brush = br;
          engine.brush = br;
          var items = list.querySelectorAll('.bitem');
          for (var k = 0; k < items.length; k++) items[k].classList.remove('on');
          item.classList.add('on');
        });
        list.appendChild(item);
        if (!first) first = cv;
      })(brushes[j]);
    }
    body.appendChild(list);
    p.appendChild(body);

    setTimeout(function () {
      var cvs = list.querySelectorAll('canvas.bprev');
      for (var k = 0; k < cvs.length; k++) if (cvs[k]._brush) drawPreview(cvs[k], cvs[k]._brush);
    }, 20);
    return p;
  }

  function buildStudioPanel() {
    var sh = shellPanel('p-studio', '画笔工作室');
    var br = engine.brush;
    var body = sh.body;
    var cv = el('canvas', 'sprev'); cv._brush = br;
    cv.style.display = 'block'; cv.style.width = '100%'; cv.style.height = '64px';
    cv.style.background = '#242424'; cv.style.borderRadius = '12px'; cv.style.marginBottom = '6px';
    body.appendChild(cv);

    function refresh() { drawBigPreview(cv, br); }
    body.appendChild(makeSlider({
      label: '大小比例', min: 0.2, max: 3, value: br.sizeScale, step: 0.05,
      fmt: function (v) { return Math.round(v * 100) + '%'; },
      onInput: function (v) { br.sizeScale = v; refresh(); }
    }));
    body.appendChild(makeSlider({
      label: '间距', min: 0.02, max: 0.6, value: br.spacing, step: 0.01,
      fmt: function (v) { return Math.round(v * 100) + '%'; },
      onInput: function (v) { br.spacing = v; refresh(); }
    }));
    body.appendChild(makeSlider({
      label: '平滑', min: 0, max: 0.92, value: br.smooth, step: 0.02,
      fmt: function (v) { return Math.round(v * 100) + '%'; },
      onInput: function (v) { br.smooth = v; refresh(); }
    }));
    body.appendChild(makeSlider({
      label: '流量', min: 0.03, max: 1, value: br.flow, step: 0.01,
      fmt: function (v) { return Math.round(v * 100) + '%'; },
      onInput: function (v) { br.flow = v; refresh(); }
    }));
    body.appendChild(makeSlider({
      label: '渐隐', min: 0, max: 1, value: br.taper, step: 0.02,
      fmt: function (v) { return Math.round(v * 100) + '%'; },
      onInput: function (v) { br.taper = v; refresh(); }
    }));
    body.appendChild(makeSlider({
      label: '速度影响', min: 0, max: 0.8, value: br.speed, step: 0.02,
      fmt: function (v) { return Math.round(v * 100) + '%'; },
      onInput: function (v) { br.speed = v; refresh(); }
    }));
    if (br.tip === 'round' || !br.tip) {
      body.appendChild(makeSlider({
        label: '硬度', min: 0, max: 1, value: 1 - (br.softness || 0), step: 0.02,
        fmt: function (v) { return Math.round(v * 100) + '%'; },
        onInput: function (v) { br.softness = 1 - v; refresh(); }
      }));
    }
    var row = el('div', 'btnrow2');
    var reset = el('button', 'btn dim', '恢复默认'); reset.type = 'button';
    reset.addEventListener('click', function () {
      if (br._def) {
        var d = br._def;
        br.spacing = d.spacing; br.smooth = d.smooth; br.flow = d.flow; br.taper = d.taper;
        br.speed = d.speed; br.softness = d.softness; br.sizeScale = d.sizeScale;
      }
      renderPanel();
    });
    var back = el('button', 'btn accent', '完成'); back.type = 'button';
    back.addEventListener('click', function () { state.panel = 'brush'; renderPanel(); });
    row.appendChild(reset); row.appendChild(back);
    body.appendChild(row);

    setTimeout(refresh, 20);
    return sh.panel;
  }

  // ---------------------------------------------------------------- colour panel
  var ringCache = null, discCache = null, discHue = -1, discGeom = null;
  function ensureRing() {
    if (ringCache) return ringCache;
    var c = document.createElement('canvas'); c.width = 364; c.height = 364;
    var g = c.getContext('2d');
    var cx = 182, cy = 182;
    g.lineWidth = 58.5;
    for (var a = 0; a < 360; a += 1.5) {
      var s = (a - 1) * Math.PI / 180, e = (a + 2) * Math.PI / 180;
      g.beginPath();
      g.arc(cx, cy, 153, s, e);
      g.strokeStyle = 'hsl(' + a + ',100%,50%)';
      g.stroke();
    }
    ringCache = c;
    return c;
  }

  function discToSquare(u, v) {
    var r2 = 2 * Math.sqrt(2);
    function half(a, b, s) {
      var t1 = Math.max(0, 2 + a * a - b * b + r2 * s);
      var t2 = Math.max(0, 2 + a * a - b * b - r2 * s);
      return clamp(0.5 * Math.sqrt(t1) - 0.5 * Math.sqrt(t2), -1, 1);
    }
    return [half(u, v, u), half(v, u, v)];
  }
  function squareToDisc(x, y) {
    return [x * Math.sqrt(1 - y * y / 2), y * Math.sqrt(1 - x * x / 2)];
  }

  function ensureDisc(hue) {
    var hq = Math.round(hue * 72) % 72; // 5-degree steps: dragging the ring stays smooth on old tablets
    if (discCache && discHue === hq) return discCache;
    var RES = 210, half = RES / 2;
    if (!discGeom) {
      var N = RES * RES;
      var gs = new Float32Array(N), gv = new Float32Array(N), ga = new Uint8Array(N);
      for (var py = 0; py < RES; py++) {
        var v = (py + 0.5) / half - 1;
        for (var px = 0; px < RES; px++) {
          var u = (px + 0.5) / half - 1;
          var i0 = py * RES + px;
          var rr = Math.sqrt(u * u + v * v);
          var edge = clamp((1 - rr) * half + 0.5, 0, 1);
          if (edge <= 0) { ga[i0] = 0; continue; }
          var sq = discToSquare(u, v);
          gs[i0] = clamp((sq[0] + 1) / 2, 0, 1);
          gv[i0] = clamp((1 - sq[1]) / 2, 0, 1);
          ga[i0] = Math.round(edge * 255);
        }
      }
      discGeom = { s: gs, v: gv, a: ga };
    }
    var c = document.createElement('canvas'); c.width = RES; c.height = RES;
    var g = c.getContext('2d');
    var img = g.createImageData(RES, RES);
    var d = img.data;
    var h = hq / 72;
    var n = RES * RES;
    for (var i = 0; i < n; i++) {
      var al = discGeom.a[i];
      var idx = i * 4;
      if (!al) { d[idx + 3] = 0; continue; }
      var rgb = hsvToRgb(h, discGeom.s[i], discGeom.v[i]);
      d[idx] = rgb[0]; d[idx + 1] = rgb[1]; d[idx + 2] = rgb[2];
      d[idx + 3] = al;
    }
    g.putImageData(img, 0, 0);
    discCache = c; discHue = hq;
    return c;
  }

  function buildColorPanel() {
    var p = el('div', 'panel p-color');
    var title = el('div', 'cp-title', state.colorTarget === 'bg' ? '背景颜色' : '颜色');
    p.appendChild(title);
    var x = el('button', 'p-x', '✕'); x.type = 'button';
    x.style.position = 'absolute'; x.style.right = '8px'; x.style.top = '10px';
    x.addEventListener('click', closePanel);
    p.appendChild(x);
    var c = el('canvas', 'cp-canvas');
    c.width = 364; c.height = 364;
    p.appendChild(c);
    uiRefs.colorCanvas = c;

    function localPoint(e, isTouch) {
      var r = c.getBoundingClientRect();
      var cx = (isTouch ? e.clientX : e.clientX) - r.left;
      var cy = e.clientY - r.top;
      return { x: cx / r.width * 364, y: cy / r.height * 364 };
    }
    function handle(x, y) {
      var dx = x - 182, dy = y - 182;
      var dist = Math.sqrt(dx * dx + dy * dy);
      var hsv = currentHsv();
      if (dist <= 112) {
        var u = dx / 105, v = dy / 105;
        var rr = Math.sqrt(u * u + v * v);
        if (rr > 1) { u /= rr; v /= rr; }
        var sq = discToSquare(u, v);
        hsv.s = clamp((sq[0] + 1) / 2, 0, 1);
        hsv.v = clamp((1 - sq[1]) / 2, 0, 1);
      } else if (dist >= 118 && dist <= 190) {
        var ang = Math.atan2(dy, dx);
        hsv.h = ((ang / (Math.PI * 2)) % 1 + 1) % 1;
      } else return;
      applyColorFromHsv();
    }
    bindDrag(c, function (x, y) { var q = localPoint({ clientX: x, clientY: y }); handle(q.x, q.y); },
      function (x, y) { var q = localPoint({ clientX: x, clientY: y }); handle(q.x, q.y); }, null);
    // clicks on empty area near ring/disc: fine
    setTimeout(drawColorPanel, 0);
    return p;
  }

  function drawColorPanel() {
    var c = uiRefs.colorCanvas;
    if (!c) return;
    var dpr = Math.min(window.devicePixelRatio || 1, 2);
    if (c.width !== Math.round(364 * dpr)) { c.width = Math.round(364 * dpr); c.height = Math.round(364 * dpr); }
    var g = c.getContext('2d');
    g.setTransform(1, 0, 0, 1, 0, 0);
    g.clearRect(0, 0, c.width, c.height);
    g.setTransform(dpr, 0, 0, dpr, 0, 0);
    g.drawImage(ensureRing(), 0, 0);
    var hsv = currentHsv();
    g.drawImage(ensureDisc(hsv.h), 182 - 105, 182 - 105, 210, 210);
    // ring marker
    var ang = hsv.h * Math.PI * 2;
    var rx = 182 + Math.cos(ang) * 153, ry = 182 + Math.sin(ang) * 153;
    g.beginPath(); g.arc(rx, ry, 8, 0, Math.PI * 2);
    g.lineWidth = 3; g.strokeStyle = '#ffffff'; g.stroke();
    g.beginPath(); g.arc(rx, ry, 10.5, 0, Math.PI * 2);
    g.lineWidth = 1.2; g.strokeStyle = 'rgba(0,0,0,0.5)'; g.stroke();
    // disc marker
    var sx = hsv.s * 2 - 1, sy = 1 - hsv.v * 2;
    var discPos = squareToDisc(sx, sy);
    var mx = 182 + discPos[0] * 105, my = 182 + discPos[1] * 105;
    g.beginPath(); g.arc(mx, my, 8, 0, Math.PI * 2);
    g.lineWidth = 3; g.strokeStyle = '#ffffff'; g.stroke();
    g.beginPath(); g.arc(mx, my, 10.5, 0, Math.PI * 2);
    g.lineWidth = 1.2; g.strokeStyle = 'rgba(0,0,0,0.55)'; g.stroke();
  }

  // ---------------------------------------------------------------- actions panel
  function buildActionsPanel() {
    var sh = shellPanel('p-actions', '操作');
    var body = sh.body;
    function section(t) { body.appendChild(el('div', 'sec', t)); }
    function grid(items) {
      var g = el('div', 'grid2');
      for (var i = 0; i < items.length; i++) {
        (function (it) {
          var b = el('button', 'btn', it[0]); b.type = 'button';
          b.addEventListener('click', it[1]);
          g.appendChild(b);
        })(items[i]);
      }
      body.appendChild(g);
    }
    section('添加');
    grid([
      ['插入照片', function () { pickImage(function (img) { engine.insertImage(img); toast('已插入照片'); }); }],
      ['添加文本', function () {
        promptDialog('添加文本', '输入文字（可换行）', '', true, function (text) {
          engine.addText(text);
        });
      }]
    ]);
    section('画布');
    grid([
      ['清空图层', function () { engine.clearLayer(); }],
      ['填充图层', function () { engine.fillLayer(); }],
      ['反转颜色', function () { engine.invertLayer(); }],
      ['水平翻转', function () { engine.flipLayer(true); }],
      ['垂直翻转', function () { engine.flipLayer(false); }],
      ['复制图层', function () { engine.duplicateLayer(engine.active); }],
      ['向下合并', function () { if (!engine.mergeDown(engine.active)) toast('下面没有图层'); }],
      ['删除图层', function () {
        if (engine.layers.length <= 1) { toast('至少保留一个图层'); return; }
        engine.deleteLayer(engine.active);
      }]
    ]);
    section('分享');
    grid([
      ['导出 PNG', function () { openExport('png'); }],
      ['导出 JPEG', function () { openExport('jpeg'); }]
    ]);
    var save = el('button', 'btn accent', '保存到图库'); save.type = 'button';
    save.style.marginTop = '8px';
    save.addEventListener('click', function () { saveCurrentToGallery(true); });
    body.appendChild(save);
    return sh.panel;
  }

  function pickImage(cb) {
    var inp = $('filePicker');
    inp.value = '';
    inp.onchange = function () {
      var f = inp.files && inp.files[0];
      if (!f) return;
      var reader = new FileReader();
      reader.onload = function () {
        var img = new Image();
        img.onload = function () { cb(img); };
        img.onerror = function () { toast('无法读取图片'); };
        img.src = reader.result;
      };
      reader.readAsDataURL(f);
    };
    try { inp.click(); } catch (e) { toast('无法打开文件选择'); }
  }

  function openExport(kind) {
    var dataUrl;
    try { dataUrl = engine.exportDataURL(kind, 0.92); } catch (e) { toast('导出失败'); return; }
    var name = (state.artworkName || 'ProCraft') + (kind === 'png' ? '.png' : '.jpg');
    openModal(function (box) {
      box.style.width = '420px';
      box.appendChild(el('h3', null, kind === 'png' ? '导出 PNG' : '导出 JPEG'));
      var img = el('img', 'export-img');
      img.src = dataUrl;
      box.appendChild(img);
      box.appendChild(el('p', null, 'iPad / iPhone 上请长按上面的图片，选择“存储到‘照片’”。'));
      var bts = el('div', 'modal-btns');
      var a = el('a', 'btn accent', '保存文件'); a.href = dataUrl; a.download = name;
      a.style.textDecoration = 'none'; a.style.display = 'block';
      var c = el('button', 'btn dim', '关闭'); c.type = 'button'; c.addEventListener('click', closeModal);
      bts.appendChild(a); bts.appendChild(c);
      box.appendChild(bts);
    });
  }

  // ---------------------------------------------------------------- adjustments
  var ADJ_ITEMS = [
    ['hsb', '色相/饱和度/亮度'], ['balance', '色彩平衡'],
    ['blur', '高斯模糊'], ['noise', '杂色'],
    ['sharpen', '锐化'], ['bloom', '泛光'],
    ['halftone', '半调'], ['chroma', '色差']
  ];
  var ADJ_DEFS = {
    hsb: [
      { key: 'h', label: '色相', min: -0.5, max: 0.5, def: 0, step: 0.01, fmt: function (v) { return Math.round(v * 360) + '°'; } },
      { key: 's', label: '饱和度', min: -1, max: 1, def: 0, step: 0.01, fmt: function (v) { return Math.round(v * 100) + '%'; } },
      { key: 'v', label: '亮度', min: -1, max: 1, def: 0, step: 0.01, fmt: function (v) { return Math.round(v * 100) + '%'; } }
    ],
    balance: [
      { key: 'r', label: '红', min: -1, max: 1, def: 0, step: 0.01, fmt: fmtPct },
      { key: 'g', label: '绿', min: -1, max: 1, def: 0, step: 0.01, fmt: fmtPct },
      { key: 'b', label: '蓝', min: -1, max: 1, def: 0, step: 0.01, fmt: fmtPct }
    ],
    blur: [{ key: 'amount', label: '模糊', min: 0, max: 1, def: 0.25, step: 0.01, fmt: fmtPct }],
    noise: [{ key: 'amount', label: '数量', min: 0, max: 1, def: 0.25, step: 0.01, fmt: fmtPct }],
    sharpen: [{ key: 'amount', label: '数量', min: 0, max: 1, def: 0.4, step: 0.01, fmt: fmtPct }],
    bloom: [{ key: 'amount', label: '强度', min: 0, max: 1, def: 0.4, step: 0.01, fmt: fmtPct }],
    halftone: [{ key: 'amount', label: '大小', min: 0, max: 1, def: 0.4, step: 0.01, fmt: fmtPct }],
    chroma: [{ key: 'amount', label: '色差', min: 0, max: 1, def: 0.35, step: 0.01, fmt: fmtPct }]
  };
  function fmtPct(v) { return Math.round(v * 100) + '%'; }

  function buildAdjustList() {
    var sh = shellPanel('p-adjust', '调整');
    var body = sh.body;
    body.appendChild(el('div', 'sec', '调整'));
    var g = el('div', 'grid2');
    for (var i = 0; i < ADJ_ITEMS.length; i++) {
      (function (it) {
        var b = el('button', 'btn', it[1]); b.type = 'button';
        b.addEventListener('click', function () {
          if (engine.beginAdjust(it[0])) {
            state.adjustKind = it[0];
            state.adjustParams = {};
            var defs = ADJ_DEFS[it[0]];
            for (var k = 0; k < defs.length; k++) state.adjustParams[defs[k].key] = defs[k].def;
            renderPanel();
            engine.previewAdjust(state.adjustParams);
          }
        });
        g.appendChild(b);
      })(ADJ_ITEMS[i]);
    }
    body.appendChild(g);
    body.appendChild(el('div', 'sec', '快捷'));
    var g2 = el('div', 'grid2');
    var inv = el('button', 'btn', '反相'); inv.type = 'button';
    inv.addEventListener('click', function () { engine.invertLayer(); });
    var gray = el('button', 'btn', '黑白'); gray.type = 'button';
    gray.addEventListener('click', function () {
      if (engine.beginAdjust('hsb')) {
        engine.previewAdjust({ h: 0, s: -1, v: 0 });
        engine.commitAdjust();
      }
    });
    g2.appendChild(inv); g2.appendChild(gray);
    body.appendChild(g2);
    return sh.panel;
  }

  function buildAdjustEditor() {
    var kind = state.adjustKind;
    var name = '调整';
    for (var i = 0; i < ADJ_ITEMS.length; i++) if (ADJ_ITEMS[i][0] === kind) name = ADJ_ITEMS[i][1];
    var sh = shellPanel('p-adjust', name, function () {
      cancelAdjustIfAny();
      state.adjustKind = null;
      renderPanel();
      updateTopStates();
    });
    var body = sh.body;
    var defs = ADJ_DEFS[kind];
    if (!state.adjustParams) state.adjustParams = {};
    var p = state.adjustParams;
    var pending = false;
    // Coalesce slider drags into one preview per animation frame (keeps old iPads responsive)
    function preview() {
      if (pending) return;
      pending = true;
      requestAnimationFrame(function () {
        pending = false;
        if (state.adjustKind && engine.adjustState) engine.previewAdjust(p);
      });
    }

    var sliders = [];
    for (var j = 0; j < defs.length; j++) {
      (function (d) {
        var sl = makeSlider({
          label: d.label, min: d.min, max: d.max, value: p[d.key] != null ? p[d.key] : d.def, step: d.step, fmt: d.fmt,
          onInput: function (v) { p[d.key] = v; preview(); }
        });
        body.appendChild(sl);
        sliders.push({ def: d, node: sl });
      })(defs[j]);
    }

    var row = el('div', 'btnrow');
    var cancel = el('button', 'btn dim', '取消'); cancel.type = 'button';
    cancel.addEventListener('click', function () {
      engine.cancelAdjust(); state.adjustKind = null; renderPanel();
    });
    var reset = el('button', 'btn dim', '重置'); reset.type = 'button';
    reset.addEventListener('click', function () {
      for (var k = 0; k < sliders.length; k++) {
        var d = sliders[k].def;
        p[d.key] = d.def;
        sliders[k].node.setSliderValue(d.def);
      }
      preview();
    });
    var apply = el('button', 'btn accent', '应用'); apply.type = 'button';
    apply.addEventListener('click', function () {
      if (pending) { pending = false; engine.previewAdjust(p); }
      engine.commitAdjust(); state.adjustKind = null; renderPanel(); updateTopStates();
    });
    row.appendChild(cancel); row.appendChild(reset); row.appendChild(apply);
    body.appendChild(row);
    return sh.panel;
  }

  // ---------------------------------------------------------------- transform panel
  function buildTransformPanel() {
    var sh = shellPanel('p-transform', '变换');
    var body = sh.body;
    var tf = engine.tf;
    if (!tf) return sh.panel;
    body.appendChild(el('div', 'sec', '拖动画面可移动图层'));
    var ps = makeSlider({
      label: '缩放', min: 0.2, max: 4, value: tf.scale, step: 0.01,
      fmt: function (v) { return Math.round(v * 100) + '%'; },
      onInput: function (v) { if (engine.tf) { engine.tf.scale = v; engine.changed('tf'); } }
    });
    body.appendChild(ps);
    var pr = makeSlider({
      label: '旋转', min: -180, max: 180, value: Math.round(tf.rot * 180 / Math.PI), step: 1,
      fmt: function (v) { return Math.round(v) + '°'; },
      onInput: function (v) { if (engine.tf) { engine.tf.rot = v * Math.PI / 180; engine.changed('tf'); } }
    });
    body.appendChild(pr);

    var g = el('div', 'grid2');
    var fh = el('button', 'btn', '水平翻转'); fh.type = 'button';
    fh.addEventListener('click', function () { if (engine.tf) { engine.tf.flipH = !engine.tf.flipH; engine.changed('tf'); } });
    var fv = el('button', 'btn', '垂直翻转'); fv.type = 'button';
    fv.addEventListener('click', function () { if (engine.tf) { engine.tf.flipV = !engine.tf.flipV; engine.changed('tf'); } });
    g.appendChild(fh); g.appendChild(fv);
    body.appendChild(g);

    var row = el('div', 'btnrow');
    var cancel = el('button', 'btn dim', '取消'); cancel.type = 'button';
    cancel.addEventListener('click', function () { finishTransform(false); hideSelbarIfGone(); });
    var reset = el('button', 'btn dim', '重置'); reset.type = 'button';
    reset.addEventListener('click', function () {
      if (!engine.tf) return;
      engine.resetTransform();
      ps.setSliderValue(1); pr.setSliderValue(0);
    });
    var apply = el('button', 'btn accent', '应用'); apply.type = 'button';
    apply.addEventListener('click', function () { finishTransform(true); hideSelbarIfGone(); });
    row.appendChild(cancel); row.appendChild(reset); row.appendChild(apply);
    body.appendChild(row);
    return sh.panel;
  }

  // ---------------------------------------------------------------- boot
  function bindGalleryControls() {
    $('galAdd').addEventListener('click', function () { newArtwork(); }, false);
    $('galEmptyNew').addEventListener('click', function () { newArtwork(); }, false);
    $('galImport').addEventListener('click', function () { pickImage(function (img) { /* handled below */ }); }, false);
    // override gallery import: photo opens as new artwork
    var inp = $('filePicker');
    $('galImport').addEventListener('click', function () { }, false);
    // Use a dedicated handler: bind pickImage through temporary callback
    $('galImport').onclick = function () {
      var fileInp = $('filePicker');
      fileInp.value = '';
      fileInp.onchange = function () {
        var f = fileInp.files && fileInp.files[0];
        if (f) importToNewArtwork(f);
      };
      try { fileInp.click(); } catch (e) { }
    };
  }

  function init() {
    state.standalone = (window.navigator.standalone === true) ||
      (window.matchMedia && (window.matchMedia('(display-mode: standalone)').matches || window.matchMedia('(display-mode: fullscreen)').matches));
    if (!state.standalone) $('galHint').className = '';

    // brush defaults (deep copy for reset)
    for (var i = 0; i < window.PC_BRUSHES.length; i++) {
      var b = window.PC_BRUSHES[i];
      b._def = { spacing: b.spacing, smooth: b.smooth, flow: b.flow, taper: b.taper, speed: b.speed, softness: b.softness, sizeScale: b.sizeScale };
    }
    // default brush: 绘画 set first brush (圆头画笔)
    state.cat = 'paint';
    state.brush = null;
    for (var j = 0; j < window.PC_BRUSHES.length; j++) {
      if (window.PC_BRUSHES[j].cat === 'paint') { state.brush = window.PC_BRUSHES[j]; break; }
    }
    if (!state.brush) state.brush = window.PC_BRUSHES[0];

    engine = new window.PCEngine($('view'));
    engine.brush = state.brush;
    engine.sizeSlider = state.sizeSlider;
    engine.opacitySlider = state.opacitySlider;
    // initial brush colour from state.brushHsv (dark ink tone like the app)
    var rgb0 = hsvToRgb(state.brushHsv.h, state.brushHsv.s, state.brushHsv.v);
    engine.color = { r: rgb0[0], g: rgb0[1], b: rgb0[2] };

    engine.onChange = function (reason) {
      if (reason === 'pixels' || reason === 'layers' || reason === 'tf') {
        state.modified = true;
        if (state.panel === 'layers') renderPanel();
      }
      if (reason === 'tips') {
        refreshBrushPreviews();
      }
      updateHistoryButtons();
      updateTopStates();
      if (engine.selection && state.screen === 'studio' && state.tool !== 'select') {
        // keep selection bar shown
        showSelbar();
      }
    };

    buildStudio();
    bindGalleryControls();
    window.__pc = { engine: engine, state: state };

    window.addEventListener('resize', function () {
      if (state.screen === 'studio') {
        layoutStudio();
        if (engine.docW && !engine._fitted) engine.fitView();
      }
    }, false);
    window.addEventListener('orientationchange', function () {
      setTimeout(function () {
        if (state.screen === 'studio') { layoutStudio(); if (engine.docW) engine.fitView(); }
      }, 260);
    }, false);

    if ('serviceWorker' in navigator) {
      window.addEventListener('load', function () {
        try { navigator.serviceWorker.register('sw.js').catch(function () { }); } catch (e) { }
      });
    }
    refreshGallery();
    $('gallery').className = 'screen';
    $('studio').className = 'screen hidden';
  }

  if (document.readyState === 'loading') document.addEventListener('DOMContentLoaded', init, false);
  else init();

})();
