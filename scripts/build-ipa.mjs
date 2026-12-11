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

// The iOS shell markup is taken from index.html so the two can never drift apart
// (a missing button here used to crash bind() and leave a black canvas).
function buildShell() {
  const src = readFileSync('index.html', 'utf8');
  const body = src
    .slice(src.indexOf('<body>') + 6, src.lastIndexOf('</body>'))
    // drop the module <script> tag: the bundle is injected separately as an IIFE
    .replace(/<script[^>]*type="module"[^>]*><\/script>/gi, '')
    .replace(/<script[^>]*src=[^>]*><\/script>/gi, '');
  return body.trim();
}
const shell = buildShell();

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
${shell}
<script>${jsCode.replace(/<\/script>/gi, '<\\/script>')}</script>
</body>
</html>
`;

writeFileSync(join(OUT, 'index.html'), html);
rmSync(dir, { recursive: true, force: true });
const kb = (statSync(join(OUT, 'index.html')).size / 1024).toFixed(0);
console.log(`✅ ${OUT}/index.html — ${kb} KB, self-contained`);
