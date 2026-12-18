'use strict';

const assert = require('node:assert/strict');
const path = require('node:path');
const {chromium} = require('playwright-core');

const url = 'https://study.test/';
const report = path.join(__dirname, '..', 'docs', 'credit-study.html');

async function checkControls(page) {
  const slider = page.locator('#cutoff');
  async function counts(cutoff, tp, fp) {
    assert.equal(await slider.inputValue(), String(cutoff));
    for (const [id, value] of [['#history-tp', tp], ['#history-fp', fp]]) {
      const displayed = await page.locator(id).innerText();
      assert.equal(displayed.trim().replaceAll(',', ''), String(value), id + ' at ' + cutoff + '%');
    }
  }

  await counts(25, 746, 675);
  await slider.press('Home');
  await counts(0, 1327, 4673);
  await slider.press('End');
  await counts(100, 0, 0);
  await slider.fill('49');
  await slider.press('ArrowRight');
  await counts(50, 483, 208);
  await slider.fill('25');
  await counts(25, 746, 675);

  await page.locator('#month-3').click();
  assert.match(await page.locator('#cv-value').innerText(), /0\.7669/);
  await page.locator('#cal-model').selectOption('history');
  await page.locator('#cal-model').selectOption('snapshot');
  assert.match(await page.locator('#slope').innerText(), /1\.004/);
}

async function auditViewport(page, width) {
  await page.setViewportSize({width, height: 900});
  return page.evaluate(async () => {
    await document.fonts.ready;
    await new Promise(requestAnimationFrame);
    const root = document.documentElement;
    const issues = [];
    if (root.scrollWidth > root.clientWidth) issues.push('Content width ' + root.scrollWidth);
    // Select WCAG 2.0–2.2 levels A and AA, excluding experimental and best-practice rules.
    const rules = axe.getRules().filter(({tags}) =>
      tags.some(tag => /^wcag2[12]?aa?$/.test(tag)) &&
      !tags.includes('experimental') && !tags.includes('best-practice')
    ).map(rule => rule.ruleId);
    if (!rules.length) throw new Error('No WCAG checks selected');
    const {violations} = await axe.run(document, {runOnly: {type: 'rule', values: rules}});
    for (const {id, nodes} of violations) {
      for (const node of nodes.slice(0, 3)) {
        issues.push([id, node.target.join(' '), node.failureSummary].join(' '));
      }
    }
    return issues.map(issue => [root.lang, root.clientWidth, issue].join(' '));
  });
}

async function check() {
  const browser = await chromium.launch({
    executablePath: process.env.CHROME_PATH || '/usr/bin/chromium', headless: true,
  });
  try {
    const page = await browser.newPage({serviceWorkers: 'block', reducedMotion: 'reduce'});
    const errors = [];
    page.on('pageerror', error => errors.push(error.message));
    await page.route('**/*', route => {
      const request = route.request();
      if (request.url() === url && request.isNavigationRequest() && request.method() === 'GET') {
        return route.fulfill({path: report, contentType: 'text/html; charset=utf-8'});
      }
      errors.push('Unexpected request ' + request.url());
      return route.abort();
    });
    await page.addInitScript({path: require.resolve('axe-core/axe.min.js')});
    await page.goto(url);
    assert.ok(await page.evaluate(async () => {
      await document.fonts.ready;
      return [...document.fonts].length === 4 && [...document.fonts].every(f => f.status === 'loaded');
    }), 'Embedded fonts failed to load');
    await page.locator('details').evaluateAll(items => items.forEach(el => el.open = true));
    for (const lang of ['en', 'zh-Hant']) {
      assert.equal(await page.locator('html').getAttribute('lang'), lang);
      await checkControls(page);
      for (const width of [320, 390, 768, 1280]) {
        errors.push(...await auditViewport(page, width));
      }
      await page.locator('#lang').click();
    }
    assert.equal(await page.locator('html').getAttribute('lang'), 'en');
    assert.deepEqual(errors, []);
    console.log('Report passed offline interaction, layout and automated WCAG checks in both languages.');
  } finally {
    await browser.close();
  }
}

check().catch(error => { console.error(error); process.exitCode = 1; });
