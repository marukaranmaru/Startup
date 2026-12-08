// Takes README screenshots of the DEMO web build.
// Usage: node tool/screenshots.mjs http://localhost:8080 docs/screenshots
import { chromium } from 'playwright';
import { mkdirSync } from 'node:fs';

const base = process.argv[2] ?? 'http://localhost:8080';
const out = process.argv[3] ?? 'docs/screenshots';
mkdirSync(out, { recursive: true });

const shots = [
  ['01-welcome', '?shot=welcome'],
  ['02-sign-up', '?shot=signup'],
  ['03-sign-in', '?shot=login'],
  ['04-home', '?shot=home'],
  ['05-result-spread', '?shot=result&code=0000000000017'],
  ['06-result-spread-details', '?shot=result&code=0000000000017', 850],
  ['07-result-spread-more', '?shot=result&code=0000000000017', 1700],
  ['08-result-oats', '?shot=result&code=0000000000055'],
  ['09-result-cola', '?shot=result&code=0000000000048'],
  ['10-result-ham', '?shot=result&code=0000000000062'],
  ['11-history', '?shot=history'],
  ['12-profile', '?shot=profile'],
  ['13-guest-home', '?shot=home&guest=1'],
  ['14-food-explorer', '?shot=foods'],
  ['15-dark-home', '?shot=home&theme=dark'],
  ['16-dark-result', '?shot=result&code=0000000000017&theme=dark'],
  ['17-dark-profile', '?shot=profile&theme=dark'],
];

const browser = await chromium.launch();
const ctx = await browser.newContext({ viewport: { width: 412, height: 915 }, deviceScaleFactor: 2 });
for (const [name, query, scroll] of shots) {
  const page = await ctx.newPage();
  await page.goto(base + '/' + query, { waitUntil: 'networkidle' });
  await page.waitForSelector('flt-glass-pane, flutter-view', { timeout: 60000 });
  await page.waitForTimeout(3500);
  if (scroll) {
    await page.mouse.move(206, 500);
    let left = scroll;
    while (left > 0) {
      await page.mouse.wheel(0, Math.min(200, left));
      left -= 200;
      await page.waitForTimeout(120);
    }
    await page.waitForTimeout(1200);
  }
  await page.screenshot({ path: `${out}/${name}.png` });
  console.log('saved', name);
  await page.close();
}
await browser.close();
