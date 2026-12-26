// The page of the car wash (door, laptop), of the man outside who takes dirty money, and the small panel for a pickup job.
// It only shows what the server sends and asks for changes.
const app = document.getElementById('app')
const hud = document.getElementById('hud')
const START = { tab: 'work', people: null, confirm: null, busy: false, fields: {} }
const S = { labels: {}, data: null, ...START }
const huds = {}

function h(tag, props, ...kids) {
  const el = document.createElement(tag)
  for (const [k, v] of Object.entries(props || {})) {
    if (v === undefined || v === null || v === false) continue
    if (k === 'class') el.className = v
    else if (k.startsWith('on')) el.addEventListener(k.slice(2), v)
    else if (k.includes('-')) el.setAttribute(k, v)
    else el[k] = v
  }
  for (const kid of kids.flat(Infinity)) if (kid !== null && kid !== undefined && kid !== false) el.append(kid)
  return el
}

const NS = 'http://www.w3.org/2000/svg'
const PATHS = { car: 'M3 17v-4l2-5a2 2 0 0 1 2-1h10a2 2 0 0 1 2 1l2 5v4zM3 13h18M6 17v2M18 17v2', money: 'M3 7h18v10H3zM12 9.5a2.5 2.5 0 1 0 0 5a2.5 2.5 0 1 0 0-5', close: 'M6 6l12 12M18 6L6 18' }
function icon(name) {
  const svg = document.createElementNS(NS, 'svg')
  svg.setAttribute('viewBox', '0 0 24 24')
  svg.setAttribute('aria-hidden', 'true')
  const path = document.createElementNS(NS, 'path')
  path.setAttribute('d', PATHS[name])
  svg.append(path)
  return svg
}

const list = (x) => (Array.isArray(x) ? x : []) // an empty Lua table can arrive as an object
const t = (key, ...args) => args.reduce((text, a) => text.replace(/%[sd]/, () => a), S.labels[key] ?? key).replaceAll('%%', '%')
const money = (n) => '$' + Number(n || 0).toLocaleString('en-US')

async function post(name, data = {}) {
  try {
    const res = await fetch(`https://${GetParentResourceName()}/${name}`, { method: 'POST', body: JSON.stringify(data) })
    return (await res.json()) || { ok: false, err: 'err_generic' }
  } catch {
    return { ok: false, err: 'err_generic' }
  }
}

function toast(text, good) {
  app.querySelector('.toast')?.remove()
  const el = h('div', { class: good ? 'toast good' : 'toast', role: 'alert' }, text)
  app.append(el)
  setTimeout(() => el.remove(), 4500)
}

// One request at a time; afterwards the page is read again. Returns the answer.
async function act(name, data) {
  if (S.busy) return
  S.busy = true
  S.confirm = null
  draw()
  const res = await post(name, data)
  if (!res.close) {
    const again = await post('page')
    if (again.ok) S.data = again
  }
  S.busy = false
  S.people = null
  if (res.ok) S.fields = {}
  draw()
  if (!res.ok || res.msg) toast(t(res.ok ? res.msg : res.err || 'err_generic', ...list(res.args)), res.ok)
  return res
}

const button = (cls, text, onclick, disabled) => h('button', { class: ('btn ' + cls).trim(), onclick, disabled: disabled || S.busy }, text)
// The first press asks, the second does it.
function sure(id, cls, text, question, go, disabled) {
  if (S.confirm === id) return button('stop', question, go, disabled)
  return button(cls, text, () => { S.confirm = id; draw() }, disabled)
}
function field(id, label) {
  return h('input', { class: 'field small', type: 'text', inputMode: 'numeric', maxLength: 9, value: S.fields[id] ?? '', placeholder: label, 'aria-label': label, 'data-field': id,
    oninput: (e) => { S.fields[id] = e.target.value; S.confirm = null } })
}
const number = (id) => { const n = Math.floor(Number(S.fields[id])); return Number.isFinite(n) && String(S.fields[id] ?? '').trim() !== '' ? n : -1 }

function bar(label, value, max, unit = String, hot = false) {
  const fill = h('i')
  fill.style.width = Math.max(0, Math.min(100, value / Math.max(1, max) * 100)) + '%'
  return h('div', {}, h('div', { class: 'fact' }, h('span', {}, label), h('b', {}, `${unit(value)} / ${unit(max)}`)), h('div', { class: hot ? 'bar hot' : 'bar' }, fill))
}
const card = (...kids) => h('div', { class: 'card' }, ...kids)
const heading = (title, small, ...right) => h('div', { class: 'top' }, h('div', { class: 'name' }, title, small ? h('small', {}, small) : null), ...right)

const NONE = (key) => h('p', { class: 'help' }, t(key))
const hours = (min) => (min >= 60 ? t('ui_hours', Math.floor(min / 60), min % 60) : t('ui_minutes', min))

/* the car wash */
function saleCard(d) {
  return card(heading(t('wash_name'), t('ui_sale_help'), h('div', { class: 'price' }, money(d.sale.price))),
    h('ol', { class: 'steps' }, ['ui_step1', 'ui_step2', 'ui_step3'].map((k) => h('li', {}, t(k)))),
    h('div', { class: 'acts' }, sure('buy', 'go', t('ui_buy'), t('ui_buy_sure', money(d.sale.price)), () => act('buy', { price: d.sale.price }), d.sale.blocked)),
    d.sale.blocked ? h('small', {}, t('err_job')) : null)
}

function tabWork(d) {
  const percent = (n) => n + '%'
  return [card(heading(t('ui_job'), t('ui_job_help'), d.job ? sure('cancel', '', t('ui_job_cancel'), t('ui_sure'), () => act('jobCancel'))
    : button('go', t('ui_job_start'), () => act('work'), d.jobs >= d.jobsMax)),
  h('div', { class: 'fact' }, h('span', {}, t('ui_jobs_now')), h('b', {}, `${d.jobs} / ${d.jobsMax}`))),
  card(bar(t('ui_name'), d.name, 100, percent), h('small', {}, t('ui_name_help', money(d.trade)))),
  d.heat === undefined ? null : card(bar(t('ui_heat'), d.heat, 100, percent, d.police ? d.heat >= d.police : d.hot), h('small', {}, t('ui_heat_help', d.jobHeat)),
    d.police && d.heat >= d.police ? h('small', { class: 'warn' }, t('ui_heat_police')) : null,
    d.hot ? h('small', { class: 'warn' }, t('ui_heat_full', d.reopen)) : null)]
}

function tabMoney(d) {
  return [card(heading(t('ui_safe'), t('ui_safe_help'), h('div', { class: 'price' }, money(d.safe))),
    d.role === 'owner' ? h('div', { class: 'acts' }, field('amount', t('ui_amount')), button('go', t('ui_withdraw'), () => act('withdraw', { amount: number('amount') }), d.safe < 1)) : null),
  h('h2', {}, t('ui_history')),
  list(d.log).length ? card(list(d.log).map((l) => h('div', { class: 'row' }, h('div', { class: 'name' }, t('log_' + l.kind), h('small', {}, [l.name, new Date(l.created * 1000).toLocaleString()].filter(Boolean).join(' · '))),
    l.amount ? h('b', {}, money(l.amount)) : null))) : NONE('ui_no_history')]
}

async function findPeople() {
  const res = await post('nearby')
  S.people = res.ok ? list(res.people) : []
  draw()
}
function tabManage(d) {
  const team = list(d.team)
  const dirty = d.on && d.heat !== undefined
  return [dirty ? [h('h2', {}, t('ui_dirty')),
    card(heading(t('ui_dirty_take'), t('ui_dirty_help', d.cut), h('button', { class: 'switch', role: 'switch', 'aria-checked': String(d.dirty), 'aria-label': t('ui_dirty_take'), disabled: S.busy, onclick: () => act('dirty', { yes: !d.dirty }) }, t(d.dirty ? 'ui_on' : 'ui_off'))),
      h('div', { class: 'bars' }, bar(t('ui_washing'), d.washing, d.room, money), bar(t('ui_heat'), d.heat, 100, (n) => n + '%', d.hot)),
      d.closed ? h('small', { class: 'warn' }, t('ui_closed_for', hours(d.closed))) : null)] : null,
  h('h2', {}, t('ui_upgrades')), list(d.upgrades).map((u) => card(heading(t('up_' + u.name), t('up_' + u.name + '_help', u.amount ? money(u.amount) : u.percent),
    u.price ? sure('up_' + u.name, '', money(u.price), t('ui_buy_sure', money(u.price)), () => act('upgrade', { name: u.name, price: u.price })) : h('span', { class: 'chip good' }, t('ui_have'))))),
  h('h2', {}, t('ui_team', team.length, d.maxTeam)),
  card(h('small', {}, t('ui_team_help')),
    team.map((p) => h('div', { class: 'person' }, h('span', {}, p.name), sure('fire_' + p.cid, '', t('ui_fire'), t('ui_sure'), () => act('fire', { cid: p.cid })))),
    S.people ? h('div', { class: 'people' }, S.people.length ? S.people.map((p) => h('div', { class: 'person' }, h('span', {}, p.name), button('go', t('ui_hire'), () => act('hire', { target: p.id })))) : h('small', {}, t('ui_nobody')))
      : team.length < d.maxTeam ? h('div', { class: 'acts' }, button('', t('ui_find'), findPeople)) : null),
  h('h2', {}, t('ui_sell')),
  card(heading(t('ui_sell'), t('ui_sell_help', d.sellBack), sure('sell', '', money(d.sale_price), t('ui_sell_sure'), () => act('sell', { price: d.sale_price }), d.jobs > 0)))]
}

/* the man outside */
function talkPage(d) {
  const mine = list(d.batches)
  const ready = mine.filter((b) => !b.left)
  const T = d.terms
  const n = number('dirty')
  const valid = n >= T.min && n <= Math.min(T.most, d.dirty)
  const info = h('div', { class: 'fact', id: 'sum' })
  const sum = () => {
    const v = number('dirty')
    const ok = v >= T.min && v <= Math.min(T.most, d.dirty)
    info.replaceChildren(h('span', {}, t('ui_back')), h('b', {}, ok ? `${money(Math.floor(v * (100 - T.loss) / 100))} · ${hours(Math.max(T.minutes, Math.ceil(v / T.perMinute)))}` : '-'))
  }
  sum()
  const input = field('dirty', t('ui_amount'))
  input.addEventListener('input', sum)
  const all = Math.min(T.most, d.dirty)
  return [mine.length ? [h('h2', {}, t('ui_batches')), card(mine.map((b) => h('div', { class: 'row' }, h('div', { class: 'name' }, money(b.back), h('small', {}, t('ui_from', money(b.amount)))),
    h('span', { class: b.left ? 'chip' : 'chip good' }, b.left ? hours(b.left) : t('ui_ready')))),
  h('div', { class: 'acts' }, button('go', t('ui_collect', money(ready.reduce((sum, b) => sum + b.back, 0))), () => act('collect'), !ready.length)))] : null,
  d.on ? [h('h2', {}, t('ui_wash_money')), h('p', { class: 'help' }, t(T.kind === 'wash' ? 'ui_terms_wash' : 'ui_terms_street', T.loss)),
    card(heading(t('ui_you_have'), t('ui_most', money(T.most)), h('div', { class: 'price' }, money(d.dirty))),
      h('div', { class: 'acts' }, input, button('', t('ui_all'), () => { S.fields.dirty = String(all); draw() }, all < T.min),
        S.confirm === 'dirty' && valid ? button('stop', t('ui_give_sure', money(n)), () => act('launder', { amount: n, kind: T.kind, loss: T.loss }))
          : button('go', t('ui_give'), () => { // read now: drawing again while somebody leaves the field would swallow this press
            const v = number('dirty')
            if (v >= T.min && v <= Math.min(T.most, d.dirty)) { S.confirm = 'dirty'; draw() } else toast(t(v > d.dirty ? 'err_dirty' : v > T.most ? 'err_most' : 'err_min', v > T.most ? T.most : T.min), false)
          }, d.dirty < T.min || T.most < T.min)),
      info)] : mine.length ? null : NONE('ui_nothing')]
}

const TABS = { work: tabWork, money: tabMoney, manage: tabManage }

function body(d) {
  if (d.mode === 'talk') return talkPage(d)
  if (d.sale) return saleCard(d)
  if (!d.role) return card(heading(t('wash_name'), t('ui_open_help')))
  return (TABS[S.tab] || tabWork)(d)
}

function draw() {
  const d = S.data
  if (!d) return
  const close = t('ui_close')
  const scroll = app.querySelector('.view')?.scrollTop || 0
  const label = document.activeElement?.getAttribute?.('aria-label')
  const tabs = d.mode === 'company' && d.role ? Object.keys(TABS).filter((k) => k !== 'manage' || d.role === 'owner') : null
  const view = body(d)
  app.replaceChildren(
    h('div', { class: 'head' }, h('div', { class: 'logo' }, icon(d.mode === 'talk' ? 'money' : 'car')), h('h1', {}, t(d.mode === 'talk' ? 'ui_man' : 'wash_name'), h('small', {}, d.mode === 'talk' ? t('ui_man_help') : d.owner ? t('ui_owned_by', d.owner) : t('blip_sale'))), h('button', { class: 'x', title: close, 'aria-label': close, onclick: () => post('close') }, icon('close'))),
    tabs ? h('div', { class: 'tabs', role: 'tablist' }, tabs.map((k) => h('button', { class: 'btn', role: 'tab', 'aria-selected': String(S.tab === k), onclick: () => { S.tab = k; S.confirm = null; draw(); app.querySelector('.view').scrollTop = 0 } }, t('tab_' + k)))) : '',
    h('div', { class: 'view' }, ...[view].flat(Infinity).filter(Boolean)))
  app.querySelector('.view').scrollTop = scroll
  if (label) [...app.querySelectorAll('[aria-label]')].find((el) => el.getAttribute('aria-label') === label)?.focus()
}

function drawHud() {
  hud.replaceChildren(...Object.values(huds).map((d) => h('div', { class: 'box' }, h('b', {}, d.title), h('small', {}, d.text), d.count ? h('div', { class: 'fact' }, d.count) : null, d.left ? h('div', { class: 'fact' }, d.left) : null)))
}

window.addEventListener('message', ({ data }) => {
  if (data.action === 'close') app.hidden = true
  if (data.action === 'open') {
    Object.assign(S, START, { labels: data.labels, data: data.data, fields: {} })
    app.hidden = false
    draw()
    app.querySelector('.view').scrollTop = 0
  }
  if (data.action === 'hud') {
    if (data.data) huds[data.id] = data.data
    else delete huds[data.id]
    drawHud()
  }
})
window.addEventListener('keydown', (e) => { if (e.key === 'Escape' && !app.hidden) post('close') })
