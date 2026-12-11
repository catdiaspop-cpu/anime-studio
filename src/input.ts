import type { Sim } from './sim';
import type { Camera, Renderer } from './render';
import type { UI } from './ui';

export type Tool = 'inspect' | 'dig' | 'erase' | 'food' | 'alarm' | 'build';

export class InputController {
  sim: Sim;
  cam: Camera;
  renderer: Renderer;
  ui: UI;
  tool: Tool = 'inspect';
  pendingBuild: import('./world').ChamberType | null = null;
  dragging = false;
  lastWorld = { x: 0, y: 0 };
  panning = false;
  lastScreen = { x: 0, y: 0 };
  pinchDist = 0;
  pointers = new Map<number, { x: number; y: number }>();
  canvas: HTMLCanvasElement;

  constructor(canvas: HTMLCanvasElement, sim: Sim, cam: Camera, renderer: Renderer, ui: UI) {
    this.canvas = canvas;
    this.sim = sim;
    this.cam = cam;
    this.renderer = renderer;
    this.ui = ui;
    this.bind();
  }

  pos(e: PointerEvent | MouseEvent | WheelEvent | TouchEvent) {
    const r = this.canvas.getBoundingClientRect();
    const ev = e as any;
    const cx = ev.clientX ?? (ev.touches && ev.touches[0]?.clientX) ?? 0;
    const cy = ev.clientY ?? (ev.touches && ev.touches[0]?.clientY) ?? 0;
    return { x: cx - r.left, y: cy - r.top };
  }

  bind() {
    const c = this.canvas;
    c.addEventListener('pointerdown', (e) => this.onDown(e));
    window.addEventListener('pointermove', (e) => this.onMove(e));
    window.addEventListener('pointerup', (e) => this.onUp(e));
    window.addEventListener('pointercancel', (e) => this.onUp(e));
    c.addEventListener('wheel', (e) => this.onWheel(e), { passive: false });
    c.addEventListener('contextmenu', (e) => e.preventDefault());
    c.addEventListener('touchstart', (e) => this.onTouchStart(e), { passive: false });
    c.addEventListener('touchmove', (e) => this.onTouchMove(e), { passive: false });
    c.addEventListener('touchend', (e) => this.onTouchEnd(e), { passive: false });
    window.addEventListener('keydown', (e) => this.onKey(e));
  }

  onDown(e: PointerEvent) {
    const p = this.pos(e);
    this.pointers.set(e.pointerId, p);
    this.lastScreen = p;
    if (e.button === 1 || e.button === 2 || e.shiftKey) {
      this.panning = true;
      return;
    }
    const w = this.renderer.screenToWorld(p.x, p.y);
    this.lastWorld = w;
    this.dragging = true;
    this.applyTool(w.x, w.y, true);
  }

  onMove(e: PointerEvent) {
    const p = this.pos(e);
    this.pointers.set(e.pointerId, p);
    const w = this.renderer.screenToWorld(p.x, p.y);
    this.renderer.hover = { x: w.x, y: w.y, inside: true };
    if (this.panning) {
      const dx = p.x - this.lastScreen.x;
      const dy = p.y - this.lastScreen.y;
      this.cam.x -= dx / this.cam.zoom;
      this.cam.y -= dy / this.cam.zoom;
      this.lastScreen = p;
      return;
    }
    if (this.dragging) {
      this.applyTool(w.x, w.y, false);
      this.lightDrag = true;
    }
  }

  lightDrag = false;

  onUp(e: PointerEvent) {
    if (this.pendingBuild) {
      const p = this.pos(e);
      const w = this.renderer.screenToWorld(p.x, p.y);
      if (this.sim.buildChamber(this.pendingBuild, w.x, w.y)) {
        this.ui.toast('Камера построена');
      }
      this.pendingBuild = null;
      this.dragging = false;
      this.panning = false;
      this.lightDrag = false;
      return;
    }
    const wasDragging = this.dragging && !this.lightDrag;
    const p = this.pointers.get(e.pointerId);
    this.pointers.delete(e.pointerId);
    this.dragging = false;
    this.panning = false;
    this.lightDrag = false;
    if (wasDragging && p) {
      // click (no drag) -> select
      const w = this.renderer.screenToWorld(p.x, p.y);
      this.selectAt(w.x, w.y);
    }
  }

  onWheel(e: WheelEvent) {
    e.preventDefault();
    const p = this.pos(e);
    const before = this.renderer.screenToWorld(p.x, p.y);
    const factor = Math.exp(-e.deltaY * 0.0016);
    this.cam.targetZoom = Math.max(0.28, Math.min(6, this.cam.targetZoom * factor));
    // keep cursor anchored: adjust after zoom applied
    const after = this.renderer.screenToWorld(p.x, p.y);
    this.cam.x += before.x - after.x;
    this.cam.y += before.y - after.y;
  }

  onTouchStart(e: TouchEvent) {
    if (e.touches.length === 2) {
      e.preventDefault();
      const [a, b] = [e.touches[0], e.touches[1]];
      this.pinchDist = Math.hypot(a.clientX - b.clientX, a.clientY - b.clientY);
      this.dragging = false;
    }
  }

  onTouchMove(e: TouchEvent) {
    if (e.touches.length === 2 && this.pinchDist > 0) {
      e.preventDefault();
      const [a, b] = [e.touches[0], e.touches[1]];
      const d = Math.hypot(a.clientX - b.clientX, a.clientY - b.clientY);
      const factor = d / this.pinchDist;
      this.cam.targetZoom = Math.max(0.28, Math.min(6, this.cam.targetZoom * factor));
      this.pinchDist = d;
    }
  }

  onTouchEnd(e: TouchEvent) {
    if (e.touches.length < 2) this.pinchDist = 0;
  }

  onKey(e: KeyboardEvent) {
    if ((e.target as HTMLElement)?.tagName === 'INPUT' || (e.target as HTMLElement)?.tagName === 'SELECT') return;
    switch (e.key) {
      case ' ':
        e.preventDefault();
        this.sim.paused = !this.sim.paused;
        break;
      case '1':
        this.ui.setTool('inspect');
        break;
      case '2':
        this.ui.setTool('dig');
        break;
      case '3':
        this.ui.setTool('erase');
        break;
      case '4':
        this.ui.setTool('food');
        break;
      case '5':
        this.ui.setTool('alarm');
        break;
      case '6':
        this.ui.setTool('build');
        break;
      case '+':
      case '=':
        this.cam.targetZoom = Math.min(6, this.cam.targetZoom * 1.25);
        break;
      case '-':
        this.cam.targetZoom = Math.max(0.28, this.cam.targetZoom / 1.25);
        break;
      case 'w':
      case 'W':
      case 'ArrowUp':
        this.cam.y -= 90 / this.cam.zoom;
        break;
      case 's':
      case 'S':
      case 'ArrowDown':
        this.cam.y += 90 / this.cam.zoom;
        break;
      case 'a':
      case 'A':
      case 'ArrowLeft':
        this.cam.x -= 90 / this.cam.zoom;
        break;
      case 'd':
      case 'D':
      case 'ArrowRight':
        this.cam.x += 90 / this.cam.zoom;
        break;
      case 'Escape':
        this.sim.selectedAntId = null;
        break;
    }
  }

  applyTool(wx: number, wy: number, first: boolean) {
    switch (this.tool) {
      case 'dig':
        this.sim.digBrush(this.lastWorld.x, this.lastWorld.y, wx, wy, 1, false);
        break;
      case 'erase':
        this.sim.digBrush(this.lastWorld.x, this.lastWorld.y, wx, wy, 1, true);
        break;
      case 'food':
        if (first || Math.hypot(wx - this.lastWorld.x, wy - this.lastWorld.y) > 14)
          this.sim.mark('food', wx, wy, 42, 0.8);
        break;
      case 'alarm':
        if (first || Math.hypot(wx - this.lastWorld.x, wy - this.lastWorld.y) > 14)
          this.sim.mark('alarm', wx, wy, 46, 0.9);
        break;
      case 'build':
        break;
      case 'inspect':
        break;
    }
    this.lastWorld = { x: wx, y: wy };
  }

  selectAt(wx: number, wy: number) {
    const a = this.sim.antAtPx(wx, wy, 22);
    if (a) {
      this.sim.selectedAntId = a.id;
      this.ui.godPanelOpen = true;
      this.ui.refreshGodPanel();
      document.getElementById('god-panel')?.classList.add('open');
    } else {
      this.sim.selectedAntId = null;
      this.ui.refreshGodPanel();
    }
  }

  setTool(t: Tool) {
    this.tool = t;
  }
}
