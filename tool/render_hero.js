// Exporta tool/welcome_hero.svg a assets/images/welcome_hero.jpg (1080x1200).
const { chromium } = require('playwright');
const fs = require('fs');
const path = require('path');

(async () => {
  const root = path.resolve(__dirname, '..');
  const svg = fs.readFileSync(path.join(root, 'tool/welcome_hero.svg'), 'utf8');
  const browser = await chromium.launch();
  const page = await browser.newPage({ viewport: { width: 1080, height: 1200 }, deviceScaleFactor: 1 });
  await page.setContent(`<html><body style="margin:0;background:#0B1F3A">${svg}</body></html>`);
  await page.screenshot({ path: path.join(root, 'assets/images/welcome_hero.jpg'), type: 'jpeg', quality: 88, clip: { x: 0, y: 0, width: 1080, height: 1200 } });
  await browser.close();
})();
