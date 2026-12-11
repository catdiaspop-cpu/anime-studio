import { MUTATIONS, POWER_INFO, PERSONALITIES, type HeroPower, type MutationId } from './entities';
import { SEASON_INFO, type Sim } from './sim';
import type { Camera, Renderer } from './render';
import { chamberName } from './names';
import type { ChamberType } from './world';
import { fmt } from './util';
import type { Tool } from './input';

const $ = <T extends HTMLElement>(sel: string) => document.querySelector(sel) as T;

export interface UICallbacks {
  setTool: (t: Tool) => void;
  setSpeed: (n: number) => void;
  togglePause: () => void;
  centerOn: (x: number, y: number) => void;
  buildChamber: (type: ChamberType) => void;
  promoteSelected: () => void;
  setPower: (p: HeroPower, on: boolean) => void;
  setName: (name: string) => void;
  setPersonality: (text: string) => void;
  spawnHero: () => void;
  toggleField: (which: 'pheromones' | 'dig' | 'labels') => void;
  reset: () => void;
  toggleSandbox: () => void;
  restartWithMutation: (id: MutationId) => void;
}

export class UI {
  sim: Sim;
  cb: UICallbacks;
  el: Record<string, HTMLElement> = {};
  toolButtons: HTMLButtonElement[] = [];
  activeTool: Tool = 'inspect';
  panelOpen = true;
  godPanelOpen = false;
  toastT = 0;

  constructor(sim: Sim, cb: UICallbacks) {
    this.sim = sim;
    this.cb = cb;
    this.el.topbar = $('#topbar');
    this.el.hud = $('#hud-left');
    this.el.tools = $('#toolbar');
    this.el.panel = $('#side-panel');
    this.el.god = $('#god-panel');
    this.el.toast = $('#toast');
    this.el.log = $('#event-log');
    this.el.tooltip = $('#tooltip');
    this.buildToolbar();
    this.bind();
  }

  buildToolbar() {
    const tools: { id: Tool; label: string; icon: string; hint: string }[] = [
      { id: 'inspect', label: 'Осмотр', icon: '🔍', hint: 'Ткни муравья — увидишь его жизнь' },
      { id: 'dig', label: 'Копать', icon: '⛏', hint: 'Рисуй тоннели. Муравьи-копатели пойдут сами' },
      { id: 'erase', label: 'Отменить копку', icon: '⌫', hint: 'Сотри приказы на копание' },
      { id: 'food', label: 'Метка еды', icon: '🌿', hint: 'Покажи фуражирам, куда идти' },
      { id: 'alarm', label: 'Тревога', icon: '⚠', hint: 'Отпугни врагов и подними солдат' },
      { id: 'build', label: 'Строить', icon: '🏗', hint: 'Ставь камеры: ясли, склад, грибную' },
    ];
    const tb = this.el.tools;
    tb.innerHTML = '';
    for (const t of tools) {
      const b = document.createElement('button');
      b.className = 'tool' + (t.id === this.activeTool ? ' active' : '');
      b.innerHTML = `<span class="ti">${t.icon}</span><span class="tl">${t.label}</span>`;
      b.title = t.hint;
      b.onclick = () => {
        this.setTool(t.id);
      };
      b.dataset.tool = t.id;
      tb.appendChild(b);
      this.toolButtons.push(b);
    }
  }

  setTool(t: Tool) {
    this.activeTool = t;
    for (const b of this.toolButtons) b.classList.toggle('active', b.dataset.tool === t);
    this.cb.setTool(t);
    if (t === 'build') this.openBuildMenu();
    else this.closeBuildMenu();
    this.sim.selectedAntId = t === 'inspect' ? this.sim.selectedAntId : null;
    this.refreshGodPanel();
  }

  private on(id: string, ev: string, fn: (e: any) => void) {
    const el = document.getElementById(id);
    if (!el) {
      console.warn('[antnest] missing element #' + id);
      return;
    }
    el.addEventListener(ev, fn);
  }

  bind() {
    this.on('btn-pause', 'click', () => this.cb.togglePause());
    this.on('btn-speed', 'click', () => {
      const speeds = [1, 2, 4];
      const cur = speeds.indexOf(this.sim.gameSpeed);
      const next = speeds[(cur + 1) % speeds.length];
      this.sim.gameSpeed = next;
      const btn = document.getElementById('btn-speed');
      if (btn) btn.textContent = next + '×';
      this.cb.setSpeed(next);
    });
    this.on('btn-god', 'click', () => {
      this.godPanelOpen = !this.godPanelOpen;
      this.el.god.classList.toggle('open', this.godPanelOpen);
      this.refreshGodPanel();
    });
    this.on('btn-phero', 'click', () => this.cb.spawnHero());
    this.on('btn-home', 'click', () => this.cb.centerOn(this.sim.nestPos.x, this.sim.nestPos.y));
    this.on('btn-close-god', 'click', () => {
      this.godPanelOpen = false;
      this.el.god.classList.remove('open');
    });
    this.on('btn-close-panel', 'click', () => {
      this.panelOpen = false;
      this.el.panel.classList.remove('open');
    });
    this.on('btn-layers', 'click', () => {
      this.el.panel.classList.toggle('open');
    });
    document.querySelectorAll<HTMLElement>('[data-field]').forEach((b) => {
      b.addEventListener('click', () => {
        const f = b.dataset.field as 'pheromones' | 'dig' | 'labels';
        this.cb.toggleField(f);
        b.classList.toggle('off');
      });
    });
    this.on('btn-reset', 'click', () => {
      if (confirm('Начать новый муравейник?')) this.cb.reset();
    });
  }

  openBuildMenu() {
    let m = document.getElementById('build-menu');
    if (!m) {
      m = document.createElement('div');
      m.id = 'build-menu';
      m.className = 'build-menu';
      document.body.appendChild(m);
    }
    const types: ChamberType[] = ['nursery', 'storage', 'fungus', 'barracks', 'vent', 'graveyard'];
    const costs: Record<string, number> = {
      nursery: 25,
      storage: 20,
      fungus: 35,
      barracks: 30,
      vent: 12,
      graveyard: 10,
    };
    m.innerHTML =
      `<div class="bm-title">Камеры (клик по выкопанной пустоте)</div>` +
      types
        .map(
          (t) =>
            `<button class="bm-item" data-build="${t}"><b>${chamberName(t)}</b><span>${costs[t]} еды</span></button>`,
        )
        .join('');
    m.classList.add('open');
    m.querySelectorAll<HTMLButtonElement>('[data-build]').forEach((b) => {
      b.onclick = () => this.cb.buildChamber(b.dataset.build as ChamberType);
    });
  }

  closeBuildMenu() {
    document.getElementById('build-menu')?.classList.remove('open');
  }

  toast(text: string) {
    const t = this.el.toast;
    t.textContent = text;
    t.classList.add('show');
    this.toastT = 2.2;
  }

  update(dt: number) {
    this.toastT -= dt;
    if (this.toastT <= 0) this.el.toast.classList.remove('show');

    const s = this.sim.stats;
    const se = SEASON_INFO[s.season];
    const pop = s.population;
    const cap = this.sim.nestCapacity;
    const foodPct = Math.min(100, (s.food / this.sim.storageCapacity) * 100);
    const airPct = Math.min(100, s.nestAir * 100);

    const hud = this.el.hud;
    hud.innerHTML = `
      <div class="hud-row">
        <div class="hud-block">
          <div class="hud-label">Еда</div>
          <div class="hud-val">${fmt(s.food)}<span class="dim">/${this.sim.storageCapacity}</span></div>
          <div class="bar"><i style="width:${foodPct}%;background:linear-gradient(90deg,#a4d84f,#ffe066)"></i></div>
        </div>
        <div class="hud-block">
          <div class="hud-label">Рой</div>
          <div class="hud-val">${pop}<span class="dim">/${cap}</span></div>
          <div class="bar"><i style="width:${Math.min(100, (pop / cap) * 100)}%;background:linear-gradient(90deg,#8fd3ff,#c792ea)"></i></div>
        </div>
      </div>
      <div class="hud-row">
        <div class="hud-block">
          <div class="hud-label">Воздух</div>
          <div class="hud-val" style="color:${airPct < 45 ? '#ff7a7a' : '#a8ffcf'}">${Math.round(airPct)}%</div>
          <div class="bar"><i style="width:${airPct}%;background:${airPct < 45 ? 'linear-gradient(90deg,#ff6b6b,#ffb347)' : 'linear-gradient(90deg,#7ce0ff,#8ef58e)'}"></i></div>
        </div>
        <div class="hud-block">
          <div class="hud-label">Сезон</div>
          <div class="hud-val" style="color:${se.color}">${se.name}</div>
          <div class="hud-sub">День ${s.day}</div>
        </div>
      </div>
      <div class="hud-row small">
        <span>🥚 ${s.eggs}</span>
        <span>⛏ ${s.dugTiles}</span>
        <span>☠ ${s.deaths}</span>
        <span>✨ ${Math.floor(this.sim.stats.essence)}</span>
        <span class="ver" id="ver-stamp"></span>
      </div>
    `;

    const ver = document.getElementById('ver-stamp');
    if (ver) ver.textContent = 'v' + ((window as any).__ANTNEST_BUILD__ ?? '');

    // event log
    const log = this.el.log;
    const recent = this.sim.eventLog.slice(0, 4);
    log.innerHTML = recent.map((e) => `<div class="log-line ${e.kind}">${e.text}</div>`).join('');

    this.refreshGodPanel();
    this.updateChronicle();
    this.updateCollapse();
  }

  updateChronicle() {
    if (!this.chronicleEl) {
      const el = document.createElement('aside');
      el.id = 'chronicle';
      document.body.appendChild(el);
      this.chronicleEl = el;
    }
    if (!this.chronicleOpen) {
      this.chronicleEl.classList.remove('open');
      return;
    }
    const list = this.sim.archive.slice(0, 12);
    this.chronicleEl.classList.add('open');
    this.chronicleEl.innerHTML = `
      <div class="panel-head"><b>📜 Летопись героев</b><button id="ch-close" class="x">✕</button></div>
      ${list.length === 0 ? '<div class="gp-empty">Пока никто не пал. Возвышай муравьёв — и они оставят след.</div>' : ''}
      ${list
        .map(
          (h) => `<div class="ch-hero">
            <div class="ch-name">${escapeHtml(h.name)}</div>
            <div class="ch-meta">${casteName(h.caste)} · ${h.powers.map((p) => (POWER_INFO as any)[p]?.name ?? p).join(', ') || 'без сил'}</div>
            <div class="ch-stats">⛏ ${h.dug} · 🌰 ${h.delivered} · ⚔ ${h.fights} · ${h.cause === 'age' ? 'умер от старости' : h.cause === 'starve' ? 'умер от голода' : 'погиб в бою'}</div>
          </div>`,
        )
        .join('')}
    `;
    this.chronicleEl.querySelector('#ch-close')!.addEventListener('click', () => {
      this.chronicleOpen = false;
    });
  }

  updateCollapse() {
    if (!this.sim.collapsed) return;
    if (document.getElementById('collapse')) return;
    const ids = this.rollMutations(3);
    const el = document.createElement('div');
    el.id = 'collapse';
    el.className = 'collapse';
    el.innerHTML = `
      <div class="col-box">
        <div class="col-title">🐜 Колония погибла</div>
        <div class="col-sub">Муравейник прожил ${this.sim.stats.day} дней и оставил ${this.sim.archive.length} записей в летописи.</div>
        <div class="col-hint">Выбери мутацию — она останется с новой колонией навсегда.</div>
        <div class="col-muts">
          ${ids
            .map(
              (id) => `<button class="col-mut" data-mut="${id}">
              <b>${MUTATIONS[id].name}</b><span>${MUTATIONS[id].desc}</span>
            </button>`,
            )
            .join('')}
        </div>
        <div class="col-actions">
          <button class="gp-btn" id="col-look">Остаться и смотреть</button>
        </div>
      </div>
    `;
    document.body.appendChild(el);
    el.querySelectorAll<HTMLButtonElement>('[data-mut]').forEach((b) => {
      b.onclick = () => this.cb.restartWithMutation(b.dataset.mut as MutationId);
    });
    el.querySelector('#col-look')!.addEventListener('click', () => {
      this.sim.collapsed = false;
      el.remove();
    });
  }

  rollMutations(n: number): MutationId[] {
    const all = Object.keys(MUTATIONS) as MutationId[];
    const pool = all.filter((m) => !this.sim.mutations.includes(m));
    const out: MutationId[] = [];
    while (out.length < n && pool.length) out.push(pool.splice(Math.floor(Math.random() * pool.length), 1)[0]);
    return out;
  }

  openChronicle() {
    this.chronicleOpen = !this.chronicleOpen;
  }

  chronicleEl: HTMLElement | null = null;
  chronicleOpen = false;

  refreshGodPanel() {
    if (!this.godPanelOpen) return;
    const a = this.sim.selectedAnt();
    const g = this.el.god;
    if (!a) {
      g.innerHTML = `
        <div class="gp-head"><b>Режим бога</b><button id="btn-close-god" class="x">✕</button></div>
        <div class="gp-empty">Ткни муравья инструментом «Осмотр», чтобы дать ему имя, характер, силу — или возвысить его.</div>
        <div class="gp-sep"></div>
        <div class="gp-section">
          <div class="gp-title">Создать героя с нуля</div>
          <div class="gp-hint">Стоимость: 40 еды. Новый герой родится у матки.</div>
          <button id="gp-spawn" class="gp-btn big">✨ Призвать героя</button>
        </div>
      `;
      g.querySelector('#btn-close-god')!.addEventListener('click', () => {
        this.godPanelOpen = false;
        g.classList.remove('open');
      });
      g.querySelector('#gp-spawn')!.addEventListener('click', () => this.cb.spawnHero());
      return;
    }
    const powers = Object.keys(POWER_INFO) as HeroPower[];
    g.innerHTML = `
      <div class="gp-head"><b>Режим бога</b><button id="btn-close-god" class="x">✕</button></div>
      <div class="gp-ant">
        <div class="gp-name">${a.hero ? '★ ' : ''}${escapeHtml(a.name || casteName(a.caste))}</div>
        <div class="gp-meta">${casteName(a.caste)} · здоровье ${Math.round(a.hp * 100)}% · возраст ${Math.round(a.age)}с</div>
        <div class="gp-stats">
          <span>⛏ ${a.digTiles}</span><span>🌰 ${Math.round(a.delivered)}</span>
          <span>⚔ ${a.fights}</span><span>🥚 ${a.meals}</span>
        </div>
        ${a.personality ? `<div class="gp-pers">${escapeHtml(a.personality)}</div>` : ''}
      </div>
      <div class="gp-row">
        <input id="gp-name" class="gp-input" maxlength="28" placeholder="Имя муравья" value="${escapeAttr(a.name)}" />
        <button id="gp-rename" class="gp-btn">ОК</button>
      </div>
      <div class="gp-title">Характер</div>
      <select id="gp-pers" class="gp-input">
        <option value="">— обычный работяга —</option>
        ${PERSONALITIES.map(
          (p) => `<option value="${escapeAttr(p)}" ${a.personality === p ? 'selected' : ''}>${escapeHtml(p)}</option>`,
        ).join('')}
      </select>
      <div class="gp-title">Силы (можно несколько)</div>
      <div class="gp-powers">
        ${powers
          .map(
            (p) => `
          <button class="pw ${a.powers.includes(p) ? 'on' : ''}" data-pw="${p}" title="${POWER_INFO[p].desc}">
            <span class="pw-dot" style="background:${POWER_INFO[p].color}"></span>${POWER_INFO[p].name}
          </button>`,
          )
          .join('')}
      </div>
      <div class="gp-actions">
        ${a.hero ? '' : '<button id="gp-promote" class="gp-btn big">✨ Возвысить (40 еды)</button>'}
        <button id="gp-follow" class="gp-btn">🎯 Следить</button>
        <button id="gp-kill" class="gp-btn danger">☠ Отпустить</button>
      </div>
    `;
    g.querySelector('#btn-close-god')!.addEventListener('click', () => {
      this.godPanelOpen = false;
      g.classList.remove('open');
    });
    g.querySelector('#gp-rename')!.addEventListener('click', () => {
      const v = (g.querySelector('#gp-name') as HTMLInputElement).value;
      this.cb.setName(v);
    });
    (g.querySelector('#gp-pers') as HTMLSelectElement).addEventListener('change', (e) => {
      this.cb.setPersonality((e.target as HTMLSelectElement).value);
    });
    g.querySelectorAll<HTMLButtonElement>('[data-pw]').forEach((b) => {
      b.onclick = () => {
        const p = b.dataset.pw as HeroPower;
        const on = !a!.powers.includes(p);
        this.cb.setPower(p, on);
        this.refreshGodPanel();
      };
    });
    const promo = g.querySelector('#gp-promote');
    if (promo) promo.addEventListener('click', () => this.cb.promoteSelected());
    g.querySelector('#gp-follow')!.addEventListener('click', () => {
      this.cb.centerOn(a!.x, a!.y);
    });
    g.querySelector('#gp-kill')!.addEventListener('click', () => {
      if (!a) return;
      this.sim.killAnt(a, 'age');
      this.sim.selectedAntId = null;
      this.refreshGodPanel();
    });
  }

  showTooltip(html: string, x: number, y: number) {
    const t = this.el.tooltip;
    t.innerHTML = html;
    t.style.left = x + 'px';
    t.style.top = y + 'px';
    t.classList.add('show');
  }

  hideTooltip() {
    this.el.tooltip.classList.remove('show');
  }
}

function casteName(c: string) {
  return (
    {
      digger: 'Копатель',
      forager: 'Фуражир',
      soldier: 'Солдат',
      nurse: 'Нянька',
      scout: 'Разведчик',
      queen: 'Матка',
    } as Record<string, string>
  )[c] ?? c;
}

function escapeHtml(s: string) {
  return s.replace(/[&<>"]/g, (c) => ({ '&': '&amp;', '<': '&lt;', '>': '&gt;', '"': '&quot;' })[c]!);
}
function escapeAttr(s: string) {
  return escapeHtml(s).replace(/'/g, '&#39;');
}
