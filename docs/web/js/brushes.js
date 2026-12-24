// Brush library: the app's eleven sets, each with its brushes. Textures come from the project's
// stock tips (converted to small alpha masks in tips/), the rest are drawn procedurally.
window.PC_BRUSH_CATS = [
  { id: 'sketch',  name: '素描',   icon: 'M3 17 L14 6 L17 9 L6 20 Z M12 8 L15 11' },
  { id: 'inking',  name: '勾线',   icon: 'M4 20 L8 16 M9 15 L17 7 L19 9 L11 17 Z' },
  { id: 'drawing', name: '绘图',   icon: 'M4 19 C8 8 12 8 16 19 M7 12 C10 7 13 7 17 11' },
  { id: 'paint',   name: '绘画',   icon: 'M5 19 L12 5 L19 19 Z M9 14 L15 14' },
  { id: 'water',   name: '水彩',   icon: 'M10 3 C6 9 4 12 4 15 A6 6 0 0 0 16 15 C16 12 14 9 10 3 Z' },
  { id: 'calli',   name: '书法',   icon: 'M5 20 L14 4 L18 6 L10 21 Z M7 13 L20 17' },
  { id: 'air',     name: '喷枪',   icon: 'M12 4 L12 20 M6 9 L18 9 M4 14 L20 14 M8 19 L16 19' },
  { id: 'spray',   name: '喷漆',   icon: 'M12 8 L17 4 L20 7 L15 11 Z M6 20 L6 13 L10 13 L10 20 M5 11 L11 11' },
  { id: 'char',    name: '炭笔',   icon: 'M5 19 L15 5 L19 8 L9 22 Z M10 9 L14 12' },
  { id: 'tex',     name: '纹理',   icon: 'M4 4 H10 V10 H4 Z M14 4 H20 V10 H14 Z M4 14 H10 V20 H4 Z M14 14 H20 V20 H14 Z' },
  { id: 'abs',     name: '抽象',   icon: 'M12 3 L15 9 L21 12 L15 15 L12 21 L9 15 L3 12 L9 9 Z' }
];

function B(name, cat, tip, o) {
  return {
    name: name, cat: cat, tip: tip,
    softness: (o && o.softness != null) ? o.softness : 0.18,
    spacing: (o && o.spacing != null) ? o.spacing : 0.08,
    flow: (o && o.flow != null) ? o.flow : 0.5,
    opacity: (o && o.opacity != null) ? o.opacity : 1,
    sizeScale: (o && o.sizeScale != null) ? o.sizeScale : 1,
    taper: (o && o.taper != null) ? o.taper : 0.15,
    smooth: (o && o.smooth != null) ? o.smooth : 0.45,
    scatter: (o && o.scatter != null) ? o.scatter : 0,
    pressureSize: true,
    pressureFlow: (o && o.pressureFlow != null) ? o.pressureFlow : false,
    speed: (o && o.speed != null) ? o.speed : 0.18
  };
}

window.PC_BRUSHES = [
  // 素描
  B('软铅笔', 'sketch', 'grain', { softness: 0.3, spacing: 0.12, flow: 0.34, sizeScale: 0.55, taper: 0.5, smooth: 0.5, pressureFlow: true }),
  B('硬铅笔', 'sketch', 'paper', { spacing: 0.09, flow: 0.46, sizeScale: 0.42, taper: 0.4, smooth: 0.5, pressureFlow: true }),
  B('2B 铅笔', 'sketch', 'grain', { spacing: 0.1, flow: 0.42, sizeScale: 0.68, taper: 0.35, smooth: 0.45 }),
  B('炭笔', 'sketch', 'charcoal', { spacing: 0.12, flow: 0.4, sizeScale: 0.85, taper: 0.3 }),
  B('纸笔', 'sketch', 'round', { softness: 0.55, spacing: 0.07, flow: 0.28, sizeScale: 1.25, taper: 0.2 }),

  // 勾线
  B('针管笔', 'inking', 'round', { softness: 0.04, spacing: 0.06, flow: 0.92, sizeScale: 0.5, taper: 0.1, smooth: 0.5, speed: 0.3 }),
  B('勾线笔', 'inking', 'round', { softness: 0.05, spacing: 0.055, flow: 0.86, sizeScale: 0.72, taper: 0.5, smooth: 0.55, speed: 0.34 }),
  B('墨水笔', 'inking', 'round', { softness: 0.04, spacing: 0.05, flow: 1, sizeScale: 0.85, taper: 0.35, smooth: 0.58, speed: 0.3 }),
  B('马克笔', 'inking', 'flat', { spacing: 0.055, flow: 0.72, sizeScale: 1.15, taper: 0.15, smooth: 0.4 }),
  B('书法钢笔', 'inking', 'flat', { spacing: 0.05, flow: 0.82, sizeScale: 1.3, taper: 0.3, smooth: 0.48 }),

  // 绘图
  B('圆头笔', 'drawing', 'round', { softness: 0.1, spacing: 0.07, flow: 0.82, sizeScale: 1, taper: 0.1 }),
  B('平头笔', 'drawing', 'flat', { spacing: 0.06, flow: 0.7, sizeScale: 1.25, taper: 0.12 }),
  B('粉彩', 'drawing', 'pastel', { spacing: 0.1, flow: 0.44, sizeScale: 0.95, taper: 0.2 }),
  B('硬粉笔', 'drawing', 'paper', { spacing: 0.1, flow: 0.5, sizeScale: 1.15, taper: 0.15 }),
  B('细线笔', 'drawing', 'round', { softness: 0.03, spacing: 0.06, flow: 0.9, sizeScale: 0.45, taper: 0.2, smooth: 0.55 }),

  // 绘画
  B('圆头画笔', 'paint', 'round', { softness: 0.22, spacing: 0.08, flow: 0.5, sizeScale: 1.1, taper: 0.15, smooth: 0.5 }),
  B('平头画笔', 'paint', 'flat', { spacing: 0.07, flow: 0.5, sizeScale: 1.4, taper: 0.12 }),
  B('鬃毛画笔', 'paint', 'rough', { spacing: 0.08, flow: 0.45, sizeScale: 1.25, taper: 0.1 }),
  B('干刷', 'paint', 'grain', { spacing: 0.1, flow: 0.4, sizeScale: 1.35, taper: 0.15, smooth: 0.4 }),
  B('水粉', 'paint', 'round', { softness: 0.12, spacing: 0.07, flow: 0.65, sizeScale: 1.3, taper: 0.1, opacity: 0.95 }),
  B('油画', 'paint', 'rough', { spacing: 0.07, flow: 0.55, sizeScale: 1.55, taper: 0.08 }),
  B('调色刀', 'paint', 'flat', { spacing: 0.05, flow: 0.82, sizeScale: 1.65, taper: 0.05, smooth: 0.3 }),

  // 水彩
  B('水彩晕染', 'water', 'water', { spacing: 0.12, flow: 0.22, sizeScale: 1.6, taper: 0.1, opacity: 0.85, smooth: 0.5 }),
  B('湿边水彩', 'water', 'water', { spacing: 0.1, flow: 0.28, sizeScale: 1.1, taper: 0.15, opacity: 0.9 }),
  B('水彩笔', 'water', 'round', { softness: 0.6, spacing: 0.08, flow: 0.2, sizeScale: 1.45, taper: 0.12, opacity: 0.85, smooth: 0.5 }),
  B('晕开', 'water', 'blotch', { spacing: 0.15, flow: 0.18, sizeScale: 2, taper: 0.05, scatter: 0.2, opacity: 0.8 }),

  // 书法
  B('毛笔', 'calli', 'round', { softness: 0.2, spacing: 0.05, flow: 0.68, sizeScale: 1.25, taper: 0.6, smooth: 0.55, speed: 0.25 }),
  B('书法笔', 'calli', 'flat', { spacing: 0.04, flow: 0.75, sizeScale: 1.35, taper: 0.35, smooth: 0.5 }),
  B('宽头笔', 'calli', 'flat', { spacing: 0.045, flow: 0.7, sizeScale: 2, taper: 0.25, smooth: 0.5 }),
  B('枯笔', 'calli', 'ink', { spacing: 0.08, flow: 0.34, sizeScale: 1.2, taper: 0.5, pressureFlow: true }),

  // 喷枪
  B('柔边喷枪', 'air', 'round', { softness: 1, spacing: 0.05, flow: 0.055, sizeScale: 1.8, taper: 0, opacity: 0.92, smooth: 0.4, speed: 0.05 }),
  B('硬边喷枪', 'air', 'round', { softness: 0.45, spacing: 0.05, flow: 0.11, sizeScale: 1.2, taper: 0, opacity: 0.95, speed: 0.05 }),
  B('细节喷枪', 'air', 'round', { softness: 0.8, spacing: 0.05, flow: 0.11, sizeScale: 0.6, taper: 0, opacity: 0.95, speed: 0.05 }),

  // 喷漆
  B('喷漆', 'spray', 'spray', { spacing: 0.18, flow: 0.32, sizeScale: 1.6, taper: 0.05, scatter: 0.35, smooth: 0.35, speed: 0.05 }),
  B('细喷漆', 'spray', 'spray2', { spacing: 0.16, flow: 0.38, sizeScale: 1.2, taper: 0.05, scatter: 0.2, smooth: 0.35, speed: 0.05 }),
  B('飞溅', 'spray', 'spray', { spacing: 0.3, flow: 0.5, sizeScale: 1.4, taper: 0.02, scatter: 1.1, smooth: 0.3, speed: 0.05 }),

  // 炭笔
  B('木炭', 'char', 'charcoal', { spacing: 0.1, flow: 0.44, sizeScale: 1.1, taper: 0.25 }),
  B('软炭', 'char', 'charcoal', { spacing: 0.08, flow: 0.3, sizeScale: 1.65, taper: 0.2, pressureFlow: true }),
  B('炭条', 'char', 'charcoal', { spacing: 0.06, flow: 0.8, sizeScale: 0.9, taper: 0.1 }),

  // 纹理
  B('画布纹理', 'tex', 'canvas', { spacing: 0.09, flow: 0.5, sizeScale: 1.55, taper: 0.15 }),
  B('颗粒', 'tex', 'grain', { spacing: 0.1, flow: 0.48, sizeScale: 1.35, taper: 0.1 }),
  B('斑驳', 'tex', 'blotch', { spacing: 0.12, flow: 0.34, sizeScale: 1.85, taper: 0.1 }),
  B('纸纹', 'tex', 'paper', { spacing: 0.1, flow: 0.5, sizeScale: 1.45, taper: 0.12 }),

  // 抽象
  B('光斑', 'abs', 'blotch', { spacing: 0.2, flow: 0.28, sizeScale: 1.65, taper: 0.02, scatter: 0.55, smooth: 0.3 }),
  B('网点', 'abs', 'spray', { spacing: 0.22, flow: 0.4, sizeScale: 1, taper: 0.02, scatter: 0.6, smooth: 0.3 }),
  B('涂抹', 'abs', 'rough', { spacing: 0.06, flow: 0.55, sizeScale: 1.5, taper: 0.1 }),
  B('网格', 'abs', 'canvas', { spacing: 0.12, flow: 0.45, sizeScale: 1.25, taper: 0.08, scatter: 0.2 })
];

(function () {
  for (var i = 0; i < window.PC_BRUSHES.length; i++) {
    window.PC_BRUSHES[i].id = 'b' + i;
  }
})();
