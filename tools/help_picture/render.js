// Redraws game/ui/help/*.png from help_picture.html. Only needed when the
// picture changes; the game itself just loads the finished PNG files.
//
//   cd tools/help_picture
//   npm install --no-save playwright @fontsource/fredoka
//   npx playwright install chromium
//   node render.js
const { chromium } = require('playwright');
const path = require('path');

const PICTURES = [
  { hash: 'picture', file: 'help_picture.png', width: 1280, height: 720, scale: 1.5 },
  { hash: 'button', file: 'help_button.png', width: 164, height: 78, scale: 2 },
  { hash: 'picture-es', file: 'help_picture_es.png', width: 1280, height: 720, scale: 1.5 },
  { hash: 'button-es', file: 'help_button_es.png', width: 164, height: 78, scale: 2 },
];

(async () => {
  const browser = await chromium.launch();
  for (const p of PICTURES) {
    const page = await browser.newPage({
      viewport: { width: p.width, height: p.height }, deviceScaleFactor: p.scale });
    await page.goto('file://' + path.join(__dirname, 'help_picture.html') + '#' + p.hash);
    await page.evaluate(() => document.fonts.load('600 20px F'));
    await page.screenshot({
      path: path.join(__dirname, '../../game/ui/help', p.file), omitBackground: true });
  }
  await browser.close();
})();
