/* Teilo — Kern Glass v2 · Groups-first
   Standalone build of the claude.ai design canvas (page "v2 · Groups-first").

   app.js = a tiny template runtime + the prototype logic (class Component).
   The markup lives in index.html as <template id="app-tpl"> and uses:
     {{a.b}}                         value holes (text and attributes)
     <sc-if value="{{x}}">           render children when x is truthy
     <sc-for list="{{xs}}" as="x">   repeat children per item ($index available)
     onClick / onChange / onFocus / onScroll="{{fn}}"   event handlers
   Every state change re-renders the template and patches the live DOM in place,
   so scroll positions, focus and running transitions survive; nodes that come
   from a different sc-if / sc-for block are replaced, so screen entrance
   animations replay exactly as on the canvas. */

(function () {
  'use strict';

  const SVG_NS = 'http://www.w3.org/2000/svg';
  const EVENTS = { onclick: 'click', onchange: 'input', onfocus: 'focus', onscroll: 'scroll' };
  const HOLE = /\{\{\s*([^}]+?)\s*\}\}/g;
  let blockSeq = 0;

  function lookup(scope, expr) {
    if (expr === 'true') return true;
    if (expr === 'false') return false;
    if (/^-?\d+(\.\d+)?$/.test(expr)) return Number(expr);
    const parts = expr.split('.');
    let v = scope[parts[0]];
    for (let i = 1; i < parts.length && v != null; i++) v = v[parts[i]];
    return v;
  }

  function single(text) {
    const m = /^\{\{\s*([^}]+?)\s*\}\}$/.exec(text);
    return m ? m[1] : null;
  }

  function interpolate(text, scope) {
    return text.replace(HOLE, (_, expr) => {
      const v = lookup(scope, expr);
      return v == null || v === false ? '' : String(v);
    });
  }

  function blockId(node) {
    if (!node.__blk) node.__blk = 'b' + (++blockSeq);
    return node.__blk;
  }

  /* Render the children of a template node into fresh DOM nodes. */
  function renderChildren(tplParent, scope, key, out) {
    for (const node of tplParent.childNodes) renderNode(node, scope, key, out);
    return out;
  }

  function renderNode(node, scope, key, out) {
    if (node.nodeType === 3) {
      out.push(document.createTextNode(node.data.indexOf('{{') < 0 ? node.data : interpolate(node.data, scope)));
      return;
    }
    if (node.nodeType !== 1) return;
    const tag = node.localName;

    if (tag === 'sc-if') {
      const expr = single(node.getAttribute('value') || '');
      if (expr && lookup(scope, expr)) renderChildren(node, scope, blockId(node), out);
      return;
    }
    if (tag === 'sc-for') {
      const expr = single(node.getAttribute('list') || '');
      const list = (expr && lookup(scope, expr)) || [];
      const as = node.getAttribute('as') || 'item';
      const id = blockId(node);
      for (let i = 0; i < list.length; i++) {
        const inner = Object.create(scope);
        inner[as] = list[i];
        inner.$index = i;
        renderChildren(node, inner, id + ':' + i, out);
      }
      return;
    }

    const el = node.namespaceURI === SVG_NS ? document.createElementNS(SVG_NS, tag) : document.createElement(tag);
    el.__k = key;
    for (const attr of node.attributes) {
      const name = attr.name;
      if (name.startsWith('hint-')) continue;
      if (EVENTS[name]) {
        const expr = single(attr.value);
        const fn = expr && lookup(scope, expr);
        if (typeof fn === 'function') (el.__ev || (el.__ev = {}))[EVENTS[name]] = fn;
        continue;
      }
      let val;
      const expr = single(attr.value);
      if (expr) {
        const v = lookup(scope, expr);
        if (v == null) continue;
        if (v === false) { if (name.startsWith('aria-')) val = 'false'; else continue; }
        else if (v === true) val = name.startsWith('aria-') ? 'true' : '';
        else val = String(v);
      } else {
        val = attr.value.indexOf('{{') < 0 ? attr.value : interpolate(attr.value, scope);
      }
      if (name === 'value' && (tag === 'input' || tag === 'textarea')) el.__value = val;
      el.setAttribute(name, val);
    }
    if (el.__value !== undefined) el.value = el.__value;
    const kids = renderChildren(node, scope, null, []);
    for (const k of kids) el.appendChild(k);
    out.push(el);
  }

  /* Patch the live children of `parent` to match `nodes`. */
  function same(o, n) {
    if (o.nodeType !== n.nodeType) return false;
    if (n.nodeType === 3) return true;
    return o.nodeName === n.nodeName && o.__k === n.__k;
  }

  function syncAttrs(o, n) {
    for (let i = o.attributes.length - 1; i >= 0; i--) {
      const name = o.attributes[i].name;
      if (!n.hasAttribute(name)) o.removeAttribute(name);
    }
    for (const attr of n.attributes) {
      if (o.getAttribute(attr.name) !== attr.value) o.setAttribute(attr.name, attr.value);
    }
    o.__ev = n.__ev;
    if (n.__value !== undefined && o.value !== n.__value) o.value = n.__value;
  }

  function patch(parent, nodes) {
    let i = 0;
    for (; i < nodes.length; i++) {
      const n = nodes[i];
      const o = parent.childNodes[i];
      if (!o) { parent.appendChild(n); continue; }
      if (!same(o, n)) { parent.replaceChild(n, o); continue; }
      if (n.nodeType === 3) { if (o.data !== n.data) o.data = n.data; continue; }
      syncAttrs(o, n);
      patch(o, Array.from(n.childNodes));
    }
    while (parent.childNodes.length > i) parent.removeChild(parent.lastChild);
  }

  /* Delegated events: one listener per type on the host, bubbling through __ev. */
  function wireEvents(host) {
    function dispatch(type, e, bubble) {
      let stopped = false;
      for (let el = e.target; el && el !== host.parentNode; el = el.parentNode) {
        const fn = el.__ev && el.__ev[type];
        if (fn) {
          fn({
            type: type, target: e.target, currentTarget: el, nativeEvent: e, key: e.key,
            preventDefault: () => e.preventDefault(),
            stopPropagation: () => { stopped = true; e.stopPropagation(); }
          });
          if (stopped) return;
        }
        if (!bubble) return;
      }
    }
    host.addEventListener('click', (e) => dispatch('click', e, true));
    host.addEventListener('input', (e) => dispatch('input', e, true));
    host.addEventListener('focusin', (e) => dispatch('focus', e, true));
    host.addEventListener('scroll', (e) => dispatch('scroll', e, false), true);
  }

  /* Minimal class-component base: setState batches into one render per microtask. */
  class DCLogic {
    constructor(props) {
      this.props = props || {};
      this.state = {};
      this.__queue = [];
      this.__scheduled = false;
      this.__host = null;
    }
    setState(update) {
      this.__queue.push(update);
      if (this.__scheduled) return;
      this.__scheduled = true;
      queueMicrotask(() => this.__flush());
    }
    __flush() {
      this.__scheduled = false;
      if (!this.__host) return;
      let s = this.state;
      for (const u of this.__queue.splice(0)) {
        const part = typeof u === 'function' ? u(s, this.props) : u;
        if (part) s = Object.assign({}, s, part);
      }
      this.state = s;
      this.__render();
      if (this.componentDidUpdate) this.componentDidUpdate();
    }
    __render() {
      patch(this.__host, renderChildren(DCLogic.template.content, this.renderVals(), null, []));
    }
  }

  function mount(host, Klass, props) {
    if (!host.__wired) { wireEvents(host); host.__wired = true; }
    if (host.__inst) unmount(host);
    host.textContent = '';
    const inst = new Klass(props || {});
    inst.__host = host;
    host.__inst = inst;
    inst.__render();
    if (inst.componentDidMount) inst.componentDidMount();
    return inst;
  }

  function unmount(host) {
    const inst = host.__inst;
    if (!inst) return;
    if (inst.componentWillUnmount) inst.componentWillUnmount();
    inst.__host = null;
    host.__inst = null;
    host.textContent = '';
  }

  window.DCLogic = DCLogic;
  window.TeiloRuntime = { mount: mount, unmount: unmount };
})();

/* ---------- Prototype logic (unchanged from the canvas board) ---------- */
class Component extends DCLogic {
  constructor(...args) {
    super(...args);
    const CFG = (Component.CFG || { plat: 'ios', stack: ['groups'], gid: 'g1', gtab: 'expenses', boot: true, add: false, ng: false });
    this.plat = CFG.plat;
    this.timers = [];
    this.raf = {};
    this.seq = 40;
    this.lastTop = 0;
    this.last = null;
    const groups = this.seed();
    const g0 = groups.find((x) => x.id === CFG.gid) || groups[0];
    this.state = {
      boot: CFG.boot ? 'on' : 'off', pct: 0, stack: CFG.stack.slice(), anim: 'a-tab',
      gid: g0.id, gtab: CFG.gtab, sel: 'e1', q: '', fq: '',
      groups: groups, sync: 'idle', mini: false, navHidden: false,
      add: CFG.add ? 'open' : 'off', draft: CFG.add ? this.newDraft(g0, '3600', 'Sunset drinks at Park Bar', 'food') : null,
      pad: false, saved: false, settle: null, all: null, banner: 'off', comment: '', editComment: null, editCommentText: '', flashId: null,
      ng: CFG.ng ? 'open' : 'off', ngd: CFG.ng ? { name: 'Porto Spring', cur: 'EUR', tone: 'acid', simplify: true, icon: '' } : null,
      inviteSheet: null, syncSheet: false, signoutSheet: false, confirm: null, addMember: null,
      custom: null, editPay: null, notice: null, fresh: false, serverFromAccount: false,
      friendId: 'b', actGroup: 'all',
      profileName: 'Alice Lindqvist', profileTone: 'sig',
      authEmail: 'alice@example.com', authName: 'Alice Lindqvist', authPass: '', authPass2: '',
      authNewPass: '', authNewPass2: '', authServer: 'https://api.teilo.app',
      forgotSent: false, resetDone: false, welcomeUnreachable: false, signInError: false,
      checkEmailError: '', forgotError: false, resetExpired: false, serverError: false,
      notifPrefs: { expense_added: true, expense_updated: true, expense_deleted: true, settlement_recorded: true, comment_added: true, member_joined: true },
      joinPreview: { name: 'Porto Spring', code: 'PS', tone: 'acid', cur: 'EUR', inviter: 'b', inviterName: 'Bob', members: ['b', 'd'], memberCount: 3 },
      invited: false, twBal: null
    };
  }

  /* ---------- data ---------- */
  people() {
    return {
      a: { name: 'You', ini: 'AL', tone: 'sig' }, b: { name: 'Bob', ini: 'BO', tone: 'paper' }, d: { name: 'David', ini: 'DA', tone: 'acid' },
      s: { name: 'Sam', ini: 'SA', tone: 'rose' }, p: { name: 'Priya', ini: 'PR', tone: 'paper' }, k: { name: 'Kenji', ini: 'KE', tone: 'acid' },
      m: { name: 'Meera', ini: 'ME', tone: 'rose' }, r: { name: 'Rohan', ini: 'RO', tone: 'dim' }
    };
  }
  cats() {
    return {
      food: { label: 'Food & drink', code: 'FD', tone: 'sig' }, groceries: { label: 'Groceries', code: 'GR', tone: 'paper' },
      transport: { label: 'Transport', code: 'TR', tone: 'acid' }, entertainment: { label: 'Entertainment', code: 'EN', tone: 'rose' },
      lodging: { label: 'Lodging', code: 'LD', tone: '' }, general: { label: 'General', code: 'GN', tone: '' },
      utilities: { label: 'Utilities', code: 'UT', tone: 'acid' }, fees: { label: 'Fees', code: 'FE', tone: 'rose' }
    };
  }
  catOrder() { return ['food', 'groceries', 'transport', 'entertainment', 'lodging', 'utilities', 'general']; }
  curs() {
    return {
      EUR: { sym: '€', name: 'Euro', exp: 2 }, GBP: { sym: '£', name: 'British pound', exp: 2 }, USD: { sym: '$', name: 'US dollar', exp: 2 },
      INR: { sym: '₹', name: 'Indian rupee', exp: 2 }, JPY: { sym: '¥', name: 'Japanese yen', exp: 0 }, CHF: { sym: 'Fr', name: 'Swiss franc', exp: 2 },
      AUD: { sym: 'A$', name: 'Australian dollar', exp: 2 }, CAD: { sym: 'C$', name: 'Canadian dollar', exp: 2 }, SEK: { sym: 'kr', name: 'Swedish krona', exp: 2 },
      PLN: { sym: 'zł', name: 'Polish złoty', exp: 2 }, SGD: { sym: 'S$', name: 'Singapore dollar', exp: 2 }, BRL: { sym: 'R$', name: 'Brazilian real', exp: 2 }
    };
  }
  ones(ids) { const w = {}; ids.forEach((i) => { w[i] = 1; }); return w; }
  seed() {
    const mk = (ids) => (id, seq, title, total, cat, date, payer, extra) => Object.assign({ id: id, seq: seq, title: title, total: total, cat: cat, date: date, payer: payer, mode: 'equal', w: this.ones(ids), note: '', comments: [], created: '' }, extra || {});
    const L = ['a', 'b', 'd'], F = ['a', 's', 'p'], T = ['a', 'k', 'm'], G = ['a', 'r', 'p', 'm'];
    const e1 = mk(L), e2 = mk(F), e3 = mk(T), e4 = mk(G), eL = mk(['a', 'm']);
    return [
      { id: 'g1', name: 'Lisbon Weekend', code: 'LW', tone: 'sig', cur: 'EUR', owner: 'a', muted: false, members: L, simplify: true, settlements: [], invites: [
        { id: 'iv1', token: 'teilo.app/join/lisbon-7d', expires: 'in 7 days', uses: '0 of 10', revoked: false }
      ], events: [{ type: 'member_joined', who: 'b', date: '2026-12-15', seq: 0.5, text: 'Bob joined Lisbon Weekend' }], expenses: [
        e1('e1', 5, 'Dinner at Time Out Market', 4500, 'food', '2026-12-19', 'a', { note: 'Booked the long table by the window.', comments: [{ who: 'b', text: 'Same table on Sunday? I can book it.', when: '2h ago' }], created: 'Sat 19 Dec · 20:14' }),
        e1('e5', 4, 'Fado night tickets', 5400, 'entertainment', '2026-12-18', 'd', { created: 'Fri 18 Dec · 22:40' }),
        e1('e2', 3, 'Tram 28 tickets', 1890, 'transport', '2026-12-18', 'b', { created: 'Fri 18 Dec · 11:05' }),
        e1('e3', 2, 'Pastéis & coffee', 760, 'food', '2026-12-17', 'a', { note: 'Manteigaria, obviously.', created: 'Thu 17 Dec · 09:30' }),
        e1('e4', 1, 'Groceries at Pingo Doce', 6230, 'groceries', '2026-12-16', 'a', { created: 'Wed 16 Dec · 18:12' })
      ] },
      { id: 'g2', name: 'Flat 12B', code: 'FB', tone: 'paper', cur: 'GBP', owner: 's', muted: false, members: F, simplify: true, settlements: [], invites: [], events: [{ type: 'member_joined', who: 's', date: '2026-12-01', seq: 0.5, text: 'Sam joined Flat 12B' }], expenses: [
        e2('f1', 4, 'Electricity · December', 7230, 'utilities', '2026-12-14', 'p', { created: 'Mon 14 Dec · 08:20' }),
        e2('f2', 3, 'Weekly groceries', 5460, 'groceries', '2026-12-10', 'a', { created: 'Thu 10 Dec · 19:02' }),
        e2('f3', 2, 'Deep clean', 4500, 'general', '2026-12-06', 'a', { note: 'End-of-term clean before the inspection.', created: 'Sun 6 Dec · 12:45' }),
        e2('f4', 1, 'Internet · December', 3600, 'utilities', '2026-12-02', 's', { created: 'Wed 2 Dec · 09:10' })
      ] },
      { id: 'g3', name: 'Tokyo 2027', code: 'TK', tone: 'acid', cur: 'JPY', owner: 'k', muted: false, members: T, simplify: true, settlements: [], invites: [], events: [], expenses: [
        e3('t1', 2, 'Ryokan deposit', 36000, 'lodging', '2026-11-28', 'k', { note: 'Two nights in Hakone, refundable until March.', created: 'Sat 28 Nov · 21:30' }),
        e3('t2', 1, 'Museum tickets', 11400, 'entertainment', '2026-11-26', 'a', { created: 'Thu 26 Nov · 13:15' })
      ] },
      { id: 'g4', name: 'Goa · Nov 2026', code: 'GO', tone: 'rose', cur: 'INR', owner: 'r', muted: false, members: G, simplify: true, invites: [], events: [], expenses: [
        e4('o1', 2, 'Beach villa', 2400000, 'lodging', '2026-11-14', 'r', { created: 'Sat 14 Nov · 16:00' }),
        e4('o2', 1, 'Scooter rental', 480000, 'transport', '2026-11-15', 'a', { created: 'Sun 15 Nov · 10:30' })
      ], settlements: [
        { id: 'x1', seq: 3, from: 'a', to: 'r', amt: 480000, date: '2026-11-20' },
        { id: 'x2', seq: 4, from: 'p', to: 'r', amt: 600000, date: '2026-11-20' },
        { id: 'x3', seq: 5, from: 'p', to: 'a', amt: 120000, date: '2026-11-21' },
        { id: 'x4', seq: 6, from: 'm', to: 'r', amt: 600000, date: '2026-11-21' },
        { id: 'x5', seq: 7, from: 'm', to: 'a', amt: 120000, date: '2026-11-21' }
      ] },
      { id: 'gl', name: 'Barcelona 2025', code: 'BA', tone: 'rose', cur: 'EUR', owner: 'm', muted: false, left: true, members: ['a', 'm'], simplify: true, invites: [], events: [], expenses: [
        eL('b1', 2, 'Tapas at El Born', 4200, 'food', '2025-06-14', 'm', { created: 'Sat 14 Jun 2025 · 21:10' })
      ], settlements: [
        { id: 'bx1', seq: 3, from: 'a', to: 'm', amt: 2100, date: '2025-06-15' }
      ] }
    ];
  }
  newDraft(g, digits, title, cat) {
    const ids = g.members, n = ids.length;
    const on = {}, pct = {}, shares = {};
    const base = Math.floor(10000 / n);
    ids.forEach((i, k) => { on[i] = true; pct[i] = base + (k < 10000 - base * n ? 1 : 0); shares[i] = 1; });
    return { gid: g.id, digits: digits, title: title, cat: cat, payer: 'a', mode: 'equal', on: on, pct: pct, shares: shares, exact: null, multi: false, payers: null, editId: null };
  }

  /* ---------- money (integer minor units only) ---------- */
  alloc(T, w, ids) {
    const out = {};
    ids.forEach((i) => { out[i] = 0; });
    const use = ids.filter((i) => (w[i] || 0) > 0);
    const W = use.reduce((s, i) => s + w[i], 0);
    if (!W || T <= 0) return out;
    let used = 0;
    const rem = [];
    use.forEach((i) => { const p = T * w[i]; out[i] = Math.floor(p / W); used += out[i]; rem.push({ i: i, r: p % W }); });
    rem.sort((x, y) => (y.r - x.r) || (x.i < y.i ? -1 : 1));
    for (let k = 0; k < T - used; k++) out[rem[k].i] += 1;
    return out;
  }
  split(e, g) { return e.mode === 'exact' ? e.amounts : this.alloc(e.total, e.w, g.members); }
  grp(n) { return String(n).replace(/\B(?=(\d{3})+(?!\d))/g, ','); }
  fmt(v, cur, signed) {
    const C = this.curs()[cur || 'EUR'];
    const neg = v < 0;
    const a = Math.abs(Math.round(v));
    const s = C.exp === 0 ? this.grp(a) : this.grp(Math.floor(a / 100)) + '.' + String(a % 100).padStart(2, '0');
    return (neg ? '−' : (signed && v > 0 ? '+' : '')) + C.sym + s;
  }
  pctStr(bp) { return (bp / 100).toFixed(2) + '%'; }
  ledger(g) {
    const ids = g.members;
    const E = {};
    ids.forEach((i) => { E[i] = {}; ids.forEach((j) => { E[i][j] = 0; }); });
    const sorted = ids.slice().sort();
    g.expenses.forEach((e) => {
      const s = this.split(e, g);
      const paid = e.payers || { [e.payer]: e.total };
      const remO = {}, remA = {};
      sorted.forEach((i) => { remO[i] = s[i] || 0; remA[i] = paid[i] || 0; });
      sorted.forEach((i) => {
        sorted.forEach((p) => {
          const m = Math.min(remO[i], remA[p]);
          if (m > 0) { E[i][p] += m; remO[i] -= m; remA[p] -= m; }
        });
      });
    });
    g.settlements.forEach((x) => { E[x.from][x.to] -= x.amt; });
    const direct = [];
    for (let x = 0; x < ids.length; x++) for (let y = x + 1; y < ids.length; y++) {
      const i = ids[x], j = ids[y], v = E[i][j] - E[j][i];
      if (v > 0) direct.push({ from: i, to: j, amt: v }); else if (v < 0) direct.push({ from: j, to: i, amt: -v });
    }
    const net = {};
    ids.forEach((i) => { net[i] = 0; });
    direct.forEach((t) => { net[t.from] -= t.amt; net[t.to] += t.amt; });
    const debt = ids.filter((i) => net[i] < 0).map((i) => ({ i: i, v: -net[i] }));
    const cred = ids.filter((i) => net[i] > 0).map((i) => ({ i: i, v: net[i] }));
    const simp = [];
    const ord = (p, q) => (q.v - p.v) || (p.i < q.i ? -1 : 1);
    while (debt.length && cred.length) {
      debt.sort(ord); cred.sort(ord);
      const d = debt[0], c = cred[0], mm = Math.min(d.v, c.v);
      simp.push({ from: d.i, to: c.i, amt: mm });
      d.v -= mm; c.v -= mm;
      if (!d.v) debt.shift();
      if (!c.v) cred.shift();
    }
    direct.sort((p, q) => q.amt - p.amt);
    return { direct: direct, simp: simp, net: net, plan: g.simplify ? simp : direct };
  }
  sorted(g) {
    const items = g.expenses.map((e) => ({ kind: 'e', date: e.date, seq: e.seq, e: e })).concat(g.settlements.map((x) => ({ kind: 's', date: x.date, seq: x.seq, x: x })));
    return items.sort((p, q) => (p.date < q.date ? 1 : p.date > q.date ? -1 : q.seq - p.seq));
  }
  dayLabel(d) {
    const dt = new Date(d + 'T12:00:00');
    const mon = ['Jan', 'Feb', 'Mar', 'Apr', 'May', 'Jun', 'Jul', 'Aug', 'Sep', 'Oct', 'Nov', 'Dec'][dt.getMonth()];
    const wd = ['Sunday', 'Monday', 'Tuesday', 'Wednesday', 'Thursday', 'Friday', 'Saturday'][dt.getDay()];
    const name = d === '2026-12-19' ? 'Today' : d === '2026-12-18' ? 'Yesterday' : wd;
    return name + ' · ' + dt.getDate() + ' ' + mon;
  }
  shortDate(d) { const p = this.dayLabel(d).split(' · '); return p[0] === 'Today' || p[0] === 'Yesterday' ? p[0] : p[1]; }
  who(i, lower) { return i === 'a' ? (lower ? 'you' : 'You') : this.people()[i].name; }
  payerIds(e) { return e.payers ? Object.keys(e.payers).filter((i) => e.payers[i] > 0) : [e.payer]; }
  payerNames(e, lower) {
    const ids = this.payerIds(e);
    if (!ids.length) return this.who(e.payer, lower);
    const names = ids.map((i) => this.who(i, lower));
    if (names.length === 1) return names[0];
    if (names.length === 2) return names[0] + (lower ? ' and ' : ' & ') + names[1];
    return names.slice(0, -1).join(', ') + (lower ? ' and ' : ' & ') + names[names.length - 1];
  }
  itemText(it, g) {
    if (it.kind === 's') return this.who(it.x.from) + ' paid ' + this.who(it.x.to, true) + ' ' + this.fmt(it.x.amt, g.cur);
    return this.payerNames(it.e) + ' paid ' + this.fmt(it.e.total, g.cur) + ' for ' + it.e.title;
  }
  grp0(st) { return st.groups.find((x) => x.id === st.gid) || st.groups.find((x) => !x.left) || st.groups[0]; }
  updGroup(gid, fn) { this.setState((s) => ({ groups: s.groups.map((x) => (x.id === gid ? fn(x) : x)) })); }
  codeOf(name) {
    const w = (name || '').trim().split(/\s+/).filter(Boolean);
    if (!w.length) return 'NG';
    return (w.length === 1 ? w[0].slice(0, 2) : w[0][0] + w[1][0]).toUpperCase();
  }
  activeGroups(st) {
    const s = st || this.state;
    if (s.fresh) return [];
    return s.groups.filter((x) => !x.left);
  }
  iconPaths() {
    return {
      plane: 'M2.5 11.5 17.5 4l-2.5 12-4.5-4-3.5 2.5.5-4.5z',
      home: 'M3.5 9.5 10 3.5l6.5 6v6a1 1 0 0 1-1 1h-3v-4h-5v4h-3a1 1 0 0 1-1-1z',
      food: 'M5 3v7a2 2 0 0 0 2 2v5M8 3v5M11 3v14M14 3c1.5 1 2 2.5 2 4.5S15.5 11 14 11',
      gift: 'M3.5 8h13v3h-13zM4.5 11v6h11v-6M10 8v9M10 8C8.5 4 5 5 6.5 8M10 8c1.5-4 5-3 3.5 0',
      mountain: 'M2.5 16.5 8 7l3.5 5 2-3 4 7.5z',
      briefcase: 'M3.5 7h13v9h-13zM7.5 7V5h5v2',
      heart: 'M10 16.5S3.5 12.5 3.5 7.8a3.3 3.3 0 0 1 6.5-1 3.3 3.3 0 0 1 6.5 1c0 4.7-6.5 8.7-6.5 8.7z',
      sparkles: 'M10 3l1.4 4.1L15.5 8.5l-4.1 1.4L10 14l-1.4-4.1L4.5 8.5l4.1-1.4z'
    };
  }
  iconOf(g) { return g && g.icon ? (this.iconPaths()[g.icon] || '') : ''; }
  tileVM(g) {
    const p = this.iconOf(g);
    return { hasIcon: !!p, noIcon: !p, iconPath: p };
  }
  friendMap(groups) {
    const F = {};
    groups.forEach((x) => {
      const LX = this.ledger(x);
      x.members.forEach((j) => {
        if (j === 'a') return;
        F[j] = F[j] || { groups: [], groupObjs: [], bal: {}, order: [] };
        F[j].groups.push(x.name);
        F[j].groupObjs.push(x);
        let v = 0;
        LX.direct.forEach((t) => { if (t.from === j && t.to === 'a') v += t.amt; if (t.from === 'a' && t.to === j) v -= t.amt; });
        if (!(x.cur in F[j].bal)) F[j].order.push(x.cur);
        F[j].bal[x.cur] = (F[j].bal[x.cur] || 0) + v;
      });
    });
    return F;
  }
  pairwiseZero(g, who) {
    const L = this.ledger(g);
    return L.direct.every((t) => t.from !== who && t.to !== who);
  }
  hasRows(g) { return g.expenses.length > 0 || g.settlements.length > 0; }
  pendingList(st) {
    const out = [];
    st.groups.forEach((x) => {
      x.expenses.forEach((e) => { if (e.pending) out.push({ id: e.id, gid: x.id, label: e.title, kind: 'edit', group: x.name }); });
      x.settlements.forEach((s) => { if (s.pending) out.push({ id: s.id, gid: x.id, label: this.who(s.from) + ' → ' + this.who(s.to, true), kind: 'payment', group: x.name }); });
    });
    return out;
  }

  draftCalc(dr, g) {
    const ids = g.members;
    const C = this.curs()[g.cur];
    const T = parseInt(dr.digits || '0', 10);
    const on = dr.on;
    const count = ids.filter((i) => on[i]).length;
    let amounts, weights = null, ok = true, note = '';
    if (dr.mode === 'equal') { weights = {}; ids.forEach((i) => { weights[i] = on[i] ? 1 : 0; }); amounts = this.alloc(T, weights, ids); }
    else if (dr.mode === 'percent') {
      weights = {}; ids.forEach((i) => { weights[i] = on[i] ? dr.pct[i] : 0; });
      const sum = ids.reduce((s, i) => s + weights[i], 0);
      amounts = this.alloc(T, weights, ids);
      if (sum !== 10000) { ok = false; note = sum < 10000 ? this.pctStr(10000 - sum) + ' left to assign' : this.pctStr(sum - 10000) + ' over 100%'; }
    } else if (dr.mode === 'shares') {
      weights = {}; ids.forEach((i) => { weights[i] = on[i] ? dr.shares[i] : 0; });
      amounts = this.alloc(T, weights, ids);
      if (!ids.some((i) => weights[i] > 0)) { ok = false; note = 'Give someone at least one share'; }
    } else {
      const ex = dr.exact || {};
      amounts = {}; ids.forEach((i) => { amounts[i] = on[i] ? (ex[i] || 0) : 0; });
      const sum = ids.reduce((s, i) => s + amounts[i], 0);
      if (sum !== T) { ok = false; note = sum < T ? this.fmt(T - sum, g.cur) + ' left to assign' : this.fmt(sum - T, g.cur) + ' over the total'; }
    }
    if (!count) { ok = false; note = 'Pick at least one person'; }
    if (T <= 0) { ok = false; note = 'Enter an amount'; }
    let payers = null;
    if (dr.multi) {
      const pv = dr.payers || {};
      payers = {};
      ids.forEach((i) => { payers[i] = pv[i] || 0; });
      const psum = ids.reduce((s, i) => s + payers[i], 0);
      if (psum !== T) {
        if (ok || !note) note = psum < T ? this.fmt(T - psum, g.cur) + ' left to assign to payers' : this.fmt(psum - T, g.cur) + ' over the total in payers';
        ok = false;
      }
    } else {
      payers = { [dr.payer]: T };
    }
    if (ok) note = 'Adds up to ' + this.fmt(T, g.cur) + (dr.multi ? ' · ' + Object.keys(payers).filter((i) => payers[i] > 0).length + ' payers' : C.exp ? ' · exact to the cent' : ' · exact to the yen');
    return { T: T, amounts: amounts, weights: weights, payers: payers, ok: ok, note: note, count: count };
  }

  /* ---------- lifecycle ---------- */
  reduced() {
    if (this.props.reduceMotion) return true;
    try { return window.matchMedia('(prefers-reduced-motion: reduce)').matches; } catch (e) { return false; }
  }
  later(fn, ms) { const t = setTimeout(fn, ms); this.timers.push(t); return t; }
  target(st) { const g = this.grp0(st); return { gid: g.id, bal: this.ledger(g).net.a || 0 }; }
  componentDidMount() {
    this.last = this.target(this.state);
    if (this.state.boot === 'on') {
      if (this.reduced()) { this.setState({ boot: 'off' }); return; }
      this.iv = setInterval(() => { this.setState((s) => ({ pct: Math.min(99, s.pct + 6 + Math.floor(Math.random() * 9)) })); }, 90);
      this.later(() => { clearInterval(this.iv); this.setState({ pct: 100, boot: 'leaving' }); }, 1500);
      this.later(() => { this.setState({ boot: 'off' }); }, 2260);
      this.later(() => { this.setState({ banner: 'on' }); }, 4200);
      this.later(() => { if (this.state.banner === 'on') this.setState({ banner: 'out' }); }, 8200);
      this.later(() => { if (this.state.banner === 'out') this.setState({ banner: 'off' }); }, 8600);
    }
  }
  componentWillUnmount() {
    this.timers.forEach((t) => clearTimeout(t));
    clearInterval(this.iv);
    Object.keys(this.raf).forEach((k) => cancelAnimationFrame(this.raf[k]));
  }
  componentDidUpdate() {
    const t = this.target(this.state);
    const l = this.last;
    this.last = t;
    if (!l) return;
    if (t.gid !== l.gid) { cancelAnimationFrame(this.raf.twBal); if (this.state.twBal !== null) this.setState({ twBal: null }); return; }
    if (t.bal !== l.bal) this.tween('twBal', this.state.twBal == null ? l.bal : this.state.twBal, t.bal);
  }
  tween(key, from, to) {
    cancelAnimationFrame(this.raf[key]);
    if (this.reduced() || from === to) { this.setState({ [key]: null }); return; }
    const t0 = performance.now(), dur = 640;
    const step = (now) => {
      const p = Math.max(0, Math.min(1, (now - t0) / dur)); // rAF time can precede t0
      const e = 1 - Math.pow(1 - p, 3);
      this.setState({ [key]: p < 1 ? Math.round(from + (to - from) * e) : null });
      if (p < 1) this.raf[key] = requestAnimationFrame(step);
    };
    this.raf[key] = requestAnimationFrame(step);
  }

  /* ---------- navigation ---------- */
  screen() { const s = this.state.stack; return s[s.length - 1]; }
  resetScroll() { this.lastTop = 0; return { mini: false, navHidden: false }; }
  tab(name) { if (this.screen() === name && this.state.stack.length === 1) return; this.setState(Object.assign({ stack: [name], anim: 'a-tab' }, this.resetScroll())); }
  push(name, extra) { this.setState(Object.assign({ stack: this.state.stack.concat([name]), anim: 'a-push' }, this.resetScroll(), extra || {})); }
  back() { const s = this.state.stack.slice(0, -1); this.setState(Object.assign({ stack: s.length ? s : ['groups'], anim: 'a-pop' }, this.resetScroll())); }
  openGroup(id) { this.push('group', { gid: id, gtab: 'expenses', q: '', invited: false }); }
  openExpense(id) { this.push('expense', { sel: id, comment: '' }); }
  onScroll(e) {
    const t = e.currentTarget.scrollTop;
    const last = this.lastTop;
    this.lastTop = t;
    if (this.plat === 'ios') { const m = t > 34; if (m !== this.state.mini) this.setState({ mini: m }); return; }
    let h = this.state.navHidden;
    if (t > last + 3 && t > 70) h = true; else if (t < last - 3 || t < 40) h = false;
    if (h !== this.state.navHidden) this.setState({ navHidden: h });
  }

  /* ---------- actions ---------- */
  runSync() {
    if (this.state.sync === 'syncing') return;
    if (this.state.sync === 'offline') {
      this.setState({ sync: 'retrying' });
      this.later(() => { if (this.state.sync === 'retrying') this.setState({ sync: 'offline' }); }, 1500);
      return;
    }
    this.setState({ sync: 'syncing' });
    this.later(() => {
      this.setState((s) => ({ sync: 'idle', groups: s.groups.map((g) => Object.assign({}, g, {
        expenses: g.expenses.map((e) => (e.pending ? Object.assign({}, e, { pending: false }) : e)),
        settlements: g.settlements.map((x) => (x.pending ? Object.assign({}, x, { pending: false }) : x))
      })) }));
    }, 1100);
  }
  openAdd() { const g = this.grp0(this.state); this.setState({ add: 'open', draft: this.newDraft(g, '', '', 'food'), pad: true, saved: false }); }
  openEdit() {
    const g = this.grp0(this.state);
    const ex = g.expenses.find((e) => e.id === this.state.sel);
    if (!ex) return;
    const d = this.newDraft(g, String(ex.total), ex.title, ex.cat);
    const s = this.split(ex, g);
    g.members.forEach((i) => { d.on[i] = ex.mode === 'exact' ? s[i] > 0 : (ex.w[i] || 0) > 0; });
    d.payer = ex.payer; d.mode = ex.mode; d.editId = ex.id;
    if (ex.payers) { d.multi = true; d.payers = Object.assign({}, ex.payers); }
    if (ex.mode === 'percent') d.pct = Object.assign({}, d.pct, ex.w);
    if (ex.mode === 'shares') d.shares = Object.assign({}, d.shares, ex.w);
    if (ex.mode === 'exact') d.exact = Object.assign({}, ex.amounts);
    this.setState({ add: 'open', draft: d, pad: false, saved: false });
  }
  closeAdd() { if (this.state.add !== 'open') return; this.setState({ add: 'out' }); this.later(() => this.setState({ add: 'off', pad: false }), 340); }
  setDraft(patch) { this.setState((s) => ({ draft: Object.assign({}, s.draft, patch) })); }
  press(k) {
    const d = this.state.draft;
    let v = d.digits || '';
    if (k === 'del') v = v.slice(0, -1);
    else if (v.length < 10) v = (v + k).replace(/^0+/, '');
    this.setDraft({ digits: v });
  }
  setMode(m) {
    const d = this.state.draft;
    const g = this.state.groups.find((x) => x.id === d.gid);
    const patch = { mode: m };
    if (m === 'exact' && !d.exact) { const w = {}; g.members.forEach((i) => { w[i] = d.on[i] ? 1 : 0; }); patch.exact = this.alloc(parseInt(d.digits || '0', 10), w, g.members); }
    this.setDraft(patch);
  }
  stepPerson(i, dir) {
    const d = this.state.draft;
    const g = this.state.groups.find((x) => x.id === d.gid);
    const unit = 100;
    if (d.mode === 'percent') { const p = Object.assign({}, d.pct); p[i] = Math.max(0, Math.min(10000, p[i] + dir * 500)); this.setDraft({ pct: p }); }
    else if (d.mode === 'shares') { const p = Object.assign({}, d.shares); p[i] = Math.max(0, Math.min(99, p[i] + dir)); this.setDraft({ shares: p }); }
    else if (d.mode === 'exact') { const p = Object.assign({}, d.exact); p[i] = Math.max(0, (p[i] || 0) + dir * unit); this.setDraft({ exact: p }); }
  }
  toggleMulti() {
    const d = this.state.draft;
    const g = this.state.groups.find((x) => x.id === d.gid);
    if (d.multi) { this.setDraft({ multi: false, payers: null }); return; }
    const p = {};
    g.members.forEach((i) => { p[i] = 0; });
    p[d.payer] = parseInt(d.digits || '0', 10);
    this.setDraft({ multi: true, payers: p });
  }
  stepPayer(i, dir) {
    const d = this.state.draft;
    if (!d.multi) return;
    const p = Object.assign({}, d.payers);
    p[i] = Math.max(0, (p[i] || 0) + dir * 100);
    this.setDraft({ payers: p });
  }
  save() {
    const d = this.state.draft;
    const g = this.state.groups.find((x) => x.id === d.gid);
    const c = this.draftCalc(d, g);
    if (!c.ok || this.state.saved) return;
    this.setState({ saved: true, pad: false });
    const primary = d.multi ? (Object.keys(c.payers).find((i) => c.payers[i] > 0) || d.payer) : d.payer;
    const fields = { title: d.title.trim() || 'Untitled expense', total: c.T, cat: d.cat, payer: primary, payers: d.multi ? c.payers : null, mode: d.mode, w: c.weights || this.ones(g.members), amounts: d.mode === 'exact' ? c.amounts : null, pending: true };
    const id = d.editId || 'n' + (++this.seq);
    const seq = ++this.seq;
    this.later(() => this.setState({ add: 'out' }), 620);
    this.later(() => {
      this.updGroup(g.id, (x) => Object.assign({}, x, {
        expenses: d.editId
          ? x.expenses.map((e) => (e.id === d.editId ? Object.assign({}, e, fields) : e))
          : [Object.assign({ id: id, seq: seq, date: '2026-12-19', note: '', comments: [], created: 'Today · just now' }, fields)].concat(x.expenses)
      }));
      const scr = this.screen();
      const extra = scr === 'group' || scr === 'expense' ? {} : Object.assign({ stack: [this.state.stack[0], 'group'], anim: 'a-push', gid: g.id }, this.resetScroll());
      this.setState(Object.assign({ add: 'off', saved: false, flashId: id, gtab: scr === 'expense' ? this.state.gtab : 'expenses', q: '' }, extra));
    }, 960);
    this.later(() => this.runSync(), 2600);
  }
  openSettle(t) { if (!t) return; this.setState({ settle: { from: t.from, to: t.to, amt: t.amt, step: 'ask', out: false } }); }
  closeSettle() { const s = this.state.settle; if (!s || s.out) return; this.setState({ settle: Object.assign({}, s, { out: true }) }); this.later(() => this.setState({ settle: null }), 330); }
  addSettlements(gid, list) {
    const today = '2026-12-19';
    const made = list.map((t) => ({ id: 's' + (++this.seq), seq: this.seq, from: t.from, to: t.to, amt: t.amt, date: today, pending: true }));
    this.updGroup(gid, (x) => Object.assign({}, x, { settlements: x.settlements.concat(made) }));
    return made;
  }
  confirmSettle() {
    const s = this.state.settle;
    const gid = this.state.gid;
    this.setState({ settle: Object.assign({}, s, { step: 'done' }) });
    this.later(() => {
      const made = this.addSettlements(gid, [s]);
      this.setState(Object.assign({ settle: null, flashId: made[0].id, stack: this.state.stack.slice(0, -1), anim: 'a-pop', gtab: 'settlements' }, this.resetScroll()));
    }, 1250);
    this.later(() => this.runSync(), 3000);
  }
  recordAll() {
    const g = this.grp0(this.state);
    const plan = this.ledger(g).plan;
    if (!plan.length || this.state.all) return;
    this.setState({ all: { n: plan.length } });
    this.later(() => {
      const made = this.addSettlements(g.id, plan);
      const s = this.state.stack.slice(0, -1);
      this.setState(Object.assign({ all: null, stack: s, anim: 'a-pop', gtab: 'settlements', flashId: made[0].id }, this.resetScroll()));
    }, 1350);
    this.later(() => this.runSync(), 3000);
  }
  postComment() {
    const text = (this.state.comment || '').trim();
    if (!text) return;
    const sel = this.state.sel;
    this.updGroup(this.state.gid, (g) => Object.assign({}, g, { expenses: g.expenses.map((e) => (e.id === sel ? Object.assign({}, e, { comments: e.comments.concat([{ who: 'a', text: text, when: 'Just now' }]) }) : e)) }));
    this.setState({ comment: '' });
  }
  startEditComment(ci) {
    const g = this.grp0(this.state);
    const ex = g.expenses.find((e) => e.id === this.state.sel);
    if (!ex || !ex.comments[ci]) return;
    this.setState({ editComment: { idx: ci }, editCommentText: ex.comments[ci].text });
  }
  cancelEditComment() { this.setState({ editComment: null, editCommentText: '' }); }
  saveComment(ci) {
    const text = (this.state.editCommentText || '').trim();
    if (!text) return;
    const sel = this.state.sel;
    this.updGroup(this.state.gid, (g) => Object.assign({}, g, { expenses: g.expenses.map((e) => (e.id === sel ? Object.assign({}, e, { comments: e.comments.map((c, i) => (i === ci ? Object.assign({}, c, { text: text, when: 'Just now' }) : c)) }) : e)) }));
    this.setState({ editComment: null, editCommentText: '' });
  }
  deleteComment(ci) {
    const sel = this.state.sel;
    this.updGroup(this.state.gid, (g) => Object.assign({}, g, { expenses: g.expenses.map((e) => (e.id === sel ? Object.assign({}, e, { comments: e.comments.filter((c, i) => i !== ci) }) : e)) }));
    this.setState({ editComment: null, editCommentText: '' });
  }
  openBanner() {
    this.setState({ banner: 'out' });
    this.later(() => this.setState({ banner: 'off' }), 360);
    this.setState(Object.assign({ stack: [this.state.stack[0], 'group', 'expense'], anim: 'a-push', gid: 'g1', gtab: 'expenses', sel: 'e1' }, this.resetScroll()));
  }
  openNG() { this.setState({ ng: 'open', ngd: { name: '', cur: 'EUR', tone: 'acid', icon: '', simplify: true, q: '' }, fresh: false }); }
  closeNG() { if (this.state.ng !== 'open') return; this.setState({ ng: 'out' }); this.later(() => this.setState({ ng: 'off' }), 340); }
  setNG(patch) { this.setState((s) => ({ ngd: Object.assign({}, s.ngd, patch) })); }
  createGroup() {
    const n = this.state.ngd;
    if (!n || !n.name.trim()) return;
    const id = 'g' + (++this.seq);
    const g = { id: id, name: n.name.trim(), code: this.codeOf(n.name), tone: n.tone, icon: n.icon || '', cur: n.cur, owner: 'a', muted: false, members: ['a'], simplify: n.simplify, expenses: [], settlements: [], invites: [], events: [], fresh: true };
    this.setState((s) => ({ groups: [g].concat(s.groups), ng: 'out', fresh: false }));
    this.later(() => this.setState(Object.assign({ ng: 'off', stack: ['groups', 'group'], anim: 'a-push', gid: id, gtab: 'expenses', q: '' }, this.resetScroll())), 360);
  }

  /* ---------- design-source additions: auth, settings, invites, states ---------- */
  setAuth(patch) { this.setState({ auth: Object.assign({}, this.state.auth || {}, patch) }); }
  onAuthEmail(e) { this.setState({ authEmail: e.target.value }); }
  onAuthName(e) { this.setState({ authName: e.target.value }); }
  onAuthPass(e) { this.setState({ authPass: e.target.value }); }
  onAuthPass2(e) { this.setState({ authPass2: e.target.value }); }
  onAuthNewPass(e) { this.setState({ authNewPass: e.target.value }); }
  onAuthNewPass2(e) { this.setState({ authNewPass2: e.target.value }); }
  onAuthServer(e) { this.setState({ authServer: e.target.value }); }
  onProfileName(e) { this.setState({ profileName: e.target.value }); }
  saveProfile() { this.setState({ notice: 'Profile saved.' }); this.back(); }
  goAuth(name) { this.setState(Object.assign({ stack: [name], anim: name === 'welcome' ? 'a-tab' : 'a-push', boot: 'off', notice: null, forgotSent: false, resetDone: false, welcomeUnreachable: false, signInError: false, checkEmailError: '', forgotError: false, resetExpired: false, serverError: false }, this.resetScroll())); }
  authSuccess() { this.setState(Object.assign({ stack: ['groups'], anim: 'a-tab', forgetSent: false, forgotSent: false, resetDone: false, welcomeUnreachable: false, signInError: false, checkEmailError: '', forgotError: false, resetExpired: false, serverError: false, notice: null, boot: 'off' }, this.resetScroll())); }
  authSubmitSignIn() { this.authSuccess(); }
  authSubmitSignUp() { this.setState(Object.assign({ stack: ['checkemail'], anim: 'a-push', boot: 'off' }, this.resetScroll())); }
  authForgotSubmit() { this.setState({ forgotSent: true }); }
  authResetSubmit() { if (this.state.authNewPass && this.state.authNewPass === this.state.authNewPass2) this.setState({ resetDone: true }); else this.setState({ notice: 'Passwords do not match.' }); }
  openServerAuth() { this.push('server', { serverFromAccount: false }); }
  openServerAccount() { this.push('server', { serverFromAccount: true }); }
  serverSave() {
    if (this.state.serverFromAccount) { this.setState({ confirm: { kind: 'changeServer' } }); return; }
    this.back();
    this.setState({ notice: 'Server saved. Sign in with an account on this server.' });
  }
  openInvite(gid) {
    const g = this.state.groups.find((x) => x.id === gid);
    if (!g) return;
    let inv = (g.invites || []).find((i) => !i.revoked);
    if (!inv) {
      const id = 'iv' + (++this.seq);
      inv = { id: id, token: 'teilo.app/join/' + g.code.toLowerCase() + '-' + id, expires: 'in 7 days', uses: '0 of 10', revoked: false };
      this.updGroup(gid, (x) => Object.assign({}, x, { invites: (x.invites || []).concat([inv]) }));
    }
    this.setState({ inviteSheet: { gid: gid, copied: false }, invited: true });
  }
  copyInvite() { this.setState((s) => ({ inviteSheet: s.inviteSheet ? Object.assign({}, s.inviteSheet, { copied: true }) : null, invited: true })); }
  closeInvite() { this.setState({ inviteSheet: null }); }
  revokeInvite(gid, invId) {
    this.updGroup(gid, (x) => Object.assign({}, x, { invites: (x.invites || []).map((i) => (i.id === invId ? Object.assign({}, i, { revoked: true }) : i)) }));
    this.setState({ notice: 'Invite link revoked.' });
  }
  goFriend(id) { this.push('friend', { friendId: id }); }
  goSettings() { this.push('gsettings'); }
  goMembers() { this.push('members'); }
  goProfile() { if (this.screen() !== 'profile') this.push('profile'); }
  goNotifs() { if (this.screen() !== 'notifs') this.push('notifs'); }
  goLeftGroups() { this.push('leftgroups'); }
  goAbout() { this.push('about'); }
  openSyncSheet() { this.setState({ syncSheet: true }); }
  closeSyncSheet() { this.setState({ syncSheet: false }); }
  toggleNotif(type) { this.setState((s) => ({ notifPrefs: Object.assign({}, s.notifPrefs, { [type]: !s.notifPrefs[type] }) })); }
  toggleMute(gid) { this.updGroup(gid, (x) => Object.assign({}, x, { muted: !x.muted })); }
  openAddMember() { this.setState({ addMember: { gid: this.state.gid } }); }
  closeAddMember() { this.setState({ addMember: null }); }
  addKnownPerson(id) {
    const gid = this.state.addMember && this.state.addMember.gid;
    if (!gid) return;
    this.updGroup(gid, (x) => (x.members.indexOf(id) >= 0 ? x : Object.assign({}, x, { members: x.members.concat([id]) })));
    this.setState({ addMember: null, notice: this.who(id) + ' added to the group.' });
  }
  removeMember(id) { this.setState({ confirm: { kind: 'removeMember', gid: this.state.gid, memberId: id } }); }
  requestLeave() { this.setState({ confirm: { kind: 'leave', gid: this.state.gid } }); }
  requestDeleteGroup() { this.setState({ confirm: { kind: 'deleteGroup', gid: this.state.gid } }); }
  requestDeleteAccount() { this.setState({ confirm: { kind: 'deleteAccount' } }); }
  requestDeleteExpense() { this.setState({ confirm: { kind: 'deleteExpense', gid: this.state.gid, expenseId: this.state.sel } }); }
  askConfirm(kind, extra) { this.setState({ confirm: Object.assign({ kind: kind }, extra || {}) }); }
  closeConfirm() { this.setState({ confirm: null }); }
  confirmYes() {
    const c = this.state.confirm;
    if (!c) return;
    if (c.kind === 'leave') {
      const g = this.state.groups.find((x) => x.id === c.gid);
      this.updGroup(c.gid, (x) => Object.assign({}, x, { left: true }));
      this.setState(Object.assign({ confirm: null, notice: (g ? 'You left ' + g.name + '.' : 'You left the group.'), stack: ['groups'], anim: 'a-pop' }, this.resetScroll()));
    } else if (c.kind === 'deleteGroup') {
      const g = this.state.groups.find((x) => x.id === c.gid);
      this.setState((s) => ({ confirm: null, groups: s.groups.filter((x) => x.id !== c.gid), notice: (g ? 'Deleted ' + g.name + '.' : 'Group deleted.'), stack: ['groups'], anim: 'a-pop' }));
    } else if (c.kind === 'deleteAccount') {
      this.setState(Object.assign({ confirm: null, stack: ['welcome'], anim: 'a-pop', notice: 'Your account was deleted. Group history stays correct for others.', boot: 'off' }, this.resetScroll()));
    } else if (c.kind === 'deleteExpense') {
      this.updGroup(c.gid, (g) => Object.assign({}, g, { expenses: g.expenses.filter((e) => e.id !== c.expenseId) }));
      this.setState(Object.assign({ confirm: null, notice: 'Expense deleted.', stack: this.state.stack.slice(0, -1), anim: 'a-pop' }, this.resetScroll()));
    } else if (c.kind === 'deleteSettlement') {
      this.updGroup(c.gid, (g) => Object.assign({}, g, { settlements: g.settlements.filter((s) => s.id !== c.sid) }));
      this.setState({ confirm: null, editPay: null });
    } else if (c.kind === 'removeMember') {
      this.updGroup(c.gid, (g) => Object.assign({}, g, { members: g.members.filter((i) => i !== c.memberId) }));
      this.setState({ confirm: null, notice: this.who(c.memberId) + ' removed from the group.' });
    } else if (c.kind === 'changeServer') {
      this.setState(Object.assign({ confirm: null, serverFromAccount: false, stack: ['welcome'], anim: 'a-pop', notice: 'Server changed. Sign in again.', boot: 'off' }, this.resetScroll()));
    }
  }
  requestSignOut() {
    if (this.pendingList(this.state).length > 0) this.setState({ signoutSheet: true });
    else this.doSignOut(false);
  }
  doSignOut(discard) {
    this.setState((s) => ({
      signoutSheet: false, stack: ['welcome'], anim: 'a-tab', boot: 'off', notice: discard ? 'Signed out. Unsynced changes were discarded.' : null,
      groups: discard ? s.groups.map((g) => Object.assign({}, g, {
        expenses: g.expenses.filter((e) => !e.pending),
        settlements: g.settlements.filter((x) => !x.pending)
      })) : s.groups
    }), () => {});
    this.setState(Object.assign({}, this.resetScroll()));
  }
  dismissNotice() { this.setState({ notice: null }); }
  parseMoney(str, exp) {
    const raw = String(str || '').trim().replace(/\s/g, '').replace(',', '.');
    if (!/^\d+(\.\d*)?$|^\.\d+$/.test(raw)) return 0;
    const parts = raw.split('.');
    const whole = parseInt(parts[0] || '0', 10) || 0;
    let frac = parts[1] || '';
    if (exp === 0) return whole;
    frac = (frac + '0'.repeat(exp)).slice(0, exp);
    return whole * Math.pow(10, exp) + (parseInt(frac, 10) || 0);
  }
  fmtInput(minor, cur) {
    const C = this.curs()[cur];
    if (!C.exp) return String(minor);
    const whole = Math.floor(minor / 100);
    const frac = String(minor % 100).padStart(2, '0');
    return whole + '.' + frac;
  }
  openCustomPay() {
    const g = this.grp0(this.state);
    const L = this.ledger(g);
    const lane = (L.plan && L.plan[0]) || null;
    const other = g.members.find((i) => i !== 'a') || 'a';
    this.setState({ custom: { gid: g.id, from: lane ? lane.from : 'a', to: lane ? lane.to : other, amtStr: lane ? this.fmtInput(lane.amt, g.cur) : '', note: '', date: 'Today', error: '' } });
  }
  closeCustomPay() { this.setState({ custom: null }); }
  setCustom(patch) { this.setState((s) => ({ custom: s.custom ? Object.assign({}, s.custom, patch) : null })); }
  cycleCustomFrom() {
    const c = this.state.custom; if (!c) return;
    const g = this.state.groups.find((x) => x.id === c.gid);
    const m = g.members; this.setCustom({ from: m[(m.indexOf(c.from) + 1) % m.length] });
  }
  cycleCustomTo() {
    const c = this.state.custom; if (!c) return;
    const g = this.state.groups.find((x) => x.id === c.gid);
    const m = g.members; this.setCustom({ to: m[(m.indexOf(c.to) + 1) % m.length] });
  }
  cycleCustomDate() { const c = this.state.custom; if (!c) return; this.setCustom({ date: c.date === 'Today' ? 'Yesterday' : c.date === 'Yesterday' ? 'Today' : 'Today' }); }
  confirmCustomPay() {
    const c = this.state.custom;
    if (!c) return;
    const g = this.state.groups.find((x) => x.id === c.gid);
    const amt = this.parseMoney(c.amtStr, this.curs()[g.cur].exp);
    if (!amt || c.from === c.to) { this.setCustom({ error: !amt ? 'Enter an amount greater than zero' : 'Pick two different people' }); return; }
    const made = { id: 's' + (++this.seq), seq: this.seq, from: c.from, to: c.to, amt: amt, date: '2026-12-19', note: (c.note || '').trim(), pending: true };
    this.updGroup(g.id, (x) => Object.assign({}, x, { settlements: x.settlements.concat([made]) }));
    this.setState({ custom: null, flashId: made.id, gtab: 'settlements' });
    this.later(() => this.runSync(), 1600);
  }
  editPayState(g, x) {
    return {
      gid: g.id, id: x.id, from: x.from, to: x.to, amtStr: this.fmtInput(x.amt, g.cur),
      date: x.date === '2026-12-19' ? 'Today' : x.date === '2026-12-18' ? 'Yesterday' : this.shortDate(x.date),
      note: x.note || '', error: '', pending: !!x.pending
    };
  }
  openEditPayment(x) {
    const g = this.state.groups.find((x) => x.id === this.state.gid) || this.grp0(this.state);
    if (!x || g.left) return;
    this.setState({ editPay: this.editPayState(g, x) });
  }
  closeEditPay() { this.setState({ editPay: null }); }
  setEditPay(patch) { this.setState((s) => ({ editPay: s.editPay ? Object.assign({}, s.editPay, patch) : null })); }
  cycleEditFrom() {
    const e = this.state.editPay; if (!e) return;
    const g = this.state.groups.find((x) => x.id === e.gid);
    const m = g.members; this.setEditPay({ from: m[(m.indexOf(e.from) + 1) % m.length], error: '' });
  }
  cycleEditTo() {
    const e = this.state.editPay; if (!e) return;
    const g = this.state.groups.find((x) => x.id === e.gid);
    const m = g.members; this.setEditPay({ to: m[(m.indexOf(e.to) + 1) % m.length], error: '' });
  }
  cycleEditDate() { const e = this.state.editPay; if (!e) return; this.setEditPay({ date: e.date === 'Today' ? 'Yesterday' : 'Today' }); }
  confirmEditPay() {
    const e = this.state.editPay;
    if (!e) return;
    const g = this.state.groups.find((x) => x.id === e.gid);
    const amt = this.parseMoney(e.amtStr, this.curs()[g.cur].exp);
    if (!amt || e.from === e.to) { this.setEditPay({ error: !amt ? 'Enter an amount greater than zero' : 'Pick two different people' }); return; }
    const date = e.date === 'Today' ? '2026-12-19' : (e.date === 'Yesterday' ? '2026-12-18' : this.shortDate(e.date));
    this.updGroup(g.id, (x) => Object.assign({}, x, { settlements: x.settlements.map((s) => (s.id === e.id ? Object.assign({}, s, { from: e.from, to: e.to, amt: amt, date: date, note: (e.note || '').trim(), pending: true }) : s)) }));
    this.setState({ editPay: null, flashId: e.id, gtab: 'settlements' });
    this.later(() => this.runSync(), 1600);
  }
  askDeletePayment() { const e = this.state.editPay; if (!e) return; this.setState({ confirm: { kind: 'deleteSettlement', gid: e.gid, sid: e.id } }); }
  joinNow() {
    const p = this.state.joinPreview;
    const existing = this.state.groups.find((x) => x.id === 'gjoin');
    if (!existing) {
      const g = { id: 'gjoin', name: p.name, code: p.code, tone: p.tone, icon: '', cur: p.cur, owner: p.inviter, muted: false, members: ['a'].concat(p.members.filter((i) => i !== 'a')), simplify: true, expenses: [], settlements: [], invites: [], events: [] };
      this.setState((s) => ({ groups: [g].concat(s.groups), fresh: false }));
    }
    this.setState(Object.assign({ stack: ['groups', 'group'], anim: 'a-push', gid: 'gjoin', gtab: 'expenses', q: '' }, this.resetScroll()));
  }
  joinNotNow() { this.setState(Object.assign({ stack: ['groups'], anim: 'a-pop' }, this.resetScroll())); }
  jump(key) {
    const base = {
      add: 'off', pad: false, saved: false, ng: 'off', inviteSheet: null, syncSheet: false, signoutSheet: false, confirm: null, addMember: null,
      custom: null, editPay: null, notice: null, forgotSent: false, resetDone: false, welcomeUnreachable: false, signInError: false,
      checkEmailError: '', forgotError: false, resetExpired: false, serverError: false,
      serverFromAccount: false, fresh: false, settle: null, all: null, banner: 'off', boot: 'off'
    };
    const go = (stack, extra, resetSync) => {
      if (resetSync !== false) base.sync = 'idle';
      this.setState(Object.assign({}, base, { stack: stack, anim: 'a-tab', gid: 'g1', gtab: 'expenses', sel: 'e1', q: '', fq: '', friendId: 'b', actGroup: 'all' }, this.resetScroll(), extra || {}));
    };
    const g1 = this.state.groups.find((x) => x.id === 'g1');
    const e1 = g1 ? g1.expenses.find((e) => e.id === 'e1') : null;
    switch (key) {
      case 'groups': go(['groups']); break;
      case 'friends': go(['friends']); break;
      case 'activity': go(['activity']); break;
      case 'account': go(['account']); break;
      case 'group-expenses': go(['groups', 'group']); break;
      case 'group-balances': go(['groups', 'group'], { gtab: 'balances' }); break;
      case 'group-payments': go(['groups', 'group'], { gtab: 'settlements' }); break;
      case 'expense': go(['groups', 'group', 'expense']); break;
      case 'add-expense': go(['groups', 'group'], { add: 'open', pad: true, draft: this.newDraft(g1, '', '', 'food') }); break;
      case 'edit-expense': go(['groups', 'group', 'expense'], { add: 'open', pad: false, draft: this.editDraft(g1, e1) }); break;
      case 'settle': go(['groups', 'group', 'settle']); break;
      case 'stats': go(['groups', 'group', 'stats']); break;
      case 'new-group': go(['groups'], { ng: 'open', ngd: { name: 'Porto Spring', cur: 'EUR', tone: 'acid', icon: '', simplify: true, q: '' } }); break;
      case 'group-settings': go(['groups', 'group', 'gsettings']); break;
      case 'members': go(['groups', 'group', 'members']); break;
      case 'add-member': go(['groups', 'group', 'members'], { addMember: { gid: 'g1' } }); break;
      case 'confirm-leave': go(['groups', 'group', 'gsettings'], { confirm: { kind: 'leave', gid: 'g1' } }); break;
      case 'left-group': go(['groups', 'group'], { gid: 'gl' }); break;
      case 'custom-pay': {
        const lane = this.ledger(g1).plan[0];
        go(['groups', 'group', 'settle']);
        this.setState({ custom: { gid: 'g1', from: lane ? lane.from : 'a', to: lane ? lane.to : 'b', amtStr: lane ? this.fmtInput(lane.amt, g1.cur) : '', note: '', date: 'Today', error: '' } });
        break;
      }
      case 'edit-payment': {
        let gx = this.state.groups.find((x) => x.id === 'g1');
        let sx = gx && gx.settlements[0];
        if (gx && !sx) {
          sx = { id: 'x-edit', seq: ++this.seq, from: 'b', to: 'a', amt: 1500, date: '2026-12-19', note: 'Cash', pending: true };
          this.updGroup('g1', (x) => Object.assign({}, x, { settlements: [sx] }));
        }
        go(['groups', 'group'], { gtab: 'settlements' });
        if (sx) this.setState({ editPay: this.editPayState(gx, sx) });
        break;
      }
      case 'confirm-delete-payment': {
        let gx = this.state.groups.find((x) => x.id === 'g1');
        let sx = gx && gx.settlements[0];
        if (gx && !sx) {
          sx = { id: 'x-edit', seq: ++this.seq, from: 'b', to: 'a', amt: 1500, date: '2026-12-19', note: 'Cash', pending: true };
          this.updGroup('g1', (x) => Object.assign({}, x, { settlements: [sx] }));
        }
        go(['groups', 'group'], { gtab: 'settlements' });
        if (sx) this.setState({ editPay: this.editPayState(gx, sx), confirm: { kind: 'deleteSettlement', gid: 'g1', sid: sx.id } });
        break;
      }
      case 'share-invite': go(['groups', 'group', 'members']); this.openInvite('g1'); break;
      case 'join': go(['join'], { anim: 'a-push' }); break;
      case 'join-expired': go(['joinerr'], { anim: 'a-push' }); break;
      case 'left-groups': go(['account', 'leftgroups'], { anim: 'a-push' }); break;
      case 'profile': go(['account', 'profile'], { anim: 'a-push' }); break;
      case 'notifications': go(['account', 'notifs'], { anim: 'a-push' }); break;
      case 'about': go(['account', 'about'], { anim: 'a-push' }); break;
      case 'sync-sheet': go(['account'], { syncSheet: true }); break;
      case 'signout-sheet':
        this.setState((s) => ({ groups: s.groups.map((g) => (g.id === 'g1' ? Object.assign({}, g, { expenses: g.expenses.map((e) => (e.id === 'e1' ? Object.assign({}, e, { pending: true }) : e)) }) : g)) }));
        go(['account'], { signoutSheet: true });
        break;
      case 'welcome': go(['welcome'], { anim: 'a-push' }); break;
      case 'welcome-unreachable': go(['welcome'], { anim: 'a-push', welcomeUnreachable: true }); break;
      case 'signin': go(['signin'], { anim: 'a-push' }); break;
      case 'signin-error': go(['signin'], { anim: 'a-push', signInError: true }); break;
      case 'signup': go(['signup'], { anim: 'a-push' }); break;
      case 'checkemail': go(['checkemail'], { anim: 'a-push' }); break;
      case 'checkemail-resend-error': go(['checkemail'], { anim: 'a-push', checkEmailError: "Couldn't resend the email. Check your connection and try again." }); break;
      case 'checkemail-expired': go(['checkemail'], { anim: 'a-push', checkEmailError: 'This confirmation link has expired or is invalid. Resend the email to try again.' }); break;
      case 'forgot': go(['forgot'], { anim: 'a-push' }); break;
      case 'forgot-error': go(['forgot'], { anim: 'a-push', forgotError: true }); break;
      case 'reset': go(['reset'], { anim: 'a-push' }); break;
      case 'reset-expired': go(['reset'], { anim: 'a-push', resetExpired: true }); break;
      case 'server': go(['welcome', 'server'], { anim: 'a-push' }); break;
      case 'server-error': go(['welcome', 'server'], { anim: 'a-push', serverError: true }); break;
      case 'offline':
        this.setState((s) => ({ groups: s.groups.map((g) => (g.id === 'g1' ? Object.assign({}, g, { expenses: g.expenses.map((e) => (e.id === 'e1' ? Object.assign({}, e, { pending: true }) : e)) }) : g)) }));
        go(['groups'], { sync: 'offline' }, false);
        break;
      case 'retrying': go(['groups'], { sync: 'retrying' }, false); break;
      case 'conflict': go(['groups', 'group'], { anim: 'a-push', notice: 'Dinner at Time Out Market was changed by Bob; your edit was not applied.' }); break;
      case 'empty-account': go(['groups'], { fresh: true }); break;
      case 'empty-group': {
        const existing = this.state.groups.find((x) => x.id === 'gempty');
        if (!existing) {
          const g = { id: 'gempty', name: 'Porto Spring', code: 'PS', tone: 'acid', icon: '', cur: 'EUR', owner: 'a', muted: false, members: ['a'], simplify: true, expenses: [], settlements: [], invites: [], events: [] };
          this.setState((s) => ({ groups: s.groups.concat([g]) }));
        }
        go(['groups', 'group'], { anim: 'a-push', gid: 'gempty' });
        break;
      }
      default: go(['groups']);
    }
  }
  editDraft(g, ex) {
    if (!ex) return null;
    const d = this.newDraft(g, String(ex.total), ex.title, ex.cat);
    const s = this.split(ex, g);
    g.members.forEach((i) => { d.on[i] = ex.mode === 'exact' ? s[i] > 0 : (ex.w[i] || 0) > 0; });
    d.payer = ex.payer; d.mode = ex.mode; d.editId = ex.id;
    if (ex.payers) { d.multi = true; d.payers = Object.assign({}, ex.payers); }
    if (ex.mode === 'percent') d.pct = Object.assign({}, d.pct, ex.w);
    if (ex.mode === 'shares') d.shares = Object.assign({}, d.shares, ex.w);
    if (ex.mode === 'exact') d.exact = Object.assign({}, ex.amounts);
    return d;
  }

  /* ---------- view models ---------- */
  rowVM(item, g, st) {
    const P = this.people(), C = this.cats();
    const flash = st.flashId && (item.kind === 'e' ? item.e.id : item.x.id) === st.flashId;
    const cls = 'lrow' + (flash ? ' flash' : '');
    if (item.kind === 's') {
      const x = item.x;
      return { cls: cls, codeCls: 'code acid', code: 'ST', title: this.who(x.from) + ' paid ' + this.who(x.to, true), meta: 'Payment · recorded', amt: this.fmt(x.amt, g.cur), sub: 'Payment', subCls: 'pos', pending: !!x.pending, open: () => this.setState({ gtab: 'settlements' }) };
    }
    const e = item.e;
    const mine = this.split(e, g).a || 0;
    const paidByMe = e.payers ? (e.payers.a || 0) : (e.payer === 'a' ? e.total : 0);
    const effect = paidByMe - mine;
    let sub, subCls;
    if (effect > 0) { sub = this.fmt(effect, g.cur, true); subCls = 'pos'; }
    else if (effect < 0) { sub = this.fmt(effect, g.cur); subCls = 'neg'; }
    else if (mine === 0 && paidByMe === 0) { sub = 'Not involved'; subCls = 'muted'; }
    else { sub = 'Square'; subCls = 'muted'; }
    const cat = C[e.cat];
    return {
      cls: cls, codeCls: 'code ' + cat.tone, code: cat.code, title: e.title,
      meta: 'Paid by ' + this.payerNames(e, true) + ' · ' + cat.label, amt: this.fmt(e.total, g.cur), sub: sub, subCls: subCls,
      pending: !!e.pending, open: () => this.openExpense(e.id)
    };
  }
  groupVM(g, st) {
    const L = this.ledger(g);
    const net = L.net.a || 0;
    const items = this.sorted(g);
    const last = items[0];
    const tone = net > 0 ? 'pos' : net < 0 ? 'neg' : 'muted';
    const tile = this.tileVM(g);
    return Object.assign({
      g: g, net: net, lastDate: last ? last.date : '9999', settled: net === 0 && items.length > 0,
      cls: 'lrow' + (net === 0 && items.length ? ' dimr' : '') + (st.flashId === g.id ? ' flash' : ''), tone: g.tone, code: g.code, name: g.name,
      last: last ? this.itemText(last, g) : 'No expenses yet · invite people to start',
      meta: g.cur + ' · ' + g.members.length + (g.members.length === 1 ? ' member' : ' members') + (last ? ' · ' + this.shortDate(last.date) : ' · new'),
      amtCls: 'la ' + tone, amt: net === 0 ? (items.length ? 'Settled' : '—') : this.fmt(Math.abs(net), g.cur),
      sub: net > 0 ? 'Owed to you' : net < 0 ? 'You owe' : (items.length ? 'All square' : 'Empty'),
      aria: g.name + ', ' + (net > 0 ? 'you are owed ' + this.fmt(net, g.cur) : net < 0 ? 'you owe ' + this.fmt(-net, g.cur) : 'all square'),
      open: () => this.openGroup(g.id)
    }, tile);
  }
  laneVM(list) {
    const P = this.people();
    return list.map((t) => ({
      fi: P[t.from].ini, fn: P[t.from].name, ft: P[t.from].tone, ti: P[t.to].ini, tn: P[t.to].name, tt: P[t.to].tone,
      amt: this.fmt(t.amt, this.grp0(this.state).cur), aria: this.who(t.from) + ' pays ' + this.who(t.to, true) + ' ' + this.fmt(t.amt, this.grp0(this.state).cur), pick: () => this.openSettle(t)
    }));
  }
  tabIcons() {
    return {
      groups: 'M3.5 3.5h5v5h-5zM11.5 3.5h5v5h-5zM3.5 11.5h5v5h-5zM11.5 11.5h5v5h-5z',
      friends: 'M7.5 9.5a2.8 2.8 0 1 0 0-5.6 2.8 2.8 0 0 0 0 5.6ZM2.8 16.5c.6-2.7 2.4-4.2 4.7-4.2s4.1 1.5 4.7 4.2M13.4 9.3a2.4 2.4 0 1 0-.9-4.6M14.5 12.4c1.6.4 2.6 1.8 3 4.1',
      activity: 'M2.5 10h3.5l2-5 4 10 2-5h3.5',
      account: 'M10 10a3.2 3.2 0 1 0 0-6.4 3.2 3.2 0 0 0 0 6.4ZM4 17c.8-3 3.1-4.6 6-4.6s5.2 1.6 6 4.6'
    };
  }

  renderVals() {
    const st = this.state;
    const P = this.people(), C = this.cats(), CU = this.curs();
    const scr = this.screen();
    const root = st.stack[0];
    const rm = this.reduced();
    const glass = this.props.glass || 'liquid';
    const g = this.grp0(st);
    const L = this.ledger(g);
    const gNet = L.net.a || 0;
    const shownNet = st.twBal == null ? gNet : st.twBal;
    const active = this.activeGroups(st);
    const pendingAll = this.pendingList(st);
    const pendingCount = pendingAll.length;
    const pad2 = (n) => String(n).padStart(2, '0');

    // groups list
    const gvms = active.map((x) => this.groupVM(x, st)).sort((p, q) => (p.lastDate < q.lastDate ? 1 : p.lastDate > q.lastDate ? -1 : 0));
    const openG = gvms.filter((v) => !v.settled), setG = gvms.filter((v) => v.settled);
    const nOwed = gvms.filter((v) => v.net > 0).length, nOwe = gvms.filter((v) => v.net < 0).length, nSq = gvms.filter((v) => v.settled).length;
    const lbl = (n) => (n === 1 ? 'group' : 'groups');

    // friends
    const F = this.friendMap(active);
    const fq = (st.fq || '').trim().toLowerCase();
    const friends = Object.keys(F).map((j) => {
      const f = F[j];
      const nz = f.order.filter((c) => f.bal[c] !== 0);
      return {
        key: j, name: P[j].name, ini: P[j].ini, tone: P[j].tone, groups: f.groups.join(' · '), live: nz.length,
        bals: nz.length ? nz.map((c) => ({ amt: this.fmt(f.bal[c], c, true), cls: f.bal[c] > 0 ? 'pos' : 'neg' })) : [{ amt: 'Settled', cls: 'muted' }],
        open: () => this.goFriend(j)
      };
    }).filter((f) => !fq || f.name.toLowerCase().indexOf(fq) >= 0).sort((p, q) => (q.live - p.live) || (p.name < q.name ? -1 : 1));

    // activity
    const acts = [];
    active.forEach((x) => {
      (x.events || []).forEach((ev) => {
        const w = ev.who || 'a';
        const av = P[w] || P.a;
        acts.push({ groupId: x.id, date: ev.date, seq: ev.seq || 0, ini: av.ini, tone: av.tone, text: ev.text, meta: x.name, amt: '', sub: '', subCls: 'muted', open: () => this.setState(Object.assign({ stack: [root, 'group'], anim: 'a-push', gid: x.id, gtab: 'expenses', q: '' }, this.resetScroll())) });
      });
      this.sorted(x).forEach((it) => {
        if (it.kind === 'e') {
          const e = it.e, mine = this.split(e, x).a || 0;
          const paidByMe = e.payers ? (e.payers.a || 0) : (e.payer === 'a' ? e.total : 0);
          const effect = paidByMe - mine;
          let sub, subCls;
          if (effect > 0) { sub = this.fmt(effect, x.cur, true); subCls = 'pos'; }
          else if (effect < 0) { sub = this.fmt(effect, x.cur); subCls = 'neg'; }
          else if (mine === 0 && paidByMe === 0) { sub = 'Not involved'; subCls = 'muted'; }
          else { sub = 'Square'; subCls = 'muted'; }
          const p0 = this.payerIds(e)[0] || e.payer;
          acts.push({ groupId: x.id, date: e.date, seq: e.seq, ini: P[p0].ini, tone: P[p0].tone, text: this.payerNames(e) + ' added ' + e.title, meta: x.name, amt: this.fmt(e.total, x.cur), sub: sub, subCls: subCls, open: () => this.setState(Object.assign({ stack: [root, 'group', 'expense'], anim: 'a-push', gid: x.id, gtab: 'expenses', sel: e.id, q: '' }, this.resetScroll())) });
          e.comments.forEach((cm, ci) => acts.push({ groupId: x.id, date: e.date, seq: e.seq + 0.5 + ci * 0.01, ini: P[cm.who].ini, tone: P[cm.who].tone, text: this.who(cm.who) + ' commented on ' + e.title, meta: x.name + ' · “' + cm.text + '”', amt: '', sub: '', subCls: 'muted', open: () => this.setState(Object.assign({ stack: [root, 'group', 'expense'], anim: 'a-push', gid: x.id, gtab: 'expenses', sel: e.id, q: '' }, this.resetScroll())) }));
        } else {
          const y = it.x;
          let paySub, paySubCls;
          if (y.pending) { paySub = 'Syncing'; paySubCls = 'pend'; }
          else if (y.from === 'a') { paySub = this.fmt(y.amt, x.cur, true); paySubCls = 'pos'; }
          else if (y.to === 'a') { paySub = this.fmt(-y.amt, x.cur); paySubCls = 'neg'; }
          else { paySub = 'Not involved'; paySubCls = 'muted'; }
          acts.push({ groupId: x.id, date: y.date, seq: y.seq, ini: P[y.from].ini, tone: P[y.from].tone, text: this.who(y.from) + ' paid ' + this.who(y.to, true), meta: x.name + ' · payment', amt: this.fmt(y.amt, x.cur), sub: paySub, subCls: paySubCls, open: () => this.setState(Object.assign({ stack: [root, 'group'], anim: 'a-push', gid: x.id, gtab: 'settlements', q: '' }, this.resetScroll())) });
        }
      });
    });
    const actFilterRaw = st.actGroup || 'all';
    const actFilter = actFilterRaw === 'all' || active.some((x) => x.id === actFilterRaw) ? actFilterRaw : 'all';
    const actScope = actFilter === 'all' ? 'All groups' : ((active.find((x) => x.id === actFilter) || {}).name || 'All groups');
    const actsShown = actFilter === 'all' ? acts : acts.filter((a) => a.groupId === actFilter);
    actsShown.sort((p, q) => (p.date < q.date ? 1 : p.date > q.date ? -1 : q.seq - p.seq));
    const actDays = [];
    actsShown.slice(0, 16).forEach((a) => {
      let d = actDays.find((z) => z.date === a.date);
      if (!d) { d = { date: a.date, label: this.dayLabel(a.date), items: [] }; actDays.push(d); }
      d.items.push(a);
    });
    const actChips = [{ id: 'all', label: 'All', on: actFilter === 'all', cls: 'fchip' + (actFilter === 'all' ? ' on' : ''), pick: () => this.setState({ actGroup: 'all' }) }].concat(
      active.map((x) => ({ id: x.id, label: x.name, on: actFilter === x.id, cls: 'fchip' + (actFilter === x.id ? ' on' : ''), pick: () => this.setState({ actGroup: x.id }) }))
    );

    // group detail
    const items = this.sorted(g);
    const q = (st.q || '').trim().toLowerCase();
    const expItems = items.filter((it) => it.kind === 'e' && (!q || it.e.title.toLowerCase().indexOf(q) >= 0));
    const days = [];
    expItems.forEach((it) => {
      let d = days.find((z) => z.date === it.date);
      if (!d) { d = { date: it.date, label: this.dayLabel(it.date), items: [] }; days.push(d); }
      d.items.push(this.rowVM(it, g, st));
    });
    const setRows = g.settlements.slice().sort((p, q2) => q2.seq - p.seq).map((x) => ({
      cls: 'lrow' + (st.flashId === x.id ? ' flash' : ''), title: this.who(x.from) + ' paid ' + this.who(x.to, true),
      meta: this.shortDate(x.date) + ' · recorded', amt: this.fmt(x.amt, g.cur), pending: !!x.pending,
      open: () => this.openEditPayment(x)
    }));
    const paidBy = {};
    g.members.forEach((i) => { paidBy[i] = 0; });
    g.expenses.forEach((e) => {
      if (e.payers) { Object.keys(e.payers).forEach((i) => { if (paidBy[i] !== undefined) paidBy[i] += e.payers[i] || 0; }); }
      else if (paidBy[e.payer] !== undefined) paidBy[e.payer] += e.total;
    });
    const total = g.expenses.reduce((s, e) => s + e.total, 0);
    const yourShare = g.expenses.reduce((s, e) => s + (this.split(e, g).a || 0), 0);
    const gtIdx = ['expenses', 'balances', 'settlements'].indexOf(st.gtab);
    const plan = L.plan;

    // stats
    const byCat = {};
    g.expenses.forEach((e) => { byCat[e.cat] = (byCat[e.cat] || 0) + e.total; });
    const catsSorted = Object.keys(byCat).map((k) => ({ k: k, v: byCat[k] })).sort((p, q2) => q2.v - p.v);
    const catMax = catsSorted.length ? catsSorted[0].v : 1;
    const paidSorted = g.members.map((i) => ({ i: i, v: paidBy[i] })).sort((p, q2) => q2.v - p.v);
    const paidMax = paidSorted.length && paidSorted[0].v ? paidSorted[0].v : 1;

    // expense detail
    const ex = g.expenses.find((e) => e.id === st.sel) || g.expenses[0] || null;
    const exS = ex ? this.split(ex, g) : {};
    const exIds = ex ? g.members.filter((i) => exS[i] > 0) : [];
    const modeName = ex ? { equal: 'Split equally', percent: 'Split by percent', shares: 'Split by shares', exact: 'Exact amounts' }[ex.mode] : '';
    const exPaid = {};
    if (ex) { if (ex.payers) Object.keys(ex.payers).forEach((i) => { exPaid[i] = ex.payers[i] || 0; }); else exPaid[ex.payer] = ex.total; }
    const exActor = ex ? (this.payerIds(ex)[0] || ex.payer) : 'a';

    // draft
    const d = st.draft;
    const dg = d ? (st.groups.find((x) => x.id === d.gid) || g) : g;
    const dc = d ? this.draftCalc(d, dg) : null;
    const dC = CU[dg.cur];
    const dDate = d
      ? d.editId
        ? (() => { const editEx = dg.expenses.find((e) => e.id === d.editId); return editEx ? this.shortDate(editEx.date) : 'Today'; })()
        : 'Today'
      : '';
    const modeIdx = d ? ['equal', 'percent', 'shares', 'exact'].indexOf(d.mode) : 0;
    const s = st.settle;
    const ngd = st.ngd;
    const tabsList = ['groups', 'friends', 'activity', 'account'];
    const icons = this.tabIcons();
    const tabIdx = Math.max(0, tabsList.indexOf(root));
    const onRoot = st.stack.length === 1;
    const tabRoot = onRoot && tabsList.indexOf(root) >= 0;
    const authScreens = ['welcome', 'signin', 'signup', 'checkemail', 'forgot', 'reset', 'server'];
    const isAuth = authScreens.indexOf(scr) >= 0;

    // icons + group settings
    const gHasIcon = !!this.iconOf(g), gIconPath = this.iconOf(g);
    const notifDefs = [
      ['expense_added', 'Expenses added', 'Someone adds an expense'],
      ['expense_updated', 'Expenses updated', 'Someone edits an expense'],
      ['expense_deleted', 'Expenses deleted', 'Someone deletes an expense'],
      ['settlement_recorded', 'Payments recorded', 'Someone records a settlement'],
      ['comment_added', 'Comments', 'Someone comments on an expense'],
      ['member_joined', 'Members joining', 'Someone joins a group']
    ];
    const notifRows = notifDefs.map((n) => ({ key: n[0], label: n[1], sub: n[2], on: !!st.notifPrefs[n[0]], cls: 'sw2' + (st.notifPrefs[n[0]] ? ' on' : ''), toggle: () => this.toggleNotif(n[0]) }));
    const notifGroups = active.map((x) => Object.assign({ id: x.id, name: x.name, tone: x.tone, code: x.code, muted: !!x.muted, cls: 'sw2' + (x.muted ? ' on' : ''), toggle: () => this.toggleMute(x.id) }, this.tileVM(x)));
    const notifOnCount = Object.keys(st.notifPrefs).filter((k) => st.notifPrefs[k]).length;
    const mutedCount = active.filter((x) => x.muted).length;

    // profile
    const nameParts = (st.profileName || '').trim().split(/\s+/).filter(Boolean);
    const profileIni = nameParts.length ? (nameParts[0][0] + (nameParts.length > 1 ? nameParts[nameParts.length - 1][0] : '')).toUpperCase() : 'AL';
    const pfTones = [['sig', 'Signal'], ['acid', 'Acid'], ['paper', 'Paper'], ['rose', 'Rose'], ['dim', 'Graphite']].map((t) => ({ id: t[0], label: t[1], cls: 'sw t-' + t[0] + (st.profileTone === t[0] ? ' on' : ''), pick: () => this.setState({ profileTone: t[0] }) }));
    const toneList = [['sig', 'Signal'], ['acid', 'Acid'], ['paper', 'Paper'], ['rose', 'Rose'], ['dim', 'Graphite']];

    // friend detail
    const fId = st.friendId && F[st.friendId] ? st.friendId : (Object.keys(F)[0] || 'b');
    const fd = F[fId] || null;
    const fp = P[fId] || P.b;
    const fdBalRows = fd ? fd.order.map((c) => {
      const v = fd.bal[c] || 0;
      return { code: c, name: (CU[c] || {}).name || c, amt: this.fmt(v, c, true), cls: v > 0 ? 'pos' : v < 0 ? 'neg' : 'muted', sub: v > 0 ? 'Owes you' : v < 0 ? 'You owe' : 'Settled' };
    }) : [];
    const fdGroups = fd ? fd.groupObjs.map((x) => this.groupVM(x, st)) : [];
    const fdHasOpenBal = fdBalRows.some((b) => b.cls !== 'muted');

    // group settings
    const gsRows = this.hasRows(g);
    const gsIsOwner = g.owner === 'a';
    const gsOwnerTag = gsIsOwner ? 'You are the owner' : ((P[g.owner] || {}).name || 'Another member') + ' is the owner';
    const gsPairZero = this.pairwiseZero(g, 'a');
    const gsCanLeave = !g.left && g.members.length > 1 && gsPairZero;
    const gsLeaveHint = g.members.length <= 1 ? 'Delete the group instead — you are the only member.' : (!gsPairZero ? 'Settle your balance in this group first.' : 'History stays readable under Left groups.');
    const gsCanDelete = gsIsOwner && !gsRows && !g.left;
    const gsDeleteHint = !gsIsOwner ? ((P[g.owner] || {}).name || 'Another member') + ' is the owner.' : (gsRows ? 'Only available before the first expense or payment.' : 'Permanently deletes the group.');
    const iconNames = Object.keys(this.iconPaths());
    const mkIconOpts = (curIcon, pick, autoLabel) => [{ id: '', label: autoLabel, hasIcon: false, noIcon: true, iconPath: '', on: !curIcon, cls: 'icop' + (!curIcon ? ' on' : ''), pick: () => pick('') }].concat(
      iconNames.map((id) => ({ id: id, label: id, hasIcon: true, noIcon: false, iconPath: this.iconPaths()[id], on: curIcon === id, cls: 'icop' + (curIcon === id ? ' on' : ''), pick: () => pick(id) }))
    );
    const gsIcons = mkIconOpts(g.icon, (v) => this.updGroup(g.id, (x) => Object.assign({}, x, { icon: v })), 'Monogram');
    const gsTones = toneList.map((t) => ({ label: t[1], on: g.tone === t[0], cls: 'sw t-' + t[0] + (g.tone === t[0] ? ' on' : ''), pick: () => this.updGroup(g.id, (x) => Object.assign({}, x, { tone: t[0] })) }));
    const curOrder = ['EUR', 'GBP', 'USD', 'INR', 'JPY', 'CHF', 'AUD', 'CAD', 'SEK', 'PLN', 'SGD', 'BRL'];
    const gsCurLocked = gsRows;
    const gsCycleCur = () => {
      if (gsCurLocked) return;
      const nx = curOrder[(curOrder.indexOf(g.cur) + 1) % curOrder.length];
      this.updGroup(g.id, (x) => Object.assign({}, x, { cur: nx }));
    };
    const gsInvites = (g.invites || []).filter((i) => !i.revoked).length;

    // members & invites
    const gmRows = g.members.map((i) => {
      const isYou = i === 'a';
      const isOwner = g.owner === i;
      const person = P[i] || { name: i, ini: String(i).toUpperCase(), tone: 'dim' };
      const hasHistory = g.expenses.some((e) => this.payerIds(e).indexOf(i) >= 0 || (e.w && e.w[i] > 0) || (e.amounts && e.amounts[i] > 0)) || g.settlements.some((s) => s.from === i || s.to === i);
      const canRemove = gsIsOwner && !isYou && !g.left && this.pairwiseZero(g, i) && !hasHistory;
      return { key: i, name: isYou ? 'Alice' : person.name, ini: person.ini, tone: person.tone, you: isYou, role: isOwner ? 'Owner' : 'Member', roleCls: 'role' + (isOwner ? ' owner' : ''), canRemove: canRemove, paid: 'Paid ' + this.fmt(paidBy[i] || 0, g.cur), remove: () => this.removeMember(i) };
    });
    const gmInvites = (g.invites || []).filter((i) => !i.revoked).map((inv) => ({ id: inv.id, url: 'https://' + inv.token, meta: 'Expires ' + inv.expires + ' · ' + inv.uses + ' uses', revoke: () => this.revokeInvite(g.id, inv.id) }));

    // left groups
    const leftGvms = st.groups.filter((x) => x.left).map((x) => this.groupVM(x, st));

    // join preview
    const jp = st.joinPreview || {};
    const joinAvs = [jp.inviter].concat((jp.members || []).filter((i) => i !== jp.inviter)).map((i) => ({ ini: (P[i] || { ini: '?' }).ini, tone: (P[i] || { tone: 'dim' }).tone }));
    const joinInviter = P[jp.inviter] || P.b;

    // sheets: invite, confirm, sync, signout, add member, custom payment
    const invState = st.inviteSheet;
    const invGroup = invState ? st.groups.find((x) => x.id === invState.gid) : null;
    const invActive = invGroup ? (invGroup.invites || []).find((i) => !i.revoked) : null;
    const invTile = invGroup ? this.tileVM(invGroup) : { hasIcon: false, noIcon: true, iconPath: '' };
    const cf = st.confirm;
    let confirmTitle = '', confirmBody = '', confirmCta = 'Confirm', confirmDanger = false;
    if (cf) {
      if (cf.kind === 'leave') { confirmTitle = 'Leave ' + g.name + '?'; confirmBody = 'The group will move to Left groups and become read-only on this device. Your history stays.'; confirmCta = 'Leave group'; confirmDanger = true; }
      else if (cf.kind === 'deleteGroup') { confirmTitle = 'Delete ' + g.name + '?'; confirmBody = 'This permanently deletes the group. It is only allowed while the group has no expenses or payments.'; confirmCta = 'Delete group'; confirmDanger = true; }
      else if (cf.kind === 'deleteAccount') { confirmTitle = 'Delete your account?'; confirmBody = 'This is permanent. Your profile is anonymised to “Deleted user”, your email and devices are removed, and historical expenses stay correct for other members.'; confirmCta = 'Delete account'; confirmDanger = true; }
      else if (cf.kind === 'deleteExpense') { confirmTitle = 'Delete this expense?'; confirmBody = 'The expense disappears from lists and balances for everyone. Its history entry stays as deleted.'; confirmCta = 'Delete expense'; confirmDanger = true; }
      else if (cf.kind === 'deleteSettlement') { confirmTitle = 'Delete this payment?'; confirmBody = 'The payment disappears from lists and balances for everyone. Its history entry stays as deleted.'; confirmCta = 'Delete payment'; confirmDanger = true; }
      else if (cf.kind === 'removeMember') { const mp = P[cf.memberId] || { name: 'Member' }; confirmTitle = 'Remove ' + mp.name + '?'; confirmBody = mp.name + ' will be removed from this group. Only zero-balance members can be removed.'; confirmCta = 'Remove member'; confirmDanger = true; }
      else if (cf.kind === 'changeServer') { confirmTitle = 'Change server?'; confirmBody = 'Changing the server signs you out and wipes this device’s local data, including unsynced changes.'; confirmCta = 'Change server'; confirmDanger = true; }
    }
    const syncSheetStatus = { idle: pendingCount ? pendingCount + ' pending' : 'Synced', syncing: 'Syncing', offline: 'Offline', retrying: 'Retrying' }[st.sync] || 'Synced';
    const syncSheetSub = st.sync === 'offline' ? 'Offline — changes are saved on this device' : st.sync === 'retrying' ? 'Could not reach the server. Retrying automatically.' : st.sync === 'syncing' ? 'Pushing and draining the outbox, then pulling changes…' : pendingCount ? pendingCount + (pendingCount === 1 ? ' change' : ' changes') + ' waiting to sync' : 'Everything is up to date.';
    const syncPendingRows = pendingAll.map((p) => ({ label: p.label, meta: p.group + ' · ' + (p.kind === 'edit' ? 'Edit' : 'Payment') }));
    let addMemberOn = false, addMemberGroupName = '', addMemberCandidates = [];
    if (st.addMember) {
      const gAm = st.groups.find((x) => x.id === st.addMember.gid);
      if (gAm) {
        addMemberOn = true; addMemberGroupName = gAm.name;
        const seen = {};
        active.forEach((gr) => gr.members.forEach((i) => {
          if (i !== 'a' && gAm.members.indexOf(i) < 0 && !seen[i]) {
            seen[i] = true;
            const person = P[i] || { name: i, ini: i.toUpperCase(), tone: 'dim' };
            addMemberCandidates.push({ id: i, name: person.name, ini: person.ini, tone: person.tone, meta: (F[i] ? F[i].groups.filter((n) => n !== gAm.name).join(' · ') : '') || 'Shares a group with you', add: () => this.addKnownPerson(i) });
          }
        }));
      }
    }
    const cu = st.custom;
    const cuGroup = cu ? (st.groups.find((x) => x.id === cu.gid) || g) : g;
    const cuCur = (CU[cuGroup.cur] || { exp: 2, sym: '' });
    const cuFromP = cu ? (P[cu.from] || P.a) : P.a;
    const cuToP = cu ? (P[cu.to] || P.a) : P.a;
    const cuMinor = cu ? this.parseMoney(cu.amtStr, cuCur.exp) : 0;
    const cuValid = !!(cu && cuMinor > 0 && cu.from !== cu.to);
    const ep = st.editPay;
    const epGroup = ep ? (st.groups.find((x) => x.id === ep.gid) || g) : g;
    const epCur = (CU[epGroup.cur] || { exp: 2, sym: '' });
    const epFromP = ep ? (P[ep.from] || P.a) : P.a;
    const epToP = ep ? (P[ep.to] || P.a) : P.a;
    const epMinor = ep ? this.parseMoney(ep.amtStr, epCur.exp) : 0;
    const epValid = !!(ep && epMinor > 0 && ep.from !== ep.to);

    // new group icon/search
    const ngQ = ngd ? String(ngd.q || '').trim().toLowerCase() : '';
    const ngTile = this.tileVM({ icon: ngd ? ngd.icon : '' });
    const ngIcons = mkIconOpts(ngd && ngd.icon, (v) => this.setNG({ icon: v }), 'Auto');
    const ngPool = ngQ ? curOrder : curOrder.slice(0, 6);
    const ngCurList = ngPool.filter((c) => !ngQ || c.toLowerCase().indexOf(ngQ) >= 0 || CU[c].name.toLowerCase().indexOf(ngQ) >= 0).map((c) => ({ code: c, sym: CU[c].sym, on: !!ngd && ngd.cur === c, cls: 'cur' + (ngd && ngd.cur === c ? ' on' : ''), pick: () => this.setNG({ cur: c }) }));

    // draft multi-payer
    const dMulti = !!(d && d.multi);
    const dPayers = d && d.multi ? dg.members.map((i) => ({ ini: P[i].ini, name: this.who(i), tone: P[i].tone, amt: this.fmt(((d.payers || {})[i]) || 0, dg.cur), dec: () => this.stepPayer(i, -1), inc: () => this.stepPayer(i, 1) })) : [];

    // sync strip
    const syncStrip = st.sync === 'offline' ? 'Offline — changes are saved on this device' : st.sync === 'retrying' ? 'Could not reach the server — retrying in the background.' : '';
    const syncLabel = st.sync === 'syncing' ? 'Syncing' : st.sync === 'offline' ? 'Offline' : st.sync === 'retrying' ? 'Retrying' : pendingCount ? pendingCount + ' pending' : 'Synced';
    const syncCls = 'pill' + (st.sync === 'syncing' ? ' syncing' : st.sync === 'offline' ? ' offline' : st.sync === 'retrying' ? ' retrying' : pendingCount ? ' pending' : '');
    const syncRow = st.sync === 'syncing' ? 'Syncing now…' : st.sync === 'offline' ? 'Offline · saved on this device' : st.sync === 'retrying' ? 'Retrying · connection issue' : pendingCount ? pendingCount + ' change' + (pendingCount === 1 ? '' : 's') + ' waiting to sync' : 'Up to date · last synced just now';
    const sheetsOpen = st.add === 'open' || st.ng === 'open' || !!s && !s.out;
    const dimOpen = !!st.inviteSheet || !!st.confirm || st.syncSheet || st.signoutSheet || addMemberOn || !!cu;

    return {
      rootCls: ['tl', this.plat, 'g-' + glass, rm ? 'rm' : '', st.mini ? 'cnd' : ''].join(' '),
      stageCls: 'stage' + (st.add === 'open' || st.ng === 'open' ? ' behind' : '') + ((s && !s.out) || dimOpen ? ' dim' : ''),
      anim: st.anim, onScroll: (e) => this.onScroll(e), back: () => this.back(),
      isGroups: scr === 'groups', isFriends: scr === 'friends', isActivity: scr === 'activity', isAccount: scr === 'account',
      isGroup: scr === 'group', isExpense: scr === 'expense' && !!ex, isSettle: scr === 'settle', isStats: scr === 'stats',
      isFriend: scr === 'friend', isGSettings: scr === 'gsettings', isMembers: scr === 'members',
      isNotifs: scr === 'notifs', isProfile: scr === 'profile', isLeftGroups: scr === 'leftgroups', isAbout: scr === 'about',
      isJoin: scr === 'join', isJoinErr: scr === 'joinerr',
      isWelcome: scr === 'welcome', isSignin: scr === 'signin', isSignup: scr === 'signup', isCheckemail: scr === 'checkemail',
      isForgot: scr === 'forgot', isReset: scr === 'reset', isServer: scr === 'server', isAuth: isAuth,

      syncCls: syncCls, syncLabel: syncLabel, syncRow: syncRow, syncStrip: syncStrip, syncStripOn: !!syncStrip,
      runSync: () => this.runSync(), openNG: () => this.openNG(),
      noticeOn: !!st.notice, noticeText: st.notice || '', dismissNotice: () => this.dismissNotice(),

      cntOwed: pad2(nOwed), cntOwedLbl: lbl(nOwed), cntOwe: pad2(nOwe), cntOweLbl: lbl(nOwe), cntSq: pad2(nSq), cntSqLbl: lbl(nSq),
      openCount: pad2(openG.length), openGroups: openG, hasSettled: setG.length > 0, settledCount: pad2(setG.length), settledGroups: setG,
      groupsBlank: active.length === 0, hasGroups: active.length > 0, offlineOn: st.sync === 'offline', retryingOn: st.sync === 'retrying',

      fq: st.fq, onFq: (e) => this.setState({ fq: e.target.value }), friendCount: pad2(Object.keys(F).length), friends: friends, noFriends: friends.length === 0,
      friendsBlank: Object.keys(F).length === 0, hasFriends: friends.length > 0, noMatches: Object.keys(F).length > 0 && friends.length === 0,
      actDays: actDays, actChips: actChips, actScope: actScope,
      noActs: actFilter !== 'all' && actDays.length === 0,
      activityBlank: actFilter === 'all' && acts.length === 0,

      gName: g.name, gCur: g.cur, gCurLbl: g.left ? 'Left · read-only' : 'Group · ' + g.cur, gTone: g.tone, gCode: g.code,
      gHasIcon: gHasIcon, gNoIcon: !gHasIcon, gIconPath: gIconPath, gLeft: !!g.left, gActive: !g.left,
      goSettings: () => this.goSettings(), gAvs: g.members.map((i) => ({ ini: P[i].ini, tone: P[i].tone })),
      gMembersLbl: g.members.length + (g.members.length === 1 ? ' member · just you' : ' members'),
      goStats: () => this.push('stats'), goSettle: () => { if (plan.length) this.push('settle'); },
      balCls: 'tile bal st d3' + (st.sync === 'syncing' ? ' sweep' : ''),
      gSimpLbl: g.simplify ? 'Simplify on' : 'Direct IOUs',
      gAmtCls: 'bal-amt ' + (gNet > 0 ? 'pos' : gNet < 0 ? 'neg' : ''),
      gAmt: gNet === 0 && shownNet === 0 ? this.fmt(0, g.cur) : this.fmt(Math.abs(shownNet), g.cur),
      gSub: g.left ? 'You left this group · history kept' : (gNet > 0 ? 'Owed to you · ' + L.direct.filter((t) => t.to === 'a').length + ' people owe you' : gNet < 0 ? 'You owe · settle from Balances' : (items.length ? 'All square in ' + g.cur : 'Nothing to split yet')),
      gtX: gtIdx * 100,
      gTabs: [['expenses', 'Expenses'], ['balances', 'Balances'], ['settlements', 'Payments']].map((t) => ({ label: t[1], on: st.gtab === t[0], cls: 'seg-b' + (st.gtab === t[0] ? ' on' : ''), pick: () => { if (st.gtab !== t[0]) this.setState({ gtab: t[0] }); } })),
      gtExp: st.gtab === 'expenses', gtBal: st.gtab === 'balances', gtSet: st.gtab === 'settlements',
      gHasExp: g.expenses.length > 0, gEmpty: g.expenses.length === 0,
      q: st.q, onQ: (e) => this.setState({ q: e.target.value }), days: days, noHits: !!q && days.length === 0,
      invite: () => this.openInvite(g.id), inviteLbl: (st.inviteSheet && st.inviteSheet.gid === g.id && st.inviteSheet.copied) ? 'Link copied · valid 7 days' : 'Share invite link',
      settleCtaCls: 'cta' + (plan.length && !g.left ? '' : ' done'), settleOff: !plan.length || !!g.left,
      settleCtaLbl: g.left ? 'Read-only' : (plan.length ? 'Settle up · ' + plan.length + (plan.length === 1 ? ' payment' : ' payments') : 'All square'),
      balRows: g.members.slice().sort((p, q2) => (L.net[q2] - L.net[p])).map((i) => {
        const v = L.net[i];
        return { ini: P[i].ini, tone: P[i].tone, name: i === 'a' ? 'Alice' : P[i].name, you: i === 'a', meta: 'Paid ' + this.fmt(paidBy[i], g.cur), cls: 'la ' + (v > 0 ? 'pos' : v < 0 ? 'neg' : 'muted'), amt: v === 0 ? this.fmt(0, g.cur) : this.fmt(v, g.cur, true), sub: v > 0 ? 'Gets back' : v < 0 ? 'Pays' : 'Square' };
      }),
      spentYou: this.fmt(paidBy.a || 0, g.cur), spentAll: this.fmt(total, g.cur), spentCount: g.expenses.length + (g.expenses.length === 1 ? ' expense' : ' expenses'),
      hasSets: setRows.length > 0, noSets: setRows.length === 0, setRows: setRows,

      openEdit: () => this.openEdit(),
      exCat: ex ? C[ex.cat].label : '', exCode: ex ? C[ex.cat].code : '', exDay: ex ? this.shortDate(ex.date) : '',
      exTitle: ex ? ex.title : '', exAmt: ex ? this.fmt(ex.total, g.cur) : '', exPayer: ex ? this.payerNames(ex, true) : '',
      exSync: ex && ex.pending ? 'Saved · syncing' : (g.left ? 'Read-only' : 'Synced'),
      exMode: modeName, exCount: exIds.length + (exIds.length === 1 ? ' participant' : ' participants'),
      exSegs: ex ? exIds.map((i) => ({ tone: P[i].tone, w: (exS[i] / ex.total * 100).toFixed(2) })) : [],
      exRows: ex ? exIds.map((i) => {
        const paidExtra = exPaid[i] ? 'paid ' + this.fmt(exPaid[i], g.cur) : '';
        const weightExtra = ex.mode === 'percent' ? ' · ' + this.pctStr(ex.w[i]) : ex.mode === 'shares' ? ' · ' + ex.w[i] + '×' : ex.mode === 'equal' ? ' · 1×' : '';
        return { ini: P[i].ini, name: i === 'a' ? 'Alice' : P[i].name, tone: P[i].tone, amt: this.fmt(exS[i], g.cur), extra: paidExtra + weightExtra };
      }) : [],
      exHasNote: !!(ex && ex.note), exNote: ex ? ex.note : '',
      exComments: ex ? ex.comments.map((c, ci) => {
        const editing = !!(st.editComment && st.editComment.idx === ci);
        return { ini: P[c.who].ini, tone: P[c.who].tone, name: c.who === 'a' ? 'Alice' : P[c.who].name, text: c.text, when: c.when, own: c.who === 'a' && !g.left, editing: editing, notEditing: !editing, editText: st.editCommentText, onEditText: (e) => this.setState({ editCommentText: e.target.value }), startEdit: () => this.startEditComment(ci), cancelEdit: () => this.cancelEditComment(), saveEdit: () => this.saveComment(ci), deleteComment: () => this.deleteComment(ci) };
      }) : [],
      exCmtCount: pad2(ex ? ex.comments.length : 0),
      exCreated: ex ? ex.created : '', exHistory: ex ? (exActor === 'a' || ex.id.charAt(0) === 'n' ? 'You' : P[exActor].name) + ' added this expense' + (ex.pending ? ' · edit syncing' : '') : '',
      comment: st.comment, onComment: (e) => this.setState({ comment: e.target.value }), postComment: () => this.postComment(),
      exLeft: !!g.left, askDeleteExpense: () => this.requestDeleteExpense(),

      planX: g.simplify ? 0 : 100, simplify: g.simplify, direct: !g.simplify,
      psCls: 'ptog-b' + (g.simplify ? ' on' : ''), pdCls: 'ptog-b' + (g.simplify ? '' : ' on'),
      planS: () => this.updGroup(g.id, (x) => Object.assign({}, x, { simplify: true })),
      planD: () => this.updGroup(g.id, (x) => Object.assign({}, x, { simplify: false })),
      showPlan: plan.length > 0, allSquare: plan.length === 0,
      planNote: g.simplify
        ? L.simp.length + (L.simp.length === 1 ? ' payment' : ' payments') + (L.direct.length > L.simp.length ? ' · saves ' + (L.direct.length - L.simp.length) : ' · already minimal')
        : L.direct.length + (L.direct.length === 1 ? ' direct IOU' : ' direct IOUs') + ' · paid as they stand',
      lanes: this.laneVM(plan),
      stand: g.members.filter((i) => L.net[i] !== 0).sort((p, q2) => L.net[q2] - L.net[p]).map((i) => {
        const v = L.net[i];
        const lines = v > 0
          ? plan.filter((t) => t.to === i).map((t) => ({ label: 'from ' + this.who(t.from, true), amt: this.fmt(t.amt, g.cur) }))
          : plan.filter((t) => t.from === i).map((t) => ({ label: 'to ' + this.who(t.to, true), amt: this.fmt(t.amt, g.cur) }));
        return { ini: P[i].ini, tone: P[i].tone, head: v > 0 ? (i === 'a' ? 'You get back' : P[i].name + ' gets back') : (i === 'a' ? 'You pay' : P[i].name + ' pays'), cls: 'pamt ' + (v > 0 ? 'pos' : 'neg'), amt: this.fmt(Math.abs(v), g.cur), lines: lines };
      }),
      allCtaCls: 'cta' + (plan.length ? '' : ' off'), allOff: !plan.length,
      allCtaLbl: plan.length ? (plan.length === 1 ? 'Record 1 payment' : 'Record all ' + plan.length + ' payments') : 'Nothing to record',
      recordAll: () => this.recordAll(), allDone: !!st.all, allDoneLbl: st.all ? st.all.n + (st.all.n === 1 ? ' payment' : ' payments') + ' · ' + g.name : '',

      stTotal: this.fmt(total, g.cur),
      stShare: total ? Math.round(yourShare / total * 100) + '%' : '0%',
      stShareLbl: 'your share · ' + this.fmt(yourShare, g.cur),
      stCatCount: catsSorted.length + (catsSorted.length === 1 ? ' category' : ' categories'),
      stCats: catsSorted.map((c, i) => ({ label: C[c.k].label, code: C[c.k].code, tone: C[c.k].tone, amt: this.fmt(c.v, g.cur), pct: Math.round(c.v / (total || 1) * 100) + '%', scale: (c.v / catMax).toFixed(3), fcls: 'fill' + (i === 0 ? ' lead' : '') })),
      stPaid: paidSorted.map((c, i) => ({ ini: P[c.i].ini, tone: P[c.i].tone, name: c.i === 'a' ? 'Alice' : P[c.i].name, amt: this.fmt(c.v, g.cur), pct: Math.round(c.v / (total || 1) * 100) + '%', scale: (c.v / paidMax).toFixed(3), fcls: 'fill' + (i === 0 ? ' lead' : '') })),

      navIos: this.plat === 'ios' && tabRoot, navAnd: this.plat === 'and' && tabRoot,
      tabX: tabIdx * 100,
      tabs: tabsList.map((t) => ({ label: t.charAt(0).toUpperCase() + t.slice(1), d: icons[t], cur: root === t ? 'page' : 'false', icls: 'itab' + (root === t ? ' on' : ''), acls: 'atab' + (root === t ? ' on' : ''), go: () => this.tab(t) })),
      andCls: 'anav glass' + (st.navHidden ? ' hide' : ''),
      fabOn: scr === 'group' && st.gtab !== 'settlements' && !g.left, openAdd: () => this.openAdd(),

      bannerOn: st.banner !== 'off', bannerCls: 'banner glass' + (st.banner === 'out' ? ' out' : ''), openBanner: () => this.openBanner(),

      addOn: st.add !== 'off' && !!d, addWrapCls: 'shw' + (st.add === 'out' ? ' out' : ''), closeAdd: () => this.closeAdd(),
      dSheetTitle: d && d.editId ? 'Edit expense' : 'New expense', dGroupLbl: dg.name + ' · ' + dg.cur,
      bodyCls: 'shbody' + (st.pad ? ' padded' : ''), pad: st.pad,
      showPad: () => this.setState({ pad: true }), hidePad: () => this.setState({ pad: false }),
      dSym: dC.sym, dChip: dg.cur + (dC.exp ? ' · exact cents' : ' · whole yen'),
      dAmt: dc ? this.fmt(dc.T, dg.cur).slice(dC.sym.length) : '0', dAmtFull: dc ? this.fmt(dc.T, dg.cur) : '',
      padHint: dC.exp ? 'Typed in cents · always exact' : 'Typed in yen · no decimals',
      dTitle: d ? d.title : '', onTitle: (e) => this.setDraft({ title: e.target.value }),
      dPayer: d ? (d.multi ? 'Multiple payers' : this.who(d.payer)) : '', dPayerIni: d ? P[d.payer].ini : '', dPayerTone: d ? P[d.payer].tone : 'sig',
      cyclePayer: () => { if (!d || d.multi) return; const o = dg.members; this.setDraft({ payer: o[(o.indexOf(d.payer) + 1) % o.length] }); },
      dMultiOn: dMulti, dMultiCls: 'sw2' + (dMulti ? ' on' : ''), toggleMulti: () => this.toggleMulti(), dPayers: dPayers,
      dCat: d ? C[d.cat].label : '', dCatCode: d ? C[d.cat].code : '', dCatTone: d ? C[d.cat].tone : '',
      cycleCat: () => { const o = this.catOrder(); this.setDraft({ cat: o[(o.indexOf(d.cat) + 1) % o.length] }); },
      dDate: dDate,
      dCount: dc ? dc.count + (dc.count === 1 ? ' person' : ' people') : '',
      segX: modeIdx * 100,
      modes: [['equal', 'Equally'], ['percent', 'Percent'], ['shares', 'Shares'], ['exact', 'Exact']].map((m) => ({ label: m[1], on: !!d && d.mode === m[0], cls: 'seg-b' + (d && d.mode === m[0] ? ' on' : ''), pick: () => this.setMode(m[0]) })),
      dPeople: d ? dg.members.map((i) => ({
        ini: P[i].ini, name: this.who(i), tone: P[i].tone, on: d.on[i], chk: 'chk' + (d.on[i] ? ' on' : ''),
        toggle: () => { const on = Object.assign({}, d.on); on[i] = !on[i]; this.setDraft({ on: on }); },
        step: d.mode !== 'equal' && d.on[i],
        val: d.mode === 'percent' ? this.pctStr(d.pct[i]) : d.mode === 'shares' ? d.shares[i] + '×' : d.exact ? this.fmt(d.exact[i] || 0, dg.cur) : '',
        dec: () => this.stepPerson(i, -1), inc: () => this.stepPerson(i, 1),
        amt: d.on[i] ? this.fmt(dc.amounts[i], dg.cur) : '—', aCls: 'pa' + (d.on[i] ? '' : ' muted')
      })) : [],
      dSegs: dc && dc.T > 0 ? dg.members.filter((i) => dc.amounts[i] > 0).map((i) => ({ tone: P[i].tone, w: (dc.amounts[i] / dc.T * 100).toFixed(2) })) : [],
      dNote: dc ? dc.note : '', dNoteCls: 'vnote ' + (dc && dc.ok ? 'ok' : 'err'),
      ctaCls: 'cta' + (st.saved ? ' done' : dc && dc.ok ? '' : ' off'), ctaDisabled: !(dc && dc.ok),
      ctaLabel: st.saved ? 'Saved' : d && d.editId ? 'Save changes' : 'Save expense', saved: st.saved, save: () => this.save(),
      keys: ['1', '2', '3', '4', '5', '6', '7', '8', '9', '00', '0', 'del'].map((k) => ({ label: k === 'del' ? '⌫' : k, aria: k === 'del' ? 'Delete' : k, press: () => this.press(k) })),

      ngOn: st.ng !== 'off' && !!ngd, ngWrapCls: 'shw' + (st.ng === 'out' ? ' out' : ''), closeNG: () => this.closeNG(),
      ngTone: ngd ? ngd.tone : 'acid', ngCode: ngd ? this.codeOf(ngd.name) : 'NG', ngName: ngd ? ngd.name : '',
      ngHasIcon: ngTile.hasIcon, ngNoIcon: ngTile.noIcon, ngIconPath: ngTile.iconPath,
      onNGName: (e) => this.setNG({ name: e.target.value }),
      ngQ: ngd ? (ngd.q || '') : '', onNGQ: (e) => this.setNG({ q: e.target.value }),
      ngCurName: ngd ? (CU[ngd.cur] || {}).name || '' : '',
      ngCurs: ngCurList, ngNoCurs: ngCurList.length === 0,
      ngIcons: ngIcons,
      ngTones: toneList.map((t) => ({ label: t[1], on: !!ngd && ngd.tone === t[0], cls: 'sw t-' + t[0] + (ngd && ngd.tone === t[0] ? ' on' : ''), pick: () => this.setNG({ tone: t[0] }) })),
      ngSimp: !!(ngd && ngd.simplify), ngSwCls: 'sw2' + (ngd && ngd.simplify ? ' on' : ''), toggleNGSimp: () => this.setNG({ simplify: !(ngd && ngd.simplify) }),
      ngOff: !(ngd && ngd.name.trim()), ngCtaCls: 'cta' + (ngd && ngd.name.trim() ? '' : ' off'), createGroup: () => this.createGroup(),

      settleOn: !!s, settleWrapCls: 'shw' + (s && s.out ? ' out' : ''), closeSettle: () => this.closeSettle(),
      settleAsk: !!s && s.step === 'ask', settleDone: !!s && s.step === 'done',
      sFi: s ? P[s.from].ini : '', sFn: s ? this.who(s.from) + ' pays' : '', sFt: s ? P[s.from].tone : 'sig',
      sTi: s ? P[s.to].ini : '', sTn: s ? this.who(s.to) : '', sTt: s ? P[s.to].tone : 'sig',
      sAmt: s ? this.fmt(s.amt, g.cur) : '', sHint: g.simplify ? 'Suggested by Simplify debts' : 'Clears this direct IOU',
      sDone: s ? this.who(s.from) + ' → ' + this.who(s.to, true) + ' · ' + this.fmt(s.amt, g.cur) : '',
      confirmSettle: () => this.confirmSettle(), openCustomPay: () => this.openCustomPay(),

      /* account */
      profileName: st.profileName, profileIni: profileIni, profileTone: st.profileTone, profileEmail: st.authEmail || 'alice@example.com',
      notifRow: notifOnCount + ' of 6 types on · ' + mutedCount + ' muted group' + (mutedCount === 1 ? '' : 's'),
      openProfile: () => this.goProfile(), openNotifs: () => this.goNotifs(), openSyncSheet: () => this.openSyncSheet(),
      openServerAccount: () => this.openServerAccount(), openLeftGroups: () => this.goLeftGroups(), openAbout: () => this.goAbout(),
      requestSignOut: () => this.requestSignOut(), requestDeleteAccount: () => this.requestDeleteAccount(),

      /* friend detail */
      fdName: fp.name, fdIni: fp.ini, fdTone: fp.tone, fdBalRows: fdBalRows, fdGroups: fdGroups,
      fdGroupCount: fdGroups.length + (fdGroups.length === 1 ? ' shared group' : ' shared groups'),
      fdHasBal: fdHasOpenBal, fdNoBal: !fdHasOpenBal,

      /* group settings */
      gsName: g.name, gsCode: g.code, onGsName: (e) => { const v = e.target.value; this.updGroup(g.id, (x) => Object.assign({}, x, { name: v, code: this.codeOf(v) })); },
      gsTone: g.tone, gsIcons: gsIcons, gsTones: gsTones, gsCanEditName: true,
      gsCur: g.cur, gsCurLocked: gsCurLocked, gsCurEditable: !gsCurLocked, gsCurLockLbl: gsCurLocked ? 'Locked · expenses exist' : 'Change', gsCycleCur: gsCycleCur,
      gsSimplify: g.simplify, gsSimpCls: 'sw2' + (g.simplify ? ' on' : ''), gsToggleSimplify: () => this.updGroup(g.id, (x) => Object.assign({}, x, { simplify: !x.simplify })),
      gsMute: !!g.muted, gsMuteCls: 'sw2' + (g.muted ? ' on' : ''), gsToggleMute: () => this.toggleMute(g.id),
      gsLeaveCls: gsCanLeave ? '' : 'disabled', gsLeaveOff: !gsCanLeave,
      gsDeleteCls: gsCanDelete ? '' : 'disabled', gsDeleteOff: !gsCanDelete,
      gsMembersCount: g.members.length + (g.members.length === 1 ? ' member' : ' members'), gsInvitesCount: gsInvites + (gsInvites === 1 ? ' active link' : ' active links'),
      gsOpenMembers: () => this.goMembers(), gsOpenInvite: () => this.openInvite(g.id),
      gsOwnerTag: gsOwnerTag,
      gsCanLeave: gsCanLeave, gsLeaveHint: gsLeaveHint, gsCanDelete: gsCanDelete, gsDeleteHint: gsDeleteHint,
      gsRequestLeave: () => { if (gsCanLeave) this.requestLeave(); }, gsRequestDelete: () => { if (gsCanDelete) this.requestDeleteGroup(); },

      /* members & invites */
      gmRows: gmRows, gmInvites: gmInvites, gmNoInvites: gmInvites.length === 0, gmHasInvites: gmInvites.length > 0,
      gmAddMember: () => this.openAddMember(), gmCreateInvite: () => this.openInvite(g.id),
      gmLeft: !!g.left, gmOwnerNote: gsOwnerTag,

      /* notification settings */
      nfRows: notifRows, nfGroups: notifGroups, nfMutedCount: mutedCount,
      nfPushNote: 'Push is optional. If this server has no push configured, Teilo still syncs when you open it.',

      /* profile edit */
      pfName: st.profileName, onPfName: (e) => this.setState({ profileName: e.target.value }),
      pfTones: pfTones, pfSave: () => this.saveProfile(), pfEmail: st.authEmail || 'alice@example.com',

      /* left groups */
      leftGroups: leftGvms, noLeft: leftGvms.length === 0, hasLeft: leftGvms.length > 0,

      /* join preview */
      joinName: jp.name || '', joinCode: jp.code || 'NG', joinTone: jp.tone || 'acid', joinCur: jp.cur || 'EUR',
      joinInviter: joinInviter.name, joinInviterIni: joinInviter.ini, joinInviterTone: joinInviter.tone,
      joinAvs: joinAvs, joinMemberCount: (jp.memberCount || 3), joinJoinNow: () => this.joinNow(), joinNotNow: () => this.joinNotNow(),
      joinErrBack: () => this.joinNotNow(),

      /* about */
      aboutVersion: 'Teilo 0.1.0 · dev build', aboutServer: (st.authServer || 'https://api.teilo.app').replace(/^https?:\/\//, ''),

      /* auth */
      authEmail: st.authEmail, authName: st.authName, authPass: st.authPass, authPass2: st.authPass2,
      authNewPass: st.authNewPass, authNewPass2: st.authNewPass2, authServer: st.authServer,
      authServerHost: String(st.authServer || '').replace(/^https?:\/\//, '').replace(/\/$/, ''),
      onAuthEmail: (e) => this.onAuthEmail(e), onAuthName: (e) => this.onAuthName(e), onAuthPass: (e) => this.onAuthPass(e),
      onAuthPass2: (e) => this.onAuthPass2(e), onAuthNewPass: (e) => this.onAuthNewPass(e), onAuthNewPass2: (e) => this.onAuthNewPass2(e),
      onAuthServer: (e) => this.onAuthServer(e),
      goWelcome: () => this.goAuth('welcome'), goSignIn: () => this.goAuth('signin'), goSignUp: () => this.goAuth('signup'),
      goForgot: () => this.goAuth('forgot'), goReset: () => this.goAuth('reset'),
      authSuccess: () => this.authSuccess(), authSubmitSignIn: () => this.authSubmitSignIn(), authSubmitSignUp: () => this.authSubmitSignUp(),
      authForgotSubmit: () => this.authForgotSubmit(), authResetSubmit: () => this.authResetSubmit(),
      forgotSent: st.forgotSent, resetDone: st.resetDone, forgotForm: !st.forgotSent, resetForm: !st.resetDone, openServerAuth: () => this.openServerAuth(),
      welcomeUnreachable: st.welcomeUnreachable, welcomeRetry: () => this.setState({ welcomeUnreachable: false }),
      signInError: st.signInError, checkEmailError: st.checkEmailError, forgotError: st.forgotError,
      resetExpired: st.resetExpired, serverError: st.serverError, serverRetry: () => this.setState({ serverError: false }),
      serverSave: () => this.serverSave(), serverFromAccount: st.serverFromAccount,
      serverCta: st.serverFromAccount ? 'Change server' : 'Use this server',
      resendEmail: () => this.setState({ notice: 'Confirmation email sent again to ' + (st.authEmail || 'your email') + '.' }),
      authNameDisplay: st.authName || 'Alice', authEmailDisplay: st.authEmail || 'alice@example.com',

      /* hints / joins */
      fabHidden: g.left,

      /* invite sheet */
      inviteOn: !!st.inviteSheet && !!invGroup && !!invActive,
      invName: invGroup ? invGroup.name : '', invCode: invGroup ? invGroup.code : '', invTone: invGroup ? invGroup.tone : 'sig',
      invHasIcon: invTile.hasIcon, invNoIcon: invTile.noIcon, invIconPath: invTile.iconPath,
      invUrl: invActive ? 'https://' + invActive.token : '', invMeta: invActive ? 'Expires ' + invActive.expires + ' · ' + invActive.uses + ' uses' : '',
      invCopied: !!(invState && invState.copied), invCopyLabel: invState && invState.copied ? 'Link copied' : 'Copy link',
      copyInvite: () => this.copyInvite(), closeInvite: () => this.closeInvite(), invShare: () => this.copyInvite(),

      /* confirm sheet */
      confirmOn: !!cf, confirmTitle: confirmTitle, confirmBody: confirmBody, confirmCta: confirmCta, confirmDanger: confirmDanger,
      confirmBtnCls: 'cta' + (confirmDanger ? ' danger' : ''),
      confirmYes: () => this.confirmYes(), closeConfirm: () => this.closeConfirm(),

      /* sync status sheet */
      syncSheetOn: st.syncSheet, syncSheetStatus: syncSheetStatus, syncSheetSub: syncSheetSub,
      syncPendingRows: syncPendingRows, syncSheetHasPending: syncPendingRows.length > 0, syncPendingCount: pendingCount,
      syncPendingLabel: pendingCount + ' change' + (pendingCount === 1 ? '' : 's') + ' waiting',
      closeSyncSheet: () => this.closeSyncSheet(), syncSheetNow: () => this.runSync(),
      syncSheetPillCls: syncCls,

      /* sign out sheet */
      signoutOn: st.signoutSheet, signoutHasPending: pendingCount > 0, signoutNoPending: pendingCount === 0, signoutCount: pendingCount,
      signoutKicker: pendingCount > 0 ? 'Unsynced changes' : 'Account',
      signoutSyncLabel: pendingCount + ' change' + (pendingCount === 1 ? '' : 's') + ' · Sync now',
      signoutLabel: 'Sign out and discard ' + pendingCount + ' change' + (pendingCount === 1 ? '' : 's'),
      signoutTitle: pendingCount > 0 ? pendingCount + ' unsynced change' + (pendingCount === 1 ? '' : 's') : 'Sign out?',
      signoutBody: pendingCount > 0 ? 'These changes have not reached the server yet. Sync now, or sign out and discard them from this device.' : 'Your changes are synced. Signing out clears this device’s local database.',
      closeSignout: () => this.setState({ signoutSheet: false }), signoutSyncNow: () => this.runSync(),
      signoutClean: () => this.doSignOut(false), signoutDiscard: () => this.doSignOut(true),

      /* add known member sheet */
      addMemberOn: addMemberOn, addMemberGroupName: addMemberGroupName, addMemberCandidates: addMemberCandidates,
      addMemberNoCandidates: addMemberCandidates.length === 0,
      closeAddMember: () => this.closeAddMember(),

      /* custom payment sheet */
      customOn: !!cu, customValid: cuValid, customOff: !cuValid, customCtaCls: 'cta' + (cuValid ? '' : ' off'),
      cFromName: cu ? (cu.from === 'a' ? 'You' : cuFromP.name) : '', cFromIni: cuFromP.ini, cFromTone: cuFromP.tone,
      cToName: cu ? (cu.to === 'a' ? 'You' : cuToP.name) : '', cToIni: cuToP.ini, cToTone: cuToP.tone,
      cAmtStr: cu ? cu.amtStr : '', onCustomAmt: (e) => this.setCustom({ amtStr: e.target.value, error: '' }),
      cNote: cu ? cu.note : '', onCustomNote: (e) => this.setCustom({ note: e.target.value }),
      cDate: cu ? cu.date : 'Today', cGroupName: cuGroup.name, cCur: cuGroup.cur,
      cPreview: cu ? this.fmt(cuMinor, cuGroup.cur) : '',
      cError: cu ? (cu.error || (!cuValid && cu.amtStr ? '' : '')) : '',
      cycleCustomFrom: () => this.cycleCustomFrom(), cycleCustomTo: () => this.cycleCustomTo(), cycleCustomDate: () => this.cycleCustomDate(),
      closeCustomPay: () => this.closeCustomPay(), confirmCustomPay: () => this.confirmCustomPay(),

      /* edit payment sheet */
      editPayOn: !!ep && !cf, editPayPending: !!(ep && ep.pending), editPayValid: epValid,
      epCtaCls: 'cta' + (epValid ? '' : ' off'),
      epFromName: ep ? (ep.from === 'a' ? 'You' : epFromP.name) : '', epFromIni: epFromP.ini, epFromTone: epFromP.tone,
      epToName: ep ? (ep.to === 'a' ? 'You' : epToP.name) : '', epToIni: epToP.ini, epToTone: epToP.tone,
      epAmtStr: ep ? ep.amtStr : '', onEditAmt: (e) => this.setEditPay({ amtStr: e.target.value, error: '' }),
      epNote: ep ? ep.note : '', onEditNote: (e) => this.setEditPay({ note: e.target.value }),
      epDate: ep ? ep.date : 'Today', epGroupName: epGroup.name, epCur: epGroup.cur,
      epPreview: ep ? this.fmt(epMinor, epGroup.cur) : '',
      epError: ep ? ep.error : '',
      cycleEditFrom: () => this.cycleEditFrom(), cycleEditTo: () => this.cycleEditTo(), cycleEditDate: () => this.cycleEditDate(),
      closeEditPay: () => this.closeEditPay(), confirmEditPay: () => this.confirmEditPay(), askDeletePayment: () => this.askDeletePayment(),

      bootOn: st.boot !== 'off', bootCls: 'boot' + (st.boot === 'leaving' ? ' leaving' : ''), bootPct: pad2(st.pct) + '%'
    };
  }
}

/* ---------- Page shell: platform switch, glass style, motion, replay, screen jump ---------- */
(function () {
  'use strict';
  DCLogic.template = document.getElementById('app-tpl');
  const host = document.getElementById('app');
  const device = document.getElementById('device');
  const platBtns = document.querySelectorAll('[data-platform-btn]');
  const glassSel = document.getElementById('glass');
  const rmBox = document.getElementById('reduce-motion');
  const replayBtn = document.getElementById('replay');
  const jumpSel = document.getElementById('jump');

  const qs = new URLSearchParams(location.search);
  const opts = {
    plat: (qs.get('platform') || (location.hash === '#android' ? 'android' : 'ios')) === 'android' ? 'android' : 'ios',
    glass: qs.get('glass') || 'liquid',
    reduceMotion: qs.get('rm') === '1',
    jump: qs.get('jump') || ''
  };
  if (glassSel) glassSel.value = opts.glass;
  if (rmBox) rmBox.checked = opts.reduceMotion;

  function syncUrl() {
    const u = new URL(location.href);
    u.searchParams.set('platform', opts.plat);
    if (opts.glass && opts.glass !== 'liquid') u.searchParams.set('glass', opts.glass); else u.searchParams.delete('glass');
    if (opts.reduceMotion) u.searchParams.set('rm', '1'); else u.searchParams.delete('rm');
    if (opts.jump) u.searchParams.set('jump', opts.jump); else u.searchParams.delete('jump');
    u.hash = opts.plat === 'android' ? '#android' : '';
    try { history.replaceState(null, '', u.toString()); } catch (e) { /* file:// */ }
  }

  function start(boot) {
    const useJump = !!opts.jump;
    Component.CFG = {
      plat: opts.plat === 'android' ? 'and' : 'ios',
      stack: ['groups'], gid: 'g1', gtab: 'expenses',
      boot: boot && !useJump, add: false, ng: false
    };
    device.dataset.platform = opts.plat;
    platBtns.forEach((b) => {
      const on = b.dataset.platformBtn === opts.plat;
      b.classList.toggle('is-active', on);
      b.setAttribute('aria-pressed', String(on));
    });
    const inst = TeiloRuntime.mount(host, Component, { glass: opts.glass, reduceMotion: opts.reduceMotion });
    if (useJump && inst && inst.jump) inst.jump(opts.jump);
    if (jumpSel) jumpSel.value = opts.jump || 'groups';
    syncUrl();
  }

  platBtns.forEach((b) => b.addEventListener('click', () => {
    if (opts.plat === b.dataset.platformBtn) return;
    opts.plat = b.dataset.platformBtn;
    start(false);
  }));
  if (glassSel) glassSel.addEventListener('change', () => { opts.glass = glassSel.value; start(false); });
  if (rmBox) rmBox.addEventListener('change', () => { opts.reduceMotion = rmBox.checked; start(false); });
  if (jumpSel) jumpSel.addEventListener('change', () => {
    opts.jump = jumpSel.value;
    if (host.__inst && host.__inst.jump) host.__inst.jump(opts.jump);
    syncUrl();
  });
  if (replayBtn) replayBtn.addEventListener('click', () => { opts.jump = ''; if (jumpSel) jumpSel.value = 'groups'; start(true); });

  start(true);
})();
