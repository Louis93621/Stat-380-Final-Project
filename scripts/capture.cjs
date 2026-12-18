'use strict';

// Write the README screenshots from the built report:
// docs/report.png (English hero), docs/report-zh.png (Chinese hero) and docs/thresholds.png (threshold section at 25%).
const path = require('node:path');
const {chromium} = require('playwright-core');

const url = 'https://study.test/';
const docs = path.join(__dirname, '..', 'docs');
const report = path.join(docs, 'credit-study.html');

async function open(browser, width, height) {
  const page = await browser.newPage({viewport: {width, height}, deviceScaleFactor: 1, reducedMotion: 'reduce'});
  await page.route('**/*', route => {
    const request = route.request();
    if (request.url() === url && request.isNavigationRequest()) {
      return route.fulfill({path: report, contentType: 'text/html; charset=utf-8'});
    }
    return route.abort();
  });
  await page.goto(url);
  await page.evaluate(() => document.fonts.ready);
  return page;
}

async function capture() {
  const browser = await chromium.launch({
    executablePath: process.env.CHROME_PATH || '/usr/bin/chromium', headless: true,
  });
  try {
    const hero = await open(browser, 1440, 900);
    await hero.screenshot({path: path.join(docs, 'report.png')});
    await hero.locator('#lang').click();
    await hero.screenshot({path: path.join(docs, 'report-zh.png')});
    await hero.close();

    // The threshold panel, framed from the section opener, without the sticky header.
    const page = await open(browser, 1440, 900);
    const [top, bottom] = await page.evaluate(() => {
      document.querySelector('.masthead').style.position = 'static';
      const panel = document.querySelector('#threshold .counts').getBoundingClientRect();
      return [panel.top + window.scrollY, panel.bottom + window.scrollY];
    });
    const y = Math.round(top) - 26;
    if (bottom + 6 > y + 567) throw new Error('The threshold panel no longer fits the 1440 x 567 screenshot');
    const value = await page.locator('#cutoff').inputValue();
    if (value !== '25') throw new Error('Expected the default 25% cutoff, found ' + value);
    await page.screenshot({path: path.join(docs, 'thresholds.png'), fullPage: true,
      clip: {x: 0, y, width: 1440, height: 567}});
    await page.close();
    console.log('Wrote docs/report.png, docs/report-zh.png and docs/thresholds.png.');
  } finally {
    await browser.close();
  }
}

capture().catch(error => { console.error(error); process.exitCode = 1; });
