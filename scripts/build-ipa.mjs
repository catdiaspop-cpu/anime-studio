// Bundles the game into ONE self-contained index.html so it works from file://
// inside the WKWebView shell (no ES modules, no external requests).
import { build } from 'vite';
import { mkdirSync, readdirSync, readFileSync, rmSync, statSync, writeFileSync } from 'node:fs';
import { join } from 'node:path';

const OUT = 'dist-ipa';
rmSync(OUT, { recursive: true, force: true });
mkdirSync(OUT, { recursive: true });

await build({
  configFile: false,
  base: './',
  logLevel: 'warn',
  build: {
    target: 'es2019',
    outDir: 'dist-intermediate',
    emptyOutDir: true,
    modulePreload: false,
    cssCodeSplit: false,
    assetsInlineLimit: 100_000_000,
    minify: 'esbuild',
    rollupOptions: {
      output: {
        format: 'iife',
        inlineDynamicImports: true,
        entryFileNames: 'game.js',
        assetFileNames: 'game.[ext]',
      },
    },
  },
});

const dir = 'dist-intermediate';
const files = readdirSync(dir);
const js = files.find((f) => f.endsWith('.js'));
const css = files.find((f) => f.endsWith('.css'));
if (!js) throw new Error('no js bundle produced');

const jsCode = readFileSync(join(dir, js), 'utf8');
const cssCode = css ? readFileSync(join(dir, css), 'utf8') : '';

// Offline fonts: the CDN import will fail without internet, so strip it and fall back
// to a monospace stack. Keeps the IPA fully self-contained.
const cssClean = cssCode
  .replace(/@import url\([^)]*\);?/g, '')
  .replace(/font-family:\s*'Press Start 2P',\s*/g, 'font-family: ');

const html = `<!doctype html>
<html lang="ru">
<head>
<meta charset="UTF-8" />
<meta name="viewport" content="width=device-width, initial-scale=1.0, maximum-scale=1.0, user-scalable=no, viewport-fit=cover" />
<meta name="apple-mobile-web-app-capable" content="yes" />
<meta name="apple-mobile-web-app-status-bar-style" content="black-translucent" />
<meta name="theme-color" content="#0a0b0d" />
<title>Муравейник</title>
<style>
${cssClean}
:root{--safe-top:env(safe-area-inset-top,0px);--safe-bottom:env(safe-area-inset-bottom,0px)}
</style>
</head>
<body>
<canvas id="game"></canvas>
<header id="topbar">
  <div class="brand"><span class="logo">🐜</span><span class="brand-t">МУРАВЕЙНИК</span></div>
  <div class="top-actions">
    <button id="btn-home" title="К центру гнезда">🏠</button>
    <button id="btn-layers" title="Слои">🗂</button>
    <button id="btn-chronicle" title="Летопись героев">📜</button>
    <button id="btn-god" title="Режим бога">✨</button>
    <button id="btn-speed" title="Скорость">1×</button>
    <button id="btn-pause" title="Пауза">⏸</button>
  </div>
</header>
<div id="hud-left"></div>
<div id="event-log"></div>
<div id="toolbar"></div>
<aside id="side-panel" class="open">
  <div class="panel-head"><b>Слои</b><button id="btn-close-panel" class="x">✕</button></div>
  <button class="layer-btn" data-field="pheromones">🌿 Феромоны</button>
  <button class="layer-btn" data-field="dig">⛏ Приказы копать</button>
  <button class="layer-btn" data-field="labels">🏷 Имена героев</button>
  <div class="panel-sep"></div>
  <div class="panel-hint"><b>Управление</b><br />Тап — инструмент<br />Два пальца — двигать карту<br />Щипок — зум</div>
  <div class="panel-sep"></div>
  <button id="btn-reset" class="layer-btn danger">🧨 Новый муравейник</button>
</aside>
<aside id="god-panel"></aside>
<div id="toast"></div>
<div id="tooltip"></div>
<div id="fps"></div>
<div id="build-menu" class="build-menu"></div>
<script>${jsCode.replace(/<\/script>/gi, '<\\/script>')}</script>
</body>
</html>
`;

writeFileSync(join(OUT, 'index.html'), html);
rmSync(dir, { recursive: true, force: true });
const kb = (statSync(join(OUT, 'index.html')).size / 1024).toFixed(0);
console.log(`✅ ${OUT}/index.html — ${kb} KB, self-contained`);
