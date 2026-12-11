import { Ant } from './entities';
import { MAP_H, MAP_W, T, TILE, World } from './world';
import { TAU, clamp, hash2, lerp, lerpAngle } from './util';
import type { Sim } from './sim';

export interface Camera {
  x: number;
  y: number;
  zoom: number;
  targetZoom: number;
}

const CH = 16; // chunk size in tiles
const CHAMBER_ICON: Record<string, string> = { queen: '👑', nursery: '🥚', storage: '🌰', fungus: '🍄', barracks: '⚔', graveyard: '🪦', vent: '💨' };
const CHPX = CH * TILE;

const SOIL_COLORS: Record<number, [string, string, string]> = {
  [T.GRASS]: ['#4a7c3f', '#457438', '#6ba04d'],
  [T.SOIL]: ['#6b4a32', '#64452e', '#725037'],
  [T.LOAM]: ['#7a5538', '#734f33', '#815b3d'],
  [T.CLAY]: ['#8a6a52', '#83634c', '#91715a'],
  [T.SAND]: ['#b9a172', '#b19a6c', '#c1a97a'],
  [T.STONE]: ['#5f6068', '#585960', '#6a6b73'],
  [T.ROOT]: ['#4a3520', '#42301d', '#533b25'],
  [T.MOSS]: ['#3f6b3a', '#3a6335', '#4d7f46'],
};

export class Renderer {
  canvas: HTMLCanvasElement;
  ctx: CanvasRenderingContext2D;
  world: World;
  cam: Camera;
  chunks = new Map<string, HTMLCanvasElement>();
  dpr = 1;
  w = 0;
  h = 0;
  time = 0;
  /** interpolation factor between the previous and the current sim step */
  alpha = 1;
  /** tile hover for brush */
  hover = { x: 0, y: 0, inside: false };
  showPheromones = true;
  showDigOrder = true;
  showAir = false;
  labels = true;

  constructor(canvas: HTMLCanvasElement, world: World, cam: Camera) {
    if (typeof document === 'undefined') {
      const c = canvas as any;
      this.canvas = canvas;
      this.world = world;
      this.cam = cam;
      this.ctx = c.getContext('2d') as CanvasRenderingContext2D;
      this.w = c.width;
      this.h = c.height;
      return;
    }
    this.canvas = canvas;
    this.world = world;
    this.cam = cam;
    const ctx = canvas.getContext('2d', { alpha: false });
    if (!ctx) throw new Error('no 2d context');
    this.ctx = ctx;
    this.resize();
  }

  resize() {
    const dpr = Math.min(2, window.devicePixelRatio || 1);
    this.dpr = dpr;
    const r = this.canvas.getBoundingClientRect();
    this.w = Math.max(1, Math.floor(r.width));
    this.h = Math.max(1, Math.floor(r.height));
    this.canvas.width = Math.floor(this.w * dpr);
    this.canvas.height = Math.floor(this.h * dpr);
  }

  worldToScreen(wx: number, wy: number) {
    return {
      x: (wx - this.cam.x) * this.cam.zoom + this.w / 2,
      y: (wy - this.cam.y) * this.cam.zoom + this.h / 2,
    };
  }

  screenToWorld(sx: number, sy: number) {
    return {
      x: (sx - this.w / 2) / this.cam.zoom + this.cam.x,
      y: (sy - this.h / 2) / this.cam.zoom + this.cam.y,
    };
  }

  clampCam() {
    const halfW = this.w / 2 / this.cam.zoom;
    const halfH = this.h / 2 / this.cam.zoom;
    const maxX = MAP_W * TILE;
    const maxY = MAP_H * TILE;
    this.cam.x = clamp(this.cam.x, halfW * 0.2, maxX - halfW * 0.2);
    this.cam.y = clamp(this.cam.y, 0, maxY - halfH * 0.2);
  }

  getChunk(cx: number, cy: number): HTMLCanvasElement {
    const key = cx + ',' + cy;
    const existing = this.chunks.get(key);
    if (existing) return existing;
    const c = document.createElement('canvas');
    c.width = CHPX;
    c.height = CHPX;
    const g = c.getContext('2d')!;
    this.paintChunk(g, cx, cy);
    this.chunks.set(key, c);
    return c;
  }

  invalidateDirty() {
    if (!this.world.dirty.size) return;
    for (const k of this.world.dirty) this.chunks.delete(k);
    this.world.dirty.clear();
  }

  paintChunk(g: CanvasRenderingContext2D, cx: number, cy: number) {
    const px = TILE;
    g.clearRect(0, 0, CHPX, CHPX);
    for (let ty = cy * CH; ty < (cy + 1) * CH; ty++) {
      for (let tx = cx * CH; tx < (cx + 1) * CH; tx++) {
        const t = this.world.get(tx, ty);
        const lx = (tx - cx * CH) * px;
        const ly = (ty - cy * CH) * px;
        if (t === T.SKY) continue; // sky is drawn in screen space (gradient + parallax)
        if (t === T.AIR) {
          // cavity: dark, cool light spilling in from above, soft shadow on the floor
          g.fillStyle = '#0b0906';
          g.fillRect(lx, ly, px, px);
          const up = this.world.get(tx, ty - 1);
          const down = this.world.get(tx, ty + 1);
          const gr = g.createLinearGradient(lx, ly, lx, ly + px);
          const lit = up === T.SKY || up === T.AIR || up === T.GRASS;
          gr.addColorStop(0, lit ? 'rgba(110,150,200,0.14)' : 'rgba(0,0,0,0)');
          gr.addColorStop(1, 'rgba(0,0,0,0)');
          g.fillStyle = gr;
          g.fillRect(lx, ly, px, px);
          if (down !== T.AIR && down !== T.SKY) {
            const fg = g.createLinearGradient(lx, ly + px, lx, ly + px - 5);
            fg.addColorStop(0, 'rgba(0,0,0,0.75)');
            fg.addColorStop(1, 'rgba(0,0,0,0)');
            g.fillStyle = fg;
            g.fillRect(lx, ly, px, px);
          }
          continue;
        }
        const cols = SOIL_COLORS[t] ?? ['#6b4a32', '#5a3e29', '#7d5839'];
        const n = hash2(tx, ty, 7);
        const n2 = hash2(tx, ty, 19);
        const n3 = hash2(tx, ty, 41);
        const depth = clamp((ty - this.world.surfaceY[clamp(tx, 0, MAP_W - 1)]) / 190, 0, 0.62);
        // soft large-scale variation instead of a tiled pattern
        const big =
          0.5 +
          0.32 * Math.sin(tx * 0.13 + ty * 0.07 + hash2(tx >> 2, ty >> 2, 3) * 6.28) +
          0.18 * Math.sin(tx * 0.41 - ty * 0.29 + hash2(tx >> 1, ty >> 1, 5) * 6.28);
        g.fillStyle = cols[0];
        g.fillRect(lx, ly, px, px);
        if (big > 0.66) {
          g.fillStyle = 'rgba(255,235,205,0.055)';
          g.fillRect(lx, ly, px, px);
        } else if (big < 0.3) {
          g.fillStyle = 'rgba(0,0,0,0.07)';
          g.fillRect(lx, ly, px, px);
        }
        // sparse grain
        if (n > 0.72) {
          g.fillStyle = 'rgba(0,0,0,0.12)';
          g.fillRect(lx + Math.floor(n2 * 8), ly + Math.floor(n3 * 8), 2, 2);
        }
        if (n3 > 0.9) {
          g.fillStyle = 'rgba(255,255,255,0.05)';
          g.fillRect(lx + Math.floor(n * 8), ly + 2, 2, 1);
        }
        // pebbles
        if (n2 > 0.93 && (t === T.SOIL || t === T.LOAM || t === T.CLAY)) {
          g.fillStyle = '#7d7f88';
          g.beginPath();
          g.ellipse(lx + 6, ly + 6, 2.4, 1.8, n * 3, 0, Math.PI * 2);
          g.fill();
          g.fillStyle = 'rgba(255,255,255,0.16)';
          g.fillRect(lx + 5, ly + 5, 2, 1);
        }
        if (depth > 0.01) {
          g.fillStyle = `rgba(8,12,26,${depth})`;
          g.fillRect(lx, ly, px, px);
        }
        if (t === T.STONE) {
          // chunky rock: large-scale masses + angular facets, no regular pattern
          const rock = hash2(tx >> 1, ty >> 1, 91);
          const shade = hash2(tx, ty, 93);
          g.fillStyle = rock > 0.66 ? '#3d3f47' : rock > 0.33 ? '#45474f' : '#4d4f58';
          g.fillRect(lx, ly, px, px);
          if (shade > 0.72) {
            g.fillStyle = 'rgba(255,255,255,0.05)';
            g.beginPath();
            g.moveTo(lx + 2, ly + 3);
            g.lineTo(lx + px - 3, ly + 2);
            g.lineTo(lx + px - 5, ly + 6);
            g.closePath();
            g.fill();
          }
          if (shade < 0.28) {
            g.fillStyle = 'rgba(0,0,0,0.28)';
            g.beginPath();
            g.moveTo(lx + 1, ly + px - 2);
            g.lineTo(lx + px - 2, ly + px - 4);
            g.lineTo(lx + px - 4, ly + px - 2);
            g.closePath();
            g.fill();
          }
          // crack
          if (hash2(tx, ty, 95) > 0.955) {
            g.strokeStyle = 'rgba(0,0,0,0.45)';
            g.lineWidth = 0.9;
            g.beginPath();
            g.moveTo(lx + 2, ly + 1);
            g.lineTo(lx + 5, ly + 6);
            g.lineTo(lx + 8, ly + 10);
            g.stroke();
          }
        }
        if (t === T.GRASS) {
          g.fillStyle = '#7fbd5c';
          for (let i = 0; i < 4; i++) {
            const gx = lx + Math.floor(hash2(tx, ty, 30 + i) * (px - 2));
            const gh = 2 + Math.floor(hash2(tx, ty, 40 + i) * 5);
            g.fillRect(gx, ly - gh, 1, gh + 1);
          }
          g.fillStyle = '#5f9646';
          g.fillRect(lx, ly, px, 2);
        }
        if (t === T.MOSS) {
          g.fillStyle = '#5f9646';
          g.fillRect(lx + 1, ly + 1, 3, 3);
          g.fillRect(lx + 7, ly + 6, 4, 3);
        }
        if (t === T.ROOT) {
          g.strokeStyle = 'rgba(58,40,24,0.75)';
          g.lineWidth = 1.4;
          g.beginPath();
          const cx0 = lx + px / 2;
          const cy0 = ly + px / 2;
          g.moveTo(cx0, cy0);
          if (this.world.get(tx, ty - 1) === T.ROOT) g.lineTo(cx0, ly - 1);
          if (this.world.get(tx, ty + 1) === T.ROOT) g.lineTo(cx0, ly + px + 1);
          if (this.world.get(tx - 1, ty) === T.ROOT) g.lineTo(lx - 1, cy0);
          if (this.world.get(tx + 1, ty) === T.ROOT) g.lineTo(lx + px + 1, cy0);
          g.stroke();
          g.strokeStyle = 'rgba(140,108,66,0.22)';
          g.lineWidth = 0.6;
          g.beginPath();
          g.moveTo(cx0 - 0.5, cy0 - 1);
          g.lineTo(cx0 + 0.5, cy0 + 2);
          g.stroke();
        }
        // rim shading against open air
        const openAbove = this.world.isPassable(tx, ty - 1) || this.world.get(tx, ty - 1) === T.SKY;
        if (openAbove && t !== T.GRASS) {
          g.fillStyle = 'rgba(255,225,180,0.14)';
          g.fillRect(lx, ly, px, 2);
          g.fillStyle = 'rgba(0,0,0,0.35)';
          g.fillRect(lx, ly + 2, px, 3);
        }
      }
    }
  }

  render(sim: Sim, dt: number) {
    this.time += dt;
    this.cam.zoom = lerp(this.cam.zoom, this.cam.targetZoom, 1 - Math.pow(0.0001, dt));
    this.clampCam();
    this.invalidateDirty();

    const ctx = this.ctx;
    ctx.setTransform(this.dpr, 0, 0, this.dpr, 0, 0);
    // sky gradient backdrop
    const sky = ctx.createLinearGradient(0, 0, 0, this.h);
    sky.addColorStop(0, '#0a1024');
    sky.addColorStop(0.45, '#101a30');
    sky.addColorStop(1, '#0a0b0d');
    ctx.fillStyle = sky;
    ctx.fillRect(0, 0, this.w, this.h);
    this.drawSky(ctx);

    ctx.save();
    ctx.translate(this.w / 2, this.h / 2);
    ctx.scale(this.cam.zoom, this.cam.zoom);
    ctx.translate(-this.cam.x, -this.cam.y);

    const z = this.cam.zoom;
    const viewL = this.cam.x - this.w / 2 / z;
    const viewR = this.cam.x + this.w / 2 / z;
    const viewT = this.cam.y - this.h / 2 / z;
    const viewB = this.cam.y + this.h / 2 / z;

    const c0x = Math.floor(viewL / CHPX);
    const c1x = Math.floor(viewR / CHPX);
    const c0y = Math.floor(viewT / CHPX);
    const c1y = Math.floor(viewB / CHPX);
    const chunksDrawn: { c: HTMLCanvasElement; x: number; y: number; s: number }[] = [];
    const zz = this.cam.zoom;
    for (let cy = c0y; cy <= c1y; cy++) {
      for (let cx = c0x; cx <= c1x; cx++) {
        if (cx < 0 || cy < 0 || cx * CH >= MAP_W || cy * CH >= MAP_H) continue;
        const chunk = this.getChunk(cx, cy);
        const s = this.worldToScreen(cx * CHPX, cy * CHPX);
        chunksDrawn.push({ c: chunk, x: Math.round(s.x), y: Math.round(s.y), s: Math.ceil(CHPX * zz) + 1 });
      }
    }
    ctx.restore();
    ctx.imageSmoothingEnabled = false;
    for (const d of chunksDrawn) ctx.drawImage(d.c, d.x, d.y, d.s, d.s);
    ctx.save();
    ctx.translate(this.w / 2, this.h / 2);
    ctx.scale(this.cam.zoom, this.cam.zoom);
    ctx.translate(-this.cam.x, -this.cam.y);
    ctx.imageSmoothingEnabled = false;

    this.drawPheromones(ctx);
    this.drawDigOrder(ctx, sim);
    this.drawCorpses(ctx, sim);
    this.drawEggs(ctx, sim);
    this.drawFood(ctx, sim);
    this.drawPredators(ctx, sim);
    this.drawAnts(ctx, sim);
    this.drawParticles(ctx, sim);

    ctx.restore();

    this.drawOverlay(ctx, sim);
  }

  /** sky is drawn in screen space with parallax so it never tiles in world units */
  drawSky(ctx: CanvasRenderingContext2D) {
    const horizon = this.worldToScreen(0, this.world.surfaceY[clamp(Math.round(this.cam.x / TILE), 0, MAP_W - 1)] * TILE).y;
    const g = ctx.createLinearGradient(0, Math.min(0, horizon - this.h), 0, Math.max(1, horizon + 10));
    const night = clamp(Math.cos((this.time / 40) % TAU) * 0.5 + 0.5, 0, 1);
    g.addColorStop(0, night > 0.5 ? '#0a1330' : '#16304f');
    g.addColorStop(0.55, night > 0.5 ? '#122040' : '#2b5c78');
    g.addColorStop(1, night > 0.5 ? '#1d2a3d' : '#6b8ea0');
    ctx.fillStyle = g;
    ctx.fillRect(0, 0, this.w, Math.max(0, horizon + 2));

    // stars
    const starAlpha = 0.35 + night * 0.65;
    for (let i = 0; i < 90; i++) {
      const sx = ((i * 173.3 - this.cam.x * 0.05) % (this.w + 200) + this.w + 200) % (this.w + 200) - 100;
      const sy = (i * 97.7) % Math.max(1, horizon - 10);
      const tw = 0.6 + 0.4 * Math.sin(this.time * 1.7 + i);
      ctx.fillStyle = `rgba(210,228,255,${starAlpha * tw * 0.8})`;
      ctx.fillRect(sx, sy, 1, 1);
    }
    // moon
    const mx = this.w * 0.78 - this.cam.x * 0.02;
    const my = horizon * 0.22;
    ctx.fillStyle = `rgba(230,240,255,${0.65 + night * 0.3})`;
    ctx.beginPath();
    ctx.arc(mx, my, 13, 0, TAU);
    ctx.fill();
    ctx.fillStyle = 'rgba(190,205,230,0.5)';
    ctx.beginPath();
    ctx.arc(mx - 4, my - 3, 3, 0, TAU);
    ctx.arc(mx + 5, my + 4, 2, 0, TAU);
    ctx.fill();

    // far hills (parallax)
    const layers = [
      { k: 0.18, hgt: 46, col: 'rgba(26,48,58,0.95)', y: horizon },
      { k: 0.32, hgt: 30, col: 'rgba(20,38,44,0.95)', y: horizon + 4 },
    ];
    for (const L of layers) {
      ctx.fillStyle = L.col;
      ctx.beginPath();
      ctx.moveTo(0, horizon + 20);
      for (let x = 0; x <= this.w; x += 16) {
        const wx = (x + this.cam.x * L.k) * 0.006;
        const y = horizon - L.hgt * (0.55 + 0.45 * Math.sin(wx) * Math.cos(wx * 2.3));
        ctx.lineTo(x, y);
      }
      ctx.lineTo(this.w, horizon + 20);
      ctx.closePath();
      ctx.fill();
    }
  }

  drawPheromones(ctx: CanvasRenderingContext2D) {
    if (!this.showPheromones) return;
    const w = this.world;
    const z = this.cam.zoom;
    if (z < 0.25) return;
    const step = z < 0.6 ? 3 : z < 1.1 ? 2 : 1;
    if ((this.w / z) * (this.h / z) > 4_000_000) return;
    const tx0 = Math.max(0, Math.floor((this.cam.x - this.w / 2 / z) / TILE));
    const tx1 = Math.min(MAP_W - 1, Math.ceil((this.cam.x + this.w / 2 / z) / TILE));
    const ty0 = Math.max(0, Math.floor((this.cam.y - this.h / 2 / z) / TILE));
    const ty1 = Math.min(MAP_H - 1, Math.ceil((this.cam.y + this.h / 2 / z) / TILE));
    ctx.globalCompositeOperation = 'lighter';
    for (let ty = ty0; ty <= ty1; ty += step) {
      for (let tx = tx0; tx <= tx1; tx += step) {
        const i = ty * MAP_W + tx;
        if (!w.isPassable(tx, ty)) continue;
        const f = w.phFood[i];
        const al = w.phAlarm[i];
        if (f > 0.03) {
          ctx.fillStyle = `rgba(90,255,150,${Math.min(0.5, f * 0.35)})`;
          ctx.fillRect(tx * TILE, ty * TILE, TILE * step, TILE * step);
        }
        if (al > 0.03) {
          ctx.fillStyle = `rgba(255,70,90,${Math.min(0.45, al * 0.3)})`;
          ctx.fillRect(tx * TILE, ty * TILE, TILE * step, TILE * step);
        }
      }
    }
    ctx.globalCompositeOperation = 'source-over';
  }

  drawDigOrder(ctx: CanvasRenderingContext2D, sim: Sim) {
    if (!this.showDigOrder) return;
    const z = this.cam.zoom;
    if (z < 0.3) return;
    const tx0 = Math.max(0, Math.floor((this.cam.x - this.w / 2 / z) / TILE));
    const tx1 = Math.min(MAP_W - 1, Math.ceil((this.cam.x + this.w / 2 / z) / TILE));
    const ty0 = Math.max(0, Math.floor((this.cam.y - this.h / 2 / z) / TILE));
    const ty1 = Math.min(MAP_H - 1, Math.ceil((this.cam.y + this.h / 2 / z) / TILE));
    const pulse = 0.35 + Math.sin(this.time * 4) * 0.15;
    for (let ty = ty0; ty <= ty1; ty++) {
      for (let tx = tx0; tx <= tx1; tx++) {
        const i = ty * MAP_W + tx;
        if (sim.world.digOrder[i]) {
          ctx.strokeStyle = `rgba(255,210,80,${pulse})`;
          ctx.lineWidth = 1.5 / z;
          ctx.strokeRect(tx * TILE + 1, ty * TILE + 1, TILE - 2, TILE - 2);
        }
        const p = sim.world.digProg[i];
        if (p > 0) {
          const t = sim.world.tiles[i];
          const hard = t === T.CLAY ? 40 : t === T.ROOT ? 90 : 18;
          const frac = clamp(p / hard, 0, 1);
          ctx.fillStyle = 'rgba(0,0,0,0.45)';
          ctx.fillRect(tx * TILE, ty * TILE + TILE - 3, TILE, 3);
          ctx.fillStyle = 'rgba(255,180,80,0.9)';
          ctx.fillRect(tx * TILE, ty * TILE + TILE - 3, TILE * frac, 3);
        }
      }
    }
  }

  drawCorpses(ctx: CanvasRenderingContext2D, sim: Sim) {
    for (const c of sim.corpses) {
      const alpha = clamp(c.life / 10, 0, 1);
      ctx.save();
      ctx.translate(c.x, c.y);
      ctx.rotate(c.angle);
      ctx.globalAlpha = alpha;
      ctx.fillStyle = c.kind === 'predator' ? '#7a2b2b' : '#4a3a2a';
      // dead curled ant
      ctx.beginPath();
      ctx.ellipse(0, 0, 5, 3, 0, 0, TAU);
      ctx.fill();
      ctx.fillStyle = '#2b2118';
      ctx.fillRect(4, -1, 3, 2);
      ctx.restore();
    }
    ctx.globalAlpha = 1;
  }

  drawEggs(ctx: CanvasRenderingContext2D, sim: Sim) {
    const z = this.cam.zoom;
    for (const e of sim.eggs) {
      const grow = clamp(e.age / e.hatch, 0, 1);
      ctx.save();
      ctx.translate(e.x, e.y);
      ctx.fillStyle = grow > 0.6 ? '#f6f0d8' : '#efe6c4';
      const rx = 2 + grow * 1.6;
      const ry = 1.4 + grow * 1.4;
      ctx.beginPath();
      ctx.ellipse(0, 0, rx, ry, (e.id % 7) * 0.3, 0, TAU);
      ctx.fill();
      ctx.fillStyle = 'rgba(120,100,70,0.5)';
      ctx.fillRect(-0.5, -0.5, 1, 1);
      if (z > 1.6) {
        ctx.strokeStyle = 'rgba(140,200,255,0.25)';
        ctx.lineWidth = 0.6;
        ctx.beginPath();
        ctx.arc(0, 0, rx + 2, 0, TAU * grow);
        ctx.stroke();
      }
      ctx.restore();
    }
  }

  drawFood(ctx: CanvasRenderingContext2D, sim: Sim) {
    for (const f of sim.food) {
      const bob = Math.sin(f.bob) * 0.8;
      ctx.save();
      ctx.translate(f.x, f.y + bob);
      if (f.kind === 'seed') {
        ctx.fillStyle = '#c9a227';
        ctx.beginPath();
        ctx.ellipse(0, 0, 3.4, 2.2, f.rot, 0, TAU);
        ctx.fill();
        ctx.fillStyle = '#8a6f1a';
        ctx.fillRect(-1, -0.5, 2, 1);
      } else if (f.kind === 'leaf') {
        ctx.fillStyle = '#5aa845';
        ctx.beginPath();
        ctx.ellipse(0, 0, 4.2, 2.4, f.rot, 0, TAU);
        ctx.fill();
        ctx.strokeStyle = '#3d7530';
        ctx.lineWidth = 0.7;
        ctx.beginPath();
        ctx.moveTo(-3.5, 0);
        ctx.lineTo(3.5, 0);
        ctx.stroke();
      } else if (f.kind === 'sugar') {
        ctx.fillStyle = '#ffe066';
        ctx.fillRect(-2, -2, 4, 4);
        ctx.fillStyle = '#fffbe0';
        ctx.fillRect(-1, -1, 2, 2);
      } else if (f.kind === 'fungus') {
        ctx.fillStyle = '#a98bd0';
        ctx.beginPath();
        ctx.arc(0, 0, 2.6, Math.PI, 0);
        ctx.fill();
        ctx.fillStyle = '#e6dcf5';
        ctx.fillRect(-0.6, 0, 1.2, 2.4);
      } else {
        ctx.fillStyle = '#8d6a4a';
        ctx.beginPath();
        ctx.arc(0, 0, 3, 0, TAU);
        ctx.fill();
      }
      // remaining fraction
      if (f.taken > 0) {
        ctx.strokeStyle = 'rgba(0,0,0,0.35)';
        ctx.lineWidth = 1;
        ctx.beginPath();
        ctx.arc(0, 0, 5, 0, TAU * (1 - f.taken / f.max));
        ctx.stroke();
      }
      ctx.restore();
    }
  }

  drawPredators(ctx: CanvasRenderingContext2D, sim: Sim) {
    for (const p of sim.predators) {
      ctx.save();
      ctx.translate(p.x, p.y);
      ctx.rotate(p.angle);
      const s = p.kind === 1 ? 1.5 : 1.2;
      if (p.kind === 1) {
        // beetle
        ctx.fillStyle = '#2b2b33';
        ctx.beginPath();
        ctx.ellipse(0, 0, 9 * s, 6 * s, 0, 0, TAU);
        ctx.fill();
        ctx.fillStyle = '#c0392b';
        ctx.fillRect(-4 * s, -1, 8 * s, 2);
        ctx.strokeStyle = '#111';
        ctx.lineWidth = 1;
        for (let i = 0; i < 3; i++) {
          ctx.beginPath();
          ctx.moveTo(-3 * s + i * 3 * s, -5 * s);
          ctx.lineTo(-6 * s + i * 3 * s, -9 * s);
          ctx.moveTo(-3 * s + i * 3 * s, 5 * s);
          ctx.lineTo(-6 * s + i * 3 * s, 9 * s);
          ctx.stroke();
        }
        ctx.fillStyle = '#111';
        ctx.beginPath();
        ctx.arc(9 * s, 0, 3 * s, 0, TAU);
        ctx.fill();
      } else {
        // ladybug
        ctx.fillStyle = '#c1272d';
        ctx.beginPath();
        ctx.arc(0, 0, 6 * s, 0, TAU);
        ctx.fill();
        ctx.fillStyle = '#111';
        ctx.fillRect(-1.5 * s, -5 * s, 3 * s, 10 * s);
        for (const [dx, dy] of [
          [-3, -2],
          [-3, 2],
          [2, -3],
          [2, 3],
          [-4.5, 0],
        ]) {
          ctx.beginPath();
          ctx.arc(dx * s, dy * s, 1.3 * s, 0, TAU);
          ctx.fill();
        }
        ctx.beginPath();
        ctx.arc(-5 * s, 0, 3 * s, 0, TAU);
        ctx.fill();
      }
      ctx.restore();
    }
  }

  drawAnts(ctx: CanvasRenderingContext2D, sim: Sim) {
    const z = this.cam.zoom;
    for (const a of sim.ants) {
      if (!a.alive) continue;
      // smooth camera-scale movement instead of jumping tile to tile
      const ix = a.px + (a.x - a.px) * this.alpha;
      const iy = a.py + (a.y - a.py) * this.alpha;
      const ia = lerpAngle(a.pa, a.angle, this.alpha);
      const ox = a.x;
      const oy = a.y;
      const oa = a.angle;
      a.x = ix;
      a.y = iy;
      a.angle = ia;
      this.drawAnt(ctx, a, z, sim);
      a.x = ox;
      a.y = oy;
      a.angle = oa;
    }
  }

  drawAnt(ctx: CanvasRenderingContext2D, a: Ant, z: number, sim: Sim) {
    const selected = sim.selectedAntId === a.id;
    const sizeMul = a.genome.size * (a.powers.includes('giant') ? 1.7 : 1) * 1.15;
    const detailed = z > 0.7;
    const mid = z > 0.33;
    const gait = a.gait;
    const phase = a.phase;

    ctx.save();
    ctx.translate(a.x, a.y);
    ctx.rotate(a.angle);

    // palette per caste
    let dark = '#3a2418';
    let body = '#5b3a24';
    let light = '#8a5f3c';
    let legs = '#2b1a11';
    let sheen = '#c9a06b';
    if (a.caste === 'soldier') {
      dark = '#4a1610'; body = '#8e2f22'; light = '#c25a41'; legs = '#33100b'; sheen = '#e89070';
    } else if (a.caste === 'nurse') {
      dark = '#5a3d20'; body = '#b98a52'; light = '#dcb784'; legs = '#3a2715'; sheen = '#f3ddb2';
    } else if (a.caste === 'scout') {
      dark = '#232f3a'; body = '#3f5566'; light = '#6f8a9c'; legs = '#1a2229'; sheen = '#b8d0dc';
    } else if (a.caste === 'queen') {
      dark = '#5a1d1d'; body = '#a02f2f'; light = '#c96a5a'; legs = '#3a1010'; sheen = '#ffb1a1';
    }
    if (a.hero) {
      dark = '#6b4a12'; body = '#d8a32e'; light = '#f5cf6a'; legs = '#4a3208'; sheen = '#fff3c4';
    }

    const gasterR = 3.6 * sizeMul;
    const gasterX = -5.0 * sizeMul;
    const headX = 3.9 * sizeMul;
    const thoraxR = 2.3 * sizeMul;

    // ---------- legs (drawn first, behind body) ----------
    const legCount = detailed ? 6 : mid ? 4 : 3;
    ctx.lineCap = 'round';
    for (let i = 0; i < legCount; i++) {
      const side = i % 2 === 0 ? -1 : 1;
      const t = Math.floor(i / 2) / Math.max(1, Math.ceil(legCount / 2) - 1 || 1);
      const baseX = (1.1 - t * 3.0) * sizeMul;
      const swing = Math.sin(phase * 1.9 + i * 1.9) * (detailed ? 1.5 : 1.0) * gait;
      const kneeX = baseX + swing * 0.6;
      const kneeY = side * 2.6 * sizeMul;
      const footX = baseX + swing;
      const footY = side * (4.3 * sizeMul);
      ctx.strokeStyle = legs;
      ctx.lineWidth = detailed ? 0.85 : 1.1;
      ctx.beginPath();
      ctx.moveTo(baseX, side * 0.9 * sizeMul);
      ctx.quadraticCurveTo(kneeX, kneeY, footX, footY);
      ctx.stroke();
      if (detailed) {
        ctx.fillStyle = dark;
        ctx.beginPath();
        ctx.arc(kneeX, kneeY, 0.55, 0, TAU);
        ctx.fill();
      }
    }

    // ---------- antennae ----------
    if (detailed) {
      ctx.strokeStyle = legs;
      ctx.lineWidth = 0.7;
      for (const sgn of [-1, 1]) {
        const wag = Math.sin(phase * 2.4 + sgn * 1.3) * 0.9;
        ctx.beginPath();
        ctx.moveTo(headX + 0.9 * sizeMul, sgn * 0.9 * sizeMul);
        ctx.quadraticCurveTo(headX + 3.0 * sizeMul, sgn * (1.6 + wag), headX + 5.2 * sizeMul, sgn * (2.9 + wag));
        ctx.stroke();
        ctx.fillStyle = light;
        ctx.beginPath();
        ctx.arc(headX + 5.2 * sizeMul, sgn * (2.9 + wag), 0.7, 0, TAU);
        ctx.fill();
      }
    }

    // ---------- gaster (abdomen) ----------
    const gg = ctx.createRadialGradient(gasterX - gasterR * 0.25, -gasterR * 0.45, 0.4, gasterX, 0, gasterR * 1.2);
    gg.addColorStop(0, light);
    gg.addColorStop(0.62, body);
    gg.addColorStop(1, dark);
    ctx.fillStyle = gg;
    ctx.beginPath();
    ctx.ellipse(gasterX, 0, gasterR, gasterR * 0.86, 0, 0, TAU);
    ctx.fill();
    if (detailed) {
      ctx.strokeStyle = 'rgba(0,0,0,0.32)';
      ctx.lineWidth = 0.5;
      for (let i = 1; i <= 3; i++) {
        const gx = gasterX - gasterR + (i * gasterR * 1.35) / 3.6;
        ctx.beginPath();
        ctx.moveTo(gx, -gasterR * 0.66);
        ctx.quadraticCurveTo(gx + 0.7, 0, gx, gasterR * 0.66);
        ctx.stroke();
      }
      // specular sheen
      ctx.fillStyle = `rgba(255,255,255,${a.hero ? 0.34 : 0.16})`;
      ctx.beginPath();
      ctx.ellipse(gasterX - gasterR * 0.3, -gasterR * 0.42, gasterR * 0.4, gasterR * 0.2, -0.5, 0, TAU);
      ctx.fill();
    }

    // ---------- petiole ----------
    ctx.fillStyle = dark;
    ctx.fillRect(-1.9 * sizeMul, -0.9 * sizeMul, 1.6 * sizeMul, 1.8 * sizeMul);

    // ---------- thorax ----------
    ctx.fillStyle = body;
    ctx.beginPath();
    ctx.ellipse(0.1 * sizeMul, 0, thoraxR, thoraxR * 0.8, 0, 0, TAU);
    ctx.fill();
    ctx.fillStyle = light;
    ctx.beginPath();
    ctx.ellipse(0.45 * sizeMul, -0.55 * sizeMul, thoraxR * 0.55, thoraxR * 0.34, -0.2, 0, TAU);
    ctx.fill();

    // ---------- head ----------
    const hg = ctx.createRadialGradient(headX - 0.5, -0.6, 0.3, headX, 0, 2.2 * sizeMul);
    hg.addColorStop(0, light);
    hg.addColorStop(1, dark);
    ctx.fillStyle = hg;
    ctx.beginPath();
    ctx.ellipse(headX, 0, 2.05 * sizeMul, 1.72 * sizeMul, 0, 0, TAU);
    ctx.fill();

    // mandibles
    if (detailed) {
      ctx.strokeStyle = dark;
      ctx.lineWidth = 0.8;
      for (const sgn of [-1, 1]) {
        ctx.beginPath();
        ctx.moveTo(headX + 1.5 * sizeMul, sgn * 0.9 * sizeMul);
        ctx.quadraticCurveTo(headX + 2.9 * sizeMul, sgn * 1.6 * sizeMul, headX + 3.3 * sizeMul, sgn * 1.0 * sizeMul);
        ctx.stroke();
      }
      // eyes
      ctx.fillStyle = '#120b07';
      ctx.beginPath();
      ctx.ellipse(headX + 0.7 * sizeMul, -1.05 * sizeMul, 0.62, 0.72, 0.2, 0, TAU);
      ctx.ellipse(headX + 0.7 * sizeMul, 1.05 * sizeMul, 0.62, 0.72, -0.2, 0, TAU);
      ctx.fill();
      ctx.fillStyle = 'rgba(255,255,255,0.5)';
      ctx.fillRect(headX + 0.55 * sizeMul, -1.2 * sizeMul, 0.4, 0.4);
    }

    // ---------- carried item ----------
    if (a.carrying > 0) {
      ctx.save();
      ctx.translate(headX + 2.6 * sizeMul, 0);
      if (a.carryKind === 'seed') {
        ctx.fillStyle = '#c9a227';
        ctx.beginPath();
        ctx.ellipse(0, 0, 2.6, 1.7, 0.4, 0, TAU);
        ctx.fill();
        ctx.fillStyle = '#8f6f18';
        ctx.fillRect(-0.6, -0.4, 1.6, 0.8);
      } else if (a.carryKind === 'leaf') {
        ctx.fillStyle = '#5aa845';
        ctx.beginPath();
        ctx.ellipse(0, 0, 3.0, 1.8, -0.3, 0, TAU);
        ctx.fill();
        ctx.strokeStyle = '#3d7530';
        ctx.lineWidth = 0.6;
        ctx.beginPath();
        ctx.moveTo(-2.4, 0);
        ctx.lineTo(2.4, 0);
        ctx.stroke();
      } else if (a.carryKind === 'corpse') {
        ctx.fillStyle = '#8a6a55';
        ctx.beginPath();
        ctx.ellipse(0, 0, 1.9, 1.3, 0.2, 0, TAU);
        ctx.fill();
      } else {
        ctx.fillStyle = '#7a5a3a';
        ctx.beginPath();
        ctx.arc(0, 0, 1.6, 0, TAU);
        ctx.fill();
      }
      ctx.restore();
    }

    // ---------- hero aura ----------
    if (a.hero) {
      const pulse = 0.5 + Math.sin(this.time * 2.4 + a.id) * 0.3;
      ctx.save();
      ctx.strokeStyle = `rgba(255,222,130,${0.2 + pulse * 0.28})`;
      ctx.lineWidth = 1.8;
      ctx.beginPath();
      ctx.arc(0, 0, 10 * sizeMul + Math.sin(this.time * 2) * 1.6, 0, TAU);
      ctx.stroke();
      ctx.strokeStyle = `rgba(255,246,200,${0.1 + pulse * 0.14})`;
      ctx.lineWidth = 3.6;
      ctx.beginPath();
      ctx.arc(0, 0, 12 * sizeMul, 0, TAU);
      ctx.stroke();
      ctx.restore();
    }

    // ---------- selection ----------
    if (selected) {
      ctx.save();
      ctx.strokeStyle = '#7ce0ff';
      ctx.lineWidth = 1.3;
      ctx.setLineDash([3, 3]);
      ctx.beginPath();
      ctx.arc(0, 0, 13 * sizeMul, this.time * 2, this.time * 2 + TAU);
      ctx.stroke();
      ctx.setLineDash([]);
      ctx.restore();
    }

    ctx.restore();
  }

  particles: { x: number; y: number; vx: number; vy: number; life: number; max: number; color: string; size: number }[] = [];
  addParticle(x: number, y: number, color: string, size = 2, spread = 30) {
    if (this.particles.length > 900) return;
    const ang = Math.random() * TAU;
    const sp = Math.random() * spread;
    this.particles.push({
      x,
      y,
      vx: Math.cos(ang) * sp,
      vy: Math.sin(ang) * sp - 10,
      life: 0.6 + Math.random() * 0.6,
      max: 1.2,
      color,
      size,
    });
  }

  drawParticles(ctx: CanvasRenderingContext2D, sim: Sim) {
    void sim;
    for (let i = this.particles.length - 1; i >= 0; i--) {
      const p = this.particles[i];
      p.life -= 1 / 60;
      if (p.life <= 0) {
        this.particles.splice(i, 1);
        continue;
      }
      p.x += p.vx * 0.016;
      p.y += p.vy * 0.016;
      p.vy += 24 * 0.016;
      ctx.globalAlpha = clamp(p.life / p.max, 0, 1);
      ctx.fillStyle = p.color;
      ctx.fillRect(p.x, p.y, p.size, p.size);
    }
    ctx.globalAlpha = 1;
  }

  drawOverlay(ctx: CanvasRenderingContext2D, sim: Sim) {
    // chamber markers (screen space labels + progress rings in world space)
    for (const c of sim.world.chambers) {
      const p = this.worldToScreen(c.cx * TILE, c.cy * TILE);
      if (p.x < -60 || p.y < -60 || p.x > this.w + 60 || p.y > this.h + 60) continue;
      const r = Math.max(8, c.r * TILE * this.cam.zoom);
      if (c.dug < 1) {
        ctx.strokeStyle = 'rgba(255,190,80,0.55)';
        ctx.lineWidth = 2;
        ctx.setLineDash([4, 4]);
        ctx.beginPath();
        ctx.arc(p.x, p.y, r, 0, TAU);
        ctx.stroke();
        ctx.setLineDash([]);
        ctx.fillStyle = 'rgba(255,190,80,0.9)';
        ctx.font = '9px ui-monospace, monospace';
        ctx.textAlign = 'center';
        ctx.fillText(`копают ${Math.round(c.dug * 100)}%`, p.x, p.y + 3);
      } else if (this.cam.zoom > 0.5) {
        ctx.fillStyle = 'rgba(140,200,255,0.35)';
        ctx.font = '10px ui-monospace, monospace';
        ctx.textAlign = 'center';
        const icon = (CHAMBER_ICON as any)[c.type] ?? '•';
        ctx.fillText(icon, p.x, p.y - r - 3);
      }
    }
    void sim;
  }

  camTime() {
    return (this.time / 60) % 1;
  }

  /** screen-space effects drawn after restore */
  drawScreenFX(ctx: CanvasRenderingContext2D, sim: Sim) {
    // day/night vignette
    const dayPhase = (sim.stats.timeOfDay + 0.25) % 1;
    const nightAmt = clamp(Math.cos(dayPhase * TAU) * -0.5 + 0.5, 0, 1) * 0.45;
    if (nightAmt > 0.02) {
      const g = ctx.createRadialGradient(
        this.w / 2,
        this.h / 2,
        Math.min(this.w, this.h) * 0.15,
        this.w / 2,
        this.h / 2,
        Math.max(this.w, this.h) * 0.75,
      );
      g.addColorStop(0, `rgba(10,16,40,${nightAmt * 0.4})`);
      g.addColorStop(1, `rgba(4,8,24,${nightAmt})`);
      ctx.fillStyle = g;
      ctx.fillRect(0, 0, this.w, this.h);
    }
    // danger vignette
    if (sim.stats.danger > 0.15) {
      const d = clamp(sim.stats.danger, 0, 1);
      const pulse = 0.5 + Math.sin(this.time * 5) * 0.5;
      const g = ctx.createRadialGradient(
        this.w / 2,
        this.h / 2,
        Math.min(this.w, this.h) * 0.3,
        this.w / 2,
        this.h / 2,
        Math.max(this.w, this.h) * 0.72,
      );
      g.addColorStop(0, 'rgba(180,20,40,0)');
      g.addColorStop(1, `rgba(180,20,40,${d * 0.35 * (0.6 + pulse * 0.4)})`);
      ctx.fillStyle = g;
      ctx.fillRect(0, 0, this.w, this.h);
    }
  }
}
