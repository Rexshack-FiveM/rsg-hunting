// The wind panel, the progress bar of skinning and the page of the hunting camp.
const $ = id => document.getElementById(id)
const panel = $('panel'), page = $('page'), progress = $('progress')
let labels = {}, busy = false, view = null, dial = null, timer = 0

const t = (key, ...args) => { let s = labels[key] ?? key; for (const a of args) s = s.replace('%s', () => a); return s }
const money = n => '$' + Number(n || 0).toLocaleString('en-US')
const arr = v => Array.isArray(v) ? v : Object.values(v || {}) // empty Lua tables can arrive as objects
const post = (name, data = {}) => fetch('https://' + GetParentResourceName() + '/' + name, { method: 'POST', body: JSON.stringify(data) }).catch(() => {})

function h(tag, props, ...kids) {
  const el = document.createElement(tag)
  for (const [k, v] of Object.entries(props || {})) {
    if (v === undefined || v === null) continue
    if (k.startsWith('on')) el.addEventListener(k.slice(2), v)
    else if (k.includes('-')) el.setAttribute(k, v)
    else el[k] = v
  }
  el.append(...kids.flat().filter(k => k !== null && k !== undefined && k !== false))
  return el
}

function arrow() {
  const ns = 'http://www.w3.org/2000/svg'
  const svg = document.createElementNS(ns, 'svg'), path = document.createElementNS(ns, 'path')
  svg.setAttribute('viewBox', '0 0 24 24')
  path.setAttribute('d', 'M12 2l7 9h-4v11h-6V11H5z')
  path.setAttribute('fill', '#e8ecf5')
  svg.append(path)
  return svg
}

function drawPanel(d) {
  if (d.labels) { labels = d.labels; dial = null }
  if (!dial) {
    const p = { arrow: arrow(), wind: h('div'), speed: h('div', { className: 'mut' }), who: h('span'), state: h('b'), fill: h('i'), lic: h('div', { className: 'lic' }), angle: 0 }
    p.bar = h('div', { className: 'bar' }, p.fill)
    p.dial = h('div', { className: 'dial' }, p.arrow)
    panel.replaceChildren(h('div', { className: 'wind' }, p.dial, h('div', {}, p.wind, p.speed)), h('div', { className: 'alarm' }, h('div', { className: 'line' }, p.who, p.state), p.bar), p.lic)
    dial = p
  }
  const p = dial, windy = d.angle !== undefined
  panel.className = ['right', 'left', 'top'].includes(d.position) ? d.position : 'right'
  p.arrow.style.visibility = windy ? 'visible' : 'hidden'
  if (windy) {
    p.angle += ((d.angle - p.angle) % 360 + 540) % 360 - 180 // the short way round
    p.arrow.style.transform = 'rotate(' + p.angle + 'deg)'
  }
  p.wind.textContent = t(windy ? 'hud_wind' : 'hud_still')
  p.speed.textContent = windy ? d.speed + ' m/s' : ''
  const level = d.level === undefined ? -1 : d.level, hot = d.spooked || level >= 0.5
  p.who.textContent = level < 0 ? t('hud_none') : t('kind_' + d.kind)
  p.state.textContent = level < 0 ? '' : d.spooked ? '! ' + t(d.why ? 'why_' + d.why : 'hud_spooked') : t(hot ? 'hud_uneasy' : 'hud_calm')
  p.state.className = hot ? 'warn' : 'good'
  p.bar.hidden = level < 0
  p.bar.className = hot ? 'bar hot' : 'bar'
  p.fill.style.width = (d.spooked ? 100 : Math.max(0, level) * 100) + '%'
  p.lic.textContent = (d.licence ? '✓ ' : '✕ ') + t(d.licence ? 'hud_licence' : 'hud_no_licence')
  p.lic.className = 'lic ' + (d.licence ? 'good' : 'warn')
  panel.hidden = false
}

// How many packs of a shop line to buy. Only things sold in packs have it.
const packs = {}
function stepper(i, s, cash) {
  const n = packs[i], name = t('item_' + s.item)
  const step = (key, text, by, off) => h('button', { textContent: text, title: t(key), 'aria-label': t(key) + ': ' + name, 'data-key': key + i, disabled: busy || off, onclick: () => { packs[i] += by; drawPage() } })
  return h('div', { className: 'step' }, step('ui_less', '−', -1, n < 2), h('b', { textContent: n }), step('ui_more', '+', 1, n >= s.max || cash < s.price * (n + 1)))
}
// The number that is chosen now, never more than there is money for.
const chosen = (i, s, cash) => packs[i] = Math.max(1, Math.min(packs[i] || 1, s.max || 1, Math.floor(cash / Math.max(1, s.price))))

function send(name, data) {
  if (busy) return
  busy = true
  drawPage()
  post(name, data)
}

function drawPage() {
  if (!view) return
  const d = view, has = d.licence > 0, list = arr(d.catch)
  const focused = document.activeElement?.dataset?.key
  const button = (key, text, fn, off, main) => h('button', { textContent: text, onclick: fn, disabled: busy || off, className: main ? 'pri' : '', 'data-key': key })
  const licence = h('section', { className: 'wide' }, h('div', { className: 'sum' },
    h('div', {}, h('h2', { textContent: t('ui_licence') }), h('div', { className: has ? 'good' : 'warn', textContent: (has ? '✓ ' : '✕ ') + (has ? t('ui_licence_days', Math.ceil(d.licence / 86400)) : t('ui_licence_none')) })),
    button('licence', t(has ? 'ui_renew' : 'ui_get', d.days, money(d.licencePrice)), () => send('licence'), d.cash < d.licencePrice, !has)))
  const shop = h('section', {}, h('h2', { textContent: t('ui_shop') }), arr(d.shop).map((s, i) => {
    const locked = s.licence && !has, out = s.stock === 0, n = chosen(i, s, d.cash)
    return h('div', { className: 'row' }, h('div', { className: 'nm' }, h('div', { textContent: t('item_' + s.item) + (s.count > 1 ? ' ×' + s.count * n : '') }),
      locked || out ? h('div', { className: 'mut', textContent: t(locked ? 'ui_need' : 'err_stock') }) : null), s.max > 1 && !locked ? stepper(i, s, d.cash) : null, h('b', { textContent: money(s.price * n) }),
      button('buy' + i, t('ui_buy'), () => send('buy', { index: i + 1, count: n }), locked || out || d.cash < s.price * n))
  }))
  const sale = h('section', {}, h('h2', { textContent: t('ui_catch') }),
    list.length ? list.map(c => h('div', { className: 'row' }, h('div', { className: 'nm' }, h('div', { textContent: t('item_' + c.name) }),
      c.quality ? h('div', { className: 'mut', textContent: t('quality_' + c.quality) }) : null), h('b', { textContent: '×' + c.count }))) : h('div', { className: 'mut', textContent: t('ui_empty') }),
    list.length ? h('div', {}, h('button', { className: 'pri sell', 'data-key': 'sell', textContent: t('ui_sell', money(d.total)), disabled: busy || !has, onclick: () => send('sell') }),
      has ? null : h('div', { className: 'mut', textContent: t('ui_need') })) : null)
  page.replaceChildren(h('div', { className: 'box', role: 'dialog', 'aria-label': t('ui_title') },
    h('header', {}, h('h1', { textContent: t('ui_title') }), h('span', { textContent: t('ui_cash', money(d.cash)) }),
      h('button', { className: 'x', textContent: '×', title: t('ui_close'), 'aria-label': t('ui_close'), 'data-key': 'close', onclick: () => post('close') })),
    h('main', {}, licence, shop, sale, h('section', { className: 'wide mut', textContent: t('ui_help') })),
    h('footer', { textContent: t('ui_stats', d.animals, d.perfect, money(d.earned)) })))
  page.hidden = false
  if (focused) page.querySelector('[data-key="' + focused + '"]')?.focus()
}

function drawProgress(d) {
  clearTimeout(timer)
  progress.hidden = !d.time
  if (!d.time) return
  progress.firstElementChild.textContent = d.label
  const fill = progress.querySelector('i')
  fill.style.transition = 'none'
  fill.style.width = '0'
  fill.getBoundingClientRect() // starts the bar from the left again
  fill.style.transition = 'width ' + d.time + 'ms linear'
  fill.style.width = '100%'
  timer = setTimeout(() => { progress.hidden = true }, d.time + 1000)
}

window.addEventListener('message', ({ data }) => {
  if (data.action === 'panel') drawPanel(data)
  else if (data.action === 'hide') panel.hidden = true
  else if (data.action === 'progress') drawProgress(data)
  else if (data.action === 'page') { labels = data.labels || labels; view = data.data; busy = false; drawPage() }
  else if (data.action === 'idle') { busy = false; if (!page.hidden) drawPage() }
  else if (data.action === 'close') { view = null; busy = false; page.hidden = true; page.replaceChildren() }
})
window.addEventListener('keydown', e => { if (e.key === 'Escape' && !page.hidden) post('close') })
