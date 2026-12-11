// Node shim: small immediate-mode 2D canvas with an affine transform, backed by an RGBA buffer.
// Not pixel-perfect vs browser canvas, but good enough to verify composition/visuals.

type C = { w: number; h: number; data: Uint8Array };

export function hexToRgb(c: any): [number, number, number, number] {
  if (typeof c !== 'string') return [40, 60, 90, 255];
  if (c.startsWith('#')) {
    const h = c.slice(1);
    if (h.length === 3) return [parseInt(h[0] + h[0], 16), parseInt(h[1] + h[1], 16), parseInt(h[2] + h[2], 16), 255];
    if (h.length === 8) return [parseInt(h.slice(0, 2), 16), parseInt(h.slice(2, 4), 16), parseInt(h.slice(4, 6), 16), parseInt(h.slice(6, 8), 16)];
    return [parseInt(h.slice(0, 2), 16), parseInt(h.slice(2, 4), 16), parseInt(h.slice(4, 6), 16), 255];
  }
  const m = c.match(/rgba?\(([^)]+)\)/);
  if (m) {
    const p = m[1].split(',').map((v) => parseFloat(v));
    return [p[0], p[1], p[2], p.length > 3 ? p[3] * 255 : 255];
  }
  return [255, 0, 255, 255];
}

export class FakeCtx {
  canvas: any;
  private buf: C;
  private stack: any[] = [];
  fillStyle: any = '#000';
  strokeStyle: any = '#000';
  lineWidth = 1;
  globalAlpha = 1;
  globalCompositeOperation = 'source-over';
  font = '';
  textAlign = 'left';
  imageSmoothingEnabled = true;
  a = 1; b = 0; c = 0; d = 1; e = 0; f = 0;
  private path: number[][] = [];
  private cursor = { x: 0, y: 0 };

  constructor(canvas: any) {
    this.canvas = canvas;
    this.buf = { w: canvas.width, h: canvas.height, data: new Uint8Array(canvas.width * canvas.height * 4) };
  }
  get width() { return this.buf.w; }
  get height() { return this.buf.h; }
  _pixels() { return this.buf; }

  save() {
    this.stack.push({ ...this.pick() });
  }
  restore() {
    const s = this.stack.pop();
    if (s) Object.assign(this, s);
  }
  private pick() {
    return {
      fillStyle: this.fillStyle, strokeStyle: this.strokeStyle, lineWidth: this.lineWidth,
      globalAlpha: this.globalAlpha, a: this.a, b: this.b, c: this.c, d: this.d, e: this.e, f: this.f,
    };
  }
  setTransform(a: number, b: number, c: number, d: number, e: number, f: number) {
    this.a = a; this.b = b; this.c = c; this.d = d; this.e = e; this.f = f;
  }
  translate(x: number, y: number) {
    this.e += x * this.a + y * this.c;
    this.f += x * this.b + y * this.d;
  }
  scale(x: number, y: number) {
    this.a *= x; this.b *= x; this.c *= y; this.d *= y;
  }
  rotate(r: number) {
    const cos = Math.cos(r), sin = Math.sin(r);
    const { a, b, c, d } = this;
    this.a = a * cos + c * sin;
    this.b = b * cos + d * sin;
    this.c = c * cos - a * sin;
    this.d = d * cos - b * sin;
  }
  private tp(x: number, y: number) {
    return [x * this.a + y * this.c + this.e, x * this.b + y * this.d + this.f];
  }
  private scaleAmt() {
    return Math.max(0.0001, Math.sqrt(Math.abs(this.a * this.d - this.b * this.c)));
  }
  createLinearGradient(x0: number, y0: number, x1: number, y1: number) {
    const g: any = { __grad: true, stops: [] as any[], x0, y0, x1, y1 };
    g.addColorStop = (t: number, col: string) => g.stops.push([t, col]);
    return g;
  }
  createRadialGradient(x0: number, y0: number, r0: number, x1: number, y1: number, r1: number) {
    const g: any = { __grad: true, rad: true, stops: [] as any[], x0, y0, r0, x1, y1, r1 };
    g.addColorStop = (t: number, col: string) => g.stops.push([t, col]);
    return g;
  }
  measureText(t: string) { return { width: t.length * 4 }; }
  setLineDash() {}
  fillText() {}
  private resolve(style: any): [number, number, number, number] {
    if (style && style.__grad) {
      const cs = style.stops.map((s: any) => hexToRgb(s[1]));
      if (!cs.length) return [40, 60, 90, 255];
      const avg = cs.reduce((acc: number[], col: number[]) => [acc[0] + col[0], acc[1] + col[1], acc[2] + col[2], acc[3] + col[3]], [0, 0, 0, 0]);
      const n = cs.length;
      return [avg[0] / n, avg[1] / n, avg[2] / n, avg[3] / n];
    }
    return hexToRgb(style);
  }
  private blend(px: number, py: number, col: [number, number, number, number], alphaMul = 1) {
    if (px < 0 || py < 0 || px >= this.buf.w || py >= this.buf.h) return;
    const alpha = (col[3] / 255) * this.globalAlpha * alphaMul;
    if (alpha <= 0.002) return;
    const di = (py * this.buf.w + px) * 4;
    const d = this.buf.data;
    if (this.globalCompositeOperation === 'lighter') {
      d[di] = Math.min(255, d[di] + col[0] * alpha);
      d[di + 1] = Math.min(255, d[di + 1] + col[1] * alpha);
      d[di + 2] = Math.min(255, d[di + 2] + col[2] * alpha);
    } else {
      d[di] = d[di] * (1 - alpha) + col[0] * alpha;
      d[di + 1] = d[di + 1] * (1 - alpha) + col[1] * alpha;
      d[di + 2] = d[di + 2] * (1 - alpha) + col[2] * alpha;
    }
    d[di + 3] = 255;
  }
  fillRect(x: number, y: number, w: number, h: number) {
    const col = this.resolve(this.fillStyle);
    const p0 = this.tp(x, y);
    const p1 = this.tp(x + w, y + h);
    const x0 = Math.round(Math.min(p0[0], p1[0]));
    const x1 = Math.round(Math.max(p0[0], p1[0]));
    const y0 = Math.round(Math.min(p0[1], p1[1]));
    const y1 = Math.round(Math.max(p0[1], p1[1]));
    for (let py = y0; py < Math.max(y0 + 1, y1); py++) {
      for (let px = x0; px < Math.max(x0 + 1, x1); px++) this.blend(px, py, col);
    }
  }
  clearRect(x: number, y: number, w: number, h: number) {
    const p0 = this.tp(x, y);
    const p1 = this.tp(x + w, y + h);
    for (let py = Math.round(p0[1]); py < Math.round(p1[1]); py++)
      for (let px = Math.round(p0[0]); px < Math.round(p1[0]); px++) {
        if (px < 0 || py < 0 || px >= this.buf.w || py >= this.buf.h) continue;
        const di = (py * this.buf.w + px) * 4;
        this.buf.data[di] = this.buf.data[di + 1] = this.buf.data[di + 2] = this.buf.data[di + 3] = 0;
      }
  }
  beginPath() { this.path = []; this.cursor = { x: 0, y: 0 }; this.subpaths = []; }
  moveTo(x: number, y: number) { this.cursor = { x, y }; }
  lineTo(x: number, y: number) {
    this.path.push([this.cursor.x, this.cursor.y, x, y]);
    this.cursor = { x, y };
  }
  private subpaths: number[][][] = [];
  quadraticCurveTo(cx: number, cy: number, x: number, y: number) {
    const p0 = this.cursor;
    for (let i = 1; i <= 8; i++) {
      const t = i / 8;
      const mt = 1 - t;
      const px = mt * mt * p0.x + 2 * mt * t * cx + t * t * x;
      const py = mt * mt * p0.y + 2 * mt * t * cy + t * t * y;
      this.path.push([this.cursor.x, this.cursor.y, px, py]);
      this.cursor = { x: px, y: py };
    }
  }
  arc(x: number, y: number, r: number, a0: number, a1: number) { this.ellipse(x, y, r, r, 0, a0, a1); }
  ellipse(cx: number, cy: number, rx: number, ry: number, rot: number, a0: number, a1: number) {
    if (this.path.length === 0) {
      // start a closed shape: fill() will use the ellipse directly
      this.ellipseShapes.push({ cx, cy, rx, ry, rot });
      return;
    }
    const steps = 14;
    for (let i = 0; i <= steps; i++) {
      const ang = a0 + ((a1 - a0) * i) / steps;
      const ex = Math.cos(ang) * rx;
      const ey = Math.sin(ang) * ry;
      const px = cx + ex * Math.cos(rot) - ey * Math.sin(rot);
      const py = cy + ex * Math.sin(rot) + ey * Math.cos(rot);
      this.path.push([this.cursor.x, this.cursor.y, px, py]);
      this.cursor = { x: px, y: py };
    }
  }
  private ellipseShapes: any[] = [];
  closePath() {
    if (this.path.length) {
      this.subpaths.push([...this.path]);
      this.path = [];
    }
  }
  stroke() {
    const col = this.resolve(this.strokeStyle);
    if (this.subpaths.length) {
      this.path = this.subpaths.reduce((acc, sp) => acc.concat(sp), this.path);
      this.subpaths = [];
    }
    const lw = Math.max(1, Math.round(this.lineWidth * this.scaleAmt()));
    for (const [x0, y0, x1, y1] of this.path) {
      const p0 = this.tp(x0, y0);
      const p1 = this.tp(x1, y1);
      const steps = Math.max(2, Math.ceil(Math.hypot(p1[0] - p0[0], p1[1] - p0[1]) * 1.5));
      for (let i = 0; i <= steps; i++) {
        const px = p0[0] + ((p1[0] - p0[0]) * i) / steps;
        const py = p0[1] + ((p1[1] - p0[1]) * i) / steps;
        for (let dy = -((lw / 2) | 0); dy <= ((lw / 2) | 0); dy++)
          for (let dx = -((lw / 2) | 0); dx <= ((lw / 2) | 0); dx++)
            this.blend(Math.round(px) + dx, Math.round(py) + dy, col);
      }
    }
    this.path = [];
  }
  strokeRect(x: number, y: number, w: number, h: number) {
    const lw = Math.max(1, Math.round(this.lineWidth * this.scaleAmt()));
    const prev = this.lineWidth;
    this.lineWidth = lw;
    this.fillRect(x, y, w, lw);
    this.fillRect(x, y + h - lw, w, lw);
    this.fillRect(x, y, lw, h);
    this.fillRect(x + w - lw, y, lw, h);
    this.lineWidth = prev;
  }
  fill() {
    const col = this.resolve(this.fillStyle);
    for (const s of this.ellipseShapes) {
      const steps = 18;
      const pts: number[][] = [];
      for (let i = 0; i < steps; i++) {
        const ang = (i / steps) * Math.PI * 2;
        const ex = Math.cos(ang) * s.rx;
        const ey = Math.sin(ang) * s.ry;
        const px = s.cx + ex * Math.cos(s.rot) - ey * Math.sin(s.rot);
        const py = s.cy + ex * Math.sin(s.rot) + ey * Math.cos(s.rot);
        pts.push(this.tp(px, py));
      }
      this.fillPoly(pts, col);
    }
    this.ellipseShapes = [];
    if (this.path.length) {
      const pts: number[][] = [];
      for (const [x0, y0, x1, y1] of this.path) {
        pts.push(this.tp(x0, y0));
        pts.push(this.tp(x1, y1));
      }
      this.fillPoly(pts, col);
    }
    for (const sub of this.subpaths) {
      const pts: number[][] = [];
      for (const [x0, y0, x1, y1] of sub) {
        pts.push(this.tp(x0, y0));
        pts.push(this.tp(x1, y1));
      }
      this.fillPoly(pts, col);
    }
    this.subpaths = [];
    this.path = [];
  }
  private fillPoly(pts: number[][], col: [number, number, number, number]) {
    if (pts.length < 3) return;
    let minY = Infinity, maxY = -Infinity;
    for (const p of pts) {
      minY = Math.min(minY, p[1]);
      maxY = Math.max(maxY, p[1]);
    }
    for (let y = Math.floor(minY); y <= Math.ceil(maxY); y++) {
      const xs: number[] = [];
      for (let i = 0; i < pts.length; i++) {
        const p1 = pts[i];
        const p2 = pts[(i + 1) % pts.length];
        if ((p1[1] <= y && p2[1] > y) || (p2[1] <= y && p1[1] > y)) {
          xs.push(p1[0] + ((y - p1[1]) / (p2[1] - p1[1])) * (p2[0] - p1[0]));
        }
      }
      xs.sort((a, b) => a - b);
      for (let i = 0; i + 1 < xs.length; i += 2) {
        for (let x = Math.round(xs[i]); x <= Math.round(xs[i + 1]); x++) this.blend(x, y, col);
      }
    }
  }
  drawImage(img: any, dx: number, dy: number, w?: number, h?: number) {
    const src: C | null = img && img.__ctx ? img.__ctx._pixels() : img && img.__pixels ? img.__pixels() : null;
    if (!src) return;
    const zx = Math.hypot(this.a, this.b);
    const zy = Math.hypot(this.c, this.d);
    const o = this.tp(dx, dy);
    const srcW = w != null ? w : src.w;
    const srcH = h != null ? h : src.h;
    const dw = Math.round(srcW * zx);
    const dh = Math.round(srcH * zy);
    const zsx = dw / src.w;
    const zsy = dh / src.h;
    for (let y = 0; y < dh; y++) {
      const sy = Math.min(src.h - 1, Math.floor(y / zsy));
      for (let x = 0; x < dw; x++) {
        const sx = Math.min(src.w - 1, Math.floor(x / zsx));
        const si = (sy * src.w + sx) * 4;
        if (src.data[si + 3] === 0) continue;
        const px = Math.round(o[0]) + x;
        const py = Math.round(o[1]) + y;
        if (px < 0 || py < 0 || px >= this.buf.w || py >= this.buf.h) continue;
        const di = (py * this.buf.w + px) * 4;
        this.buf.data[di] = src.data[si];
        this.buf.data[di + 1] = src.data[si + 1];
        this.buf.data[di + 2] = src.data[si + 2];
        this.buf.data[di + 3] = 255;
      }
    }
  }
}

export function fakeDocument() {
  return {
    createElement(tag: string) {
      if (tag !== 'canvas') return {};
      const c: any = { width: 300, height: 150, style: {} };
      c.getContext = () => (c.__ctx ??= new FakeCtx(c));
      return c;
    },
    querySelector: () => null,
    getElementById: () => null,
  };
}

export function writePPM(path: string, data: Uint8Array, w: number, h: number) {
  const fs = require('fs');
  const header = Buffer.from(`P6\n${w} ${h}\n255\n`);
  const rgb = Buffer.alloc(w * h * 3);
  for (let i = 0; i < w * h; i++) {
    rgb[i * 3] = data[i * 4];
    rgb[i * 3 + 1] = data[i * 4 + 1];
    rgb[i * 3 + 2] = data[i * 4 + 2];
  }
  fs.writeFileSync(path, Buffer.concat([header, rgb]));
}
