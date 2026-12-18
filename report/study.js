'use strict';

const byId = id => document.getElementById(id);
const data = JSON.parse(byId('data').textContent);
const scores = Object.fromEntries(data.summary_scores.map(row => [row.model, row]));
const windows = data.validation.filter(row => row.months && row.model !== 'extended');
const comparison = data.paired.find(row => row.reference === 'snapshot' && row.candidate === 'history');
const LANG_KEY = 'credit-study-language';
let zh = false;
let month = 6;
let firstDraw = true;
const t = (en, tw) => zh ? tw : en;
const fixed = (n, digits = 4) => n == null ? '—' : n.toFixed(digits);
const percent = n => n == null ? '—' : fixed(n * 100, 1) + '%';
const count = n => n.toLocaleString('en-US');
const set = (id, text) => { byId(id).textContent = text; };
const MINUS = '−';
const signed = (n, text) => (n > 0 ? '+' : n < 0 ? MINUS : '') + text;

// One set of model names, shared with the README.
const NAMES = {
  prevalence: ['Training event rate', '訓練違約率'],
  recent: ['Status only', '僅還款狀態'],
  snapshot: ['One-month snapshot', '單月快照'],
  history: ['Six-month history', '六個月歷史'],
  extended: ['Exploratory extension', '探索延伸模型']
};
const modelName = key => t(...NAMES[key]);
const MARKS = {
  snapshot: '<svg class="key-mark snapshot" width="12" height="12" viewBox="0 0 12 12" aria-hidden="true"><rect x="1.5" y="1.5" width="9" height="9"/></svg>',
  history: '<svg class="key-mark history" width="12" height="12" viewBox="0 0 12 12" aria-hidden="true"><circle cx="6" cy="6" r="4.8"/></svg>'
};

// Holdout facts come from the aggregate bands, not from retyped numbers.
const holdoutBands = data.reliability.filter(r => r.model === 'history');
const holdout = {
  accounts: holdoutBands.reduce((sum, r) => sum + r.n, 0),
  defaults: holdoutBands.reduce((sum, r) => sum + r.events, 0)
};
holdout.others = holdout.accounts - holdout.defaults;

function findings() {
  const d = comparison;
  set('before', fixed(scores.snapshot.auc));
  set('after', fixed(scores.history.auc));
  byId('gain').innerHTML = `<b>+${fixed(d.auc_gain)} AUC</b><span class="sep" aria-hidden="true">·</span><span class="ci">${t('95% CI','95% 信賴區間')} ${fixed(d.auc_lo)}–${fixed(d.auc_hi)}</span>`;
  set('serial', `No. ${String(holdout.accounts).padStart(5, '0')}·${String(holdout.defaults).padStart(5, '0')}`);
  const facts = t(
    `Held-out accounts ${count(holdout.accounts)} · defaults ${count(holdout.defaults)} · one-month snapshot ${fixed(scores.snapshot.auc)} · six-month history ${fixed(scores.history.auc)} · paired gain +${fixed(d.auc_gain)} · `,
    `測試帳戶 ${count(holdout.accounts)} · 違約 ${count(holdout.defaults)} · 單月快照 ${fixed(scores.snapshot.auc)} · 六個月歷史 ${fixed(scores.history.auc)} · 配對差異 +${fixed(d.auc_gain)} · `);
  set('microtext', facts.repeat(8));
  const boot = data.primary_bootstrap[0];
  const interval = `${fixed(boot.lower)}–${fixed(boot.upper)}`;
  set('intervals', t(
    `The headline interval uses paired DeLong estimates. A paired bootstrap with ${count(boot.draws)} stratified draws gives a 95% interval of ${interval}. Both hold the fitted models and test class counts fixed.`,
    `主結果採用配對 DeLong 信賴區間。以分層配對方式重抽樣 ${count(boot.draws)} 次，得到的 95% 區間為 ${interval}。兩者都固定模型與測試集的違約及未違約戶數。`));
  const subset = data.sensitivity.find(r => r.cohort === 'unseen_profile');
  const shared = 6000 - subset.n;
  set('overlap', t(
    `Removing ${shared} test accounts with identical financial fields to a training account leaves an AUC gain of ${fixed(subset.gain)}. Matching records alone do not identify the same person.`,
    `排除 ${shared} 個與訓練帳戶財務欄位完全相同的測試帳戶後，AUC 仍提高 ${fixed(subset.gain)}。相同紀錄不足以判斷是否為同一人。`));
  seal();
}

// A round stamp that restates the holdout facts in plain words.
function seal() {
  const ring = t(
    `Held-out test set · ${count(holdout.accounts)} accounts · ${count(holdout.defaults)} defaults · ${count(holdout.others)} non-defaults · `,
    `保留測試集 · ${count(holdout.accounts)} 個帳戶 · ${count(holdout.defaults)} 次違約 · ${count(holdout.others)} 個未違約 · `);
  const summary = t(
    `Holdout summary: ${count(holdout.accounts)} accounts, ${count(holdout.defaults)} defaults and ${count(holdout.others)} non-defaults.`,
    `測試集摘要：${count(holdout.accounts)} 個帳戶，${count(holdout.defaults)} 次違約，${count(holdout.others)} 個未違約。`);
  byId('seal').innerHTML = `<svg viewBox="-80 -80 160 160" role="img" aria-label="${summary}">
    <defs><path id="seal-path" d="M0 62A62 62 0 1 1 0.01 62"/></defs>
    <g class="seal-art" fill="none">
      <circle r="77" stroke="var(--green)" stroke-width="1.2"/><circle r="73.5" stroke="var(--green)" stroke-width=".5"/>
      <circle r="52" stroke="var(--green)" stroke-width=".6"/><circle r="49" stroke="var(--green)" stroke-width=".4"/>
      <use href="#r-core" transform="scale(.82)" stroke="var(--tint-3)" stroke-width=".7"/>
    </g>
    <text fill="var(--green)" font-size="${zh ? 9 : 8.3}" font-weight="600" letter-spacing="${zh ? 1.4 : 1.05}"><textPath href="#seal-path" textLength="384">${ring.toUpperCase()}</textPath></text>
    <text y="-6" text-anchor="middle" fill="var(--green)" font-size="9" font-weight="650" letter-spacing="1.6">${t('HOLDOUT','測試集')}</text>
    <text y="18" text-anchor="middle" fill="var(--ink)" class="seal-year">2005</text>
  </svg>`;
}

// All coordinates use CSS pixels so labels remain readable at small widths. For print the charts are drawn
// at a fixed page size; the viewBox lets the drawing scale to the printed box instead of overflowing it.
const PRINT_SIZE = {'cv-graph': [680, 230], reliability: [680, 330]};
let printing = false;
function chart(id, label, draw, role = 'img') {
  const el = byId(id);
  const [width, height] = printing ? PRINT_SIZE[id] : [el.clientWidth, el.clientHeight];
  const right = width - 14;
  const bottom = height - 30;
  el.innerHTML = `<svg width="100%" height="100%" viewBox="0 0 ${width} ${height}" role="${role}" aria-label="${label}">${draw(right, bottom, width)}</svg>`;
}

// The y-domain comes from the data with padding, rounded to the tick step.
function cvDomain() {
  const values = windows.map(r => r.auc);
  const low = Math.min(...values);
  const high = Math.max(...values);
  const pad = (high - low) * 0.15;
  const step = 0.005;
  return {from: Math.floor((low - pad) / step), to: Math.ceil((high + pad) / step), step};
}

function historyPlot() {
  const selected = windows[month - 1];
  const start = ['Sep','Aug','Jul','Jun','May','Apr'][month - 1];
  const span = month === 1 ? t('September', '9 月') : t(`${start}–Sep`, `${10-month} 至 9 月`);
  const windowLabel = t(`${month} ${month === 1 ? 'month' : 'months'}`, `${month} 個月`);
  set('cv-period', windowLabel + ' · ' + t(span + ' 2005', '2005 年 ' + span));
  const step = month > 1 ? fixed(selected.auc - windows[month-2].auc) : null;
  set('cv-step', step === null
    ? t('September alone sets the comparison point.', '單獨使用九月的資料作為比較基準。')
    : t(`Including ${start} adds ${step} AUC over the shorter window.`,
        `從 ${month-1} 個月增加到 ${month} 個月，AUC 提升 ${step}。`));
  set('cv-value', fixed(selected.auc));
  for (const row of windows) {
    const button = byId(`month-${row.months}`);
    button.setAttribute('aria-pressed', row.months === month);
    button.setAttribute('aria-label', t(`${row.months} ${row.months === 1 ? 'month' : 'months'}`, `${row.months} 個月`) + `, AUC ${fixed(row.auc)}`);
  }
  const domain = cvDomain();
  const floor = fixed(domain.from * domain.step, 3);
  byId('axis-note').innerHTML = `<svg width="22" height="14" viewBox="0 0 22 14" aria-hidden="true"><path d="M1 13l6-12M9 13l6-12" stroke-width="1.3"/></svg><span>${t(
    `The vertical axis starts at ${floor}, not at 0, so small differences look large.`,
    `縱軸從 ${floor} 開始，而不是從 0 開始，因此小差異看起來較大。`)}</span>`;
  const label = t('Cross-validated AUC on training accounts by months of history', '訓練帳戶各歷史月份數的交叉驗證 AUC')
    + `, ${windowLabel}, ${fixed(selected.auc)}. ` + t(`Axis starts at ${floor}.`, `縱軸從 ${floor} 開始。`);
  const animate = firstDraw;
  firstDraw = false;
  chart('cv-graph', label, (right, bottom) => {
    const left = 52;
    const top = 26;
    const x = m => left + 14 + (m - 1) * (right - left - 28) / 5;
    const y = value => bottom - (bottom - top) * (value / domain.step - domain.from) / (domain.to - domain.from);
    const ticks = [];
    for (let i = domain.from; i <= domain.to; i++) {
      const v = i * domain.step;
      ticks.push(`<path class="grid-line" d="M${left} ${y(v)}H${right}"/><path class="tick" d="M${left - 7} ${y(v)}h7"/>
        <text x="${left - 11}" y="${y(v) + 4}" text-anchor="end">${fixed(v, 3)}</text>`);
      if (i < domain.to) {
        for (let k = 1; k < 5; k++) ticks.push(`<path class="tick" d="M${left - 3.5} ${y(v + k * domain.step / 5)}h3.5"/>`);
      }
    }
    const xTicks = windows.map(r => `<path class="tick" d="M${x(r.months)} ${bottom}v6"/>
      <text x="${x(r.months)}" y="${bottom + 20}" text-anchor="middle">${r.months}</text>`).join('');
    const line = windows.map(r => `${x(r.months)},${y(r.auc)}`).join(' ');
    const mark = r => {
      const cx = x(r.months), cy = y(r.auc), on = r === selected;
      if (r.months === 1) return `<rect x="${cx - 5.5}" y="${cy - 5.5}" width="11" height="11" fill="var(--panel)" stroke="var(--blue)" stroke-width="1.8"/>`;
      if (r.months === 6) return `<circle cx="${cx}" cy="${cy}" r="6" fill="var(--green)" stroke="var(--panel)" stroke-width="1.5"/>`;
      return `<path d="M${cx} ${cy - 5}l5 5-5 5-5-5z" fill="${on ? 'var(--ink)' : 'var(--panel)'}" stroke="var(--ink)" stroke-width="1.3"/>`;
    };
    const sx = x(month);
    const bandFrom = Math.max(left + 1, sx - 16);
    const bandTo = Math.min(right, sx + 16);
    const band = `<rect x="${bandFrom}" y="${top - 12}" width="${bandTo - bandFrom}" height="${bottom - top + 12}" fill="url(#cv-hatch)"/>
      <path d="M${sx} ${y(selected.auc) + 9}V${bottom}" stroke="var(--ink)" stroke-width=".8" stroke-dasharray="2 3"/>
      <circle cx="${sx}" cy="${y(selected.auc)}" r="11" fill="none" stroke="var(--red)" stroke-width="1.2"/>`;
    const points = windows.map(r => `<g>${mark(r)}<circle cx="${x(r.months)}" cy="${y(r.auc)}" r="18" fill="transparent" data-point="${r.months}" cursor="pointer"/></g>`).join('');
    const anchor = month === 6 ? 'end' : month === 1 ? 'start' : 'middle';
    const brk = `<path d="M${left} ${top - 12}V${bottom - 16}M${left} ${bottom - 6}V${bottom}" class="axis"/>
      <path d="M${left - 6} ${bottom - 13}l12 -5M${left - 6} ${bottom - 7}l12 -5" class="axis" stroke-width="1.2"/>
      <path d="M${left} ${bottom}H${right}" class="axis"/>`;
    return `<defs><pattern id="cv-hatch" width="5" height="5" patternUnits="userSpaceOnUse" patternTransform="rotate(40)">
        <path d="M0 0v5" stroke="var(--tint-2)" stroke-width="1.2"/></pattern></defs>
      ${band}${ticks.join('')}${xTicks}${brk}
      <text x="${left - 11}" y="${bottom + 20}" text-anchor="end">${t('Months','月數')}</text>
      <polyline points="${line}" fill="none" stroke="var(--ink)" stroke-linejoin="round" stroke-width="1.5"${animate ? ' pathLength="1" class="draw"' : ''}/>
      ${points}<text class="active-value" text-anchor="${anchor}" x="${sx + (month === 6 ? 8 : month === 1 ? -8 : 0)}" y="${y(selected.auc) - 18}">${fixed(selected.auc)}</text>`;
  });
}

const dirMark = n => n > 0
  ? '<svg class="dir" viewBox="0 0 10 10" aria-hidden="true"><path d="M5 1l4.5 8h-9z"/></svg>'
  : '<svg class="dir" viewBox="0 0 10 10" aria-hidden="true"><path d="M5 9L.5 1h9z"/></svg>';

let announceTimer = 0;
function announce(text) {
  clearTimeout(announceTimer);
  announceTimer = setTimeout(() => { set('announce', text); }, 450);
}

function cutoffTable(speak = false) {
  const value = Number(byId('cutoff').value);
  const row = model => data.curves.find(r => r.model === model && r.cutoff === value / 100);
  const old = row('snapshot');
  const next = row('history');
  set('pct', value + '%');
  byId('cutoff').setAttribute('aria-valuetext', value + '%');
  set('current', t('Cutoff ','門檻 ') + value + '%');
  document.querySelectorAll('[data-set]').forEach(button => {
    button.setAttribute('aria-pressed', Number(button.dataset.set) === value);
  });
  const rows = [
    ['tp', t('Defaults found','找出違約')],
    ['fp', t('False alerts','誤報')],
    ['fn', t('Missed defaults','漏報')],
    ['precision', t('Precision','精確率')],
    ['recall', t('Recall','召回率')]
  ];
  byId('counts').innerHTML = rows.map(([key, label]) => {
    const rate = key === 'precision' || key === 'recall';
    const display = rate ? percent : count;
    const diff = next[key] - old[key];
    const valid = next[key] != null && old[key] != null;
    const size = rate ? fixed(100 * Math.abs(diff), 1) + t(' pp', ' 百分點') : count(Math.abs(diff));
    // Compare what is displayed: a rate change that rounds to 0.0 pp is no change.
    const shown = rate ? Math.round(1000 * Math.abs(diff)) : Math.abs(diff);
    const good = key === 'fp' || key === 'fn' ? diff < 0 : diff > 0;
    let change = '—';
    let tone = '';
    if (valid && !shown) change = `<span class="delta">${size}<span class="verdict"></span></span>`;
    if (valid && shown) {
      tone = good ? 'better' : 'worse';
      change = `<span class="delta">${dirMark(diff)}${signed(diff, size)}<span class="verdict">${good ? t('better','較佳') : t('worse','較差')}</span></span>`;
    }
    return `<tr><th scope="row">${label}</th><td>${display(old[key])}</td>
      <td id="history-${key}">${display(next[key])}</td><td class="change ${tone}">${change}</td></tr>`;
  }).join('');
  labelCells(byId('counts').closest('table'));
  const flagged = count(next.tp + next.fp);
  const sentence = t(
    `At ${value}%, the six-month history flags ${flagged} accounts. It finds ${count(next.tp)} of 1,327 defaults and raises ${count(next.fp)} false alerts.`,
    `門檻為 ${value}% 時，六個月歷史模型標記 ${flagged} 個帳戶，從 1,327 個違約帳戶中找出 ${count(next.tp)} 個，另有 ${count(next.fp)} 個誤報。`);
  set('tradeoff', sentence);
  if (speak) announce(sentence);
}

// Stacked tables on phones read each cell's column name from the header.
function labelCells(table) {
  const heads = [...table.querySelectorAll('thead th')].map(th => th.textContent.trim());
  table.querySelectorAll('tbody tr').forEach(tr => {
    [...tr.children].forEach((cell, i) => { if (cell.tagName === 'TD') cell.dataset.label = heads[i]; });
  });
}

function diagnostics() {
  byId('scores').innerHTML = data.summary_scores.map(r => {
    const compared = r.model === 'snapshot' || r.model === 'history';
    return `<tr class="${compared ? 'compared ' : ''}${r.model}"><th scope="row">${compared ? MARKS[r.model] : ''}${modelName(r.model)}</th>
    <td>${fixed(r.auc)}</td><td>${fixed(r.average_precision)}</td><td>${fixed(r.brier)}</td><td>${fixed(r.log_loss)}</td></tr>`;
  }).join('');
  const rates = (r, key) => `<td>${percent(r[key])}<small>(${percent(r[key+'_lo'])}–${percent(r[key+'_hi'])})</small></td>`;
  byId('groups').innerHTML = data.subgroups.map(r => {
    const label = r.dimension === 'sex'
      ? (r.group === 'Male' ? t('Male','男性') : t('Female','女性'))
      : t(`Age ${r.group}`, `${r.group} 歲`);
    return `<tr><th scope="row">${label.replace('<','&lt;')}</th><td>${count(r.n)}</td>${rates(r,'tpr')}${rates(r,'fpr')}</tr>`;
  }).join('');
  labelCells(byId('scores').closest('table'));
  labelCells(byId('groups').closest('table'));
}

const SHAPES = {recent: 'diamond', snapshot: 'square', history: 'circle', extended: 'triangle'};
const maxBand = Math.max(...data.reliability.map(r => r.n));
const radius = n => Math.max(2.5, 15 * Math.sqrt(n / maxBand));
const bandName = r => `${Math.round(r.lower * 100)}–${Math.round(r.upper * 100)}%`;
let calPoint = 0;
const narrow = window.matchMedia('(max-width: 600px)');

function shape(kind, r, colour) {
  const style = `fill="url(#cal-hatch)" stroke="${colour}" stroke-width="1.4"`;
  if (kind === 'square') { const s = r * Math.sqrt(Math.PI) / 2; return `<rect x="${-s}" y="${-s}" width="${2 * s}" height="${2 * s}" ${style}/>`; }
  if (kind === 'diamond') { const s = r * 1.25; return `<path d="M0 ${-s}L${s} 0 0 ${s}${-s} 0z" ${style}/>`; }
  if (kind === 'triangle') { const s = r * 1.35; return `<path d="M0 ${-s}L${s * .87} ${s / 2}H${-s * .87}z" ${style}/>`; }
  return `<circle r="${r}" ${style}/>`;
}

function readout(r) {
  return t(
    `Band ${bandName(r)} · ${count(r.n)} accounts · mean forecast ${percent(r.predicted)} · observed ${percent(r.observed)} (95% CI ${percent(r.lo)}–${percent(r.hi)})`,
    `區間 ${bandName(r)} · ${count(r.n)} 個帳戶 · 平均預測 ${percent(r.predicted)} · 實際 ${percent(r.observed)}（95% 信賴區間 ${percent(r.lo)}–${percent(r.hi)}）`);
}

function calibration() {
  const model = byId('cal-model').value;
  const score = scores[model];
  set('forecast', percent(score.predicted));
  set('observed', percent(score.observed));
  set('slope', fixed(score.cal_slope,3));
  const bins = data.reliability.filter(r => r.model === model);
  byId('bins').innerHTML = bins.map(r => `<tr>
    <th scope="row">${bandName(r)}</th><td>${count(r.n)}</td>
    <td>${percent(r.predicted)}</td><td>${percent(r.observed)}</td>
    <td>${r.n ? `${percent(r.lo)}–${percent(r.hi)}` : '—'}</td></tr>`).join('');
  labelCells(byId('bins').closest('table'));
  const shown = bins.filter(r => r.n);
  calPoint = Math.min(calPoint, shown.length - 1);
  const colour = model === 'snapshot' ? 'var(--blue)' : model === 'history' ? 'var(--green)' : 'var(--ink)';
  chart('reliability', t('Observed versus predicted risk by band. Use the arrow keys to read each band; values are also in the table below.', '各區間的實際與預測風險。可用方向鍵逐一查看，數值也列在下表。'), (right, bottom) => {
    const left = 46;
    const top = 14;
    const x = v => left + v * (right - left);
    const y = v => bottom - (bottom - top) * v;
    const grid = [0,.2,.4,.6,.8,1].map(v => `
      <path class="grid-line" d="M${left} ${y(v)}H${right}"/><path class="tick" d="M${left - 6} ${y(v)}h6M${x(v)} ${bottom}v6"/>
      <text x="${left - 10}" y="${y(v)+4}" text-anchor="end">${Math.round(v*100)}%</text>
      <text x="${x(v) + (v === 1 ? 4 : 0)}" y="${bottom+20}" text-anchor="${v === 1 ? 'end' : 'middle'}">${Math.round(v*100)}%</text>`).join('');
    const hit = narrow.matches ? 22 : 14;
    const minor = Array.from({length: 51}, (_, i) => i / 50).filter(v => Math.round(v * 50) % 10)
      .map(v => `<path class="tick" d="M${left - 3} ${y(v)}h3M${x(v)} ${bottom}v3"/>`).join('');
    const points = shown.map((r, i) => {
      const rad = radius(r.n);
      return `<g class="pt${i === calPoint ? ' on' : ''}" data-i="${i}" tabindex="${i === calPoint ? 0 : -1}" role="img" aria-label="${readout(r)}" transform="translate(${x(r.predicted)} 0)">
        <path d="M-5 ${y(r.lo)}h10M0 ${y(r.lo)}V${y(r.hi)}M-5 ${y(r.hi)}h10" fill="none" stroke="${colour}" stroke-width="1.2"/>
        <g transform="translate(0 ${y(r.observed)})">${shape(SHAPES[model], rad, colour)}<circle class="halo" r="${rad + 5}"/><circle class="ring" r="${rad + 5}"/><circle r="${Math.max(rad, hit)}" fill="transparent"/></g>
      </g>`;
    }).join('');
    return `<defs><pattern id="cal-hatch" width="3.2" height="3.2" patternUnits="userSpaceOnUse" patternTransform="rotate(45)">
        <rect width="3.2" height="3.2" fill="var(--panel)"/><path d="M0 0v3.2" stroke="${colour}" stroke-width="1"/></pattern></defs>
      ${grid}${minor}<path class="axis" d="M${left} ${top - 6}V${bottom}H${right}"/>
      <path d="M${left} ${bottom}L${right} ${top}" stroke="var(--red)" stroke-width="1.1" stroke-dasharray="5 4"/>
      ${points}`;
  }, 'group');
  set('cal-readout', shown.length ? readout(shown[calPoint]) : '');
  sizeKey(colour);
}

function sizeKey() {
  const refs = [100, 1000, 3000];
  byId('size-key').innerHTML = `<span class="ideal-key"><svg width="30" height="32" viewBox="0 -24 30 32"><path class="diag" d="M0 4L30 -14"/></svg>${t('Predicted = observed','預測 = 實際')}</span><span>${t('Accounts in band','區間帳戶數')}</span>` + refs.map(n => {
    const r = radius(n);
    return `<span><svg width="${2 * r + 2}" height="32" viewBox="${-r - 1} ${-31 + r} ${2 * r + 2} 32"><circle r="${r}"/></svg>${count(n)}</span>`;
  }).join('');
}

function focusPoint(i) {
  const points = [...byId('reliability').querySelectorAll('.pt')];
  if (!points.length) return;
  calPoint = Math.max(0, Math.min(points.length - 1, i));
  points.forEach((p, k) => { p.tabIndex = k === calPoint ? 0 : -1; p.classList.toggle('on', k === calPoint); });
  points[calPoint].focus();
}

function showPoint(target) {
  const point = target.closest && target.closest('.pt');
  if (!point) return;
  const model = byId('cal-model').value;
  const shown = data.reliability.filter(r => r.model === model && r.n);
  set('cal-readout', readout(shown[Number(point.dataset.i)]));
  byId('reliability').querySelectorAll('.pt').forEach(p => p.classList.toggle('on', p === point));
}

function chooseMonth(m) {
  month = m;
  historyPlot();
}

for (const row of windows) {
  const button = document.createElement('button');
  button.type = 'button';
  button.id = `month-${row.months}`;
  button.textContent = row.months;
  button.addEventListener('click', () => chooseMonth(row.months));
  byId('months').append(button);
}
byId('cv-graph').addEventListener('click', event => {
  if (event.target.dataset.point) chooseMonth(Number(event.target.dataset.point));
});
byId('cutoff').addEventListener('input', () => cutoffTable(true));
document.querySelectorAll('[data-set]').forEach(button => {
  button.addEventListener('click', () => {
    byId('cutoff').value = button.dataset.set;
    cutoffTable(true);
  });
});
byId('cal-model').addEventListener('change', calibration);
const reliability = byId('reliability');
reliability.addEventListener('mouseover', event => showPoint(event.target));
reliability.addEventListener('focusin', event => showPoint(event.target));
reliability.addEventListener('click', event => {
  const point = event.target.closest('.pt');
  if (point) focusPoint(Number(point.dataset.i));
});
reliability.addEventListener('keydown', event => {
  const moves = {ArrowRight: 1, ArrowUp: 1, ArrowLeft: -1, ArrowDown: -1};
  if (event.key in moves) focusPoint(calPoint + moves[event.key]);
  else if (event.key === 'Home') focusPoint(0);
  else if (event.key === 'End') focusPoint(Infinity);
  else return;
  event.preventDefault();
});
byId('print').addEventListener('click', () => window.print());

const strings = [...document.querySelectorAll('[data-zh]')].map(el => [el, el.textContent]);
const ariaStrings = [...document.querySelectorAll('[data-zh-aria]')].map(el => [el, el.getAttribute('aria-label')]);
function render() {
  document.documentElement.lang = t('en','zh-Hant');
  document.title = t('Payment history and credit default','還款歷史與信用卡違約') + ' · STAT 380';
  set('lang-action', t('Switch language:', '切換語言：'));
  byId('lang-name').lang = t('zh-Hant','en');
  byId('lang-name').innerHTML = t('<span class="full">繁體中文</span><span class="short">中文</span>', '<span class="full">English</span><span class="short">EN</span>');
  byId('print').setAttribute('aria-label',t('Print report','列印報告'));
  strings.forEach(([el,en]) => { el.textContent = t(en, el.dataset.zh); });
  ariaStrings.forEach(([el,en]) => { el.setAttribute('aria-label', t(en, el.dataset.zhAria)); });
  findings();
  historyPlot();
  cutoffTable();
  diagnostics();
  calibration();
}

// The language choice is remembered and can be linked with ?lang=zh-Hant.
function savedLanguage() {
  try {
    const asked = new URLSearchParams(location.search).get('lang');
    if (asked) return /^zh/i.test(asked);
  } catch (error) { /* no query string support */ }
  try { return localStorage.getItem(LANG_KEY) === 'zh-Hant'; } catch (error) { return false; }
}
function keepLanguage() {
  try { localStorage.setItem(LANG_KEY, t('en', 'zh-Hant')); } catch (error) { /* storage unavailable */ }
  try {
    const address = new URL(location.href);
    if (zh) address.searchParams.set('lang', 'zh-Hant');
    else address.searchParams.delete('lang');
    history.replaceState(history.state, '', address.href);
  } catch (error) { /* some file viewers block history updates */ }
}
byId('lang').addEventListener('click', () => {
  zh = !zh;
  render();
  keepLanguage();
});
zh = savedLanguage();
render();

// The header marks the section in view.
const navLinks = [...document.querySelectorAll('nav a')];
const sections = navLinks.map(a => byId(a.hash.slice(1)));
let marking = 0;
function markSection() {
  marking = 0;
  const line = document.querySelector('.masthead').offsetHeight + 40;
  let current = sections[0];
  for (const section of sections) if (section.getBoundingClientRect().top <= line) current = section;
  if (window.innerHeight + window.scrollY >= document.documentElement.scrollHeight - 4) current = sections[sections.length - 1];
  navLinks.forEach(a => {
    if (a.hash === '#' + current.id) a.setAttribute('aria-current', 'location');
    else a.removeAttribute('aria-current');
  });
}
window.addEventListener('scroll', () => { if (!marking) marking = requestAnimationFrame(markSection); }, {passive: true});
markSection();

// Printing opens the collapsed tables and restores them afterwards.
let closedForPrint = [];
const resize = () => { historyPlot(); calibration(); };
window.addEventListener('beforeprint', () => {
  closedForPrint = [...document.querySelectorAll('details:not([open])')];
  closedForPrint.forEach(el => { el.open = true; });
  printing = true;
  resize();
});
window.addEventListener('afterprint', () => {
  closedForPrint.forEach(el => { el.open = false; });
  closedForPrint = [];
  printing = false;
  resize();
});
const sizes = new Map();
const observer = new ResizeObserver(entries => {
  // Redraw only when a chart box really changes size (the first callback reports the initial size).
  const changed = entries.some(({target, contentRect}) => {
    const key = `${contentRect.width}x${contentRect.height}`;
    const seen = sizes.get(target);
    sizes.set(target, key);
    return seen !== undefined && seen !== key;
  });
  if (changed) resize();
});
observer.observe(byId('cv-graph'));
observer.observe(byId('reliability'));
