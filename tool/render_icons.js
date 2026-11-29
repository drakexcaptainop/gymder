// Genera los íconos y las imágenes de lanzamiento desde el logo.
// Uso (desde la raíz del repo): node tool/render_icons.js
// Necesita Chrome o Chromium. Lo busca en la caché de Playwright o en
// /Applications; también se puede indicar con CHROME=/ruta/al/binario.
// En macOS, quita el canal alfa de los íconos de iOS con `sips`.
const { execFileSync } = require('child_process');
const fs = require('fs');
const os = require('os');
const path = require('path');

const root = process.cwd();

const glyph = (fg, spark) => `
  <g fill="none" stroke="${fg}" stroke-width="119.8" stroke-linecap="round" stroke-linejoin="round">
    <path d="M685.75 304.94 A270.3 270.3 0 1 0 782.3 512 L542.7 512"/>
  </g>
  <circle cx="757" cy="397.8" r="41" fill="${spark}"/>`;
const svg = (body) =>
  `<svg xmlns="http://www.w3.org/2000/svg" viewBox="0 0 1024 1024" width="100%" height="100%">${body}</svg>`;
const variants = {
  // Android heredado: cuadrado redondeado con esquinas transparentes.
  rounded: svg(`<rect width="1024" height="1024" rx="286.7" fill="#0B1F3A"/>${glyph('#B6F23A', '#22D3EE')}`),
  // iOS: a sangre y sin transparencia (el sistema aplica la máscara).
  full: svg(`<rect width="1024" height="1024" fill="#0B1F3A"/>${glyph('#B6F23A', '#22D3EE')}`),
  // Android adaptativo: solo el glifo dentro de la zona segura (66/108).
  foreground: svg(`<g transform="translate(512 512) scale(.8) translate(-512 -512)">${glyph('#B6F23A', '#22D3EE')}</g>`),
  // Pantalla de lanzamiento sobre navy: logo invertido.
  launch: svg(`<rect width="1024" height="1024" rx="286.7" fill="#B6F23A"/>${glyph('#0B1F3A', '#0B1F3A')}`),
};

const jobs = [];
const android = { mdpi: 1, hdpi: 1.5, xhdpi: 2, xxhdpi: 3, xxxhdpi: 4 };
for (const [d, k] of Object.entries(android)) {
  const res = 'android/app/src/main/res';
  jobs.push(['rounded', 48 * k, `${res}/mipmap-${d}/ic_launcher.png`]);
  jobs.push(['foreground', 108 * k, `${res}/mipmap-${d}/ic_launcher_foreground.png`]);
  jobs.push(['launch', 72 * k, `${res}/drawable-${d}/launch_logo.png`]);
}
const ios = 'ios/Runner/Assets.xcassets/AppIcon.appiconset';
for (const [pt, scales] of [[20, [1, 2, 3]], [29, [1, 2, 3]], [40, [1, 2, 3]], [60, [2, 3]], [76, [1, 2]], [83.5, [2]], [1024, [1]]]) {
  for (const s of scales) jobs.push(['full', pt * s, `${ios}/Icon-App-${pt}x${pt}@${s}x.png`]);
}
const li = 'ios/Runner/Assets.xcassets/LaunchImage.imageset';
jobs.push(['launch', 72, `${li}/LaunchImage.png`], ['launch', 144, `${li}/LaunchImage@2x.png`], ['launch', 216, `${li}/LaunchImage@3x.png`]);
jobs.push(['rounded', 512, 'tool/app_icon_preview.png']);

function findChrome() {
  if (process.env.CHROME) return process.env.CHROME;
  const caches = [
    path.join(os.homedir(), 'Library/Caches/ms-playwright'),
    path.join(os.homedir(), '.cache/ms-playwright'),
    '/opt/pw-browsers',
  ];
  const candidates = [];
  for (const cache of caches) {
    if (!fs.existsSync(cache)) continue;
    for (const dir of fs.readdirSync(cache).sort().reverse()) {
      const base = path.join(cache, dir);
      candidates.push(
        path.join(base, 'chrome-headless-shell-mac-arm64/chrome-headless-shell'),
        path.join(base, 'chrome-headless-shell-mac-x64/chrome-headless-shell'),
        path.join(base, 'chrome-headless-shell-linux64/chrome-headless-shell'),
        path.join(base, 'chrome-linux/chrome'),
      );
    }
  }
  candidates.push(
    '/Applications/Google Chrome.app/Contents/MacOS/Google Chrome',
    '/Applications/Chromium.app/Contents/MacOS/Chromium',
  );
  const found = candidates.find((file) => fs.existsSync(file));
  if (!found) throw new Error('No encontré Chrome. Indica la ruta con CHROME=...');
  return found;
}

const chrome = findChrome();
const tmp = fs.mkdtempSync(path.join(os.tmpdir(), 'gymtastic-icons-'));
for (const [variant, px, out] of jobs) {
  const html = path.join(tmp, `${variant}.html`);
  fs.writeFileSync(
    html,
    `<html><body style="margin:0;background:transparent;width:${px}px;height:${px}px">${variants[variant]}</body></html>`,
  );
  const target = path.join(root, out);
  fs.mkdirSync(path.dirname(target), { recursive: true });
  execFileSync(chrome, [
    '--headless',
    '--disable-gpu',
    '--hide-scrollbars',
    '--force-device-scale-factor=1',
    // Chrome se niega a arrancar como root en Linux sin esta opción.
    ...(process.platform === 'linux' && process.getuid() === 0 ? ['--no-sandbox'] : []),
    `--window-size=${px},${px}`,
    `--default-background-color=${variant === 'full' ? '0B1F3AFF' : '00000000'}`,
    `--screenshot=${target}`,
    `file://${html}`,
  ], { stdio: 'ignore' });
  // La App Store rechaza íconos con canal alfa.
  if (variant === 'full' && process.platform === 'darwin') {
    const jpg = path.join(tmp, 'opaque.jpg');
    execFileSync('sips', ['-s', 'format', 'jpeg', '-s', 'formatOptions', '100', target, '--out', jpg], { stdio: 'ignore' });
    execFileSync('sips', ['-s', 'format', 'png', jpg, '--out', target], { stdio: 'ignore' });
  }
}
fs.rmSync(tmp, { recursive: true, force: true });
console.log(`rendered ${jobs.length} con ${chrome}`);
