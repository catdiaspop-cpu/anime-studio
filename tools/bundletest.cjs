// Load the REAL single-file bundle produced for the IPA inside jsdom with a fake canvas
const { JSDOM, VirtualConsole } = require('jsdom');
const fs = require('fs');
const html = fs.readFileSync('dist-ipa/index.html', 'utf8');

const errors = [];
const vc = new VirtualConsole();
vc.on('jsdomError', (e) => errors.push('jsdomError: ' + (e.stack || e.message)));
vc.on('error', (...a) => errors.push('console.error: ' + a.join(' ')));

const dom = new JSDOM('<!doctype html><html><body></body></html>', {
  runScripts: 'dangerously',
  pretendToBeVisual: true,
  virtualConsole: vc,
  url: 'file:///app/www/index.html',
});

const { window } = dom;
// canvas 2d stub  (must be installed BEFORE the game script runs)
window.HTMLCanvasElement.prototype.getContext = function (type) {
  if (type !== '2d') return null;
  const noop = () => {};
  const grad = { addColorStop: noop };
  return {
    canvas: this,
    fillStyle: '#000', strokeStyle: '#000', lineWidth: 1, globalAlpha: 1,
    globalCompositeOperation: 'source-over', font: '', textAlign: 'left',
    imageSmoothingEnabled: true, lineCap: 'butt',
    save: noop, restore: noop, setTransform: noop, translate: noop, scale: noop, rotate: noop,
    fillRect: noop, strokeRect: noop, clearRect: noop, beginPath: noop, closePath: noop,
    moveTo: noop, lineTo: noop, quadraticCurveTo: noop, arc: noop, ellipse: noop,
    fill: noop, stroke: noop, drawImage: noop, fillText: noop, measureText: () => ({ width: 10 }),
    setLineDash: noop, createLinearGradient: () => grad, createRadialGradient: () => grad,
  };
};
window.HTMLCanvasElement.prototype.getBoundingClientRect = function () {
  return { width: 1400, height: 900, left: 0, top: 0, right: 1400, bottom: 900, x: 0, y: 0 };
};
Object.defineProperty(window.HTMLElement.prototype, 'offsetWidth', { get: () => 100 });

// now inject the real bundle
const script = window.document.createElement('script');
script.textContent = [...html.matchAll(/<script>([\s\S]*?)<\/script>/g)].map((m) => m[1]).join('\n;\n');
window.document.body.innerHTML = html.slice(html.indexOf('<body>') + 6, html.lastIndexOf('</body>'));
window.document.body.appendChild(script);

let frames = 0;
const origRAF = window.requestAnimationFrame;
window.requestAnimationFrame = (cb) => {
  if (frames++ > 120) return 0; // let it run ~120 frames then stop
  return setTimeout(() => cb(performance.now() + frames * 16), 0);
};

setTimeout(() => {
  const canvas = window.document.getElementById('game');
  const hud = window.document.getElementById('hud-left');
  const hudText = (hud && hud.textContent) || '';
  console.log('--- frames scheduled:', frames);
  console.log('--- canvas size:', canvas.width, 'x', canvas.height);
  console.log('--- hud rendered:', hudText.trim().length > 0, JSON.stringify(hudText.slice(0, 60)));
  console.log('--- errors:', errors.length);
  for (const e of errors.slice(0, 6)) console.log(e.split('\n').slice(0, 6).join('\n'));
  const ok = errors.length === 0 && frames > 0 && hudText.trim().length > 0;
  console.log(ok ? 'SMOKE OK' : 'SMOKE FAIL');
  process.exit(ok ? 0 : 1);
}, 6000);
