// يصدّر: catalog.png (معاينة) و print-A3-300dpi.png (ملف الطباعة الشفاف)
const { chromium } = require('playwright');
const path = require('path');
(async () => {
  const browser = await chromium.launch();
  const scale = Number(process.argv[2] || 3.125); // 1123px × 3.125 ≈ 3508px = A3 بدقة 300
  const page = await browser.newPage({ viewport: { width: 1123, height: 1587 }, deviceScaleFactor: scale });
  await page.goto('file://' + path.join(__dirname, 'sheet.html'));
  await page.evaluate(() => document.fonts.ready);
  await page.screenshot({ path: path.join(__dirname, 'catalog.png') });
  await page.evaluate(() => document.body.classList.add('print'));
  await page.screenshot({ path: path.join(__dirname, 'print-A3-300dpi.png'), omitBackground: true });
  await browser.close();
})();
