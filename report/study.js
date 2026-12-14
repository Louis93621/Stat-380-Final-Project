'use strict';

const byId = id => document.getElementById(id);
const data = JSON.parse(byId('data').textContent);
const scores = Object.fromEntries(data.summary_scores.map(row => [row.model, row]));
const windows = data.validation.filter(row => row.months && row.model !== 'extended');
const comparison = data.paired.find(row => row.reference === 'snapshot' && row.candidate === 'history');
let zh = false;
let month = 6;
const t = (en, tw) => zh ? tw : en;
const fixed = (n, digits = 4) => n == null ? '—' : n.toFixed(digits);
const percent = n => n == null ? '—' : fixed(n * 100, 1) + '%';
const count = n => n.toLocaleString('en-US');
const set = (id, text) => { byId(id).textContent = text; };

function findings() {
  const d = comparison;
  set('before', fixed(scores.snapshot.auc));
  set('after', fixed(scores.history.auc));
  byId('gain').innerHTML = `<b>+${fixed(d.auc_gain)} AUC</b> &nbsp;·&nbsp; ${t('95% CI','95% 信賴區間')} ${fixed(d.auc_lo)}–${fixed(d.auc_hi)}`;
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
}

// All coordinates use CSS pixels so labels remain readable at small widths.
function chart(id, label, draw) {
  const el = byId(id);
  const width = el.clientWidth;
  const height = el.clientHeight;
  const right = width - 23;
  const bottom = height - (id === 'reliability' ? 26 : 6);
  el.innerHTML = `<svg width="100%" height="100%" role="img" aria-label="${label}">${draw(right, bottom)}</svg>`;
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
  byId('months').setAttribute('aria-label', t('History in months','歷史月份數'));
  for (const row of windows) {
    const button = byId(`month-${row.months}`);
    button.setAttribute('aria-pressed', row.months === month);
    button.setAttribute('aria-label', t(`${row.months} ${row.months === 1 ? 'month' : 'months'}`, `${row.months} 個月`) + `, AUC ${fixed(row.auc)}`);
  }
  chart('cv-graph', t('Cross-validated AUC by month', '各月份數的交叉驗證 AUC') + `, ${windowLabel}, ${fixed(selected.auc)}`, (right, bottom) => {
    const x = m => 49 + (m-1) * (right - 49) / 5;
    const y = value => bottom - (bottom - 30) * (value - .748) / .026;
    const line = windows.map(r => `${x(r.months)},${y(r.auc)}`).join(' ');
    const grid = [0.75, 0.755, 0.76, 0.765, 0.77].map(v =>
      `<path d="M49 ${y(v)}H${right}" stroke="var(--rule)"/>
       <text x="0" y="${y(v)+4}">${fixed(v,3)}</text>`).join('');
    const markers = windows.map(r => `<g>
      <path d="M${x(r.months)} ${y(r.auc)}V${bottom}" stroke="${r === selected ? 'var(--rust)' : 'var(--teal)'}" stroke-dasharray="3 4" opacity=".65"/>
      <circle cx="${x(r.months)}" cy="${y(r.auc)}" r="${r === selected ? 7 : 4.5}" stroke-width="2.5"
        fill="${r === selected ? 'var(--rust)' : 'var(--paper)'}" stroke="${r === selected ? 'var(--paper)' : 'var(--teal)'}"/>
      <circle cx="${x(r.months)}" cy="${y(r.auc)}" r="17" fill="transparent" data-point="${r.months}" cursor="pointer"/>
    </g>`).join('');
    const anchor = month === 6 ? 'end' : month === 1 ? 'start' : 'middle';
    return `<defs><pattern id="hatch" width="6" height="6" patternUnits="userSpaceOnUse" patternTransform="rotate(32)">
        <rect width="6" height="6" fill="#e4efe8"/><path d="M0 0v6" stroke="#98bcb0" stroke-width="1.4"/>
      </pattern></defs>
      ${grid}<polygon points="49,${bottom} ${line} ${right},${bottom}" fill="url(#hatch)" opacity=".85"/>
      <polyline points="${line}" fill="none" stroke="var(--teal)" stroke-linejoin="round" stroke-width="3"/>
      ${markers}<text class="active-value" text-anchor="${anchor}" x="${x(month)}" y="${y(selected.auc)-17}">${fixed(selected.auc)}</text>`;
  });
}

function cutoffTable() {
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
    const change = rate ? fixed(100 * diff, 1) + t(' pp', ' 百分點') : count(diff);
    const good = key === 'fp' || key === 'fn' ? diff < 0 : diff > 0;
    const tone = !valid || !diff ? '' : good ? 'important' : 'caution';
    return `<tr><th scope="row">${label}</th><td>${display(old[key])}</td>
      <td id="history-${key}">${display(next[key])}</td><td class="${tone}">${valid ? (diff > 0 ? '+' : '') + change : '—'}</td></tr>`;
  }).join('');
  const flagged = count(next.tp + next.fp);
  set('tradeoff', t(
    `At ${value}%, the six-month model flags ${flagged} accounts. It finds ${count(next.tp)} of 1,327 defaults and raises ${count(next.fp)} false alerts.`,
    `門檻為 ${value}% 時，六個月模型標記 ${flagged} 個帳戶，從 1,327 個違約帳戶中找出 ${count(next.tp)} 個，另有 ${count(next.fp)} 個誤報。`));
}

function diagnostics() {
  const labels = {
    prevalence: t('Training prevalence', '訓練違約率'),
    recent: t('Latest status','最近還款狀態'),
    snapshot: t('One month','單月'),
    history: t('Six months','六個月'),
    extended: t('Exploratory','延伸模型')
  };
  byId('scores').innerHTML = data.summary_scores.map(r => `<tr><th scope="row">${labels[r.model]}</th>
    <td>${fixed(r.auc)}</td><td>${fixed(r.average_precision)}</td><td>${fixed(r.brier)}</td><td>${fixed(r.log_loss)}</td></tr>`).join('');
  const rates = (r, key) => `<td>${percent(r[key])}<small>(${percent(r[key+'_lo'])}–${percent(r[key+'_hi'])})</small></td>`;
  byId('groups').innerHTML = data.subgroups.map(r => {
    const label = r.dimension === 'sex'
      ? (r.group === 'Male' ? t('Male','男性') : t('Female','女性'))
      : t(`Age ${r.group}`, `${r.group} 歲`);
    return `<tr><th scope="row">${label.replace('<','&lt;')}</th><td>${count(r.n)}</td>${rates(r,'tpr')}${rates(r,'fpr')}</tr>`;
  }).join('');
}

function calibration() {
  const model = byId('cal-model').value;
  const score = scores[model];
  set('forecast', percent(score.predicted));
  set('observed', percent(score.observed));
  set('slope', fixed(score.cal_slope,3));
  const bins = data.reliability.filter(r => r.model === model);
  byId('bins').innerHTML = bins.map(r => `<tr>
    <th scope="row">${r.lower*100}–${r.upper*100}%</th><td>${count(r.n)}</td>
    <td>${percent(r.predicted)}</td><td>${percent(r.observed)}</td>
    <td>${r.n ? `${percent(r.lo)}–${percent(r.hi)}` : '—'}</td></tr>`).join('');
  chart('reliability', t('Observed versus predicted risk. Values in the table below.', '實際與預測風險比較，數值詳見下表。'), (right, bottom) => {
    const x = v => 44 + v * (right - 44);
    const y = v => bottom - (bottom - 12) * v;
    const grid = [0,.2,.4,.6,.8,1].map(v => `
      <path d="M44 ${y(v)}H${right}" stroke="var(--rule)"/>
      <text x="0" y="${y(v)+4}">${v*100}%</text>
      <text x="${x(v)}" y="${bottom+20}" text-anchor="middle">${v*100}%</text>`).join('');
    const points = bins.filter(r => r.n).map(r =>
      `<g transform="translate(${x(r.predicted)} 0)">
        <path d="M-5 ${y(r.lo)}h10M0 ${y(r.lo)}V${y(r.hi)}M-5 ${y(r.hi)}h10" fill="none" stroke="var(--teal)" stroke-width="1.6"/>
        <circle cy="${y(r.observed)}" r="4.5" fill="var(--teal)"/>
      </g>`).join('');
    return `${grid}<path d="M44 ${bottom}L${right} 12" stroke="var(--rust)" stroke-width="1.6" stroke-dasharray="6 5"/>${points}`;
  });
}

function chooseMonth(m) {
  month = m;
  historyPlot();
}

for (const row of windows) {
  const button = document.createElement('button');
  button.id = `month-${row.months}`;
  button.textContent = row.months;
  button.addEventListener('click', () => chooseMonth(row.months));
  byId('months').append(button);
}
byId('cv-graph').addEventListener('click', event => {
  if (event.target.dataset.point) chooseMonth(Number(event.target.dataset.point));
});
byId('cutoff').addEventListener('input', cutoffTable);
document.querySelectorAll('[data-set]').forEach(button => {
  button.addEventListener('click', () => {
    byId('cutoff').value = button.dataset.set;
    cutoffTable();
  });
});
byId('cal-model').addEventListener('change', calibration);
byId('print').addEventListener('click', () => window.print());
const strings = [...document.querySelectorAll('[data-zh]')].map(el => [el, el.textContent]);
function render() {
  document.documentElement.lang = t('en','zh-Hant');
  document.title = t('Payment history and credit default','還款歷史與信用卡違約') + ' · STAT 380';
  byId('lang').lang = t('zh-Hant','en');
  set('lang', t('繁體中文','English'));
  byId('print').setAttribute('aria-label',t('Print report','列印報告'));
  strings.forEach(([el,en]) => { el.textContent = t(en, el.dataset.zh); });
  findings();
  historyPlot();
  cutoffTable();
  diagnostics();
  calibration();
}
byId('lang').addEventListener('click', () => {
  zh = !zh;
  render();
});
render();
const resize = () => { historyPlot(); calibration(); };
window.addEventListener('beforeprint', resize);
window.addEventListener('afterprint', resize);
const observer = new ResizeObserver(resize);
observer.observe(byId('cv-graph'));
observer.observe(byId('reliability'));
