// يحوّل ملفات HTML بهذا المجلد إلى PDF وPNG (معاينة) داخل ../pdf
// التشغيل: node render.js
const { chromium } = require('playwright');
const path = require('path');
const fs = require('fs');

const files = [
  ['01-tawari.html', '01-tawari-hard-days-guide'],
  ['02-dollar.html', '02-dollar-exchange-kids-card'],
  ['03-qaren.html', '03-price-tracking-sheet'],
  ['04-amaan.html', '04-family-digital-safety-card'],
  ['05-card.html', '05-balance-game-sheet'],
  ['06-ihtifal.html', '06-new-year-celebration-ideas'],
  ['07-shahar.html', '07-family-no-buy-month'],
  ['08-yom.html', '08-wait-a-day-card'],
  ['09-itnashar.html', '09-annual-expenses-by-12'],
];

(async () => {
  const out = path.join(__dirname, '..', 'pdf');
  const preview = process.argv[2];
  fs.mkdirSync(out, { recursive: true });
  if (preview) fs.mkdirSync(preview, { recursive: true });
  const browser = await chromium.launch();
  const page = await browser.newPage({ viewport: { width: 794, height: 1123 } });
  for (const [src, name] of files) {
    await page.goto('file://' + path.join(__dirname, src));
    await page.evaluate(() => document.fonts.ready);
    await page.pdf({ path: path.join(out, name + '.pdf'), format: 'A4', printBackground: true, preferCSSPageSize: true });
    if (preview) await page.screenshot({ path: path.join(preview, name + '.png'), fullPage: true });
    console.log('ok', name);
  }
  await browser.close();
})();
