// Draws the labelled guides, in every language, from the pictures that
// game/tests/guide_shots.gd takes. The texts are in pages.js.
//   node tools/screen_guide/render.js <folder with pictures> docs/guide [folder for PDFs]
// Needs Playwright (npm install playwright).
const fs = require('fs');
const path = require('path');
const { chromium } = require('playwright');
const pages = require('./pages.js');

const NAMES = { en: 'Block Island guide', es: 'Guia de Block Island' };
const CSS = `
*{box-sizing:border-box}
body{margin:0;width:1360px;background:#f4faff;color:#1d3557;font-family:"DejaVu Sans",Arial,sans-serif}
section{padding:36px 40px 40px;break-after:page}
section:last-child{break-after:auto}
h1{font-size:32px;margin:0 0 20px}
.shot{position:relative;width:1280px;height:720px;border:4px solid #1d3557;border-radius:16px;overflow:hidden}
.shot img{width:1280px;height:720px;display:block;margin:-4px 0 0 -4px}
.n{display:inline-flex;align-items:center;justify-content:center;width:38px;height:38px;border-radius:50%;background:#1d3557;color:#fff;font-weight:bold;font-size:21px;border:3px solid #fff;flex:none}
.note{background:#ffd93d;color:#1d3557}
.shot .n{position:absolute;transform:translate(-50%,-50%)}
.f3{position:absolute;left:258px;top:122px;width:250px;height:66px;border:3px dashed #fff;border-radius:10px;background:#1d355799;color:#fff;font-size:16px;padding:20px 0 0 12px}
.legend{display:grid;grid-template-columns:1fr 1fr;gap:18px 40px;margin-top:26px}
.legend div{display:flex;gap:14px;font-size:19px;line-height:1.4}`;

function section(page, language, shots) {
  const picture = fs.readFileSync(path.join(shots, `${page.id}-${language}.png`)).toString('base64');
  const mark = (x, i, at = '') => `<span class="n${x === null ? ' note' : ''}"${at}>${x === null ? '!' : i + 1}</span>`;
  return `<section><h1>${page.title[language]}</h1>
<div class="shot"><img src="data:image/png;base64,${picture}">
${page.extra ? `<div class="f3">${page.extra[language]}</div>` : ''}
${page.points.map(([x, y], i) => (x === null ? '' : mark(x, i, ` style="left:${x}px;top:${y}px"`))).join('')}</div>
<div class="legend">${page.points.map(([x, , text], i) => `<div>${mark(x, i)}<span>${text[language]}</span></div>`).join('\n')}</div></section>`;
}

(async () => {
  const [shots, out, pdfs] = process.argv.slice(2);
  fs.mkdirSync(out, { recursive: true });
  const browser = await chromium.launch();
  const tab = await browser.newPage({ viewport: { width: 1360, height: 800 }, deviceScaleFactor: 1.5 });
  for (const language of Object.keys(NAMES)) {
    const body = pages.map((p) => section(p, language, shots)).join('');
    await tab.setContent(`<!DOCTYPE html><html lang="${language}"><head><meta charset="utf-8"><title>${NAMES[language]}</title><style>${CSS}</style></head><body>${body}</body></html>`);
    const parts = await tab.locator('section').all();
    for (let i = 0; i < parts.length; i++) {
      await parts[i].screenshot({ path: path.join(out, `${pages[i].id}-${language}.png`) });
    }
    if (pdfs) {
      const heights = await Promise.all(parts.map(async (s) => (await s.boundingBox()).height));
      await tab.pdf({ path: path.join(pdfs, `${NAMES[language]}.pdf`), printBackground: true, width: '1360px', height: `${Math.ceil(Math.max(...heights)) + 2}px` });
    }
  }
  await browser.close();
})();
