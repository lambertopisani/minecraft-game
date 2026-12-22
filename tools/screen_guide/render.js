// Draws the labelled "how to read the screen" picture from a 16:9 screenshot.
//   node tools/screen_guide/render.js screenshot.png docs/images/game-screen.png
// Needs Playwright (npm install playwright).
const fs = require('fs');
const path = require('path');
const { chromium } = require('playwright');

(async () => {
  const [shot, out] = process.argv.slice(2);
  const picture = 'data:image/png;base64,' + fs.readFileSync(shot).toString('base64');
  const html = fs.readFileSync(path.join(__dirname, 'screen_guide.html'), 'utf8').replace('SCREENSHOT', picture);
  const browser = await chromium.launch();
  const page = await browser.newPage({ viewport: { width: 1360, height: 800 }, deviceScaleFactor: 2 });
  await page.setContent(html);
  await page.screenshot({ path: out, fullPage: true });
  await browser.close();
})();
