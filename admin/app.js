/* =========================================================================
   Rately Farms — Admin Console
   Static HTML/CSS/JS. Same Supabase project as the Flutter app.
   Costs come from daily_records (feed_cost, medicine_cost, vaccine_cost,
   labour_cost, electricity_cost, transport_cost, others_cost, total_cost) —
   the exact columns lib/daily_record_screen.dart writes — with manual rows
   from the expenses table merged in as a separate source.
   ========================================================================= */
(() => {
"use strict";

const $  = (s, r = document) => r.querySelector(s);
const $$ = (s, r = document) => Array.from(r.querySelectorAll(s));
const CFG = Object.assign({
  SUPABASE_URL: "", SUPABASE_ANON_KEY: "", MODE: "auto", PAGE_SIZE: 12, ADMIN_EMAILS: [],
}, window.RATELY_ADMIN_CONFIG || {});

/* ------------------------------------------------------------ language */
let LANG = (() => { try { return localStorage.getItem("rately_admin_lang") || "en"; } catch (_) { return "en"; } })();
const DICT = window.RATELY_I18N || { en: {}, bn: {} };
function t(key, vars) {
  const pack = DICT[LANG] || {};
  let s = pack[key] !== undefined ? pack[key] : (DICT.en[key] !== undefined ? DICT.en[key] : key);
  if (vars) Object.keys(vars).forEach(k => { s = s.split("{" + k + "}").join(vars[k]); });
  return s;
}
function setLang(next) {
  LANG = next === "bn" ? "bn" : "en";
  try { localStorage.setItem("rately_admin_lang", LANG); } catch (_) {}
  document.documentElement.lang = LANG;
  const lb = $("#lang-btn"); if (lb) lb.textContent = LANG === "en" ? "বাংলা" : "EN";
  applyChrome(); renderShellActive(); renderPage();
}

/* --------------------------------------------------------------- utils */
const KM = v => (Number(v) || 0).toLocaleString("en-IN", { maximumFractionDigits: 0 });
const money = v => "৳" + (Number(v) || 0).toLocaleString("en-IN", { maximumFractionDigits: 0 });
const num1 = v => (Number(v) || 0).toLocaleString("en-IN", { maximumFractionDigits: 2 });
const N = v => { const n = Number(v); return isFinite(n) ? n : 0; };
const esc = s => String(s ?? "").replace(/[&<>"']/g, c => ({ "&": "&amp;", "<": "&lt;", ">": "&gt;", '"': "&quot;", "'": "&#39;" }[c]));
const todayISO = () => new Date().toISOString().slice(0, 10);
const dshort = d => {
  if (!d) return "—";
  const dt = new Date(d);
  if (isNaN(dt)) return String(d);
  return dt.toLocaleDateString("en-GB", { day: "2-digit", month: "short", year: "numeric" });
};
const monthKey = d => (d ? String(d).slice(0, 7) : "");
const uid = () => "x" + Math.random().toString(36).slice(2, 10) + Date.now().toString(36).slice(-4);
const clamp = (v, a, b) => Math.max(a, Math.min(b, v));

function toast(msg, kind) {
  const el = $("#toast");
  el.textContent = msg;
  el.className = "toast" + (kind === "err" ? " err" : "");
  el.hidden = false;
  clearTimeout(toast._t);
  toast._t = setTimeout(() => { el.hidden = true; }, 3400);
}

/* ------------------------------------------------------------ demo seed */
const CATEGORIES = ["Broiler", "Sonali", "Layer", "Cockerel", "Duck"];
const BREEDS = ["Cobb 500", "Ross 308", "Hubbard", "Sonali Deshi", "Lohmann Brown", "Bovans Brown", "Hy-Line"];
const SHOPS = ["Kazi Farm Corner", "Rahman Poultry", "Agro Bazar", "Nurjahan Feed", "Fresh Chicken House"];
const MARKETS = ["Kawran Bazar", "Mohammadpur Bazar", "Savar Bazar", "Narayanganj Bazar"];
const FARMERS = [
  ["Abdul Karim", "01711000001", "Karim Poultry Farm"],
  ["Fatema Begum", "01711000002", "Begum Agro"],
  ["Rashed Mia", "01711000003", "Rashed Broiler House"],
  ["Sabina Akter", "01711000004", "Akter Layer Farm"],
  ["Jahangir Alam", "01711000005", "Alam Farms"],
  ["Nazmul Hasan", "01711000006", "Hasan Sonali Farm"],
  ["Shirin Sultana", "01711000007", "Sultana Eggs"],
  ["Imran Hossain", "01711000008", "Imran Poultry"],
];

function seedDemo() {
  const rnd = (a, b) => Math.floor(Math.random() * (b - a + 1)) + a;
  const profiles = FARMERS.map(([n, m, f], i) => ({
    id: "u" + (i + 1), full_name: n, mobile_number: m, farm_name: f,
    email: "farmer" + (i + 1) + "@ratelyfarms.com",
    role: i === 0 ? "admin" : "farmer", created_at: `2026-0${(i % 6) + 1}-1${i % 9}T09:0${i}:00Z`,
  }));
  const batches = [], daily = [], expenses = [], sales = [], weights = [], prices = [], members = [];
  const start = new Date("2026-01-05");
  let bid = 0;
  FARMERS.forEach((_, fi) => {
    const n = fi < 5 ? 2 : 1;
    for (let b = 0; b < n; b++) {
      bid++;
      const isEgg = Math.random() > .55;
      const sd = new Date(start.getTime() + rnd(0, 210) * 864e5);
      const birds = rnd(3, 26) * 100;
      const bId = "b" + bid;
      batches.push({
        id: bId, user_id: "u" + (fi + 1), name: `Batch-${String(bid).padStart(2, "0")}`,
        production_type: isEgg ? "Egg Production" : "Bird Production",
        production_category: isEgg ? "Layer" : CATEGORIES[rnd(0, 1)],
        breed: isEgg ? "Lohmann Brown" : BREEDS[rnd(0, 2)],
        start_date: sd.toISOString().slice(0, 10), initial_birds: birds,
        additional_birds: rnd(0, 4) === 0 ? rnd(1, 3) * 100 : 0,
        start_age_days: 0, opening_feed_kg: 0, opening_cost: 0,
      });
      const days = clamp(Math.round((Date.now() - sd.getTime()) / 864e5), 7, 90);
      let mort = 0;
      const feedRate = isEgg ? 58 : 62;
      for (let d = 0; d < days; d += 1) {
        const dd = new Date(sd.getTime() + d * 864e5);
        const m = Math.random() > .82 ? rnd(1, 6) : 0;
        mort += m;
        const alive = Math.max(1, birds - mort);
        const feedKg = +(alive * (isEgg ? .11 : .09) + Math.random()).toFixed(2);
        const feedCost = Math.round(feedKg * feedRate);
        const medCost = Math.random() > .72 ? rnd(3, 14) * 100 : 0;
        const vacCost = d % 14 === 3 ? rnd(2, 8) * 100 : 0;
        const labourCost = d % 7 === 0 ? rnd(10, 20) * 100 : 0;
        const elecCost = d % 10 === 0 ? rnd(3, 9) * 100 : 0;
        const transCost = d % 9 === 4 ? rnd(4, 12) * 100 : 0;
        const otherCost = Math.random() > .88 ? rnd(2, 10) * 100 : 0;
        const total = feedCost + medCost + vacCost + labourCost + elecCost + transCost + otherCost;
        daily.push({
          id: uid(), user_id: "u" + (fi + 1), batch_id: bId,
          record_date: dd.toISOString().slice(0, 10),
          session: d % 3 === 0 ? "evening" : "morning",
          shed_number: "Shed-" + rnd(1, 3),
          feed_type: isEgg ? "Layer Mash" : "Broiler Starter",
          feed_kg: feedKg, water_litre: +(alive * (isEgg ? .23 : .19)).toFixed(2),
          eggs_collected: isEgg && d > 18 ? Math.round(alive * .78) : 0,
          mortality: m, remarks: m > 3 ? "Sudden mortality" : "",
          feed_unit_price: feedRate, feed_cost: feedCost,
          medicine_qty: medCost ? 1 : 0, medicine_unit_price: medCost, medicine_cost: medCost,
          vaccine_qty: vacCost ? 1 : 0, vaccine_unit_price: vacCost, vaccine_cost: vacCost,
          others_cost: otherCost, labour_cost: labourCost, electricity_cost: elecCost,
          transport_cost: transCost, applied_cost: feedCost + medCost, other_expense_cost: otherCost,
          total_cost: total, sample_size: 10,
          avg_weight_kg: isEgg ? 0 : +(0.04 + d * 0.045).toFixed(3),
          market_price_per_kg: 0, egg_price_per_piece: 0,
        });
      }
      const cyc = Math.round((Date.now() - sd.getTime()) / 864e5);
      for (let e = 0; e < rnd(1, 3); e++) {
        const dd = new Date(sd.getTime() + rnd(0, Math.max(1, cyc)) * 864e5);
        const type = ["Chick", "Equipment", "Shed repair", "Transport"][rnd(0, 3)];
        expenses.push({
          id: uid(), user_id: "u" + (fi + 1), batch_id: bId,
          expense_date: dd.toISOString().slice(0, 10), expense_type: type,
          description: SHOPS[rnd(0, 4)],
          amount: type === "Chick" ? rnd(15, 40) * (birds / 10) : rnd(20, 120) * 100,
          remarks: "",
        });
      }
      for (let s = 0; s < rnd(3, 7); s++) {
        const dd = new Date(sd.getTime() + rnd(20, Math.max(21, cyc)) * 864e5);
        if (isEgg) {
          sales.push({
            id: uid(), user_id: "u" + (fi + 1), batch_id: bId,
            sale_date: dd.toISOString().slice(0, 10), sale_type: "Table Eggs",
            quantity: rnd(15, 90) * 30, weight_kg: null, unit_price: +(10 + Math.random() * 3).toFixed(1),
            buyer_name: MARKETS[rnd(0, 3)], remarks: "",
          });
        } else {
          const q = rnd(20, 60);
          sales.push({
            id: uid(), user_id: "u" + (fi + 1), batch_id: bId,
            sale_date: dd.toISOString().slice(0, 10), sale_type: "Bird",
            quantity: q, weight_kg: +(q * (1.4 + Math.random() * .7)).toFixed(2),
            unit_price: +(145 + Math.random() * 40).toFixed(0),
            buyer_name: MARKETS[rnd(0, 3)], remarks: "",
          });
        }
      }
      for (let w = 0; w < Math.min(6, Math.floor(cyc / 7)); w++) {
        const dd = new Date(sd.getTime() + (w + 1) * 7 * 864e5);
        weights.push({
          id: uid(), user_id: "u" + (fi + 1), batch_id: bId,
          weight_date: dd.toISOString().slice(0, 10), sample_count: rnd(8, 30),
          average_weight_kg: +(0.042 + w * 0.29 + Math.random() * .12).toFixed(3), remarks: "",
        });
      }
    }
  });
  for (let i = 0; i < 26; i++) {
    const dd = new Date(Date.now() - rnd(0, 40) * 864e5);
    prices.push({
      id: uid(), user_id: "u" + rnd(1, 8), price_date: dd.toISOString().slice(0, 10),
      price_type: Math.random() > .5 ? "Bird" : "Egg",
      production_category: CATEGORIES[rnd(0, 4)], breed: BREEDS[rnd(0, 6)],
      unit: "kg", price: rnd(130, 195), market_name: MARKETS[rnd(0, 3)], remarks: "",
    });
  }
  batches.slice(0, 5).forEach((b, i) => {
    members.push({
      id: "m" + (i + 1), batch_id: b.id, user_id: "u" + (i + 2),
      member_email: "farmer" + ((i + 1) % 8 + 1) + "@ratelyfarms.com",
      status: i === 4 ? "pending" : "accepted",
      can_edit_records: i % 2 === 0, can_add_expenses: i % 3 === 0, can_edit_sales: i === 2,
    });
  });
  return { profiles, batches, daily_records: daily, expenses, sales, weekly_weights: weights, market_prices: prices, batch_members: members };
}

/* ------------------------------------------------------------ storage */
const LS = "rately_admin_demo_v2";
const Demo = {
  load() {
    try { const raw = localStorage.getItem(LS); if (raw) return JSON.parse(raw); } catch (_) {}
    const s = seedDemo(); this.save(s); return s;
  },
  save(s) { try { localStorage.setItem(LS, JSON.stringify(s)); } catch (_) {} },
  reset() { localStorage.removeItem(LS); localStorage.removeItem("rately_admin_demo_v1"); },
};
const Session = {
  key: "rately_admin_session",
  get() { try { return JSON.parse(localStorage.getItem(this.key) || "null"); } catch { return null; } },
  set(v) { localStorage.setItem(this.key, JSON.stringify(v)); },
  clear() { localStorage.removeItem(this.key); },
};

const IS_LIVE = CFG.MODE === "live" || (
  CFG.MODE === "auto" && /^https?:\/\/.+\.supabase\./.test(CFG.SUPABASE_URL || "") &&
  (CFG.SUPABASE_ANON_KEY || "").length > 40 && !/^YOUR-/.test(CFG.SUPABASE_ANON_KEY)
);
const MODE = IS_LIVE ? "live" : "demo";

const TABLES = ["profiles", "batches", "daily_records", "expenses", "sales", "weekly_weights", "market_prices", "batch_members"];
const EMPTY_STORE = () => ({ profiles: [], batches: [], daily_records: [], expenses: [], sales: [], weekly_weights: [], market_prices: [], batch_members: [] });

const DB = {
  mode: MODE,
  get session() { return Session.get(); },
  get token() { const s = Session.get(); return s && s.access_token; },
  get userId() { const s = Session.get(); return s && s.user && s.user.id; },
  headers(extra) {
    return Object.assign({
      "Content-Type": "application/json",
      apikey: CFG.SUPABASE_ANON_KEY,
      Authorization: "Bearer " + (this.token || CFG.SUPABASE_ANON_KEY),
    }, extra || {});
  },
  async signIn(email, password) {
    if (this.mode === "demo") {
      if (!/^[^@\s]+@[^@\s]+\.[^@\s]+$/.test(email)) throw new Error(LANG === "bn" ? "সঠিক ইমেইল দিন" : "Enter a valid email");
      if (password.length < 4) throw new Error(LANG === "bn" ? "পাসওয়ার্ড কমপক্ষে ৪ অক্ষর" : "Password must be at least 4 characters");
      const p = DEMO.profiles.find(x => (x.email || "").toLowerCase() === email.toLowerCase()) || DEMO.profiles[0];
      const s = { mode: "demo", access_token: "demo", user: { id: p.id, email: p.email || email } };
      Session.set(s); return s;
    }
    const res = await fetch(`${CFG.SUPABASE_URL}/auth/v1/token?grant_type=password`, {
      method: "POST", headers: this.headers(), body: JSON.stringify({ email, password }),
    });
    const body = await res.json();
    if (!res.ok) throw new Error(body.error_description || body.msg || body.error || "Sign-in failed");
    const s = { mode: "live", access_token: body.access_token, refresh_token: body.refresh_token, user: body.user };
    Session.set(s); return s;
  },
  async signOut() {
    if (this.mode === "live" && this.token) {
      try { await fetch(`${CFG.SUPABASE_URL}/auth/v1/logout`, { method: "POST", headers: this.headers() }); } catch (_) {}
    }
    Session.clear();
  },
  async select(table) {
    if (this.mode === "demo") return (DEMO[table] || []).slice();
    const res = await fetch(`${CFG.SUPABASE_URL}/rest/v1/${table}?select=*`, { headers: this.headers() });
    if (!res.ok) throw new Error(`${table}: ${res.status} ${await res.text()}`);
    return res.json();
  },
  async insert(table, row) {
    if (this.mode === "demo") {
      const rec = Object.assign({ id: uid() }, row);
      if (table !== "profiles" && "user_id" in rec && !rec.user_id) rec.user_id = "u1";
      DEMO[table] = DEMO[table] || []; DEMO[table].unshift(rec); Demo.save(DEMO); return rec;
    }
    const res = await fetch(`${CFG.SUPABASE_URL}/rest/v1/${table}`, {
      method: "POST", headers: this.headers({ Prefer: "return=representation" }), body: JSON.stringify(row),
    });
    if (!res.ok) throw new Error(`insert ${table}: ${res.status} ${await res.text()}`);
    return (await res.json())[0];
  },
  async update(table, id, patch) {
    if (this.mode === "demo") {
      const rows = DEMO[table] || [];
      const i = rows.findIndex(r => r.id === id);
      if (i > -1) Object.assign(rows[i], patch);
      Demo.save(DEMO); return rows[i];
    }
    const res = await fetch(`${CFG.SUPABASE_URL}/rest/v1/${table}?id=eq.${encodeURIComponent(id)}`, {
      method: "PATCH", headers: this.headers({ Prefer: "return=representation" }), body: JSON.stringify(patch),
    });
    if (!res.ok) throw new Error(`update ${table}: ${res.status} ${await res.text()}`);
    return (await res.json())[0];
  },
  async remove(table, id) {
    if (this.mode === "demo") {
      DEMO[table] = (DEMO[table] || []).filter(r => r.id !== id); Demo.save(DEMO); return true;
    }
    const res = await fetch(`${CFG.SUPABASE_URL}/rest/v1/${table}?id=eq.${encodeURIComponent(id)}`, {
      method: "DELETE", headers: this.headers(),
    });
    if (!res.ok) throw new Error(`delete ${table}: ${res.status} ${await res.text()}`);
    return true;
  },
  async loadAll() {
    const out = {};
    for (const tbl of TABLES) {
      try { out[tbl] = await this.select(tbl); }
      catch (e) { out[tbl] = []; console.warn("skip", tbl, e.message); }
    }
    return out;
  },
};

let DEMO = null;
let STORE = EMPTY_STORE();
let INDEX = {};
let SCHEMA = { costColumns: false };

function rebuildIndex() {
  INDEX = {};
  Object.keys(STORE).forEach(k => {
    INDEX[k] = {};
    STORE[k].forEach(r => { INDEX[k][r.id] = r; });
  });
  SCHEMA.costColumns = STORE.daily_records.some(r => r.total_cost !== undefined || r.feed_cost !== undefined);
}
async function reloadStore() {
  if (DB.mode === "demo") { DEMO = Demo.load(); STORE = Object.assign(EMPTY_STORE(), DEMO); }
  else { STORE = Object.assign(EMPTY_STORE(), await DB.loadAll()); }
  rebuildIndex();
  return STORE;
}
const batchName = id => (INDEX.batches && INDEX.batches[id] ? INDEX.batches[id].name : "—");
const farmerName = id => {
  const p = INDEX.profiles && INDEX.profiles[id];
  return p ? (p.farm_name || p.full_name || "—") : "—";
};
const saleTotal = s => (s.sale_type === "Bird" && s.weight_kg ? N(s.weight_kg) * N(s.unit_price) : N(s.quantity) * N(s.unit_price));

/* ------------------------------------------------------- cost ledger ---
   Mirrors lib/expense_screen.dart: daily_records carries the per-day cost
   buckets AND total_cost; manual rows in `expenses` ride on top.
   total_cost is authoritative (it is the sum of the buckets), so totals use
   total_cost only — summing both would double count.
   ---------------------------------------------------------------------- */
const COST_BUCKETS = [
  { key: "feed", col: "feed_cost", label: "col.feedCost" },
  { key: "medicine", col: "medicine_cost", label: "col.medCost" },
  { key: "vaccine", col: "vaccine_cost", label: "col.vacCost" },
  { key: "labour", col: "labour_cost", label: "col.labourCost" },
  { key: "electricity", col: "electricity_cost", label: "col.elecCost" },
  { key: "transport", col: "transport_cost", label: "col.transCost" },
  { key: "other", col: "others_cost", label: "col.otherCost" },
];
const emptyBuckets = () => ({ feed: 0, medicine: 0, vaccine: 0, labour: 0, electricity: 0, transport: 0, other: 0 });

function rowTotalCost(r) {
  if (r.total_cost !== undefined && r.total_cost !== null) return N(r.total_cost);
  return COST_BUCKETS.reduce((s, b) => s + N(r[b.col]), 0);
}

function costLedger() {
  const rows = [];
  const byCat = emptyBuckets();
  let dailySum = 0, manualSum = 0;

  STORE.daily_records.forEach(r => {
    const total = rowTotalCost(r);
    if (total <= 0) return;
    const buckets = emptyBuckets();
    COST_BUCKETS.forEach(b => { buckets[b.key] = N(r[b.col]); });
    COST_BUCKETS.forEach(b => { byCat[b.key] += buckets[b.key]; });
    dailySum += total;
    rows.push({
      id: r.id, _src: "daily", _table: "daily_records", raw: r,
      date: r.record_date, batch_id: r.batch_id,
      session: r.session || "", note: r.remarks || "", buckets, total,
    });
  });

  STORE.expenses.forEach(e => {
    const amt = N(e.amount);
    if (amt <= 0) return;
    const buckets = emptyBuckets();
    const type = String(e.expense_type || "").toLowerCase();
    const map = { feed: "feed", medicine: "medicine", vaccine: "vaccine", labour: "labour", electricity: "electricity", transport: "transport" };
    const key = map[type] || "other";
    buckets[key] = amt;
    byCat[key] += amt;
    manualSum += amt;
    rows.push({
      id: e.id, _src: "manual", _table: "expenses", raw: e,
      date: e.expense_date, batch_id: e.batch_id,
      session: "", note: e.description || e.expense_type || "", buckets, total: amt,
    });
  });

  rows.sort((a, b) => String(b.date || "").localeCompare(String(a.date || "")));
  const total = rows.reduce((s, r) => s + r.total, 0);
  return { rows, byCat, total, dailySum, manualSum };
}

const BROILER_CURVE = [[7, .18], [14, .45], [21, .95], [28, 1.55], [35, 2.2], [42, 2.75]];
function broilerTarget(age) {
  if (!age || age <= 0) return 0;
  for (let i = 0; i < BROILER_CURVE.length; i++) {
    if (age <= BROILER_CURVE[i][0]) {
      const [d1, w1] = BROILER_CURVE[i];
      const [d0, w0] = i === 0 ? [0, 0] : BROILER_CURVE[i - 1];
      return +(w0 + ((age - d0) / (d1 - d0)) * (w1 - w0)).toFixed(2);
    }
  }
  return 2.75;
}

/* ---------------------------------------------------------------- auth */
async function checkAdmin(session) {
  const email = (session.user && session.user.email) || "";
  const listed = (CFG.ADMIN_EMAILS || []).map(e => e.toLowerCase());
  if (listed.includes(email.toLowerCase())) return { ok: true, via: "allowlist" };
  if (session.mode === "demo") {
    const p = STORE.profiles.find(x => x.id === session.user.id) || STORE.profiles[0];
    return { ok: (p && p.role) !== "farmer", via: "profiles.role", role: (p && p.role) || "admin" };
  }
  try {
    const res = await fetch(`${CFG.SUPABASE_URL}/rest/v1/profiles?select=role&id=eq.${encodeURIComponent(session.user.id)}`, { headers: DB.headers() });
    const rows = await res.json();
    const role = rows && rows[0] && rows[0].role;
    if (role === "admin") return { ok: true, via: "profiles.role", role };
    if (!role) return { ok: false, msg: "No <code>role</code> on your profiles row — set <code>role = 'admin'</code>." };
    return { ok: false, msg: `Your role is <code>${esc(role)}</code>, not admin.` };
  } catch (e) {
    return { ok: false, msg: "Role check failed: " + esc(e.message) };
  }
}

/* -------------------------------------------------------------- router */
const PAGES = [
  { id: "overview", icon: "◎" },
  { id: "batches", icon: "❏" },
  { id: "daily", icon: "✎" },
  { id: "cost", icon: "৳" },
  { id: "sales", icon: "↗" },
  { id: "weights", icon: "⚖" },
  { id: "prices", icon: "◈" },
  { id: "users", icon: "☺" },
  { id: "members", icon: "⇄" },
  { id: "settings", icon: "⚙" },
];
let ROUTE = "overview";
const UI = { q: "", sort: null, dir: 1, page: 1, costSrc: "all" };

function go(route) {
  ROUTE = route;
  UI.q = ""; UI.sort = null; UI.dir = 1; UI.page = 1;
  location.hash = "#/" + route;
  renderShellActive(); renderPage();
  $("#sidebar").classList.remove("open");
  $("#scrim").hidden = true;
}

function renderShellActive() {
  $("#nav").innerHTML = PAGES.map((p, i) => `
    ${i === 1 || i === 7 || i === 9 ? '<div class="nav-sep"></div>' : ""}
    <a class="nav-item ${p.id === ROUTE ? "active" : ""}" data-route="${p.id}">
      <span class="ico">${p.icon}</span><span>${t("nav." + p.id)}</span>
    </a>`).join("");
  $$("#nav [data-route]").forEach(a => a.onclick = () => go(a.dataset.route));
  $("#page-title").textContent = t("nav." + ROUTE);
  $("#page-sub").textContent = t("nav." + ROUTE + ".sub");
}

function renderPage() {
  $("#page").innerHTML = "";
  const fn = {
    overview: pageOverview, cost: pageCost, settings: pageSettings,
    batches: () => entityPage("batches"), daily: () => entityPage("daily_records"),
    sales: () => entityPage("sales"), weights: () => entityPage("weekly_weights"),
    prices: () => entityPage("market_prices"), users: () => entityPage("profiles"),
    members: () => entityPage("batch_members"),
  }[ROUTE];
  if (fn) fn();
}

/* =======================================================================
   Entity definitions — labels come from i18n keys
   ======================================================================= */
const profileOpts = () => STORE.profiles.map(p => ({ v: p.id, l: `${p.full_name || "—"}${p.farm_name ? " — " + p.farm_name : ""}` }));
const batchOpts = () => STORE.batches.map(b => ({ v: b.id, l: `${b.name} (${b.breed})` }));

const ENTITIES = {
  batches: {
    order: "start_date", asc: false, search: ["name", "breed", "production_category", "production_type"],
    cols: [
      { k: "name", l: "col.batch" },
      { k: "production_type", l: "col.type", chip: v => v === "Egg Production" ? "blue" : "green" },
      { k: "production_category", l: "col.category" },
      { k: "breed", l: "col.breed" },
      { k: "start_date", l: "col.start", fmt: "date" },
      { k: "initial_birds", l: "col.initialBirds", fmt: "int", num: true },
      { k: "additional_birds", l: "col.addedBirds", fmt: "int", num: true },
      { k: "total_birds", l: "col.totalBirds", fmt: "int", num: true },
      { k: "_owner", l: "col.owner" },
    ],
    fields: [
      { k: "name", l: "f.name", req: 1 },
      { k: "user_id", l: "f.farmer", type: "select", opts: profileOpts, req: 1 },
      { k: "production_type", l: "f.productionType", type: "select", opts: () => [{ v: "Bird Production", l: "Bird Production" }, { v: "Egg Production", l: "Egg Production" }], req: 1 },
      { k: "production_category", l: "f.category", type: "select", opts: () => CATEGORIES.map(c => ({ v: c, l: c })), req: 1 },
      { k: "breed", l: "f.breed", req: 1 },
      { k: "start_date", l: "f.startDate", type: "date", req: 1 },
      { k: "initial_birds", l: "f.initialBirds", type: "number", req: 1 },
      { k: "additional_birds", l: "f.addedBirds", type: "number" },
    ],
    derive: r => ({ total_birds: N(r.initial_birds) + N(r.additional_birds), _owner: farmerName(r.user_id) }),
  },

  daily_records: {
    order: "record_date", asc: false, search: ["remarks", "shed_number", "feed_type", "session"],
    cols: [
      { k: "record_date", l: "col.date", fmt: "date" },
      { k: "_batch", l: "col.batch" },
      { k: "session", l: "col.session" },
      { k: "shed_number", l: "col.shed" },
      { k: "feed_type", l: "col.feedType" },
      { k: "feed_kg", l: "col.feedKg", fmt: "num", num: true },
      { k: "water_litre", l: "col.water", fmt: "num", num: true },
      { k: "eggs_collected", l: "col.eggs", fmt: "int", num: true },
      { k: "mortality", l: "col.mortality", fmt: "int", num: true, chip: v => N(v) > 4 ? "red" : N(v) > 0 ? "amber" : "grey" },
      { k: "_cost", l: "col.total", fmt: "money", num: true },
    ],
    fields: [
      { k: "batch_id", l: "col.batch", type: "select", opts: batchOpts, req: 1 },
      { k: "record_date", l: "f.date", type: "date", req: 1 },
      { k: "session", l: "f.session", placeholder: "f.sessionHint" },
      { k: "shed_number", l: "f.shed" },
      { k: "feed_type", l: "f.feedType" },
      { k: "feed_kg", l: "f.feedKg", type: "number", req: 1 },
      { k: "water_litre", l: "f.water", type: "number" },
      { k: "eggs_collected", l: "f.eggs", type: "number" },
      { k: "mortality", l: "f.mortality", type: "number" },
      { k: "remarks", l: "f.remarks", type: "textarea", full: 1 },
      { k: "__costHeader", l: "f.costGroup", type: "header" },
      { k: "feed_unit_price", l: "f.feedUnitPrice", type: "number" },
      { k: "feed_cost", l: "f.feedCost", type: "number" },
      { k: "medicine_cost", l: "f.medCost", type: "number" },
      { k: "vaccine_cost", l: "f.vacCost", type: "number" },
      { k: "labour_cost", l: "f.labourCost", type: "number" },
      { k: "electricity_cost", l: "f.elecCost", type: "number" },
      { k: "transport_cost", l: "f.transCost", type: "number" },
      { k: "others_cost", l: "f.otherCost", type: "number" },
    ],
    derive: r => ({ _batch: batchName(r.batch_id), _cost: rowTotalCost(r) }),
    autoSum: 1,
  },

  sales: {
    order: "sale_date", asc: false, search: ["buyer_name", "sale_type", "remarks"],
    cols: [
      { k: "sale_date", l: "col.date", fmt: "date" },
      { k: "_batch", l: "col.batch" },
      { k: "sale_type", l: "col.type", chip: v => v === "Bird" ? "green" : v === "Table Eggs" ? "blue" : "purple" },
      { k: "quantity", l: "col.qty", fmt: "int", num: true },
      { k: "weight_kg", l: "col.weight", fmt: "num", num: true },
      { k: "unit_price", l: "col.price", fmt: "money", num: true },
      { k: "_total", l: "col.total", fmt: "money", num: true },
      { k: "buyer_name", l: "col.buyer" },
    ],
    fields: [
      { k: "batch_id", l: "col.batch", type: "select", opts: batchOpts, req: 1 },
      { k: "sale_date", l: "f.date", type: "date", req: 1 },
      { k: "sale_type", l: "f.saleType", type: "select", opts: () => ["Bird", "Table Eggs", "Hatching Eggs"].map(x => ({ v: x, l: x })), req: 1 },
      { k: "quantity", l: "f.qty", type: "number", req: 1 },
      { k: "weight_kg", l: "f.weightKg", type: "number" },
      { k: "unit_price", l: "f.unitPrice", type: "number", req: 1 },
      { k: "buyer_name", l: "f.buyer" },
      { k: "remarks", l: "f.remarks", type: "textarea", full: 1 },
    ],
    derive: r => ({ _batch: batchName(r.batch_id), _total: saleTotal(r) }),
    total: r => saleTotal(r), totalLabel: "col.total",
  },

  weekly_weights: {
    order: "weight_date", asc: false, search: ["remarks"],
    cols: [
      { k: "weight_date", l: "col.date", fmt: "date" },
      { k: "_batch", l: "col.batch" },
      { k: "sample_count", l: "col.sample", fmt: "int", num: true },
      { k: "average_weight_kg", l: "col.avgWeight", fmt: "num", num: true },
      { k: "_target", l: "col.standard", fmt: "num", num: true },
      { k: "_gap", l: "col.gap", fmt: "pct", num: true },
    ],
    fields: [
      { k: "batch_id", l: "col.batch", type: "select", opts: batchOpts, req: 1 },
      { k: "weight_date", l: "f.date", type: "date", req: 1 },
      { k: "sample_count", l: "f.sample", type: "number", req: 1 },
      { k: "average_weight_kg", l: "f.avgWeight", type: "number", req: 1 },
      { k: "remarks", l: "f.remarks", type: "textarea", full: 1 },
    ],
    derive: r => {
      const b = INDEX.batches[r.batch_id];
      const age = b ? Math.round((new Date(r.weight_date) - new Date(b.start_date)) / 864e5) : 0;
      const target = broilerTarget(age);
      const actual = N(r.average_weight_kg);
      return { _batch: batchName(r.batch_id), _target: target, _gap: target ? ((actual - target) / target) * 100 : 0 };
    },
  },

  market_prices: {
    order: "price_date", asc: false, search: ["market_name", "breed", "production_category"],
    cols: [
      { k: "price_date", l: "col.date", fmt: "date" },
      { k: "price_type", l: "col.type", chip: v => v === "Egg" ? "blue" : "green" },
      { k: "production_category", l: "col.category" },
      { k: "breed", l: "col.breed" },
      { k: "unit", l: "col.unit" },
      { k: "price", l: "col.price", fmt: "money", num: true },
      { k: "market_name", l: "col.market" },
      { k: "_farmer", l: "col.enteredBy" },
    ],
    fields: [
      { k: "price_date", l: "f.date", type: "date", req: 1 },
      { k: "price_type", l: "f.priceType", type: "select", opts: () => [{ v: "Bird", l: "Bird" }, { v: "Egg", l: "Egg" }], req: 1 },
      { k: "production_category", l: "f.category", type: "select", opts: () => CATEGORIES.map(c => ({ v: c, l: c })), req: 1 },
      { k: "breed", l: "f.breed" },
      { k: "unit", l: "f.unit", type: "select", opts: () => [{ v: "kg", l: "kg" }, { v: "piece", l: "piece" }], req: 1 },
      { k: "price", l: "f.price", type: "number", req: 1 },
      { k: "market_name", l: "f.market", req: 1 },
      { k: "remarks", l: "f.remarks", type: "textarea", full: 1 },
    ],
    derive: r => ({ _farmer: farmerName(r.user_id) }),
  },

  profiles: {
    order: "created_at", asc: false, search: ["full_name", "farm_name", "mobile_number", "email", "role"],
    cols: [
      { k: "full_name", l: "col.name" },
      { k: "farm_name", l: "col.farmName" },
      { k: "mobile_number", l: "col.mobile" },
      { k: "role", l: "col.role", chip: v => v === "admin" ? "purple" : "grey" },
      { k: "_batches", l: "col.batchN", fmt: "int", num: true },
      { k: "_birds", l: "col.birdsN", fmt: "int", num: true },
      { k: "_revenue", l: "col.revenue", fmt: "money", num: true },
      { k: "created_at", l: "col.joined", fmt: "date" },
    ],
    fields: [
      { k: "full_name", l: "f.fullName", req: 1 },
      { k: "farm_name", l: "f.farmName" },
      { k: "mobile_number", l: "f.mobile" },
      { k: "role", l: "f.role", type: "select", opts: () => [{ v: "farmer", l: "farmer" }, { v: "admin", l: "admin" }], req: 1 },
      { k: "email", l: "f.email", full: 1 },
    ],
    derive: r => {
      const bs = STORE.batches.filter(b => b.user_id === r.id);
      const ids = new Set(bs.map(b => b.id));
      return {
        _batches: bs.length,
        _birds: bs.reduce((s, b) => s + N(b.initial_birds) + N(b.additional_birds), 0),
        _revenue: STORE.sales.filter(s => ids.has(s.batch_id)).reduce((s, x) => s + saleTotal(x), 0),
      };
    },
  },

  batch_members: {
    order: "batch_id", asc: false, search: ["member_email", "status"],
    cols: [
      { k: "_batch", l: "col.batch" },
      { k: "member_email", l: "col.member" },
      { k: "status", l: "col.status", chip: v => v === "accepted" ? "green" : v === "pending" ? "amber" : "red" },
      { k: "_perm", l: "col.permission" },
      { k: "_owner", l: "col.batchOwner" },
    ],
    fields: [
      { k: "batch_id", l: "col.batch", type: "select", opts: batchOpts, req: 1 },
      { k: "member_email", l: "f.memberEmail", req: 1 },
      { k: "status", l: "f.status", type: "select", opts: () => [{ v: "pending", l: "pending" }, { v: "accepted", l: "accepted" }, { v: "revoked", l: "revoked" }], req: 1 },
      { k: "can_edit_records", l: "f.canEditRecords", type: "select", opts: () => [{ v: "true", l: t("f.yes") }, { v: "false", l: t("f.no") }] },
      { k: "can_add_expenses", l: "f.canAddExpenses", type: "select", opts: () => [{ v: "true", l: t("f.yes") }, { v: "false", l: t("f.no") }] },
      { k: "can_edit_sales", l: "f.canEditSales", type: "select", opts: () => [{ v: "true", l: t("f.yes") }, { v: "false", l: t("f.no") }] },
    ],
    derive: r => {
      const p = [];
      if (r.can_edit_records) p.push("R/W");
      if (r.can_add_expenses) p.push("Cost");
      if (r.can_edit_sales) p.push("Sales");
      const b = INDEX.batches[r.batch_id];
      return { _batch: batchName(r.batch_id), _perm: p.length ? p.join(", ") : "View", _owner: b ? farmerName(b.user_id) : "—" };
    },
  },
};
const TABLE_OF = {
  overview: null, batches: "batches", daily: "daily_records", cost: null, sales: "sales",
  weights: "weekly_weights", prices: "market_prices", users: "profiles", members: "batch_members", settings: null,
};

/* =======================================================================
   Table page
   ======================================================================= */
function rowsFor(table) {
  const def = ENTITIES[table];
  return STORE[table].map(r => Object.assign({}, r, def.derive ? def.derive(r) : {}));
}
function filterRows(rows, def) {
  const q = UI.q.trim().toLowerCase();
  if (!q) return rows;
  const keys = def.cols.map(c => c.k).concat(def.search || []);
  return rows.filter(r => keys.some(k => String(r[k] ?? "").toLowerCase().includes(q)));
}
function sortRows(rows) {
  if (!UI.sort) return rows;
  const k = UI.sort, d = UI.dir;
  return rows.slice().sort((a, b) => {
    const nx = parseFloat(a[k]), ny = parseFloat(b[k]);
    if (!isNaN(nx) && !isNaN(ny) && String(a[k]).trim() !== "" && String(b[k]).trim() !== "") return (nx - ny) * d;
    return String(a[k] ?? "").localeCompare(String(b[k] ?? "")) * d;
  });
}
function cellHTML(row, col) {
  const v = row[col.k];
  let html;
  switch (col.fmt) {
    case "money": html = money(v); break;
    case "num": html = num1(v); break;
    case "int": html = KM(v); break;
    case "date": html = dshort(v); break;
    case "pct": {
      const n = N(v);
      return `<span class="chip ${n < -8 ? "red" : n > 5 ? "green" : "amber"}">${n > 0 ? "+" : ""}${n.toFixed(1)}%</span>`;
    }
    default: html = (v === null || v === undefined || v === "") ? "—" : esc(v);
  }
  if (col.chip) {
    const tone = typeof col.chip === "function" ? col.chip(v, row) : col.chip;
    return `<span class="chip ${tone}">${html}</span>`;
  }
  return html;
}

function entityPage(table) {
  const def = ENTITIES[table];
  let rows = sortRows(filterRows(rowsFor(table), def));
  const per = Math.max(5, N(CFG.PAGE_SIZE) || 12);
  const pages = Math.max(1, Math.ceil(rows.length / per));
  const p = clamp(UI.page, 1, pages);
  const slice = rows.slice((p - 1) * per, p * per);
  const totalFn = def.total ? rows.reduce((s, r) => s + def.total(r), 0) : null;

  $("#page").innerHTML = `
    <div class="card">
      <div class="toolbar">
        <input class="input" id="q" placeholder="${t("common.search")}" value="${esc(UI.q)}" />
        <span class="chip grey">${t("common.entries", { n: rows.length })}</span>
        ${totalFn !== null ? `<span class="chip green">${t("common.total")}: ${money(totalFn)}</span>` : ""}
        <div class="spacer"></div>
        <button class="btn btn-ghost btn-sm" id="xlsx-btn">⤓ ${t("common.export")}</button>
        <button class="btn btn-primary btn-sm" id="add-btn">${t("common.add", { label: t("add." + table) })}</button>
      </div>
      <div class="table-wrap">
        <table>
          <thead><tr>${def.cols.map(c => `<th data-k="${c.k}" class="${c.num ? "num" : ""}">${t(c.l)}${UI.sort === c.k ? (UI.dir > 0 ? " ↑" : " ↓") : ""}</th>`).join("")}<th class="num">${t("common.actions")}</th></tr></thead>
          <tbody>
            ${slice.length ? slice.map(r => `<tr>${def.cols.map(c => `<td class="${c.num ? "num" : ""}">${cellHTML(r, c)}</td>`).join("")}
              <td><div class="row-actions">
                <button class="btn btn-ghost btn-sm" data-edit="${esc(r.id)}">${t("common.edit")}</button>
                <button class="btn btn-ghost btn-sm" data-del="${esc(r.id)}">${t("common.delete")}</button>
              </div></td></tr>`).join("")
              : `<tr><td colspan="${def.cols.length + 1}"><div class="empty"><span class="big">∅</span>${t("common.noEntries")}</div></td></tr>`}
          </tbody>
        </table>
      </div>
      <div class="pager">
        <span class="muted small">${t("common.page", { a: p, b: pages })}</span>
        <button class="btn btn-ghost btn-sm" id="prev" ${p <= 1 ? "disabled" : ""}>${t("common.prev")}</button>
        <button class="btn btn-ghost btn-sm" id="next" ${p >= pages ? "disabled" : ""}>${t("common.next")}</button>
      </div>
    </div>`;

  const qEl = $("#q");
  qEl.oninput = e => {
    UI.q = e.target.value; UI.page = 1; entityPage(table);
    const el = $("#q"); el.focus(); el.setSelectionRange(el.value.length, el.value.length);
  };
  $("#add-btn").onclick = () => openModal(table, null);
  $("#xlsx-btn").onclick = () => exportTable(table);
  $("#prev").onclick = () => { if (p > 1) { UI.page = p - 1; entityPage(table); } };
  $("#next").onclick = () => { if (p < pages) { UI.page = p + 1; entityPage(table); } };
  $$("th[data-k]").forEach(th => th.onclick = () => {
    const k = th.dataset.k;
    if (UI.sort === k) UI.dir = -UI.dir; else { UI.sort = k; UI.dir = 1; }
    entityPage(table);
  });
  $$("[data-edit]").forEach(b => b.onclick = () => openModal(table, STORE[table].find(x => x.id === b.dataset.edit)));
  $$("[data-del]").forEach(b => b.onclick = async () => {
    if (!confirm(t("common.deleteConfirm"))) return;
    try {
      await DB.remove(table, b.dataset.del);
      await reloadStore(); entityPage(table); toast(t("common.deleted"));
    } catch (e) { toast(t("common.deleteFailed") + ": " + e.message, "err"); }
  });
}

/* =======================================================================
   Modal form
   ======================================================================= */
const Modal = {
  open(title, bodyHTML, onSave) {
    $("#modal-title").textContent = title;
    $("#modal-form").innerHTML = bodyHTML;
    $("#modal-root").hidden = false;
    $("#modal-form").onsubmit = async ev => {
      ev.preventDefault();
      const btn = $("#modal-save");
      btn.disabled = true; btn.textContent = t("common.saving");
      try {
        const data = {};
        $$("#modal-form [data-k]").forEach(el => {
          let v = el.value;
          if (el.dataset.type === "number") v = v === "" ? null : Number(v);
          if (el.dataset.type === "bool") v = v === "true";
          data[el.dataset.k] = v;
        });
        await onSave(data);
        Modal.close();
      } catch (e) {
        toast(t("common.saveFailed") + ": " + e.message, "err");
      } finally {
        btn.disabled = false; btn.textContent = t("common.save");
      }
    };
    setTimeout(() => { const f = $("#modal-form [data-k]"); if (f) f.focus(); }, 40);
  },
  close() { $("#modal-root").hidden = true; $("#modal-form").innerHTML = ""; },
};

function openModal(table, row) {
  const def = ENTITIES[table];
  const isEdit = !!row;
  const d = row || {};
  const body = def.fields.map(f => {
    if (f.type === "header") {
      return `<div class="full" style="margin-top:16px;padding-top:12px;border-top:1px dashed var(--line)">
        <strong class="small">${t(f.l)}</strong>
        ${def.autoSum ? `<p class="tiny muted" style="margin-top:4px">${t("f.costHint")}</p>` : ""}
      </div>`;
    }
    const val = d[f.k];
    if (f.type === "select") {
      const opts = typeof f.opts === "function" ? f.opts() : f.opts;
      return `<label class="field-label ${f.full ? "full" : ""}">${t(f.l)}</label>
        <select class="input ${f.full ? "full" : ""}" data-k="${f.k}" data-type="text" ${f.req ? "required" : ""}>
          <option value="">${t("common.select")}</option>
          ${opts.map(o => `<option value="${esc(o.v)}" ${String(val) === String(o.v) ? "selected" : ""}>${esc(o.l)}</option>`).join("")}
        </select>`;
    }
    if (f.type === "textarea") {
      return `<label class="field-label full">${t(f.l)}</label>
        <textarea class="input" data-k="${f.k}" data-type="text">${esc(val ?? "")}</textarea>`;
    }
    const type = f.type || "text";
    const ph = f.placeholder ? ` placeholder="${esc(t(f.placeholder))}"` : "";
    return `<label class="field-label ${f.full ? "full" : ""}">${t(f.l)}</label>
      <input class="input ${f.full ? "full" : ""}" type="${type}" data-k="${f.k}"
        data-type="${type === "number" ? "number" : "text"}"${ph}
        value="${esc(val ?? (type === "date" && !isEdit ? todayISO() : ""))}"
        ${f.req ? "required" : ""} ${type === "number" ? 'step="any" min="0"' : ""} />`;
  }).join("") + (DB.mode === "live" ? `<p class="full tiny muted" style="margin-top:12px">${t("common.liveNote")}</p>` : "");

  Modal.open(isEdit ? `${t("ent." + table)} · ${t("common.edit")}` : t("add." + table), body, async data => {
    if (DB.mode === "live") data.user_id = DB.userId;
    else if (!data.user_id) data.user_id = DB.userId || "u1";
    // keep total_cost consistent with the buckets the app writes
    if (table === "daily_records") {
      const sum = ["feed_cost", "medicine_cost", "vaccine_cost", "labour_cost", "electricity_cost", "transport_cost", "others_cost"]
        .reduce((s, k) => s + N(data[k]), 0);
      data.total_cost = sum;
      data.applied_cost = N(data.feed_cost) + N(data.medicine_cost);
    }
    if (isEdit) {
      const patch = Object.assign({}, data);
      if ("user_id" in patch && DB.mode === "live") delete patch.user_id;
      await DB.update(table, row.id, patch);
    } else {
      await DB.insert(table, data);
    }
    await reloadStore();
    renderPage();
    toast(isEdit ? t("common.updated") : t("common.saved"));
  });
}

/* =======================================================================
   Overview
   ======================================================================= */
function computeMetrics() {
  const live = id => {
    const b = INDEX.batches[id];
    return b ? N(b.initial_birds) + N(b.additional_birds) : 0;
  };
  const mortalityByBatch = {};
  STORE.daily_records.forEach(r => { mortalityByBatch[r.batch_id] = (mortalityByBatch[r.batch_id] || 0) + N(r.mortality); });

  const totalBirds = STORE.batches.reduce((s, b) => s + live(b.id), 0);
  const totalMortality = Object.values(mortalityByBatch).reduce((s, v) => s + v, 0);
  const revenue = STORE.sales.reduce((s, x) => s + saleTotal(x), 0);
  const ledger = costLedger();
  const expense = ledger.total;
  const feedKg = STORE.daily_records.reduce((s, x) => s + N(x.feed_kg), 0);
  const eggs = STORE.daily_records.reduce((s, x) => s + N(x.eggs_collected), 0);
  const gainKg = STORE.sales.filter(s => s.sale_type === "Bird" && N(s.weight_kg) > 0).reduce((s, x) => s + N(x.weight_kg), 0);
  const fcr = feedKg > 0 && gainKg > 0 ? feedKg / gainKg : 0;
  const mortalityRate = totalBirds > 0 ? (totalMortality / totalBirds) * 100 : 0;
  const today = todayISO();
  const todayCost = STORE.daily_records.filter(r => String(r.record_date).slice(0, 10) === today)
    .reduce((s, r) => s + rowTotalCost(r), 0) +
    STORE.expenses.filter(e => String(e.expense_date).slice(0, 10) === today).reduce((s, e) => s + N(e.amount), 0);
  const costPerBird = totalBirds > 0 ? expense / totalBirds : 0;
  const feedShare = expense > 0 ? (ledger.byCat.feed / expense) * 100 : 0;

  const monthly = {};
  STORE.sales.forEach(s => {
    const k = monthKey(s.sale_date); if (!k) return;
    monthly[k] = monthly[k] || { rev: 0, exp: 0 }; monthly[k].rev += saleTotal(s);
  });
  STORE.daily_records.forEach(r => {
    const k = monthKey(r.record_date); if (!k) return;
    monthly[k] = monthly[k] || { rev: 0, exp: 0 }; monthly[k].exp += rowTotalCost(r);
  });
  STORE.expenses.forEach(e => {
    const k = monthKey(e.expense_date); if (!k) return;
    monthly[k] = monthly[k] || { rev: 0, exp: 0 }; monthly[k].exp += N(e.amount);
  });
  return {
    totalBirds, totalMortality, revenue, expense, profit: revenue - expense,
    feedKg, eggs, fcr, mortalityRate, todayCost, costPerBird, feedShare, ledger,
    months: Object.keys(monthly).sort().slice(-6), monthly, mortalityByBatch,
  };
}

function bad(txt) { return `<strong>${txt}</strong>`; }

function pageOverview() {
  const m = computeMetrics();
  const top = STORE.batches.map(b => {
    const rev = STORE.sales.filter(s => s.batch_id === b.id).reduce((s, x) => s + saleTotal(x), 0);
    const exp = STORE.daily_records.filter(r => r.batch_id === b.id).reduce((s, r) => s + rowTotalCost(r), 0)
      + STORE.expenses.filter(e => e.batch_id === b.id).reduce((s, e) => s + N(e.amount), 0);
    return { b, rev, exp, net: rev - exp };
  }).sort((a, b) => b.net - a.net).slice(0, 6);
  const maxNet = Math.max(1, ...top.map(x => Math.abs(x.net)));

  const alerts = [];
  Object.entries(m.mortalityByBatch).forEach(([id, v]) => {
    const birds = INDEX.batches[id] ? N(INDEX.batches[id].initial_birds) + N(INDEX.batches[id].additional_birds) : 0;
    if (birds > 0 && v / birds > 0.05) {
      alerts.push({ tone: "red", title: t("ov.highMortality"), detail: t("ov.mortDetail", { batch: batchName(id), n: KM(v), pct: ((v / birds) * 100).toFixed(1) }) });
    }
  });
  STORE.weekly_weights.slice(-14).forEach(w => {
    const b = INDEX.batches[w.batch_id]; if (!b) return;
    const age = Math.round((new Date(w.weight_date) - new Date(b.start_date)) / 864e5);
    const target = broilerTarget(age);
    if (target > 0 && N(w.average_weight_kg) < target * 0.88) {
      alerts.push({ tone: "amber", title: t("ov.underweight"), detail: t("ov.weightDetail", { batch: b.name, w: num1(w.average_weight_kg), t: target }) });
    }
  });
  STORE.batch_members.filter(x => x.status === "pending").forEach(x => {
    alerts.push({ tone: "blue", title: t("ov.pendingInvite"), detail: `${x.member_email} — ${batchName(x.batch_id)}` });
  });
  if (!alerts.length) alerts.push({ tone: "green", title: t("ov.noAlerts"), detail: t("ov.allNormal") });

  const maxMonthly = Math.max(1, ...m.months.map(k => Math.max(m.monthly[k].rev, m.monthly[k].exp)));
  const recent = STORE.sales.slice().sort((a, b) => String(b.sale_date).localeCompare(String(a.sale_date))).slice(0, 6);
  const kpi = (label, value, note, tone) => `<div class="card kpi ${tone || ""}">
      <div class="k-label">${label}</div><div class="k-value">${value}</div><div class="k-note">${note || ""}</div></div>`;

  $("#page").innerHTML = `
    <div class="kpi-grid">
      ${kpi(t("kpi.batches"), KM(STORE.batches.length), t("kpi.farmers", { n: KM(STORE.profiles.length) }))}
      ${kpi(t("kpi.liveBirds"), KM(m.totalBirds), t("kpi.allBatches"), "alt")}
      ${kpi(t("kpi.revenue"), money(m.revenue), t("kpi.txns", { n: KM(STORE.sales.length) }), "good")}
      ${kpi(t("kpi.expense"), money(m.expense), t("kpi.expEntries", { n: KM(m.ledger.rows.length) }), "warn")}
      ${kpi(t("kpi.net"), money(m.profit), m.profit >= 0 ? t("kpi.inProfit") : t("kpi.inLoss"), m.profit >= 0 ? "good" : "bad")}
      ${kpi(t("kpi.mortality"), m.mortalityRate.toFixed(2) + "%", t("kpi.birdsN", { n: KM(m.totalMortality) }), m.mortalityRate > 5 ? "bad" : "")}
      ${kpi(t("kpi.costBird"), money(m.costPerBird), t("kpi.costBirdNote"))}
      ${kpi(t("kpi.today"), money(m.todayCost), t("kpi.todayNote"), m.todayCost > 0 ? "" : "warn")}
      ${kpi(t("kpi.feed"), KM(m.feedKg) + " kg", t("kpi.fromDaily"))}
      ${kpi(t("kpi.fcr"), m.fcr ? m.fcr.toFixed(2) : "—", t("kpi.fcrNote"))}
      ${kpi(t("kpi.feedShare"), m.expense ? m.feedShare.toFixed(0) + "%" : "—", t("kpi.feedShareNote"))}
      ${kpi(t("kpi.expense") + " · " + t("cost.dailySrc"), money(m.ledger.dailySum), t("cost.autoDeep"))}
    </div>

    <div class="split">
      <div class="card">
        <div class="card-head"><h3>${t("ov.monthly")}</h3><span class="chip grey">${t("ov.last6")}</span>
          <div class="spacer" style="flex:1"></div><button class="btn btn-ghost btn-sm" id="xlsx-all">⤓ ${t("xlsx.all")}</button></div>
        <div class="card-body">
          <div class="legend"><span><i class="dot" style="background:var(--brand)"></i>${t("ov.sales")}</span><span><i class="dot" style="background:var(--danger)"></i>${t("ov.cost")}</span></div>
          <div class="chart">
            ${m.months.length ? m.months.map(k => `
              <div class="bar-col">
                <div class="bar-pair">
                  <div class="bar rev" style="height:${Math.max(3, (m.monthly[k].rev / maxMonthly) * 150)}px" title="${t("ov.sales")} ${money(m.monthly[k].rev)}"></div>
                  <div class="bar exp" style="height:${Math.max(3, (m.monthly[k].exp / maxMonthly) * 150)}px" title="${t("ov.cost")} ${money(m.monthly[k].exp)}"></div>
                </div>
                <span class="bar-label">${k.slice(5)}/${k.slice(2, 4)}</span>
              </div>`).join("") : `<div class="empty">${t("ov.noData")}</div>`}
          </div>
        </div>
      </div>

      <div class="card">
        <div class="card-head"><h3>${t("ov.topBatches")}</h3></div>
        <div class="card-body rank">
          ${top.length ? top.map(x => `
            <div class="rank-row">
              <span>${esc(x.b.name)} <span class="muted tiny">· ${esc(farmerName(x.b.user_id))}</span></span>
              <strong style="color:${x.net >= 0 ? "var(--success)" : "var(--danger)"}">${money(x.net)}</strong>
              <div class="rank-track"><div class="rank-fill" style="width:${(Math.abs(x.net) / maxNet) * 100}%"></div></div>
            </div>`).join("") : `<div class="empty">${t("ov.noBatches")}</div>`}
        </div>
      </div>
    </div>

    <div class="split">
      <div class="card">
        <div class="card-head"><h3>${t("ov.recentSales")}</h3><div class="spacer" style="flex:1"></div>
          <button class="btn btn-ghost btn-sm" id="goto-sales">${t("ov.viewAll")}</button></div>
        <div class="table-wrap">
          <table><thead><tr><th>${t("col.date")}</th><th>${t("col.batch")}</th><th>${t("col.type")}</th><th class="num">${t("col.qty")}</th><th class="num">${t("col.total")}</th></tr></thead>
          <tbody>${recent.length ? recent.map(s => `<tr>
            <td>${dshort(s.sale_date)}</td><td>${esc(batchName(s.batch_id))}</td>
            <td><span class="chip ${s.sale_type === "Bird" ? "green" : "blue"}">${esc(s.sale_type)}</span></td>
            <td class="num">${KM(s.quantity)}</td><td class="num">${money(saleTotal(s))}</td></tr>`).join("")
            : `<tr><td colspan="5"><div class="empty">${t("ov.noSales")}</div></td></tr>`}</tbody></table>
        </div>
      </div>

      <div class="card">
        <div class="card-head"><h3>${t("ov.alerts")}</h3><span class="chip amber">${alerts.length}</span></div>
        <div class="card-body" style="display:grid;gap:10px">
          ${alerts.slice(0, 7).map(a => {
            const c = a.tone === "red" ? "danger" : a.tone === "amber" ? "warning" : a.tone === "green" ? "success" : "info";
            return `<div class="note" style="border-color:var(--${c});background:var(--${c}-soft)">
              ${bad(esc(a.title))}<br><span class="small">${esc(a.detail)}</span></div>`;
          }).join("")}
        </div>
      </div>
    </div>`;

  $("#goto-sales").onclick = () => go("sales");
  $("#xlsx-all").onclick = () => exportWorkbook();
}

/* =======================================================================
   Cost ledger page — the fix for "expenses shows zero"
   ======================================================================= */
function pageCost() {
  const L = costLedger();
  const src = UI.costSrc;
  const rows = L.rows.filter(r => src === "all" || r._src === src);
  const per = Math.max(5, N(CFG.PAGE_SIZE) || 12);
  const pages = Math.max(1, Math.ceil(rows.length / per));
  const p = clamp(UI.page, 1, pages);
  const slice = rows.slice((p - 1) * per, p * per);
  const shownTotal = rows.reduce((s, r) => s + r.total, 0);

  const cats = COST_BUCKETS.map(b => ({
    key: b.key, label: t("col." + ({ feed: "feedCost", medicine: "medCost", vaccine: "vacCost", labour: "labourCost", electricity: "elecCost", transport: "transCost", other: "otherCost" }[b.key])),
    value: L.byCat[b.key],
  })).filter(c => c.value > 0).sort((a, b) => b.value - a.value);
  const catMax = Math.max(1, ...cats.map(c => c.value));

  const byBatch = {};
  L.rows.forEach(r => { byBatch[r.batch_id] = (byBatch[r.batch_id] || 0) + r.total; });
  const batchRank = Object.entries(byBatch).map(([id, v]) => ({ id, v })).sort((a, b) => b.v - a.v).slice(0, 6);
  const bMax = Math.max(1, ...batchRank.map(x => x.v));

  $("#page").innerHTML = `
    <div class="kpi-grid">
      <div class="card kpi warn"><div class="k-label">${t("cost.totalCost")}</div><div class="k-value">${money(L.total)}</div><div class="k-note">${t("cost.rows", { n: KM(L.rows.length) })}</div></div>
      <div class="card kpi"><div class="k-label">${t("cost.dailySrc")}</div><div class="k-value">${money(L.dailySum)}</div><div class="k-note">daily_records.total_cost</div></div>
      <div class="card kpi"><div class="k-label">${t("cost.manualSrc")}</div><div class="k-value">${money(L.manualSum)}</div><div class="k-note">expenses.amount</div></div>
      <div class="card kpi alt"><div class="k-label">${t("kpi.feedShare")}</div><div class="k-value">${L.total ? ((L.byCat.feed / L.total) * 100).toFixed(0) + "%" : "—"}</div><div class="k-note">${t("kpi.feedShareNote")}</div></div>
    </div>

    ${!SCHEMA.costColumns ? `<div class="card"><div class="card-body"><div class="note" style="border-color:var(--warning);background:var(--warning-soft)">
      <strong>${t("cost.empty")}</strong></div></div></div>` : ""}

    <div class="split">
      <div class="card">
        <div class="card-head"><h3>${t("cost.byCategory")}</h3></div>
        <div class="card-body rank">
          ${cats.length ? cats.map(c => `
            <div class="rank-row">
              <span>${esc(c.label)}</span><strong>${money(c.value)}</strong>
              <div class="rank-track"><div class="rank-fill" style="width:${(c.value / catMax) * 100}%"></div></div>
            </div>`).join("") : `<div class="empty">${t("ov.noData")}</div>`}
        </div>
      </div>
      <div class="card">
        <div class="card-head"><h3>${t("cost.byBatch")}</h3></div>
        <div class="card-body rank">
          ${batchRank.length ? batchRank.map(x => `
            <div class="rank-row">
              <span>${esc(batchName(x.id))}</span><strong>${money(x.v)}</strong>
              <div class="rank-track"><div class="rank-fill" style="width:${(x.v / bMax) * 100}%;background:var(--warning)"></div></div>
            </div>`).join("") : `<div class="empty">${t("ov.noData")}</div>`}
        </div>
      </div>
    </div>

    <div class="card">
      <div class="toolbar">
        <input class="input" id="cost-q" placeholder="${t("common.search")}" value="${esc(UI.q)}" />
        <span class="chip grey">${t("common.entries", { n: rows.length })}</span>
        <span class="chip green">${t("common.total")}: ${money(shownTotal)}</span>
        <div class="spacer"></div>
        <select class="input" id="cost-src" style="max-width:180px">
          <option value="all" ${src === "all" ? "selected" : ""}>${t("cost.all")}</option>
          <option value="daily" ${src === "daily" ? "selected" : ""}>${t("cost.dailySrc")}</option>
          <option value="manual" ${src === "manual" ? "selected" : ""}>${t("cost.manualSrc")}</option>
        </select>
        <button class="btn btn-ghost btn-sm" id="cost-xlsx">⤓ ${t("common.export")}</button>
      </div>
      <div class="table-wrap">
        <table>
          <thead><tr>
            <th>${t("col.date")}</th><th>${t("col.batch")}</th><th>${t("col.source")}</th><th>${t("col.session")}</th>
            <th class="num">${t("col.feedCost")}</th><th class="num">${t("col.medCost")}</th><th class="num">${t("col.vacCost")}</th>
            <th class="num">${t("col.labourCost")}</th><th class="num">${t("col.elecCost")}</th><th class="num">${t("col.transCost")}</th>
            <th class="num">${t("col.otherCost")}</th><th class="num">${t("col.total")}</th>
          </tr></thead>
          <tbody>
            ${slice.length ? slice.map(r => `<tr>
              <td>${dshort(r.date)}</td>
              <td>${esc(batchName(r.batch_id))}</td>
              <td><span class="chip ${r._src === "manual" ? "amber" : "green"}">${r._src === "manual" ? t("cost.fromManual") : t("cost.dailySrc")}</span></td>
              <td>${esc(r.session || "—")}</td>
              <td class="num">${r.buckets.feed ? money(r.buckets.feed) : "—"}</td>
              <td class="num">${r.buckets.medicine ? money(r.buckets.medicine) : "—"}</td>
              <td class="num">${r.buckets.vaccine ? money(r.buckets.vaccine) : "—"}</td>
              <td class="num">${r.buckets.labour ? money(r.buckets.labour) : "—"}</td>
              <td class="num">${r.buckets.electricity ? money(r.buckets.electricity) : "—"}</td>
              <td class="num">${r.buckets.transport ? money(r.buckets.transport) : "—"}</td>
              <td class="num">${r.buckets.other ? money(r.buckets.other) : "—"}</td>
              <td class="num"><strong>${money(r.total)}</strong></td>
            </tr>`).join("")
            : `<tr><td colspan="12"><div class="empty"><span class="big">৳</span>${t("cost.empty")}</div></td></tr>`}
          </tbody>
        </table>
      </div>
      <div class="pager">
        <span class="muted small">${t("common.page", { a: p, b: pages })}</span>
        <button class="btn btn-ghost btn-sm" id="cost-prev" ${p <= 1 ? "disabled" : ""}>${t("common.prev")}</button>
        <button class="btn btn-ghost btn-sm" id="cost-next" ${p >= pages ? "disabled" : ""}>${t("common.next")}</button>
      </div>
      <div class="card-body" style="border-top:1px solid var(--line)">
        <p class="tiny muted">${t("cost.explain")}</p>
        ${L.manualSum > 0 ? `<p class="tiny muted" style="margin-top:6px">${t("cost.manualMerged")}</p>` : ""}
      </div>
    </div>`;

  $("#cost-q").oninput = e => { UI.q = e.target.value; UI.page = 1; pageCost(); const el = $("#cost-q"); el.focus(); el.setSelectionRange(el.value.length, el.value.length); };
  $("#cost-src").onchange = e => { UI.costSrc = e.target.value; UI.page = 1; pageCost(); };
  $("#cost-prev").onclick = () => { if (p > 1) { UI.page = p - 1; pageCost(); } };
  $("#cost-next").onclick = () => { if (p < pages) { UI.page = p + 1; pageCost(); } };
  $("#cost-xlsx").onclick = () => exportCostLedger();
}

/* =======================================================================
   Settings
   ======================================================================= */
const COST_SQL = `-- Rately Farms — cost columns on daily_records
-- The Flutter app (lib/daily_record_screen.dart) probes
--   .select('total_cost, session')
-- If that probe fails it silently stops writing costs. Run this once.

alter table public.daily_records add column if not exists session text;
alter table public.daily_records add column if not exists feed_unit_price numeric(12,2) default 0;
alter table public.daily_records add column if not exists feed_cost numeric(12,2) default 0;
alter table public.daily_records add column if not exists medicine_qty numeric(12,2) default 0;
alter table public.daily_records add column if not exists medicine_unit_price numeric(12,2) default 0;
alter table public.daily_records add column if not exists medicine_cost numeric(12,2) default 0;
alter table public.daily_records add column if not exists vaccine_qty numeric(12,2) default 0;
alter table public.daily_records add column if not exists vaccine_unit_price numeric(12,2) default 0;
alter table public.daily_records add column if not exists vaccine_cost numeric(12,2) default 0;
alter table public.daily_records add column if not exists others_cost numeric(12,2) default 0;
alter table public.daily_records add column if not exists labour_cost numeric(12,2) default 0;
alter table public.daily_records add column if not exists electricity_cost numeric(12,2) default 0;
alter table public.daily_records add column if not exists transport_cost numeric(12,2) default 0;
alter table public.daily_records add column if not exists applied_cost numeric(12,2) default 0;
alter table public.daily_records add column if not exists other_expense_cost numeric(12,2) default 0;
alter table public.daily_records add column if not exists total_cost numeric(12,2) default 0;
alter table public.daily_records add column if not exists sample_size integer default 0;
alter table public.daily_records add column if not exists avg_weight_kg numeric(12,3) default 0;
alter table public.daily_records add column if not exists market_price_per_kg numeric(12,2) default 0;
alter table public.daily_records add column if not exists egg_price_per_piece numeric(12,2) default 0;
alter table public.daily_records add column if not exists eggs_good integer default 0;
alter table public.daily_records add column if not exists eggs_damaged integer default 0;
alter table public.daily_records add column if not exists updated_at timestamptz default now();

create index if not exists daily_records_cost_idx on public.daily_records(batch_id, record_date);`;

const ROLE_SQL = `alter table public.profiles add column if not exists role text not null default 'farmer';
alter table public.profiles add column if not exists email text;

update public.profiles set role = 'admin' where id = auth.uid();

create or replace function public.is_admin() returns boolean
language sql stable security definer set search_path = public as $$
  select exists(select 1 from public.profiles p where p.id = auth.uid() and p.role = 'admin');
$$;

create policy admin_read_batches  on public.batches        for select using (public.is_admin());
create policy admin_read_daily    on public.daily_records  for select using (public.is_admin());
create policy admin_read_expenses on public.expenses       for select using (public.is_admin());
create policy admin_read_sales    on public.sales          for select using (public.is_admin());
create policy admin_read_weights  on public.weekly_weights for select using (public.is_admin());
create policy admin_read_prices   on public.market_prices  for select using (public.is_admin());
create policy admin_read_profiles on public.profiles       for select using (public.is_admin());`;

function pageSettings() {
  const s = DB.session || {};
  $("#page").innerHTML = `
    <div class="split">
      <div class="card">
        <div class="card-head"><h3>${t("set.connection")}</h3>
          <span class="chip ${DB.mode === "live" ? "green" : "amber"}">${DB.mode === "live" ? t("set.live") : t("set.demo")}</span></div>
        <div class="card-body info-list">
          <div><strong>${t("set.mode")}:</strong> <code>${DB.mode}</code></div>
          <div><strong>${t("set.url")}:</strong> <code>${esc((CFG.SUPABASE_URL || "—").replace(/(https:\/\/[^.]{0,6}).*/, "$1…"))}</code></div>
          <div><strong>${t("set.login")}:</strong> <code>${esc((s.user && s.user.email) || "—")}</code></div>
          <div><strong>${t("set.roleCheck")}:</strong> <code>profiles.role = 'admin'</code> / <code>ADMIN_EMAILS</code></div>
          <div><strong>${t("set.tables")}:</strong> ${TABLES.join(", ")}</div>
          <div><strong>Cost columns:</strong> <code>${SCHEMA.costColumns ? "detected ✓" : "not found ✕"}</code></div>
        </div>
      </div>
      <div class="card">
        <div class="card-head"><h3>${t("set.golive")}</h3></div>
        <div class="card-body info-list small">
          <div><strong>1.</strong> ${t("set.step1")}</div>
          <div><strong>2.</strong> ${t("set.step2")}</div>
          <div><strong>3.</strong> ${t("set.step3")}</div>
          <div class="note">${t("set.note")}</div>
        </div>
      </div>
    </div>

    <div class="card">
      <div class="card-head"><h3>${t("set.sqlTitle")}</h3><button class="btn btn-ghost btn-sm" data-copy="cost-sql">${t("set.copy")}</button></div>
      <div class="card-body"><pre id="cost-sql" class="sql">${esc(COST_SQL)}</pre></div>
    </div>

    <div class="card">
      <div class="card-head"><h3>${t("set.sqlRole")}</h3><button class="btn btn-ghost btn-sm" data-copy="role-sql">${t("set.copy")}</button></div>
      <div class="card-body"><pre id="role-sql" class="sql">${esc(ROLE_SQL)}</pre></div>
    </div>

    <div class="card">
      <div class="card-head"><h3>${t("set.excel")}</h3></div>
      <div class="card-body" style="display:flex;gap:12px;flex-wrap:wrap;align-items:center">
        <button class="btn btn-primary btn-sm" id="xlsx-full">⤓ ${t("xlsx.all")}</button>
        <button class="btn btn-ghost btn-sm" id="xlsx-cost">⤓ ${t("xlsx.costs")}</button>
        <span class="muted small">${t("set.excelHint")}</span>
      </div>
    </div>

    <div class="card">
      <div class="card-head"><h3>${t("set.danger")}</h3></div>
      <div class="card-body" style="display:flex;gap:12px;flex-wrap:wrap;align-items:center">
        <button class="btn btn-ghost btn-sm" id="reseed">${t("set.reseed")}</button>
        <span class="muted small">${t("set.reseedHint")}</span>
      </div>
    </div>`;

  $$("[data-copy]").forEach(b => b.onclick = async () => {
    const src = $("#" + b.dataset.copy);
    try { await navigator.clipboard.writeText(src.textContent); toast(t("set.copied")); }
    catch { toast(t("set.copyFail"), "err"); }
  });
  $("#xlsx-full").onclick = () => exportWorkbook();
  $("#xlsx-cost").onclick = () => exportCostLedger();
  $("#reseed").onclick = () => {
    if (!confirm(t("set.reseedConfirm"))) return;
    Demo.reset(); DEMO = Demo.load(); STORE = Object.assign(EMPTY_STORE(), DEMO); rebuildIndex();
    toast(t("set.reseeded")); renderPage();
  };
}

/* =======================================================================
   Excel export (SheetJS from CDN, lazy-loaded)
   ======================================================================= */
const XLSX_CDN = "https://cdn.sheetjs.com/xlsx-0.20.3/package/dist/xlsx.full.min.js";

function loadXLSX() {
  if (window.XLSX) return Promise.resolve(window.XLSX);
  if (loadXLSX._p) return loadXLSX._p;
  loadXLSX._p = new Promise((resolve, reject) => {
    const s = document.createElement("script");
    s.src = XLSX_CDN;
    s.async = true;
    s.onload = () => window.XLSX ? resolve(window.XLSX) : reject(new Error("SheetJS missing"));
    s.onerror = () => reject(new Error("CDN blocked"));
    document.head.appendChild(s);
    setTimeout(() => reject(new Error("timeout")), 12000);
  });
  return loadXLSX._p;
}

const stamp = () => new Date().toISOString().slice(0, 10);
const SHEET_NAME = {
  batches: "xlsx.sheet.batches", daily_records: "xlsx.sheet.daily", sales: "xlsx.sheet.sales",
  weekly_weights: "xlsx.sheet.weights", market_prices: "xlsx.sheet.prices",
  profiles: "xlsx.sheet.profiles", batch_members: "xlsx.sheet.members",
};

function sheetFromRows(headers, rows) {
  const aoa = [headers.map(h => t(h))].concat(rows.map(r => headers.map(h => {
    const v = r[h];
    if (typeof v === "boolean") return v ? "yes" : "no";
    if (v === null || v === undefined) return "";
    return v;
  })));
  return XLSX.utils.aoa_to_sheet(aoa);
}

function autoWidth(ws) {
  const ref = XLSX.utils.decode_range(ws["!ref"] || "A1");
  const w = [];
  for (let c = ref.s.c; c <= ref.e.c; c++) {
    let max = 8;
    for (let r = ref.s.r; r <= ref.e.r; r++) {
      const cell = ws[XLSX.utils.encode_cell({ r, c })];
      if (cell && cell.v != null) max = Math.max(max, String(cell.v).length + 2);
    }
    w.push({ wch: Math.min(max, 34) });
  }
  ws["!cols"] = w;
}

/* one table ------------------------------------------------ */
async function exportTable(table) {
  toast(t("common.exporting"));
  try {
    await loadXLSX();
    const def = ENTITIES[table];
    const rows = rowsFor(table);
    const keys = def.cols.map(c => c.k).filter(k => !k.startsWith("_") || k === "_cost");
    const mapped = rows.map(r => {
      const o = {};
      def.cols.forEach(c => {
        const label = t(c.l);
        let v = r[c.k];
        if (c.fmt === "date") v = v ? String(v).slice(0, 10) : "";
        o[label] = v === undefined || v === null ? "" : v;
      });
      return o;
    });
    const headers = def.cols.map(c => t(c.l));
    const ws = sheetFromRows(headers, mapped);
    autoWidth(ws);
    const wb = XLSX.utils.book_new();
    XLSX.utils.book_append_sheet(wb, ws, t(SHEET_NAME[table] || entLabel(table)));
    XLSX.writeFile(wb, `rately-${table}-${stamp()}.xlsx`);
    toast(t("common.export"));
  } catch (e) {
    toast(t("xlsx.failed") + ": " + e.message, "err");
  }
}
const entLabel = table => t("ent." + table);

/* cost ledger ---------------------------------------------- */
async function exportCostLedger() {
  toast(t("common.exporting"));
  try {
    await loadXLSX();
    const L = costLedger();
    const headers = [t("col.date"), t("col.batch"), t("col.source"), t("col.session"), t("col.farmer"),
      t("col.feedCost"), t("col.medCost"), t("col.vacCost"), t("col.labourCost"),
      t("col.elecCost"), t("col.transCost"), t("col.otherCost"), t("col.total"), t("col.remarks")];
    const rows = L.rows.map(r => ({
      [headers[0]]: r.date ? String(r.date).slice(0, 10) : "",
      [headers[1]]: batchName(r.batch_id),
      [headers[2]]: r._src === "manual" ? t("cost.manualSrc") : t("cost.dailySrc"),
      [headers[3]]: r.session || "",
      [headers[4]]: farmerName((INDEX.batches[r.batch_id] || {}).user_id),
      [headers[5]]: r.buckets.feed, [headers[6]]: r.buckets.medicine, [headers[7]]: r.buckets.vaccine,
      [headers[8]]: r.buckets.labour, [headers[9]]: r.buckets.electricity,
      [headers[10]]: r.buckets.transport, [headers[11]]: r.buckets.other,
      [headers[12]]: r.total, [headers[13]]: r.note || "",
    }));
    const ws = sheetFromRows(headers, rows);
    autoWidth(ws);
    const wb = XLSX.utils.book_new();
    XLSX.utils.book_append_sheet(wb, ws, t("xlsx.costs"));
    XLSX.writeFile(wb, `rately-cost-ledger-${stamp()}.xlsx`);
    toast(t("common.export"));
  } catch (e) {
    toast(t("xlsx.failed") + ": " + e.message, "err");
  }
}

/* full workbook -------------------------------------------- */
async function exportWorkbook() {
  toast(t("common.exporting"));
  try {
    await loadXLSX();
    const m = computeMetrics();
    const L = m.ledger;
    const wb = XLSX.utils.book_new();

    /* summary */
    const sHeaders = [t("xlsx.metric"), t("xlsx.value")];
    const sRows = [
      [t("kpi.batches"), STORE.batches.length],
      [t("kpi.farmers", { n: "" }).replace("{n}", "").trim() || t("nav.users"), STORE.profiles.length],
      [t("kpi.liveBirds"), m.totalBirds],
      [t("kpi.revenue"), m.revenue],
      [t("kpi.expense"), m.expense],
      [t("kpi.net"), m.profit],
      [t("kpi.mortality"), +m.mortalityRate.toFixed(2)],
      [t("kpi.feed"), +m.feedKg.toFixed(2)],
      [t("kpi.costBird"), +m.costPerBird.toFixed(2)],
      [t("kpi.today"), m.todayCost],
      [t("kpi.fcr"), m.fcr ? +m.fcr.toFixed(2) : 0],
      [t("col.eggs") + " total", m.eggs],
      [t("cost.dailySrc") + " — daily_records.total_cost", L.dailySum],
      [t("cost.manualSrc") + " — expenses.amount", L.manualSum],
      [t("cost.totalCost"), L.total],
    ];
    const sws = XLSX.utils.aoa_to_sheet([sHeaders].concat(sRows));
    sws["!cols"] = [{ wch: 42 }, { wch: 20 }];
    XLSX.utils.book_append_sheet(wb, sws, t("xlsx.summary"));

    /* cost ledger */
    const cHeaders = [t("col.date"), t("col.batch"), t("col.source"), t("col.session"), t("col.farmer"),
      t("col.feedCost"), t("col.medCost"), t("col.vacCost"), t("col.labourCost"),
      t("col.elecCost"), t("col.transCost"), t("col.otherCost"), t("col.total")];
    const cRows = L.rows.map(r => ({
      [cHeaders[0]]: r.date ? String(r.date).slice(0, 10) : "",
      [cHeaders[1]]: batchName(r.batch_id),
      [cHeaders[2]]: r._src === "manual" ? t("cost.manualSrc") : t("cost.dailySrc"),
      [cHeaders[3]]: r.session || "",
      [cHeaders[4]]: farmerName((INDEX.batches[r.batch_id] || {}).user_id),
      [cHeaders[5]]: r.buckets.feed, [cHeaders[6]]: r.buckets.medicine, [cHeaders[7]]: r.buckets.vaccine,
      [cHeaders[8]]: r.buckets.labour, [cHeaders[9]]: r.buckets.electricity,
      [cHeaders[10]]: r.buckets.transport, [cHeaders[11]]: r.buckets.other, [cHeaders[12]]: r.total,
    }));
    const cws = sheetFromRows(cHeaders, cRows);
    autoWidth(cws);
    XLSX.utils.book_append_sheet(wb, cws, t("xlsx.costs"));

    /* every entity */
    ["batches", "daily_records", "sales", "weekly_weights", "market_prices", "profiles", "batch_members"].forEach(tbl => {
      const def = ENTITIES[tbl];
      const rows = rowsFor(tbl).map(r => {
        const o = {};
        def.cols.forEach(c => {
          let v = r[c.k];
          if (c.fmt === "date") v = v ? String(v).slice(0, 10) : "";
          o[t(c.l)] = v === undefined || v === null ? "" : v;
        });
        return o;
      });
      const ws = sheetFromRows(def.cols.map(c => t(c.l)), rows);
      autoWidth(ws);
      XLSX.utils.book_append_sheet(wb, ws, t(SHEET_NAME[tbl]).slice(0, 31));
    });

    XLSX.writeFile(wb, `rately-farms-${stamp()}.xlsx`);
    toast(t("common.export"));
  } catch (e) {
    toast(t("xlsx.failed") + ": " + e.message, "err");
  }
}

/* =======================================================================
   Bootstrap
   ======================================================================= */
function showOnly(id) {
  ["login-view", "denied-view", "app-shell"].forEach(v => { $("#" + v).hidden = (v !== id); });
}

function applyChrome() {
  document.documentElement.lang = LANG;
  $("#brand-name").textContent = t("app.name");
  $("#brand-sub").textContent = t("app.sub");
  $("#login-title").textContent = t("login.title");
  $("#lbl-email").textContent = t("login.email");
  $("#lbl-password").textContent = t("login.password");
  $("#login-submit").textContent = t("login.btn");
  $("#login-mode").textContent = DB.mode === "demo" ? t("login.demo") : t("login.live");
  $("#denied-title").textContent = t("denied.title");
  $("#denied-hint").textContent = t("denied.hint");
  $("#logout-btn").textContent = t("common.logout");
  $("#denied-logout").textContent = t("common.logout");
  $("#menu-btn").setAttribute("aria-label", t("common.menu"));
  $("#refresh-btn").title = t("common.refresh");
  $("#theme-btn").title = t("common.theme");
  $("#modal-save").textContent = t("common.save");
  const cancelBtn = $("#modal-root .modal-foot .btn-ghost");
  if (cancelBtn) cancelBtn.textContent = t("common.cancel");
  $("#demo-badge").textContent = t("set.demo");
  const lb = $("#lang-btn"); if (lb) lb.textContent = LANG === "en" ? "বাংলা" : "EN";
}

async function enterApp() {
  showOnly("app-shell");
  const s = DB.session || {};
  $("#user-mail").textContent = (s.user && s.user.email) || "admin";
  $("#user-avatar").textContent = ((s.user && s.user.email) || "A").slice(0, 1).toUpperCase();
  $("#demo-badge").hidden = DB.mode !== "demo";
  $("#page").innerHTML = `<div class="card"><div class="empty">${t("common.loading")}</div></div>`;
  await reloadStore();
  const hash = (location.hash || "").replace(/^#\//, "");
  ROUTE = PAGES.some(p => p.id === hash) ? hash : "overview";
  renderShellActive(); renderPage();
}

async function boot() {
  if (DB.mode === "demo") { DEMO = Demo.load(); STORE = Object.assign(EMPTY_STORE(), DEMO); rebuildIndex(); }
  applyChrome();
  const s = Session.get();
  if (s && (s.access_token || s.mode === "demo")) {
    if (DB.mode === "demo") { await enterApp(); return; }
    const chk = await checkAdmin(s);
    if (chk.ok) { await enterApp(); return; }
    showOnly("denied-view");
    $("#denied-text").innerHTML = chk.msg || t("denied.hint");
    return;
  }
  showOnly("login-view");
}

/* events */
$("#login-form").addEventListener("submit", async ev => {
  ev.preventDefault();
  const email = $("#login-email").value.trim();
  const pass = $("#login-password").value;
  const err = $("#login-error"), btn = $("#login-submit");
  err.hidden = true; btn.disabled = true; btn.textContent = t("common.saving");
  try {
    const s = await DB.signIn(email, pass);
    if (DB.mode === "demo") {
      DEMO = Demo.load(); STORE = Object.assign(EMPTY_STORE(), DEMO); rebuildIndex(); await enterApp();
    } else {
      const chk = await checkAdmin(s);
      if (!chk.ok) { showOnly("denied-view"); $("#denied-text").innerHTML = chk.msg || t("denied.hint"); return; }
      await enterApp();
    }
    toast(t("common.welcome"));
  } catch (e) {
    err.textContent = e.message; err.hidden = false;
  } finally {
    btn.disabled = false; btn.textContent = t("login.btn");
  }
});

$("#logout-btn").onclick = $("#denied-logout").onclick = async () => {
  await DB.signOut(); showOnly("login-view"); $("#login-password").value = "";
};
$("#refresh-btn").onclick = async () => { await reloadStore(); renderPage(); toast(t("common.refresh")); };
$("#theme-btn").onclick = () => {
  const next = document.documentElement.getAttribute("data-theme") === "dark" ? "light" : "dark";
  document.documentElement.setAttribute("data-theme", next);
  try { localStorage.setItem("rately_admin_theme", next); } catch (_) {}
};
$("#lang-btn").onclick = () => { setLang(LANG === "en" ? "bn" : "en"); applyChrome(); };
$("#menu-btn").onclick = () => { $("#sidebar").classList.add("open"); $("#scrim").hidden = false; };
$("#scrim").onclick = () => { $("#sidebar").classList.remove("open"); $("#scrim").hidden = true; };
$$("[data-close]").forEach(el => el.addEventListener("click", () => Modal.close()));
document.addEventListener("keydown", e => { if (e.key === "Escape" && !$("#modal-root").hidden) Modal.close(); });

try {
  const th = localStorage.getItem("rately_admin_theme");
  if (th) document.documentElement.setAttribute("data-theme", th);
} catch (_) {}

window.addEventListener("hashchange", () => {
  if ($("#app-shell").hidden) return;
  const id = (location.hash || "").replace(/^#\//, "");
  if (PAGES.some(p => p.id === id) && id !== ROUTE) go(id);
});

boot();
})();
