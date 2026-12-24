// Draws the labelled guides, in every language, from the pictures that
// game/tests/guide_shots.gd takes. The texts are in pages.js.
//   node tools/screen_guide/render.js <folder with pictures> docs/guide [folder for PDFs]
// Needs Playwright (npm install playwright).
const fs = require('fs');
const path = require('path');
const { chromium } = require('playwright');
const pages = require('./pages.js');

const NAMES = { en: 'Block Island guide', es: 'Guia de Block Island' };
const PLAY = {
  goal: { en: 'The goal', es: 'El objetivo' },
  how: { en: 'How to play', es: 'Cómo se juega' },
  points: { en: 'Points', es: 'Puntos' },
};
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
.legend div{display:flex;gap:14px;font-size:19px;line-height:1.4}
.play{display:grid;grid-template-columns:3fr 5fr 3fr;gap:16px;margin-bottom:22px}
.play div{background:#fff;border:3px solid #1d3557;border-radius:14px;padding:12px 16px;font-size:18px;line-height:1.5}
.play b.head{display:block;font-size:20px;margin-bottom:4px}
.play .goal{background:#fff3c4}
.play .points{background:#d9f2e0}
k{display:inline-block;background:#1d3557;color:#fff;font-weight:bold;font-size:.85em;line-height:1.3;border-radius:6px;padding:1px 8px}
table{width:100%;border-collapse:separate;border-spacing:0;border:3px solid #1d3557;border-radius:14px;overflow:hidden;font-size:18px;line-height:1.5}
th,td{text-align:left;vertical-align:top;padding:12px 16px;background:#fff;border-top:2px solid #cfe3f5}
th{background:#1d3557;color:#fff;border-top:0;font-size:20px}
td:first-child{font-weight:bold;font-size:20px;width:190px}
td:nth-child(2){background:#fff3c4;width:250px}
td:last-child{background:#d9f2e0;width:290px}`;

// The goal, how to play and the points of one way to play, above its picture.
function play(mode, language) {
  return `<div class="play">${Object.keys(PLAY).map((k) => `<div class="${k}"><b class="head">${PLAY[k][language]}</b>${mode[k][language]}</div>`).join('')}</div>`;
}

// All ways to play in one table, instead of a picture.
function table(modes, language) {
  const keys = Object.keys(PLAY);
  const rows = modes.map((m, i) => `<tr><td>${i + 1}. ${m.name[language]}</td>${keys.map((k) => `<td>${m[k][language]}</td>`).join('')}</tr>`);
  return `<table><tr><th></th>${keys.map((k) => `<th>${PLAY[k][language]}</th>`).join('')}</tr>${rows.join('')}</table>`;
}

function section(page, language, shots) {
  const mark = (x, i, at = '') => `<span class="n${x === null ? ' note' : ''}"${at}>${x === null ? '!' : i + 1}</span>`;
  const legend = `<div class="legend">${page.points.map(([x, , text], i) => `<div>${mark(x, i)}<span>${text[language]}</span></div>`).join('\n')}</div>`;
  if (page.modes) return `<section><h1>${page.title[language]}</h1>${table(page.modes, language)}${legend}</section>`;
  const picture = fs.readFileSync(path.join(shots, `${page.id}-${language}.png`)).toString('base64');
  return `<section><h1>${page.title[language]}</h1>${page.play ? play(page.play, language) : ''}
<div class="shot"><img src="data:image/png;base64,${picture}">
${page.extra ? `<div class="f3">${page.extra[language]}</div>` : ''}
${page.points.map(([x, y], i) => (x === null ? '' : mark(x, i, ` style="left:${x}px;top:${y}px"`))).join('')}</div>
${legend}</section>`;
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
