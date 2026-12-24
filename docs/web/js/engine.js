/* ProCraft web painting engine: layered canvas document, pressure brush strokes, undo/redo,
   adjustments, selection, transform and export. Written for older Safari (iOS 12) as well. */
(function () {
  'use strict';

  var TIP_NAMES = ['grain', 'rough', 'charcoal', 'spray', 'water', 'canvas', 'blotch', 'ink', 'flat', 'pastel', 'paper', 'spray2'];
  var tipImgs = {};
  var tipsLoaded = 0;
  var tintCache = {};
  var tintCount = 0;
  var roundTipCache = {};

  var BLEND_OPS = {
    normal: 'source-over', multiply: 'multiply', screen: 'screen', overlay: 'overlay',
    darken: 'darken', lighten: 'lighten', 'color-dodge': 'color-dodge', 'color-burn': 'color-burn',
    'hard-light': 'hard-light', 'soft-light': 'soft-light', difference: 'difference', exclusion: 'exclusion',
    hue: 'hue', saturation: 'saturation', color: 'color', luminosity: 'luminosity'
  };
  var BLENDS = [
    { id: 'normal', name: '正常' }, { id: 'multiply', name: '正片叠底' }, { id: 'screen', name: '滤色' },
    { id: 'overlay', name: '叠加' }, { id: 'darken', name: '变暗' }, { id: 'lighten', name: '变亮' },
    { id: 'color-dodge', name: '颜色减淡' }, { id: 'color-burn', name: '颜色加深' },
    { id: 'hard-light', name: '强光' }, { id: 'soft-light', name: '柔光' },
    { id: 'difference', name: '差值' }, { id: 'exclusion', name: '排除' },
    { id: 'hue', name: '色相' }, { id: 'saturation', name: '饱和度' },
    { id: 'color', name: '颜色' }, { id: 'luminosity', name: '明度' }
  ];

  function clamp(v, a, b) { return v < a ? a : (v > b ? b : v); }
  function blendOp(id) { return BLEND_OPS[id] || 'source-over'; }

  function hsvToRgb(h, s, v) {
    h = ((h % 1) + 1) % 1;
    var i = Math.floor(h * 6), f = h * 6 - i;
    var p = v * (1 - s), q = v * (1 - f * s), t = v * (1 - (1 - f) * s);
    var r, g, b;
    switch (i % 6) {
      case 0: r = v; g = t; b = p; break;
      case 1: r = q; g = v; b = p; break;
      case 2: r = p; g = v; b = t; break;
      case 3: r = p; g = q; b = v; break;
      case 4: r = t; g = p; b = v; break;
      default: r = v; g = p; b = q; break;
    }
    return [Math.round(r * 255), Math.round(g * 255), Math.round(b * 255)];
  }
  function rgbToHsv(r, g, b) {
    r /= 255; g /= 255; b /= 255;
    var mx = Math.max(r, g, b), mn = Math.min(r, g, b), d = mx - mn;
    var h = 0;
    if (d > 1e-6) {
      if (mx === r) h = ((g - b) / d + (g < b ? 6 : 0)) / 6;
      else if (mx === g) h = ((b - r) / d + 2) / 6;
      else h = ((r - g) / d + 4) / 6;
    }
    return [h, mx > 0 ? d / mx : 0, mx];
  }
  function rgbStr(c) { return 'rgb(' + Math.round(c.r) + ',' + Math.round(c.g) + ',' + Math.round(c.b) + ')'; }
  function hexOf(c) { return '#' + ('0' + Math.round(c.r).toString(16)).slice(-2) + ('0' + Math.round(c.g).toString(16)).slice(-2) + ('0' + Math.round(c.b).toString(16)).slice(-2); }
  function parseHex(hex) {
    var m = /^#?([0-9a-f]{6})$/i.exec(hex || '');
    if (!m) return null;
    var n = parseInt(m[1], 16);
    return { r: (n >> 16) & 255, g: (n >> 8) & 255, b: n & 255 };
  }

  // ---------------------------------------------------------------- brush tips
  function roundTip(softness) {
    var key = Math.round(clamp(softness, 0, 1) * 20);
    if (roundTipCache[key]) return roundTipCache[key];
    var S = 128, c = document.createElement('canvas');
    c.width = S; c.height = S;
    var g = c.getContext('2d');
    var grad = g.createRadialGradient(S / 2, S / 2, 0, S / 2, S / 2, S / 2);
    var s = key / 20;
    if (s <= 0.05) {
      grad.addColorStop(0, 'rgba(255,255,255,1)');
      grad.addColorStop(0.88, 'rgba(255,255,255,1)');
      grad.addColorStop(0.95, 'rgba(255,255,255,0.55)');
      grad.addColorStop(1, 'rgba(255,255,255,0)');
    } else {
      var inner = Math.max(0, 1 - s);
      grad.addColorStop(0, 'rgba(255,255,255,1)');
      if (inner > 0.01) grad.addColorStop(inner, 'rgba(255,255,255,1)');
      var steps = 6;
      for (var i = 1; i <= steps; i++) {
        var t = i / steps;
        var pos = inner + (1 - inner) * t;
        var a = Math.pow(1 - t, 1.0 + s * 1.5);
        grad.addColorStop(Math.min(1, pos), 'rgba(255,255,255,' + a.toFixed(3) + ')');
      }
      grad.addColorStop(1, 'rgba(255,255,255,0)');
    }
    g.fillStyle = grad;
    g.fillRect(0, 0, S, S);
    roundTipCache[key] = c;
    return c;
  }

  function tipFor(brush) {
    if (brush.tip === 'round' || !brush.tip) return roundTip(brush.softness != null ? brush.softness : 0.2);
    var img = tipImgs[brush.tip];
    if (img && img.complete && img.naturalWidth) return img;
    return roundTip(brush.softness != null ? brush.softness : 0.3);
  }

  function coloredTip(brush, color) {
    var base = tipFor(brush);
    var softKey = brush.tip === 'round' ? Math.round(clamp(brush.softness, 0, 1) * 20) : 't';
    var key = brush.tip + '|' + softKey + '|' + Math.round(color.r) + ',' + Math.round(color.g) + ',' + Math.round(color.b);
    var c = tintCache[key];
    if (c) return c;
    var S = 128;
    c = document.createElement('canvas'); c.width = S; c.height = S;
    var g = c.getContext('2d');
    g.drawImage(base, 0, 0, S, S);
    g.globalCompositeOperation = 'source-in';
    g.fillStyle = rgbStr(color);
    g.fillRect(0, 0, S, S);
    if (tintCount > 400) { tintCache = {}; tintCount = 0; }
    tintCache[key] = c; tintCount++;
    return c;
  }

  function loadTips(onAll) {
    if (tipsLoaded === TIP_NAMES.length) { onAll(); return; }
    for (var i = 0; i < TIP_NAMES.length; i++) {
      (function (name) {
        var img = new Image();
        img.onload = function () { tipsLoaded++; tintCache = {}; tintCount = 0; if (tipsLoaded >= TIP_NAMES.length) onAll(); };
        img.onerror = function () { tipsLoaded++; if (tipsLoaded >= TIP_NAMES.length) onAll(); };
        img.src = 'tips/' + name + '.png';
        tipImgs[name] = img;
      })(TIP_NAMES[i]);
    }
  }

  function makeCanvas(w, h) { var c = document.createElement('canvas'); c.width = w; c.height = h; return c; }

  // ---------------------------------------------------------------- engine
  function PCEngine(view) {
    this.view = view;
    this.vctx = view.getContext('2d');
    this.docW = 0; this.docH = 0;
    this.layers = []; this.active = 0;
    this.bgColor = '#ffffff';
    this.nextId = 1; this.layerCounter = 0;
    this.history = []; this.redoStack = []; this.maxHistory = 10;
    this.cssW = 1; this.cssH = 1; this.dpr = 1;
    this.viewScale = 1; this.viewX = 0; this.viewY = 0;
    this.insets = { left: 0, top: 0, right: 0, bottom: 0 };
    this.tool = 'paint';
    this.color = { r: 26, g: 26, b: 31 };
    this.sizeSlider = 0.25; this.opacitySlider = 1;
    this.brush = window.PC_BRUSHES[0];
    this.selection = null;
    this.tf = null;
    this.adjustState = null;
    this.onChange = null;
    this._raf = 0; this._antTimer = 0; this._antPhase = 0;
    this.stroke = null;
    this.gesture = null;
    this._suppress = false;
    this._selDrag = null;
    this._tfDrag = null;
    this._fitted = false;

    this.comp = makeCanvas(1, 1); this.compCtx = this.comp.getContext('2d');
    this._preCanvas = makeCanvas(1, 1); this._preCtx = this._preCanvas.getContext('2d');
    this._strokeCanvas = makeCanvas(1, 1); this._strokeCtx = this._strokeCanvas.getContext('2d');
    this._tmp = makeCanvas(1, 1); this._tmpCtx = this._tmp.getContext('2d');
    this._adjOut = null;

    var self = this;
    loadTips(function () { self.changed('tips'); });
    this.bindInput();
  }

  PCEngine.BLENDS = BLENDS;
  PCEngine.hsvToRgb = hsvToRgb;
  PCEngine.rgbToHsv = rgbToHsv;
  PCEngine.hexOf = hexOf;
  PCEngine.parseHex = parseHex;
  PCEngine.coloredTip = coloredTip;
  PCEngine.tipFor = tipFor;

  var P = PCEngine.prototype;

  // ---------------------------------------------------------------- doc & layers
  P.initDoc = function (w, h, bg) {
    this.docW = Math.round(w); this.docH = Math.round(h);
    this.comp.width = this.docW; this.comp.height = this.docH;
    this._preCanvas.width = this.docW; this._preCanvas.height = this.docH;
    this._strokeCanvas.width = this.docW; this._strokeCanvas.height = this.docH;
    this._tmp.width = this.docW; this._tmp.height = this.docH;
    this.bgColor = bg || '#ffffff';
    this.layers = []; this.active = 0; this.nextId = 1; this.layerCounter = 0;
    this.history = []; this.redoStack = [];
    this.selection = null; this.tf = null; this.stroke = null; this.adjustState = null;
    this._fitted = false;
    this.addLayer('图层 1', true);
  };

  P.activeLayer = function () { return this.layers[this.active] || null; };
  P.findLayer = function (id) {
    for (var i = 0; i < this.layers.length; i++) if (this.layers[i].id === id) return this.layers[i];
    return null;
  };
  P.layerIndex = function (id) {
    for (var i = 0; i < this.layers.length; i++) if (this.layers[i].id === id) return i;
    return -1;
  };

  P.makeLayer = function (name) {
    var c = makeCanvas(this.docW, this.docH);
    return { id: this.nextId++, name: name, canvas: c, ctx: c.getContext('2d'), visible: true, opacity: 1, blend: 'normal', thumb: null, thumbDirty: true };
  };

  P.addLayer = function (name, silent) {
    var L = this.makeLayer(name);
    var at = this.layers.length ? this.active + 1 : 0;
    this.layers.splice(at, 0, L);
    this.active = at;
    if (!silent) { this.changed('layers'); }
    return L;
  };
  P.setActive = function (index) {
    if (index < 0 || index >= this.layers.length) return;
    this.active = index;
    this.changed('layers');
  };
  P.setLayerVisible = function (id, visible) {
    var L = this.findLayer(id); if (!L) return;
    L.visible = !!visible; this.changed('layers');
  };
  P.setLayerOpacity = function (id, op) {
    var L = this.findLayer(id); if (!L) return;
    L.opacity = clamp(op, 0, 1); this.changed('layers');
  };
  P.setLayerBlend = function (id, blend) {
    var L = this.findLayer(id); if (!L) return;
    L.blend = blend; this.changed('layers');
  };
  P.renameLayer = function (id, name) {
    var L = this.findLayer(id); if (!L) return;
    L.name = name; this.changed('layers');
  };
  P.duplicateLayer = function (index) {
    var L = this.layers[index]; if (!L) return;
    var N = this.makeLayer(L.name + ' 副本');
    N.opacity = L.opacity; N.blend = L.blend;
    N.ctx.drawImage(L.canvas, 0, 0);
    this.layers.splice(index + 1, 0, N);
    this.active = index + 1;
    this.changed('layers');
  };
  P.deleteLayer = function (index) {
    if (this.layers.length <= 1) return false;
    if (index < 0 || index >= this.layers.length) return false;
    this.layers.splice(index, 1);
    if (this.active >= this.layers.length) this.active = this.layers.length - 1;
    this.changed('layers');
    return true;
  };
  P.mergeDown = function (index) {
    if (index <= 0 || index >= this.layers.length) return false;
    var top = this.layers[index], below = this.layers[index - 1];
    below.ctx.save();
    below.ctx.globalAlpha = top.opacity;
    below.ctx.globalCompositeOperation = blendOp(top.blend);
    below.ctx.drawImage(top.canvas, 0, 0);
    below.ctx.restore();
    below.thumbDirty = true;
    this.layers.splice(index, 1);
    this.active = index - 1;
    this.changed('layers');
    return true;
  };

  P.getLayerThumb = function (L, size) {
    if (!L.thumbDirty && L.thumb) return L.thumb;
    if (!L.thumb) L.thumb = makeCanvas(size, size);
    var c = L.thumb, g = c.getContext('2d');
    g.setTransform(1, 0, 0, 1, 0, 0);
    g.clearRect(0, 0, size, size);
    g.fillStyle = '#1b1b1b'; g.fillRect(0, 0, size, size);
    // faint checker
    g.fillStyle = '#232323';
    for (var y = 0; y < 4; y++) for (var x = 0; x < 4; x++) if ((x + y) % 2 === 0) g.fillRect(x * size / 4, y * size / 4, size / 4 + 0.5, size / 4 + 0.5);
    var s = Math.min(size / this.docW, size / this.docH);
    var w = this.docW * s, h = this.docH * s;
    g.drawImage(L.canvas, (size - w) / 2, (size - h) / 2, w, h);
    L.thumbDirty = false;
    return c;
  };

  // ---------------------------------------------------------------- history
  P.pushPatch = function (patch) {
    this.history.push(patch);
    if (this.history.length > this.maxHistory) this.history.shift();
    this.redoStack = [];
  };
  P.applyPatch = function (patch, which) {
    var L = this.findLayer(patch.layerId); if (!L) return;
    var d = patch[which];
    if (!d) return;
    if (patch.full) L.ctx.putImageData(d, 0, 0);
    else L.ctx.putImageData(d, patch.x, patch.y);
    L.thumbDirty = true;
    var i = this.layers.indexOf(L);
    if (i >= 0) this.active = i;
  };
  P.undo = function () {
    if (this.stroke) this._endStroke();
    var p = this.history.pop();
    if (!p) return false;
    this.applyPatch(p, 'before');
    this.redoStack.push(p);
    this.changed('pixels');
    return true;
  };
  P.redo = function () {
    if (this.stroke) this._endStroke();
    var p = this.redoStack.pop();
    if (!p) return false;
    this.applyPatch(p, 'after');
    this.history.push(p);
    this.changed('pixels');
    return true;
  };

  // ---------------------------------------------------------------- view
  P.resize = function (cssW, cssH) {
    this.cssW = cssW; this.cssH = cssH;
    var dpr = Math.min(window.devicePixelRatio || 1, 2);
    this.dpr = dpr;
    this.view.width = Math.round(cssW * dpr);
    this.view.height = Math.round(cssH * dpr);
    this.view.style.width = cssW + 'px';
    this.view.style.height = cssH + 'px';
    if (!this._fitted && this.docW) { this.fitView(); }
    else this.changed('view');
  };

  P.fitView = function () {
    if (!this.docW) return;
    var aw = this.cssW - this.insets.left - this.insets.right;
    var ah = this.cssH - this.insets.top - this.insets.bottom;
    var s = Math.min(aw / this.docW, ah / this.docH);
    this.viewScale = s;
    this.viewX = this.insets.left + (aw - this.docW * s) / 2;
    this.viewY = this.insets.top + (ah - this.docH * s) / 2;
    this._fitted = true;
    this.changed('view');
  };

  P.screenToDoc = function (x, y) {
    return { x: (x - this.viewX) / this.viewScale, y: (y - this.viewY) / this.viewScale };
  };
  P.docToScreen = function (x, y) {
    return { x: this.viewX + x * this.viewScale, y: this.viewY + y * this.viewScale };
  };
  P.zoomAt = function (cx, cy, factor) {
    var d = this.screenToDoc(cx, cy);
    var ns = clamp(this.viewScale * factor, 0.08, 12);
    this.viewX = cx - d.x * ns;
    this.viewY = cy - d.y * ns;
    this.viewScale = ns;
    this.changed('view');
  };

  // ---------------------------------------------------------------- change & render
  P.changed = function (reason) {
    if (reason === 'pixels' || reason === 'layers') {
      for (var i = 0; i < this.layers.length; i++) if (reason === 'pixels') this.layers[i].thumbDirty = true;
    }
    if (this.onChange) this.onChange(reason);
    this.requestRender();
  };
  P.requestRender = function () {
    var self = this;
    if (this._raf) return;
    this._raf = requestAnimationFrame(function () { self._raf = 0; self.render(); });
  };

  P.renderComp = function () {
    var c = this.compCtx, W = this.docW, H = this.docH;
    c.setTransform(1, 0, 0, 1, 0, 0);
    c.globalAlpha = 1; c.globalCompositeOperation = 'source-over';
    c.clearRect(0, 0, W, H);
    c.fillStyle = this.bgColor;
    c.fillRect(0, 0, W, H);
    for (var i = 0; i < this.layers.length; i++) {
      var L = this.layers[i];
      if (!L.visible || L.opacity <= 0) continue;
      var drawingTf = this.tf && this.tf.layerId === L.id;
      var hasLive = this.stroke && this.stroke.mode === 'paint' && this.stroke.layerId === L.id && this.stroke.hasInk;
      c.globalAlpha = L.opacity;
      c.globalCompositeOperation = blendOp(L.blend);
      if (drawingTf) {
        c.save();
        c.translate(W / 2 + this.tf.dx, H / 2 + this.tf.dy);
        c.rotate(this.tf.rot);
        c.scale((this.tf.flipH ? -1 : 1) * this.tf.scale, (this.tf.flipV ? -1 : 1) * this.tf.scale);
        c.drawImage(this.tf.canvas, -W / 2, -H / 2);
        c.restore();
      } else {
        c.drawImage(L.canvas, 0, 0);
      }
      if (hasLive) {
        c.globalAlpha = clamp(L.opacity * this.stroke.opacityFinal, 0, 1);
        c.globalCompositeOperation = blendOp(L.blend);
        c.drawImage(this.stroke.canvas, 0, 0);
      }
    }
    c.globalAlpha = 1;
    c.globalCompositeOperation = 'source-over';
  };

  P.render = function () {
    this._raf = 0;
    if (!this.docW) return;
    this.renderComp();
    var v = this.vctx, dpr = this.dpr;
    v.setTransform(dpr, 0, 0, dpr, 0, 0);
    v.globalAlpha = 1;
    v.globalCompositeOperation = 'source-over';
    v.fillStyle = '#1c1c1c';
    v.fillRect(0, 0, this.cssW, this.cssH);
    v.imageSmoothingEnabled = this.viewScale < 0.98;
    v.drawImage(this.comp, 0, 0, this.docW, this.docH, this.viewX, this.viewY, this.docW * this.viewScale, this.docH * this.viewScale);
    if (this.selection) this.drawSelection(v);
    if (this.tf) this.drawTfFrame(v);
  };

  P.drawSelection = function (v) {
    var s = this.selection;
    if (s.w < 1 && s.h < 1) return;
    var p = this.docToScreen(s.x, s.y);
    var w = s.w * this.viewScale, h = s.h * this.viewScale;
    v.save();
    v.lineWidth = 1;
    v.strokeStyle = 'rgba(0,0,0,0.9)';
    v.setLineDash([5, 4]);
    v.lineDashOffset = -this._antPhase;
    v.strokeRect(p.x + 0.5, p.y + 0.5, w, h);
    v.strokeStyle = 'rgba(255,255,255,0.95)';
    v.lineDashOffset = -this._antPhase + 5;
    v.strokeRect(p.x + 0.5, p.y + 0.5, w, h);
    v.restore();
  };

  P.drawTfFrame = function (v) {
    var tf = this.tf;
    if (!tf) return;
    var W = this.docW, H = this.docH;
    var corners = [[-W / 2, -H / 2], [W / 2, -H / 2], [W / 2, H / 2], [-W / 2, H / 2]];
    var cs = Math.cos(tf.rot), sn = Math.sin(tf.rot);
    var ctx = this.viewX + (W / 2 + tf.dx) * this.viewScale;
    var cty = this.viewY + (H / 2 + tf.dy) * this.viewScale;
    v.save();
    v.strokeStyle = 'rgba(0,118,253,0.95)';
    v.lineWidth = 1.5;
    v.setLineDash([7, 5]);
    v.beginPath();
    for (var i = 0; i < 4; i++) {
      var cx = corners[i][0] * (tf.flipH ? -1 : 1) * tf.scale;
      var cy = corners[i][1] * (tf.flipV ? -1 : 1) * tf.scale;
      var rx = cx * cs - cy * sn, ry = cx * sn + cy * cs;
      var sx = ctx + rx * this.viewScale, sy = cty + ry * this.viewScale;
      if (i === 0) v.moveTo(sx, sy); else v.lineTo(sx, sy);
    }
    v.closePath();
    v.stroke();
    v.restore();
  };

  P.startAnts = function () {
    var self = this;
    if (this._antTimer) return;
    this._antTimer = setInterval(function () {
      if (!self.selection) { self.stopAnts(); return; }
      self._antPhase = (self._antPhase + 1) % 8;
      self.requestRender();
    }, 140);
  };
  P.stopAnts = function () {
    if (this._antTimer) { clearInterval(this._antTimer); this._antTimer = 0; }
  };

  P.setSelection = function (sel) {
    if (sel && sel.w < 0) { sel.x += sel.w; sel.w = -sel.w; }
    if (sel && sel.h < 0) { sel.y += sel.h; sel.h = -sel.h; }
    if (sel && (sel.w < 2 || sel.h < 2)) sel = null;
    this.selection = sel;
    if (sel) this.startAnts(); else this.stopAnts();
    this.changed('view');
  };

  P.clipSelection = function (ctx) {
    var s = this.selection;
    if (!s) return;
    ctx.beginPath();
    if (s.inv) {
      ctx.rect(0, 0, this.docW, this.docH);
      ctx.rect(s.x, s.y, s.w, s.h);
      ctx.clip('evenodd');
    } else {
      ctx.rect(s.x, s.y, s.w, s.h);
      ctx.clip();
    }
  };

  // ---------------------------------------------------------------- colours
  P.setColor = function (c) {
    this.color = { r: clamp(c.r, 0, 255), g: clamp(c.g, 0, 255), b: clamp(c.b, 0, 255) };
    if (this.onChange) this.onChange('color');
  };
  P.setBgColor = function (colorStr) {
    this.bgColor = colorStr;
    this.changed('view');
  };

  // ---------------------------------------------------------------- input
  function pressureOf(e) {
    if (e && typeof e.pressure === 'number' && e.pressure > 0) {
      if (e.pointerType === 'mouse' && e.pressure === 0.5) return 0.55;
      return clamp(e.pressure, 0.05, 1);
    }
    return 0.55;
  }

  P._hasPtr = function (id) { return !!this.pointers[id]; };

  P.bindInput = function () {
    var self = this, el = this.view;
    this.pointers = {};
    this._rect = el.getBoundingClientRect();

    function pos(e) {
      return { x: e.clientX - self._rect.left, y: e.clientY - self._rect.top };
    }

    if (window.PointerEvent) {
      el.addEventListener('pointerdown', function (e) {
        e.preventDefault();
        self._rect = el.getBoundingClientRect();
        if (e.pointerType === 'mouse' && e.button !== 0) return;
        var p = pos(e);
        self.pointerDown(e.pointerId, p.x, p.y, pressureOf(e), e.pointerType);
        try { el.setPointerCapture(e.pointerId); } catch (err) { }
      }, false);
      el.addEventListener('pointermove', function (e) {
        e.preventDefault();
        var events = e.getCoalescedEvents ? e.getCoalescedEvents() : null;
        if (events && events.length > 1) {
          for (var i = 0; i < events.length; i++) {
            var q = pos(events[i]);
            self.pointerMove(e.pointerId, q.x, q.y, pressureOf(events[i]));
          }
        } else {
          var p = pos(e);
          self.pointerMove(e.pointerId, p.x, p.y, pressureOf(e));
        }
      }, false);
      function up(e) {
        var p = pos(e);
        self.pointerUp(e.pointerId, p.x, p.y);
      }
      el.addEventListener('pointerup', up, false);
      el.addEventListener('pointercancel', function (e) { self.pointerCancel(e.pointerId); }, false);
    } else {
      el.addEventListener('touchstart', function (e) {
        e.preventDefault();
        self._rect = el.getBoundingClientRect();
        var ts = e.changedTouches;
        for (var i = 0; i < ts.length; i++) {
          var t = ts[i], p = pos(t);
          self.pointerDown(t.identifier, p.x, p.y, 0.62, 'touch');
        }
      }, { passive: false });
      el.addEventListener('touchmove', function (e) {
        e.preventDefault();
        self._rect = el.getBoundingClientRect();
        var ts = e.changedTouches;
        for (var i = 0; i < ts.length; i++) {
          var t = ts[i], p = pos(t);
          self.pointerMove(t.identifier, p.x, p.y, 0.62);
        }
      }, { passive: false });
      function tend(e) {
        e.preventDefault();
        var ts = e.changedTouches;
        for (var i = 0; i < ts.length; i++) {
          var t = ts[i], p = pos(t);
          self.pointerUp(t.identifier, p.x, p.y);
        }
      }
      el.addEventListener('touchend', tend, { passive: false });
      el.addEventListener('touchcancel', tend, { passive: false });
      el.addEventListener('mousedown', function (e) {
        if (e.button !== 0) return;
        e.preventDefault();
        self._rect = el.getBoundingClientRect();
        var p = pos(e);
        self.pointerDown('mouse', p.x, p.y, 0.55, 'mouse');
      }, false);
      window.addEventListener('mousemove', function (e) {
        if (!self._hasPtr('mouse')) return;
        var r = el.getBoundingClientRect(), p = pos(e);
        self.pointerMove('mouse', p.x, p.y, 0.55);
      }, false);
      window.addEventListener('mouseup', function (e) {
        if (!self._hasPtr('mouse')) return;
        var r = el.getBoundingClientRect(), p = pos(e);
        self.pointerUp('mouse', p.x, p.y);
      }, false);
    }

    el.addEventListener('wheel', function (e) {
      e.preventDefault();
      var r = el.getBoundingClientRect();
      var cx = e.clientX - r.left, cy = e.clientY - r.top;
      self.zoomAt(cx, cy, Math.pow(1.0015, -e.deltaY));
    }, { passive: false });

    document.addEventListener('gesturestart', function (e) { e.preventDefault(); }, false);
    document.addEventListener('gesturechange', function (e) { e.preventDefault(); }, false);
  };

  P.pointerDown = function (id, x, y, p, type) {
    var ids = Object.keys(this.pointers);
    if (ids.length === 0) {
      this._suppress = false;
      this.pointers[id] = { x: x, y: y, p: p, t: Date.now(), type: type };
      this._begin(x, y, p, id);
    } else if (ids.length === 1 && !this.gesture) {
      // second finger: end any single-finger action, start pinch/pan
      if (this.stroke) this._endStroke();
      this._selDrag = null; this._tfDrag = null;
      var a = this.pointers[ids[0]];
      this.pointers[id] = { x: x, y: y, p: p, t: Date.now(), type: type };
      this._beginGesture(a, { x: x, y: y });
    } else {
      this.pointers[id] = { x: x, y: y, p: p, t: Date.now(), type: type };
    }
  };

  P._beginGesture = function (a, b) {
    var mx = (a.x + b.x) / 2, my = (a.y + b.y) / 2;
    var dx = a.x - b.x, dy = a.y - b.y;
    var dist = Math.max(10, Math.sqrt(dx * dx + dy * dy));
    this.gesture = {
      startScale: this.viewScale,
      startMid: { x: mx, y: my },
      docMid: this.screenToDoc(mx, my),
      startDist: dist
    };
  };

  P._updateGesture = function () {
    var ids = Object.keys(this.pointers);
    if (ids.length < 2) return;
    var a = this.pointers[ids[0]], b = this.pointers[ids[1]];
    var g = this.gesture; if (!g) return;
    var mx = (a.x + b.x) / 2, my = (a.y + b.y) / 2;
    var dx = a.x - b.x, dy = a.y - b.y;
    var dist = Math.max(10, Math.sqrt(dx * dx + dy * dy));
    var ns = clamp(g.startScale * (dist / g.startDist), 0.08, 12);
    this.viewScale = ns;
    this.viewX = mx - g.docMid.x * ns;
    this.viewY = my - g.docMid.y * ns;
    this.changed('view');
  };

  P.pointerMove = function (id, x, y, p) {
    if (!this.pointers[id]) return;
    this.pointers[id].x = x; this.pointers[id].y = y; this.pointers[id].p = p;
    if (this.gesture) { this._updateGesture(); return; }
    if (this._suppress) return;
    this._move(x, y, p, id);
  };

  P.pointerUp = function (id, x, y) {
    if (!this.pointers[id]) return;
    delete this.pointers[id];
    var remaining = Object.keys(this.pointers).length;
    if (this.gesture) {
      if (remaining < 2) {
        this.gesture = null;
        if (remaining > 0) this._suppress = true;
      }
      return;
    }
    if (remaining === 0) this._end(x, y, id);
  };

  P.pointerCancel = function (id) {
    if (!this.pointers[id]) return;
    delete this.pointers[id];
    if (this.gesture) { this.gesture = null; return; }
    if (Object.keys(this.pointers).length === 0) this._end(0, 0, id);
  };

  // ---------------------------------------------------------------- stroke handling
  P._begin = function (x, y, p, id) {
    var doc = this.screenToDoc(x, y);
    if (this.tool === 'select') {
      this.selection = { x: doc.x, y: doc.y, w: 0, h: 0, inv: false };
      this._selDrag = { x0: doc.x, y0: doc.y, id: id };
      this.changed('view');
      return;
    }
    if (this.tool === 'transform') {
      if (this.tf) {
        this._tfDrag = { sx: doc.x, sy: doc.y, dx0: this.tf.dx, dy0: this.tf.dy, id: id };
      }
      return;
    }
    if (this.tool === 'paint' || this.tool === 'smudge' || this.tool === 'erase') {
      var L = this.activeLayer();
      if (!L || !L.visible) return;
      if (this.adjustState) return;
      this._startStroke(doc.x, doc.y, p, id);
    }
  };

  P._move = function (x, y, p, id) {
    var doc = this.screenToDoc(x, y);
    if (this._selDrag && this._selDrag.id === id) {
      var sd = this._selDrag;
      this.selection = {
        x: Math.min(sd.x0, doc.x), y: Math.min(sd.y0, doc.y),
        w: Math.abs(doc.x - sd.x0), h: Math.abs(doc.y - sd.y0), inv: false
      };
      this.requestRender();
      return;
    }
    if (this._tfDrag && this._tfDrag.id === id) {
      this.tf.dx = this._tfDrag.dx0 + (doc.x - this._tfDrag.sx);
      this.tf.dy = this._tfDrag.dy0 + (doc.y - this._tfDrag.sy);
      this.changed('tf');
      return;
    }
    var s = this.stroke;
    if (!s || s.id !== id) return;
    var now = Date.now();
    var dt = Math.max(1, now - s.lastT);
    s.lastT = now;
    var dx = doc.x - s.lastPt.x, dy = doc.y - s.lastPt.y;
    var d = Math.sqrt(dx * dx + dy * dy);
    s.speed = s.speed * 0.6 + (d / dt) * 0.4;
    s.lastPt.x = doc.x; s.lastPt.y = doc.y;

    if (s.mode === 'paint' || s.mode === 'erase') {
      var b = s.brush;
      var k = 1 - Math.min(0.92, b.smooth * 0.92);
      s.sx += (doc.x - s.sx) * k;
      s.sy += (doc.y - s.sy) * k;
      this._strokeTo(s, s.sx, s.sy, p);
    } else if (s.mode === 'smudge') {
      s.sx += (doc.x - s.sx) * 0.55;
      s.sy += (doc.y - s.sy) * 0.55;
      this._smudgeTo(s, s.sx, s.sy, p);
    }
  };

  P._end = function (x, y, id) {
    if (this._selDrag && this._selDrag.id === id) {
      var sel = this.selection;
      this._selDrag = null;
      if (sel && (sel.w < 3 || sel.h < 3)) this.setSelection(null);
      else { this.startAnts(); this.changed('view'); }
      return;
    }
    if (this._tfDrag && this._tfDrag.id === id) { this._tfDrag = null; return; }
    var s = this.stroke;
    if (s && s.id === id) this._endStroke();
  };

  P.computeRadius = function (brush) {
    var minDim = Math.min(this.docW, this.docH);
    var dia = (2 + 0.36 * minDim * Math.pow(this.sizeSlider, 2.0)) * (brush.sizeScale || 1);
    return dia / 2;
  };

  P._startStroke = function (x, y, p, id) {
    var self = this;
    var mode = this.tool;
    var brush;
    var layer = this.activeLayer();
    if (mode === 'erase') {
      brush = { tip: 'round', softness: 0.3, spacing: 0.07, flow: 0.55, opacity: 1, sizeScale: 1, taper: 0.2, smooth: 0.45, scatter: 0, pressureSize: true, pressureFlow: false, speed: 0.12 };
    } else if (mode === 'smudge') {
      brush = { tip: 'round', softness: 0.4, spacing: 0.15, flow: 0.5, opacity: 1, sizeScale: 1.2, taper: 0, smooth: 0.4, scatter: 0, pressureSize: false, pressureFlow: false, speed: 0 };
    } else {
      brush = this.brush;
    }
    var radius = this.computeRadius(brush);
    var s = {
      id: id, mode: mode, layerId: layer.id, layer: layer, brush: brush,
      baseRadius: radius,
      opacityFinal: clamp(this.opacitySlider * (brush.opacity != null ? brush.opacity : 1), 0, 1),
      sx: x, sy: y, lastPt: { x: x, y: y }, lastT: Date.now(),
      lsx: x, lsy: y, dist: 0, speed: 0,
      box: { x0: x - radius - 2, y0: y - radius - 2, x1: x + radius + 2, y1: y + radius + 2 },
      hasInk: false, moved: false, dirX: 0, dirY: 0, lastRadius: radius, lastAlpha: 1
    };
    if (mode === 'paint') {
      s.canvas = this._strokeCanvas;
      s.ctx = this._strokeCtx;
      s.ctx.setTransform(1, 0, 0, 1, 0, 0);
      s.ctx.globalAlpha = 1;
      s.ctx.globalCompositeOperation = 'source-over';
      s.ctx.clearRect(0, 0, this.docW, this.docH);
      s.targetCtx = s.ctx;
      s.tipColored = coloredTip(brush, this.color);
      this.stroke = s;
      // first stamp
      var dyn = brush.pressureSize ? (0.32 + 0.68 * clamp(p, 0.05, 1)) : 1;
      this._drawStamp(s, x, y, Math.max(0.5, radius * dyn), p);
      s.hasInk = true;
    } else {
      // erase / smudge modify the layer directly
      this._preCtx.setTransform(1, 0, 0, 1, 0, 0);
      this._preCtx.globalAlpha = 1;
      this._preCtx.globalCompositeOperation = 'source-over';
      this._preCtx.clearRect(0, 0, this.docW, this.docH);
      this._preCtx.drawImage(layer.canvas, 0, 0);
      layer.ctx.save();
      if (mode === 'erase') {
        layer.ctx.globalCompositeOperation = 'destination-out';
        if (this.selection) this.clipSelection(layer.ctx);
      } else {
        layer.ctx.globalCompositeOperation = 'source-over';
      }
      s.targetCtx = layer.ctx;
      s.tipColored = mode === 'erase' ? tipFor(brush) : null;
      this.stroke = s;
      if (mode === 'erase') {
        // save the clip state separately: we re-save context per stamp if needed
        layer.ctx.restore();
        this._drawErase(s, x, y, Math.max(0.5, radius * (0.35 + 0.65 * clamp(p, 0.05, 1))), p);
      } else {
        layer.ctx.restore();
      }
    }
    this.requestRender();
  };

  P._drawStamp = function (s, x, y, r, press) {
    var b = s.brush;
    if (r <= 0.15) return;
    if (b.scatter > 0) {
      x += (Math.random() * 2 - 1) * b.scatter * r * 0.6;
      y += (Math.random() * 2 - 1) * b.scatter * r * 0.6;
    }
    var ctx = s.targetCtx;
    var a = b.flow * (b.pressureFlow ? (0.35 + 0.65 * clamp(press, 0.05, 1)) : 1);
    a = clamp(a, 0.008, 1);
    ctx.globalCompositeOperation = 'source-over';
    ctx.globalAlpha = a;
    ctx.drawImage(s.tipColored, x - r, y - r, r * 2, r * 2);
    var box = s.box;
    if (x - r < box.x0) box.x0 = x - r;
    if (y - r < box.y0) box.y0 = y - r;
    if (x + r > box.x1) box.x1 = x + r;
    if (y + r > box.y1) box.y1 = y + r;
  };

  P._drawErase = function (s, x, y, r, press) {
    var b = s.brush;
    if (r <= 0.15) return;
    var ctx = s.layer.ctx;
    ctx.save();
    if (this.selection) this.clipSelection(ctx);
    ctx.globalCompositeOperation = 'destination-out';
    var a = clamp(b.flow * (b.pressureFlow ? (0.35 + 0.65 * clamp(press, 0.05, 1)) : 1), 0.008, 1);
    ctx.globalAlpha = a;
    ctx.drawImage(s.tipColored, x - r, y - r, r * 2, r * 2);
    ctx.restore();
    var box = s.box;
    if (x - r < box.x0) box.x0 = x - r;
    if (y - r < box.y0) box.y0 = y - r;
    if (x + r > box.x1) box.x1 = x + r;
    if (y + r > box.y1) box.y1 = y + r;
  };

  P._strokeTo = function (s, x, y, p) {
    var b = s.brush;
    var press = clamp(p, 0.05, 1);
    var dyn = b.pressureSize ? (0.32 + 0.68 * press) : 1;
    var speedK = 1 - b.speed * clamp(s.speed * 0.55, 0, 1);
    var r = s.baseRadius * dyn * speedK;
    if (b.taper > 0) {
      var tp = Math.min(1, s.dist / (s.baseRadius * 2.2 * b.taper + 2));
      r *= (0.35 + 0.65 * Math.pow(tp, 0.7));
    }
    r = Math.max(0.45, r);
    var step = Math.max(0.9, r * 2 * b.spacing);
    var dx = x - s.lsx, dy = y - s.lsy;
    var d = Math.sqrt(dx * dx + dy * dy);
    if (d < step) return;
    var n = Math.min(240, Math.floor(d / step));
    if (n < 1) return;
    var ux = dx / d, uy = dy / d;
    s.dirX = ux; s.dirY = uy; s.lastRadius = r;
    for (var i = 1; i <= n; i++) {
      var px = s.lsx + ux * i * step;
      var py = s.lsy + uy * i * step;
      s.dist += step;
      var ri = r;
      if (b.taper > 0) {
        var tp2 = Math.min(1, s.dist / (s.baseRadius * 2.2 * b.taper + 2));
        ri = r * (0.35 + 0.65 * Math.pow(tp2, 0.7));
        ri = Math.max(0.45, ri);
      }
      if (s.mode === 'erase') this._drawErase(s, px, py, ri, press);
      else this._drawStamp(s, px, py, ri, press);
    }
    s.lsx += ux * n * step;
    s.lsy += uy * n * step;
    s.moved = true;
  };

  P._smudgeTo = function (s, x, y, p) {
    var dx = x - s.lsx, dy = y - s.lsy;
    var d = Math.sqrt(dx * dx + dy * dy);
    var r = s.baseRadius;
    var step = Math.max(1.2, r * 0.22);
    if (d < step) return;
    var n = Math.min(24, Math.floor(d / step));
    var ctx = s.layer.ctx;
    var ux = dx / d, uy = dy / d;
    for (var i = 0; i < n; i++) {
      var px = s.lsx + ux * i * step, py = s.lsy + uy * i * step;
      ctx.save();
      ctx.beginPath();
      ctx.arc(px, py, r, 0, Math.PI * 2);
      ctx.clip();
      ctx.globalAlpha = 0.6;
      ctx.globalCompositeOperation = 'source-over';
      // Draw only the pixels inside the stamp circle (cropped source rect) - fast on old iPads.
      var ox = ux * step * 0.9, oy = uy * step * 0.9;
      // dest(x,y) = pre(x - ox, y - oy): source origin is the dest rect shifted by (-ox,-oy)
      var sx0 = px - r - ox, sy0 = py - r - oy, sw = r * 2, sh = r * 2;
      var cx0 = sx0 < 0 ? 0 : sx0, cy0 = sy0 < 0 ? 0 : sy0;
      var cx1 = sx0 + sw > this.docW ? this.docW : sx0 + sw, cy1 = sy0 + sh > this.docH ? this.docH : sy0 + sh;
      if (cx1 > cx0 && cy1 > cy0) {
        ctx.drawImage(this._preCanvas, cx0, cy0, cx1 - cx0, cy1 - cy0, cx0 + ox, cy0 + oy, cx1 - cx0, cy1 - cy0);
      }
      ctx.restore();
      var box = s.box;
      if (px - r < box.x0) box.x0 = px - r;
      if (py - r < box.y0) box.y0 = py - r;
      if (px + r > box.x1) box.x1 = px + r;
      if (py + r > box.y1) box.y1 = py + r;
    }
    s.lsx += ux * n * step;
    s.lsy += uy * n * step;
    s.moved = true;
    this.requestRender();
  };

  P._endStroke = function () {
    var s = this.stroke;
    if (!s) return;
    this.stroke = null;
    var L = s.layer, W = this.docW, H = this.docH;
    if (s.mode === 'paint') {
      if (s.hasInk) {
        // tapered tail
        if (s.brush.taper > 0 && s.moved && (s.dirX !== 0 || s.dirY !== 0)) {
          var tailLen = s.lastRadius * 2.4 * s.brush.taper;
          var tailN = 7;
          for (var i = 1; i <= tailN; i++) {
            var t = i / tailN;
            var px = s.lsx + s.dirX * tailLen * t;
            var py = s.lsy + s.dirY * tailLen * t;
            var rr = Math.max(0.35, s.lastRadius * (1 - t) * (1 - t * 0.5));
            this._drawStamp(s, px, py, rr, 1);
          }
        }
        var bx = Math.max(0, Math.floor(s.box.x0 - 1));
        var by = Math.max(0, Math.floor(s.box.y0 - 1));
        var bx1 = Math.min(W, Math.ceil(s.box.x1 + 1));
        var by1 = Math.min(H, Math.ceil(s.box.y1 + 1));
        var bw = bx1 - bx, bh = by1 - by;
        if (bw > 0 && bh > 0) {
          var before = L.ctx.getImageData(bx, by, bw, bh);
          L.ctx.save();
          if (this.selection) this.clipSelection(L.ctx);
          L.ctx.globalAlpha = s.opacityFinal;
          L.ctx.globalCompositeOperation = 'source-over';
          L.ctx.drawImage(s.canvas, 0, 0);
          L.ctx.restore();
          var after = L.ctx.getImageData(bx, by, bw, bh);
          this.pushPatch({ layerId: L.id, x: bx, y: by, w: bw, h: bh, before: before, after: after });
        }
        s.ctx.setTransform(1, 0, 0, 1, 0, 0);
        s.ctx.globalAlpha = 1;
        s.ctx.globalCompositeOperation = 'source-over';
        s.ctx.clearRect(0, 0, W, H);
      }
      L.thumbDirty = true;
    } else if (s.moved) {
      var bx2 = Math.max(0, Math.floor(s.box.x0 - 1));
      var by2 = Math.max(0, Math.floor(s.box.y0 - 1));
      var bx12 = Math.min(W, Math.ceil(s.box.x1 + 1));
      var by12 = Math.min(H, Math.ceil(s.box.y1 + 1));
      var bw2 = bx12 - bx2, bh2 = by12 - by2;
      if (bw2 > 0 && bh2 > 0) {
        var before2 = this._preCtx.getImageData(bx2, by2, bw2, bh2);
        var after2 = L.ctx.getImageData(bx2, by2, bw2, bh2);
        this.pushPatch({ layerId: L.id, x: bx2, y: by2, w: bw2, h: bh2, before: before2, after: after2 });
      }
      L.thumbDirty = true;
    }
    this.changed('pixels');
  };

  // ---------------------------------------------------------------- layer actions
  P.clearLayer = function () {
    var L = this.activeLayer(); if (!L) return;
    var before = L.ctx.getImageData(0, 0, this.docW, this.docH);
    L.ctx.setTransform(1, 0, 0, 1, 0, 0);
    L.ctx.globalAlpha = 1; L.ctx.globalCompositeOperation = 'source-over';
    L.ctx.clearRect(0, 0, this.docW, this.docH);
    var after = L.ctx.getImageData(0, 0, this.docW, this.docH);
    this.pushPatch({ layerId: L.id, full: true, before: before, after: after });
    L.thumbDirty = true;
    this.changed('pixels');
  };

  P.fillLayer = function (color) {
    var L = this.activeLayer(); if (!L) return;
    var before = L.ctx.getImageData(0, 0, this.docW, this.docH);
    L.ctx.setTransform(1, 0, 0, 1, 0, 0);
    L.ctx.globalAlpha = 1; L.ctx.globalCompositeOperation = 'source-over';
    L.ctx.fillStyle = rgbStr(color || this.color);
    L.ctx.fillRect(0, 0, this.docW, this.docH);
    var after = L.ctx.getImageData(0, 0, this.docW, this.docH);
    this.pushPatch({ layerId: L.id, full: true, before: before, after: after });
    L.thumbDirty = true;
    this.changed('pixels');
  };

  P.invertLayer = function () {
    var L = this.activeLayer(); if (!L) return;
    var before = L.ctx.getImageData(0, 0, this.docW, this.docH);
    var d = before.data;
    var out = L.ctx.createImageData(this.docW, this.docH);
    var o = out.data;
    for (var i = 0; i < d.length; i += 4) {
      o[i] = d[i + 3] ? 255 - d[i] : 0;
      o[i + 1] = d[i + 3] ? 255 - d[i + 1] : 0;
      o[i + 2] = d[i + 3] ? 255 - d[i + 2] : 0;
      o[i + 3] = d[i + 3];
    }
    L.ctx.putImageData(out, 0, 0);
    var after = L.ctx.getImageData(0, 0, this.docW, this.docH);
    this.pushPatch({ layerId: L.id, full: true, before: before, after: after });
    L.thumbDirty = true;
    this.changed('pixels');
  };

  P.flipLayer = function (horizontal) {
    var L = this.activeLayer(); if (!L) return;
    var W = this.docW, H = this.docH;
    var before = L.ctx.getImageData(0, 0, W, H);
    var t = this._tmp, g = this._tmpCtx;
    g.setTransform(1, 0, 0, 1, 0, 0);
    g.clearRect(0, 0, W, H);
    g.drawImage(L.canvas, 0, 0);
    L.ctx.clearRect(0, 0, W, H);
    L.ctx.save();
    if (horizontal) { L.ctx.translate(W, 0); L.ctx.scale(-1, 1); }
    else { L.ctx.translate(0, H); L.ctx.scale(1, -1); }
    L.ctx.drawImage(t, 0, 0);
    L.ctx.restore();
    var after = L.ctx.getImageData(0, 0, W, H);
    this.pushPatch({ layerId: L.id, full: true, before: before, after: after });
    L.thumbDirty = true;
    this.changed('pixels');
  };

  P.clearSelectionContent = function () {
    var L = this.activeLayer(); if (!L) return;
    var W = this.docW, H = this.docH;
    var s = this.selection;
    var before = L.ctx.getImageData(0, 0, W, H);
    L.ctx.save();
    L.ctx.globalCompositeOperation = 'destination-out';
    L.ctx.fillStyle = '#000';
    L.ctx.beginPath();
    if (s && s.inv) { L.ctx.rect(0, 0, W, H); L.ctx.rect(s.x, s.y, s.w, s.h); L.ctx.fill('evenodd'); }
    else if (s) { L.ctx.rect(s.x, s.y, s.w, s.h); L.ctx.fill(); }
    else { L.ctx.rect(0, 0, W, H); L.ctx.fill(); }
    L.ctx.restore();
    var after = L.ctx.getImageData(0, 0, W, H);
    this.pushPatch({ layerId: L.id, full: true, before: before, after: after });
    L.thumbDirty = true;
    this.changed('pixels');
  };

  P.addText = function (text) {
    var L = this.activeLayer(); if (!L) return;
    var W = this.docW, H = this.docH;
    var before = L.ctx.getImageData(0, 0, W, H);
    var size = Math.max(28, Math.round(Math.min(W, H) * 0.085));
    var lines = String(text).split('\n');
    L.ctx.save();
    L.ctx.globalAlpha = 1;
    L.ctx.globalCompositeOperation = 'source-over';
    L.ctx.font = '700 ' + size + 'px -apple-system, "PingFang SC", "Helvetica Neue", sans-serif';
    L.ctx.textAlign = 'center';
    L.ctx.textBaseline = 'middle';
    L.ctx.fillStyle = rgbStr(this.color);
    var lh = size * 1.25;
    for (var i = 0; i < lines.length; i++) {
      var y = H / 2 + (i - (lines.length - 1) / 2) * lh;
      L.ctx.fillText(lines[i], W / 2, y);
    }
    L.ctx.restore();
    var after = L.ctx.getImageData(0, 0, W, H);
    this.pushPatch({ layerId: L.id, full: true, before: before, after: after });
    L.thumbDirty = true;
    this.changed('pixels');
  };

  P.insertImage = function (img) {
    var L = this.addLayer('照片', true);
    var s = Math.min(this.docW / img.naturalWidth, this.docH / img.naturalHeight);
    var w = img.naturalWidth * s, h = img.naturalHeight * s;
    L.ctx.drawImage(img, (this.docW - w) / 2, (this.docH - h) / 2, w, h);
    L.thumbDirty = true;
    this.changed('layers');
  };

  // ---------------------------------------------------------------- transform
  P.beginTransform = function () {
    var L = this.activeLayer(); if (!L) return false;
    if (this.tf) return true;
    var W = this.docW, H = this.docH;
    var work = makeCanvas(W, H), orig = makeCanvas(W, H);
    work.getContext('2d').drawImage(L.canvas, 0, 0);
    orig.getContext('2d').drawImage(L.canvas, 0, 0);
    this.tf = { layerId: L.id, canvas: work, original: orig, dx: 0, dy: 0, scale: 1, rot: 0, flipH: false, flipV: false };
    L.ctx.setTransform(1, 0, 0, 1, 0, 0);
    L.ctx.clearRect(0, 0, W, H);
    this.selection = null;
    this.stopAnts();
    this.changed('tf');
    return true;
  };

  P.commitTransform = function () {
    var tf = this.tf; if (!tf) return;
    var L = this.findLayer(tf.layerId);
    var W = this.docW, H = this.docH;
    this.tf = null;
    if (L) {
      var before = tf.original.getContext('2d').getImageData(0, 0, W, H);
      L.ctx.setTransform(1, 0, 0, 1, 0, 0);
      L.ctx.clearRect(0, 0, W, H);
      L.ctx.save();
      L.ctx.translate(W / 2 + tf.dx, H / 2 + tf.dy);
      L.ctx.rotate(tf.rot);
      L.ctx.scale((tf.flipH ? -1 : 1) * tf.scale, (tf.flipV ? -1 : 1) * tf.scale);
      L.ctx.drawImage(tf.canvas, -W / 2, -H / 2);
      L.ctx.restore();
      var after = L.ctx.getImageData(0, 0, W, H);
      this.pushPatch({ layerId: L.id, full: true, before: before, after: after });
      L.thumbDirty = true;
    }
    this.changed('pixels');
  };

  P.cancelTransform = function () {
    var tf = this.tf; if (!tf) return;
    var L = this.findLayer(tf.layerId);
    this.tf = null;
    if (L) {
      L.ctx.setTransform(1, 0, 0, 1, 0, 0);
      L.ctx.clearRect(0, 0, this.docW, this.docH);
      L.ctx.drawImage(tf.original, 0, 0);
      L.thumbDirty = true;
    }
    this.changed('pixels');
  };

  P.resetTransform = function () {
    if (!this.tf) return;
    this.tf.dx = 0; this.tf.dy = 0; this.tf.scale = 1; this.tf.rot = 0;
    this.tf.flipH = false; this.tf.flipV = false;
    this.changed('tf');
  };

  // ---------------------------------------------------------------- adjustments
  P.beginAdjust = function (kind) {
    var L = this.activeLayer(); if (!L) return false;
    var before = L.ctx.getImageData(0, 0, this.docW, this.docH);
    this.adjustState = { kind: kind, layerId: L.id, before: before, params: {} };
    return true;
  };

  P.previewAdjust = function (params) {
    var st = this.adjustState; if (!st) return;
    var L = this.findLayer(st.layerId); if (!L) return;
    st.params = params || {};
    var W = this.docW, H = this.docH;
    var src = st.before;
    var out = new Uint8ClampedArray(src.data.length);
    for (var i = 0; i < src.data.length; i++) out[i] = src.data[i];
    applyAdjustment(st.kind, out, W, H, st.params);
    var id = L.ctx.createImageData(W, H);
    id.data.set(out);
    L.ctx.putImageData(id, 0, 0);
    L.thumbDirty = true;
    this.changed('pixels');
  };

  P.commitAdjust = function () {
    var st = this.adjustState; if (!st) return;
    var L = this.findLayer(st.layerId);
    if (L) {
      var after = L.ctx.getImageData(0, 0, this.docW, this.docH);
      this.pushPatch({ layerId: L.id, full: true, before: st.before, after: after });
      L.thumbDirty = true;
    }
    this.adjustState = null;
    this.changed('pixels');
  };

  P.cancelAdjust = function () {
    var st = this.adjustState; if (!st) return;
    var L = this.findLayer(st.layerId);
    if (L) { L.ctx.putImageData(st.before, 0, 0); L.thumbDirty = true; }
    this.adjustState = null;
    this.changed('pixels');
  };

  function boxBlurChannel(data, w, h, r, c) {
    if (r < 1) return;
    var tmp = new Uint8ClampedArray(w * h);
    var x, y, i, sum, count;
    for (y = 0; y < h; y++) {
      sum = 0; count = 0;
      for (i = -r; i <= r; i++) { if (i >= 0 && i < w) { sum += data[(y * w + i) * 4 + c]; count++; } }
      for (x = 0; x < w; x++) {
        tmp[y * w + x] = sum / count;
        var outIdx = x - r, inIdx = x + r + 1;
        if (outIdx >= 0) { sum -= data[(y * w + outIdx) * 4 + c]; count--; }
        if (inIdx < w) { sum += data[(y * w + inIdx) * 4 + c]; count++; }
      }
    }
    for (x = 0; x < w; x++) {
      sum = 0; count = 0;
      for (i = -r; i <= r; i++) { if (i >= 0 && i < h) { sum += tmp[i * w + x]; count++; } }
      for (y = 0; y < h; y++) {
        data[(y * w + x) * 4 + c] = sum / count;
        var oy = y - r, iy = y + r + 1;
        if (oy >= 0) { sum -= tmp[oy * w + x]; count--; }
        if (iy < h) { sum += tmp[iy * w + x]; count++; }
      }
    }
  }

  function applyAdjustment(kind, d, W, H, p) {
    var i, x, y, idx;
    if (kind === 'hsb') {
      var dh = p.h || 0, ds = p.s || 0, db = p.v || 0;
      for (i = 0; i < d.length; i += 4) {
        if (!d[i + 3]) continue;
        var hsv = rgbToHsv(d[i], d[i + 1], d[i + 2]);
        var h2 = ((hsv[0] + dh) % 1 + 1) % 1;
        var s2 = clamp(hsv[1] * (1 + ds), 0, 1);
        var v2 = clamp(hsv[2] * (1 + db), 0, 1);
        var rgb = hsvToRgb(h2, s2, v2);
        d[i] = rgb[0]; d[i + 1] = rgb[1]; d[i + 2] = rgb[2];
      }
    } else if (kind === 'balance') {
      var cr = (p.r || 0) * 110, cg = (p.g || 0) * 110, cb = (p.b || 0) * 110;
      for (i = 0; i < d.length; i += 4) {
        d[i] = d[i] + cr; d[i + 1] = d[i + 1] + cg; d[i + 2] = d[i + 2] + cb;
      }
    } else if (kind === 'blur') {
      var rad = Math.max(0, Math.round((p.amount || 0) * 26));
      if (rad > 0) {
        for (var c = 0; c < 4; c++) { boxBlurChannel(d, W, H, rad, c); }
        for (var c2 = 0; c2 < 4; c2++) { boxBlurChannel(d, W, H, Math.max(1, Math.round(rad / 2)), c2); }
      }
    } else if (kind === 'noise') {
      var amt = (p.amount || 0) * 110;
      for (i = 0; i < d.length; i += 4) {
        if (!d[i + 3]) continue;
        var n = (Math.random() * 2 - 1) * amt;
        d[i] = d[i] + n; d[i + 1] = d[i + 1] + n; d[i + 2] = d[i + 2] + n;
      }
    } else if (kind === 'sharpen') {
      var a = (p.amount || 0) * 1.6;
      if (a > 0.01) {
        var src = new Uint8ClampedArray(d);
        for (y = 1; y < H - 1; y++) {
          for (x = 1; x < W - 1; x++) {
            idx = (y * W + x) * 4;
            if (!src[idx + 3]) continue;
            for (var ch = 0; ch < 3; ch++) {
              var v = src[idx + ch] * (1 + 4 * a)
                - a * (src[(idx - 4) + ch] + src[(idx + 4) + ch] + src[(idx - W * 4) + ch] + src[(idx + W * 4) + ch]);
              d[idx + ch] = v;
            }
          }
        }
      }
    } else if (kind === 'bloom') {
      var strength = (p.amount || 0);
      if (strength > 0.01) {
        var bright = new Uint8ClampedArray(d.length);
        for (i = 0; i < d.length; i += 4) {
          var lum = 0.3 * d[i] + 0.59 * d[i + 1] + 0.11 * d[i + 2];
          var k = clamp((lum - 130) / 125 + strength * 0.4, 0, 1);
          if (k > 0) {
            bright[i] = d[i] * k; bright[i + 1] = d[i + 1] * k; bright[i + 2] = d[i + 2] * k; bright[i + 3] = d[i + 3];
          }
        }
        var rad2 = Math.max(2, Math.round(strength * 20));
        for (var cc = 0; cc < 4; cc++) { boxBlurChannel(bright, W, H, rad2, cc); boxBlurChannel(bright, W, H, Math.max(1, Math.round(rad2 / 2)), cc); }
        for (i = 0; i < d.length; i += 4) {
          d[i] = 255 - ((255 - d[i]) * (255 - bright[i]) / 255);
          d[i + 1] = 255 - ((255 - d[i + 1]) * (255 - bright[i + 1]) / 255);
          d[i + 2] = 255 - ((255 - d[i + 2]) * (255 - bright[i + 2]) / 255);
        }
      }
    } else if (kind === 'halftone') {
      var cell = Math.max(3, Math.round(3 + (p.amount || 0) * 13));
      for (var by = 0; by < H; by += cell) {
        for (var bx = 0; bx < W; bx += cell) {
          var rsum = 0, gsum = 0, bsum = 0, asum = 0, cnt = 0;
          for (y = by; y < Math.min(H, by + cell); y++) {
            for (x = bx; x < Math.min(W, bx + cell); x++) {
              idx = (y * W + x) * 4;
              rsum += d[idx]; gsum += d[idx + 1]; bsum += d[idx + 2]; asum += d[idx + 3]; cnt++;
            }
          }
          if (!cnt) continue;
          var ar = rsum / cnt, ag = gsum / cnt, ab = bsum / cnt, aa = asum / cnt;
          var lum2 = (0.3 * ar + 0.59 * ag + 0.11 * ab) / 255;
          var cx = bx + (cell - 1) / 2, cy = by + (cell - 1) / 2;
          var rad3 = Math.sqrt(lum2) * cell * 0.62;
          for (y = by; y < Math.min(H, by + cell); y++) {
            for (x = bx; x < Math.min(W, bx + cell); x++) {
              idx = (y * W + x) * 4;
              var dd = Math.sqrt((x - cx) * (x - cx) + (y - cy) * (y - cy));
              if (dd <= rad3) { d[idx] = Math.min(255, ar + 90); d[idx + 1] = Math.min(255, ag + 90); d[idx + 2] = Math.min(255, ab + 90); }
              else { d[idx] = ar * 0.25; d[idx + 1] = ag * 0.25; d[idx + 2] = ab * 0.25; }
              d[idx + 3] = aa;
            }
          }
        }
      }
    } else if (kind === 'chroma') {
      var off = Math.round((p.amount || 0) * 22);
      if (off > 0) {
        var src2 = new Uint8ClampedArray(d);
        for (y = 0; y < H; y++) {
          for (x = 0; x < W; x++) {
            idx = (y * W + x) * 4;
            var xr = clamp(x + off, 0, W - 1), xb = clamp(x - off, 0, W - 1);
            d[idx] = src2[(y * W + xr) * 4];
            d[idx + 2] = src2[(y * W + xb) * 4 + 2];
          }
        }
      }
    }
  }

  // ---------------------------------------------------------------- export
  P.flatten = function () {
    if (this.stroke) this._endStroke();
    this.renderComp();
    return this.comp;
  };

  P.exportDataURL = function (type, quality) {
    var c = this.flatten();
    if (type === 'jpeg') {
      var t = makeCanvas(this.docW, this.docH), g = t.getContext('2d');
      g.fillStyle = this.bgColor; g.fillRect(0, 0, this.docW, this.docH);
      g.drawImage(c, 0, 0);
      return t.toDataURL('image/jpeg', quality || 0.92);
    }
    return c.toDataURL('image/png');
  };

  window.PCEngine = PCEngine;
  window.PC_TOTP = null;
})();
