/* =========================================================================
   Rately Farms — Admin Console
   Stack: static HTML/CSS/JS, no build step. Talks to the SAME Supabase
   project the Flutter app uses (lib/supabase_config.dart) through the
   REST/Auth API with the anon key + the logged-in admin's JWT.
   Tables match supabase_schema.sql + lib/models.dart + lib/batch_sharing.dart
   ========================================================================= */
(() => {
"use strict";

/* ------------------------------------------------------------------ utils */
const $  = (s, r = document) => r.querySelector(s);
const $$ = (s, r = document) => Array.from(r.querySelectorAll(s));
const CFG = Object.assign({
  SUPABASE_URL: "", SUPABASE_ANON_KEY: "", MODE: "auto", PAGE_SIZE: 12,
  ADMIN_EMAILS: [],
}, window.RATELY_ADMIN_CONFIG || {});

const KM = v => (Number(v) || 0).toLocaleString("en-IN", { maximumFractionDigits: 0 });
const money = v => "৳" + (Number(v) || 0).toLocaleString("en-IN", { maximumFractionDigits: 0 });
const num1 = v => (Number(v) || 0).toLocaleString("en-IN", { maximumFractionDigits: 2 });
const esc = s => String(s ?? "").replace(/[&<>"']/g, c => ({ "&": "&amp;", "<": "&lt;", ">": "&gt;", '"': "&quot;", "'": "&#39;" }[c]));
const todayISO = () => new Date().toISOString().slice(0, 10);
const dshort = d => {
  if (!d) return "—";
  const dt = new Date(d);
  if (isNaN(dt)) return String(d);
  return dt.toLocaleDateString("en-GB", { day: "2-digit", month: "short", year: "2-digit" });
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
  toast._t = setTimeout(() => { el.hidden = true; }, 3200);
}

/* ------------------------------------------------------------- demo seed */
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
        id: bId, user_id: "u" + (fi + 1), name: `ব্যাচ-${String(bid).padStart(2, "0")}`,
        production_type: isEgg ? "Egg Production" : "Bird Production",
        production_category: isEgg ? "Layer" : CATEGORIES[rnd(0, 1)],
        breed: isEgg ? "Lohmann Brown" : BREEDS[rnd(0, 2)],
        start_date: sd.toISOString().slice(0, 10), initial_birds: birds,
        additional_birds: rnd(0, 4) === 0 ? rnd(1, 3) * 100 : 0,
        start_age_days: 0, opening_feed_kg: 0, opening_cost: 0,
      });
      const days = clamp(Math.round((Date.now() - sd.getTime()) / 864e5), 7, 90);
      let mort = 0;
      for (let d = 0; d < days; d += 1) {
        const dd = new Date(sd.getTime() + d * 864e5);
        const m = Math.random() > .82 ? rnd(1, 6) : 0;
        mort += m;
        daily.push({
          id: uid(), user_id: "u" + (fi + 1), batch_id: bId,
          record_date: dd.toISOString().slice(0, 10), shed_number: "শেড-" + rnd(1, 3),
          feed_type: isEgg ? "Layer Mash" : "Broiler Starter",
          feed_kg: +(Math.max(0, birds - mort) * (isEgg ? .11 : .09) + Math.random()).toFixed(2),
          water_litre: +(Math.max(0, birds - mort) * (isEgg ? .23 : .19)).toFixed(2),
          eggs_collected: isEgg && d > 18 ? Math.round((birds - mort) * .78) : 0,
          mortality: m, remarks: m > 3 ? "হঠাৎ মড়ক" : "",
        });
      }
      const cyc = Math.round((Date.now() - sd.getTime()) / 864e5);
      for (let e = 0; e < rnd(4, 9); e++) {
        const dd = new Date(sd.getTime() + rnd(0, Math.max(1, cyc)) * 864e5);
        const type = ["Feed", "Medicine", "Labour", "Chick", "Transport", "Utility"][rnd(0, 5)];
        const amt = type === "Chick" ? rnd(15, 40) * (birds / 10) : rnd(8, 45) * 100;
        expenses.push({
          id: uid(), user_id: "u" + (fi + 1), batch_id: bId,
          expense_date: dd.toISOString().slice(0, 10), expense_type: type,
          description: SHOPS[rnd(0, 4)], amount: amt, remarks: "",
        });
      }
      for (let s = 0; s < rnd(3, 7); s++) {
        const dd = new Date(sd.getTime() + rnd(20, Math.max(21, cyc)) * 864e5);
        if (isEgg) {
          const q = rnd(15, 90) * 30;
          sales.push({
            id: uid(), user_id: "u" + (fi + 1), batch_id: bId,
            sale_date: dd.toISOString().slice(0, 10), sale_type: "Table Eggs",
            quantity: q, weight_kg: null, unit_price: +(10 + Math.random() * 3).toFixed(1),
            buyer_name: MARKETS[rnd(0, 3)], remarks: "",
          });
        } else {
          const q = rnd(20, 60);
          const w = q * (1.4 + Math.random() * .7);
          sales.push({
            id: uid(), user_id: "u" + (fi + 1), batch_id: bId,
            sale_date: dd.toISOString().slice(0, 10), sale_type: "Bird",
            quantity: q, weight_kg: +w.toFixed(2), unit_price: +(145 + Math.random() * 40).toFixed(0),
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
  members.forEach(m => m);
  batches.slice(0, 5).forEach((b, i) => {
    members.push({
      id: "m" + (i + 1), batch_id: b.id, user_id: "u" + (i + 2),
      member_email: FARMERS[(i + 1) % 8][1] + "@rately.app", status: i === 4 ? "pending" : "accepted",
      can_edit_records: i % 2 === 0, can_add_expenses: i % 3 === 0, can_edit_sales: i === 2,
    });
  });
  return { profiles, batches, daily_records: daily, expenses, sales, weekly_weights: weights, market_prices: prices, batch_members: members };
}

/* ------------------------------------------------------------ storage/DB */
const LS = "rately_admin_demo_v1";
const Demo = {
  load() {
    try {
      const raw = localStorage.getItem(LS);
      if (raw) return JSON.parse(raw);
    } catch (_) {}
    const s = seedDemo();
    this.save(s);
    return s;
  },
  save(s) { try { localStorage.setItem(LS, JSON.stringify(s)); } catch (_) {} },
  reset() { localStorage.removeItem(LS); },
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
      const all = DEMO.profiles;
      if (!/^[^@\s]+@[^@\s]+\.[^@\s]+$/.test(email)) throw new Error("সঠিক ইমেইল দিন");
      if (password.length < 4) throw new Error("পাসওয়ার্ড কমপক্ষে ৪ অক্ষর");
      const p = all.find(x => (x.email || "").toLowerCase() === email.toLowerCase()) || all[0];
      const s = { mode: "demo", access_token: "demo", user: { id: p.id, email: p.email || email } };
      Session.set(s);
      return s;
    }
    const res = await fetch(`${CFG.SUPABASE_URL}/auth/v1/token?grant_type=password`, {
      method: "POST", headers: this.headers(), body: JSON.stringify({ email, password }),
    });
    const body = await res.json();
    if (!res.ok) throw new Error(body.error_description || body.msg || body.error || "লগইন ব্যর্থ");
    const s = { mode: "live", access_token: body.access_token, refresh_token: body.refresh_token, user: body.user };
    Session.set(s);
    return s;
  },

  async signOut() {
    if (this.mode === "live" && this.token) {
      try {
        await fetch(`${CFG.SUPABASE_URL}/auth/v1/logout`, { method: "POST", headers: this.headers() });
      } catch (_) {}
    }
    Session.clear();
  },

  /* --- generic REST --- */
  async select(table, { order, ascending = true, limit } = {}) {
    if (this.mode === "demo") {
      let rows = (DEMO[table] || []).slice();
      if (order) rows.sort((a, b) => String(a[order] ?? "").localeCompare(String(b[order] ?? "")) * (ascending ? 1 : -1));
      return limit ? rows.slice(0, limit) : rows;
    }
    const q = new URLSearchParams({ select: "*" });
    if (order) q.set("order", `${order}.${ascending ? "asc" : "desc"}`);
    if (limit) q.set("limit", String(limit));
    const res = await fetch(`${CFG.SUPABASE_URL}/rest/v1/${table}?${q}`, { headers: this.headers() });
    if (!res.ok) throw new Error(`${table}: ${res.status} ${await res.text()}`);
    return res.json();
  },

  async insert(table, row) {
    if (this.mode === "demo") {
      const rec = Object.assign({ id: uid() }, row);
      if (table !== "profiles" && "user_id" in rec && !rec.user_id) rec.user_id = "u1";
      DEMO[table] = DEMO[table] || [];
      DEMO[table].unshift(rec);
      Demo.save(DEMO);
      return rec;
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
      Demo.save(DEMO);
      return rows[i];
    }
    const res = await fetch(`${CFG.SUPABASE_URL}/rest/v1/${table}?id=eq.${encodeURIComponent(id)}`, {
      method: "PATCH", headers: this.headers({ Prefer: "return=representation" }), body: JSON.stringify(patch),
    });
    if (!res.ok) throw new Error(`update ${table}: ${res.status} ${await res.text()}`);
    return (await res.json())[0];
  },

  async remove(table, id) {
    if (this.mode === "demo") {
      DEMO[table] = (DEMO[table] || []).filter(r => r.id !== id);
      Demo.save(DEMO);
      return true;
    }
    const res = await fetch(`${CFG.SUPABASE_URL}/rest/v1/${table}?id=eq.${encodeURIComponent(id)}`, {
      method: "DELETE", headers: this.headers(),
    });
    if (!res.ok) throw new Error(`delete ${table}: ${res.status} ${await res.text()}`);
    return true;
  },

  async loadAll() {
    const tables = ["profiles", "batches", "daily_records", "expenses", "sales", "weekly_weights", "market_prices", "batch_members"];
    const out = {};
    for (const t of tables) {
      try { out[t] = await this.select(t); }
      catch (e) { out[t] = []; console.warn("skip", t, e.message); }
    }
    return out;
  },
};

let DEMO = null;
let STORE = { profiles: [], batches: [], daily_records: [], expenses: [], sales: [], weekly_weights: [], market_prices: [], batch_members: [] };
let INDEX = {};   // id -> row maps

function rebuildIndex() {
  INDEX = {};
  Object.keys(STORE).forEach(t => {
    INDEX[t] = {};
    STORE[t].forEach(r => { INDEX[t][r.id] = r; });
  });
}
const batchName = id => (INDEX.batches && INDEX.batches[id] ? INDEX.batches[id].name : "—");
const farmerName = id => {
  const p = INDEX.profiles && INDEX.profiles[id];
  return p ? (p.farm_name || p.full_name || "—") : "—";
};
const saleTotal = s => (s.sale_type === "Bird" && s.weight_kg ? Number(s.weight_kg) * Number(s.unit_price) : Number(s.quantity) * Number(s.unit_price));

const EMPTY_STORE = () => ({ profiles: [], batches: [], daily_records: [], expenses: [], sales: [], weekly_weights: [], market_prices: [], batch_members: [] });
/* Always re-read from the source of truth after a write, so the UI never shows
   a row the API rejected. */
async function reloadStore() {
  if (DB.mode === "demo") { DEMO = Demo.load(); STORE = Object.assign(EMPTY_STORE(), DEMO); }
  else { STORE = Object.assign(EMPTY_STORE(), await DB.loadAll()); }
  rebuildIndex();
  return STORE;
}

/* ------------------------------------------------------------------ auth */
async function checkAdmin(session) {
  const email = (session.user && session.user.email) || "";
  const listed = (CFG.ADMIN_EMAILS || []).map(e => e.toLowerCase());
  if (listed.includes(email.toLowerCase())) return { ok: true, via: "allowlist" };
  if (session.mode === "demo") {
    const p = STORE.profiles.find(x => x.id === session.user.id) || STORE.profiles[0];
    return { ok: (p && p.role) !== "farmer", via: "profiles.role", role: (p && p.role) || "admin" };
  }
  try {
    const res = await fetch(`${CFG.SUPABASE_URL}/rest/v1/profiles?select=role,full_name,farm_name&id=eq.${encodeURIComponent(session.user.id)}`, { headers: DB.headers() });
    const rows = await res.json();
    const role = rows && rows[0] && rows[0].role;
    if (role === "admin") return { ok: true, via: "profiles.role", role };
    if (!role) return { ok: false, via: "no-role", msg: "আপনার profiles রো-তে <code>role = 'admin'</code> নেই।" };
    return { ok: false, via: "profiles.role", role, msg: `আপনার রোল <code>${esc(role)}</code>, অ্যাডমিন নয়।` };
  } catch (e) {
    return { ok: false, via: "error", msg: "রোল যাচাই করা যায়নি: " + esc(e.message) };
  }
}

/* --------------------------------------------------------------- router */
const PAGES = [
  { id: "overview", title: "ওভারভিউ", sub: "পুরো খামারের সারসংক্ষেপ", icon: "◎" },
  { id: "batches", title: "ব্যাচ", sub: "সব ব্যাচ ও ফ্লক", icon: "❏" },
  { id: "daily", title: "দৈনিক রেকর্ড", sub: "ফিড, পানি, ডিম, মড়ক", icon: "✎" },
  { id: "expenses", title: "খরচ", sub: "ব্যাচভিত্তিক খরচের খতিয়ান", icon: "৳" },
  { id: "sales", title: "বিক্রয়", sub: "পাখি ও ডিম বিক্রয়", icon: "↗" },
  { id: "weights", title: "ওজন রেকর্ড", sub: "সাপ্তাহিক স্যাম্পল ওজন", icon: "⚖" },
  { id: "prices", title: "বাজার দর", sub: "পাখি ও ডিমের দর", icon: "◈" },
  { id: "users", title: "ব্যবহারকারী", sub: "খামারি ও অ্যাডমিন", icon: "☺" },
  { id: "members", title: "ব্যাচ শেয়ারিং", sub: "মেম্বার ও পারমিশন", icon: "⇄" },
  { id: "settings", title: "সেটিংস ও ইন্টিগ্রেশন", sub: "কানেকশন, রোল, সেটআপ", icon: "⚙" },
];

let ROUTE = "overview";
const UI = { q: "", sort: null, dir: 1, page: 1 };

function go(route) {
  ROUTE = route;
  UI.q = ""; UI.sort = null; UI.dir = 1; UI.page = 1;
  location.hash = "#/" + route;
  renderShellActive();
  renderPage();
  $("#sidebar").classList.remove("open");
  $("#scrim").hidden = true;
}

function renderShellActive() {
  const nav = $("#nav");
  nav.innerHTML = PAGES.map((p, i) => `
    ${i === 1 || i === 7 || i === 9 ? '<div class="nav-sep"></div>' : ""}
    <a class="nav-item ${p.id === ROUTE ? "active" : ""}" data-route="${p.id}">
      <span class="ico">${p.icon}</span><span>${p.title}</span>
    </a>`).join("");
  nav.querySelectorAll("[data-route]").forEach(a => a.onclick = () => go(a.dataset.route));
  const meta = PAGES.find(p => p.id === ROUTE) || PAGES[0];
  $("#page-title").textContent = meta.title;
  $("#page-sub").textContent = meta.sub;
}

function renderPage() {
  const box = $("#page");
  box.innerHTML = "";
  const fn = {
    overview: pageOverview, batches: () => entityPage("batches"), daily: () => entityPage("daily_records"),
    expenses: () => entityPage("expenses"), sales: () => entityPage("sales"),
    weights: () => entityPage("weekly_weights"), prices: () => entityPage("market_prices"),
    users: () => entityPage("profiles"), members: () => entityPage("batch_members"),
    settings: pageSettings,
  }[ROUTE];
  if (fn) fn();
}

/* =======================================================================
   PART 2 — entity definitions
   ======================================================================= */
const profileOpts = () => STORE.profiles.map(p => ({ v: p.id, l: `${p.full_name || "খামারি"}${p.farm_name ? " — " + p.farm_name : ""}` }));
const batchOpts = () => STORE.batches.map(b => ({ v: b.id, l: `${b.name} (${b.breed})` }));

const ENTITIES = {
  batches: {
    label: "ব্যাচ", addLabel: "নতুন ব্যাচ", order: "start_date", asc: false,
    search: ["name", "breed", "production_category", "production_type"],
    cols: [
      { k: "name", l: "ব্যাচ" },
      { k: "production_type", l: "টাইপ", chip: v => v === "Egg Production" ? "blue" : "green" },
      { k: "production_category", l: "ক্যাটাগরি" },
      { k: "breed", l: "ব্রিড" },
      { k: "start_date", l: "শুরু", fmt: "date" },
      { k: "initial_birds", l: "প্রাথমিক পাখি", fmt: "int", num: true },
      { k: "additional_birds", l: "যুক্ত পাখি", fmt: "int", num: true },
      { k: "total_birds", l: "মোট পাখি", fmt: "int", num: true, calc: 1 },
      { k: "_owner", l: "খামারি" },
    ],
    fields: [
      { k: "name", l: "ব্যাচের নাম", req: 1 },
      { k: "user_id", l: "খামারি", type: "select", opts: profileOpts, req: 1, liveLock: 1 },
      { k: "production_type", l: "উৎপাদন টাইপ", type: "select", opts: () => [{ v: "Bird Production", l: "Bird Production" }, { v: "Egg Production", l: "Egg Production" }], req: 1 },
      { k: "production_category", l: "ক্যাটাগরি", type: "select", opts: () => CATEGORIES.map(c => ({ v: c, l: c })), req: 1 },
      { k: "breed", l: "ব্রিড", req: 1 },
      { k: "start_date", l: "শুরুর তারিখ", type: "date", req: 1 },
      { k: "initial_birds", l: "প্রাথমিক পাখি", type: "number", req: 1 },
      { k: "additional_birds", l: "পরে যুক্ত পাখি", type: "number" },
    ],
    derive: r => ({ total_birds: (Number(r.initial_birds) || 0) + (Number(r.additional_birds) || 0), _owner: farmerName(r.user_id) }),
  },

  daily_records: {
    label: "দৈনিক রেকর্ড", addLabel: "নতুন রেকর্ড", order: "record_date", asc: false,
    search: ["remarks", "shed_number", "feed_type"],
    cols: [
      { k: "record_date", l: "তারিখ", fmt: "date" },
      { k: "_batch", l: "ব্যাচ" },
      { k: "shed_number", l: "শেড" },
      { k: "feed_type", l: "ফিড টাইপ" },
      { k: "feed_kg", l: "ফিড (kg)", fmt: "num", num: true },
      { k: "water_litre", l: "পানি (L)", fmt: "num", num: true },
      { k: "eggs_collected", l: "ডিম", fmt: "int", num: true },
      { k: "mortality", l: "মড়ক", fmt: "int", num: true, chip: v => Number(v) > 4 ? "red" : Number(v) > 0 ? "amber" : "grey" },
    ],
    fields: [
      { k: "batch_id", l: "ব্যাচ", type: "select", opts: batchOpts, req: 1 },
      { k: "record_date", l: "তারিখ", type: "date", req: 1 },
      { k: "shed_number", l: "শেড নম্বর" },
      { k: "feed_type", l: "ফিড টাইপ" },
      { k: "feed_kg", l: "ফিড (kg)", type: "number", req: 1 },
      { k: "water_litre", l: "পানি (লিটার)", type: "number" },
      { k: "eggs_collected", l: "ডিম সংগ্রহ", type: "number" },
      { k: "mortality", l: "মড়ক", type: "number" },
      { k: "remarks", l: "মন্তব্য", type: "textarea", full: 1 },
    ],
    derive: r => ({ _batch: batchName(r.batch_id) }),
  },

  expenses: {
    label: "খরচ", addLabel: "নতুন খরচ", order: "expense_date", asc: false,
    search: ["expense_type", "description", "remarks"],
    cols: [
      { k: "expense_date", l: "তারিখ", fmt: "date" },
      { k: "_batch", l: "ব্যাচ" },
      { k: "expense_type", l: "খরচের ধরন", chip: () => "amber" },
      { k: "description", l: "বিবরণ", wrap: 1 },
      { k: "amount", l: "টাকা", fmt: "money", num: true },
    ],
    fields: [
      { k: "batch_id", l: "ব্যাচ", type: "select", opts: batchOpts, req: 1 },
      { k: "expense_date", l: "তারিখ", type: "date", req: 1 },
      { k: "expense_type", l: "খরচের ধরন", type: "select", opts: () => ["Feed", "Medicine", "Labour", "Chick", "Transport", "Utility", "Other"].map(x => ({ v: x, l: x })), req: 1 },
      { k: "amount", l: "টাকার পরিমাণ", type: "number", req: 1 },
      { k: "description", l: "বিবরণ", type: "textarea", full: 1 },
      { k: "remarks", l: "মন্তব্য", type: "textarea", full: 1 },
    ],
    derive: r => ({ _batch: batchName(r.batch_id) }),
    total: r => Number(r.amount) || 0, totalLabel: "মোট খরচ",
  },

  sales: {
    label: "বিক্রয়", addLabel: "নতুন বিক্রয়", order: "sale_date", asc: false,
    search: ["buyer_name", "sale_type", "remarks"],
    cols: [
      { k: "sale_date", l: "তারিখ", fmt: "date" },
      { k: "_batch", l: "ব্যাচ" },
      { k: "sale_type", l: "ধরন", chip: v => v === "Bird" ? "green" : v === "Table Eggs" ? "blue" : "purple" },
      { k: "quantity", l: "পরিমাণ", fmt: "int", num: true },
      { k: "weight_kg", l: "ওজন (kg)", fmt: "num", num: true },
      { k: "unit_price", l: "দর", fmt: "money", num: true },
      { k: "_total", l: "মোট", fmt: "money", num: true, calc: 1 },
      { k: "buyer_name", l: "ক্রেতা" },
    ],
    fields: [
      { k: "batch_id", l: "ব্যাচ", type: "select", opts: batchOpts, req: 1 },
      { k: "sale_date", l: "তারিখ", type: "date", req: 1 },
      { k: "sale_type", l: "ধরন", type: "select", opts: () => ["Bird", "Table Eggs", "Hatching Eggs"].map(x => ({ v: x, l: x })), req: 1 },
      { k: "quantity", l: "পরিমাণ", type: "number", req: 1 },
      { k: "weight_kg", l: "মোট ওজন (kg) — পাখি হলে", type: "number" },
      { k: "unit_price", l: "একক দর", type: "number", req: 1 },
      { k: "buyer_name", l: "ক্রেতা" },
      { k: "remarks", l: "মন্তব্য", type: "textarea", full: 1 },
    ],
    derive: r => ({ _batch: batchName(r.batch_id), _total: saleTotal(r) }),
    total: r => saleTotal(r), totalLabel: "মোট বিক্রয়",
  },

  weekly_weights: {
    label: "ওজন রেকর্ড", addLabel: "নতুন ওজন", order: "weight_date", asc: false,
    search: ["remarks"],
    cols: [
      { k: "weight_date", l: "তারিখ", fmt: "date" },
      { k: "_batch", l: "ব্যাচ" },
      { k: "sample_count", l: "স্যাম্পল", fmt: "int", num: true },
      { k: "average_weight_kg", l: "গড় ওজন (kg)", fmt: "num", num: true },
      { k: "_target", l: "স্ট্যান্ডার্ড (kg)", fmt: "num", num: true, calc: 1 },
      { k: "_gap", l: "পার্থক্য", fmt: "pct", num: true, calc: 1 },
    ],
    fields: [
      { k: "batch_id", l: "ব্যাচ", type: "select", opts: batchOpts, req: 1 },
      { k: "weight_date", l: "তারিখ", type: "date", req: 1 },
      { k: "sample_count", l: "স্যাম্পল সংখ্যা", type: "number", req: 1 },
      { k: "average_weight_kg", l: "গড় ওজন (kg)", type: "number", req: 1 },
      { k: "remarks", l: "মন্তব্য", type: "textarea", full: 1 },
    ],
    derive: r => {
      const b = INDEX.batches[r.batch_id];
      const age = b ? Math.round((new Date(r.weight_date) - new Date(b.start_date)) / 864e5) : 0;
      const target = broilerTarget(age);
      const actual = Number(r.average_weight_kg) || 0;
      return { _batch: batchName(r.batch_id), _target: target, _gap: target ? ((actual - target) / target) * 100 : 0 };
    },
  },

  market_prices: {
    label: "বাজার দর", addLabel: "নতুন দর", order: "price_date", asc: false,
    search: ["market_name", "breed", "production_category"],
    cols: [
      { k: "price_date", l: "তারিখ", fmt: "date" },
      { k: "price_type", l: "ধরন", chip: v => v === "Egg" ? "blue" : "green" },
      { k: "production_category", l: "ক্যাটাগরি" },
      { k: "breed", l: "ব্রিড" },
      { k: "unit", l: "একক" },
      { k: "price", l: "দর", fmt: "money", num: true },
      { k: "market_name", l: "বাজার" },
      { k: "_farmer", l: "এন্ট্রি দিয়েছেন" },
    ],
    fields: [
      { k: "price_date", l: "তারিখ", type: "date", req: 1 },
      { k: "price_type", l: "ধরন", type: "select", opts: () => [{ v: "Bird", l: "Bird" }, { v: "Egg", l: "Egg" }], req: 1 },
      { k: "production_category", l: "ক্যাটাগরি", type: "select", opts: () => CATEGORIES.map(c => ({ v: c, l: c })), req: 1 },
      { k: "breed", l: "ব্রিড" },
      { k: "unit", l: "একক", type: "select", opts: () => [{ v: "kg", l: "kg" }, { v: "piece", l: "piece" }], req: 1 },
      { k: "price", l: "দর", type: "number", req: 1 },
      { k: "market_name", l: "বাজার", req: 1 },
      { k: "remarks", l: "মন্তব্য", type: "textarea", full: 1 },
    ],
    derive: r => ({ _farmer: farmerName(r.user_id) }),
  },

  profiles: {
    label: "ব্যবহারকারী", addLabel: "নতুন প্রোফাইল", order: "created_at", asc: false,
    search: ["full_name", "farm_name", "mobile_number", "email"],
    cols: [
      { k: "full_name", l: "নাম" },
      { k: "farm_name", l: "খামারের নাম" },
      { k: "mobile_number", l: "মোবাইল" },
      { k: "role", l: "রোল", chip: v => v === "admin" ? "purple" : "grey" },
      { k: "_batches", l: "ব্যাচ", fmt: "int", num: true, calc: 1 },
      { k: "_birds", l: "পাখি", fmt: "int", num: true, calc: 1 },
      { k: "_revenue", l: "বিক্রয়", fmt: "money", num: true, calc: 1 },
      { k: "created_at", l: "যোগদান", fmt: "date" },
    ],
    fields: [
      { k: "full_name", l: "পূর্ণ নাম", req: 1 },
      { k: "farm_name", l: "খামারের নাম" },
      { k: "mobile_number", l: "মোবাইল নম্বর" },
      { k: "role", l: "রোল", type: "select", opts: () => [{ v: "farmer", l: "farmer" }, { v: "admin", l: "admin" }], req: 1 },
      { k: "email", l: "ইমেইল (ঐচ্ছিক)", full: 1 },
    ],
    derive: r => {
      const bs = STORE.batches.filter(b => b.user_id === r.id);
      const ids = new Set(bs.map(b => b.id));
      return {
        _batches: bs.length,
        _birds: bs.reduce((s, b) => s + (Number(b.initial_birds) || 0) + (Number(b.additional_birds) || 0), 0),
        _revenue: STORE.sales.filter(s => ids.has(s.batch_id)).reduce((s, x) => s + saleTotal(x), 0),
      };
    },
  },

  batch_members: {
    label: "ব্যাচ শেয়ারিং", addLabel: "নতুন মেম্বার", order: "batch_id", asc: false,
    search: ["member_email", "status"],
    cols: [
      { k: "_batch", l: "ব্যাচ" },
      { k: "member_email", l: "মেম্বার" },
      { k: "status", l: "স্ট্যাটাস", chip: v => v === "accepted" ? "green" : v === "pending" ? "amber" : "red" },
      { k: "_perm", l: "পারমিশন" },
      { k: "_owner", l: "ব্যাচ মালিক" },
    ],
    fields: [
      { k: "batch_id", l: "ব্যাচ", type: "select", opts: batchOpts, req: 1 },
      { k: "member_email", l: "মেম্বার ইমেইল", req: 1 },
      { k: "status", l: "স্ট্যাটাস", type: "select", opts: () => [{ v: "pending", l: "pending" }, { v: "accepted", l: "accepted" }, { v: "revoked", l: "revoked" }], req: 1 },
      { k: "can_edit_records", l: "রেকর্ড এডিট", type: "select", opts: () => [{ v: "true", l: "হ্যাঁ" }, { v: "false", l: "না" }] },
      { k: "can_add_expenses", l: "খরচ যোগ", type: "select", opts: () => [{ v: "true", l: "হ্যাঁ" }, { v: "false", l: "না" }] },
      { k: "can_edit_sales", l: "বিক্রয় এডিট", type: "select", opts: () => [{ v: "true", l: "হ্যাঁ" }, { v: "false", l: "না" }] },
    ],
    derive: r => {
      const p = [];
      if (r.can_edit_records) p.push("রেকর্ড");
      if (r.can_add_expenses) p.push("খরচ");
      if (r.can_edit_sales) p.push("বিক্রয়");
      const b = INDEX.batches[r.batch_id];
      return { _batch: batchName(r.batch_id), _perm: p.length ? p.join(", ") : "শুধু দেখা", _owner: b ? farmerName(b.user_id) : "—" };
    },
  },
};
const TABLE_OF = {
  overview: null, batches: "batches", daily: "daily_records", expenses: "expenses", sales: "sales",
  weights: "weekly_weights", prices: "market_prices", users: "profiles", members: "batch_members", settings: null,
};

/* broiler standard weight curve (kg) — used for the gap column */
function broilerTarget(age) {
  const t = [[7, .18], [14, .45], [21, .95], [28, 1.55], [35, 2.2], [42, 2.75]];
  if (!age || age <= 0) return 0;
  for (let i = 0; i < t.length; i++) {
    if (age <= t[i][0]) {
      const [d1, w1] = t[i];
      const [d0, w0] = i === 0 ? [0, 0] : t[i - 1];
      return +(w0 + ((age - d0) / (d1 - d0)) * (w1 - w0)).toFixed(2);
    }
  }
  return 2.75;
}

/* =======================================================================
   PART 3 — table page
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
    const x = a[k], y = b[k];
    const nx = parseFloat(x), ny = parseFloat(y);
    if (!isNaN(nx) && !isNaN(ny) && String(x).trim() !== "" && String(y).trim() !== "") return (nx - ny) * d;
    return String(x ?? "").localeCompare(String(y ?? "")) * d;
  });
}

function cellHTML(row, col) {
  const v = row[col.k];
  let txt;
  switch (col.fmt) {
    case "money": txt = money(v); break;
    case "num": txt = num1(v); break;
    case "int": txt = KM(v); break;
    case "date": txt = dshort(v); break;
    case "pct": {
      const n = Number(v) || 0;
      const cls = n < -8 ? "chip red" : n > 5 ? "chip green" : "chip amber";
      return `<span class="${cls}">${n > 0 ? "+" : ""}${n.toFixed(1)}%</span>`;
    }
    default: txt = (v === null || v === undefined || v === "") ? "—" : esc(v);
  }
  if (col.chip) {
    const tone = typeof col.chip === "function" ? col.chip(v, row) : col.chip;
    return `<span class="chip ${tone}">${txt}</span>`;
  }
  return txt;
}

function entityPage(table) {
  const def = ENTITIES[table];
  const pageNo = UI.page;
  let rows = filterRows(rowsFor(table), def);
  rows = sortRows(rows);
  const per = Math.max(5, Number(CFG.PAGE_SIZE) || 12);
  const pages = Math.max(1, Math.ceil(rows.length / per));
  const p = clamp(pageNo, 1, pages);
  const slice = rows.slice((p - 1) * per, p * per);
  const totalFn = def.total ? rows.reduce((s, r) => s + def.total(r), 0) : null;

  const box = $("#page");
  box.innerHTML = `
    <div class="card">
      <div class="toolbar">
        <input class="input" id="q" placeholder="খুঁজুন…" value="${esc(UI.q)}" />
        <span class="chip grey">${rows.length} টি এন্ট্রি</span>
        ${totalFn !== null ? `<span class="chip green">${def.totalLabel}: ${money(totalFn)}</span>` : ""}
        <div class="spacer"></div>
        <button class="btn btn-primary btn-sm" id="add-btn">+ ${def.addLabel}</button>
      </div>
      <div class="table-wrap">
        <table>
          <thead><tr>${def.cols.map(c => `<th data-k="${c.k}" class="${c.num ? "num" : ""}">${c.l}${UI.sort === c.k ? (UI.dir > 0 ? " ↑" : " ↓") : ""}</th>`).join("")}<th class="num">অ্যাকশন</th></tr></thead>
          <tbody>
            ${slice.length ? slice.map(r => `<tr>${def.cols.map(c => `<td class="${c.num ? "num" : ""} ${c.wrap ? "wrap" : ""}">${cellHTML(r, c)}</td>`).join("")}
              <td><div class="row-actions">
                <button class="btn btn-ghost btn-sm" data-edit="${esc(r.id)}">এডিট</button>
                <button class="btn btn-ghost btn-sm" data-del="${esc(r.id)}">মুছুন</button>
              </div></td></tr>`).join("")
              : `<tr><td colspan="${def.cols.length + 1}"><div class="empty"><span class="big">∅</span>কোনো এন্ট্রি পাওয়া যায়নি</div></td></tr>`}
          </tbody>
        </table>
      </div>
      <div class="pager">
        <span class="muted small">পৃষ্ঠা ${p} / ${pages}</span>
        <button class="btn btn-ghost btn-sm" id="prev" ${p <= 1 ? "disabled" : ""}>পূর্ববর্তী</button>
        <button class="btn btn-ghost btn-sm" id="next" ${p >= pages ? "disabled" : ""}>পরবর্তী</button>
      </div>
    </div>`;

  $("#q").oninput = e => { UI.q = e.target.value; UI.page = 1; entityPage(table); $("#q").focus(); const el = $("#q"); el.setSelectionRange(el.value.length, el.value.length); };
  $("#add-btn").onclick = () => openModal(table, null);
  $("#prev").onclick = () => { if (p > 1) { UI.page = p - 1; entityPage(table); } };
  $("#next").onclick = () => { if (p < pages) { UI.page = p + 1; entityPage(table); } };
  $$("th[data-k]").forEach(th => th.onclick = () => {
    const k = th.dataset.k;
    if (UI.sort === k) UI.dir = -UI.dir; else { UI.sort = k; UI.dir = 1; }
    entityPage(table);
  });
  $$("[data-edit]").forEach(b => b.onclick = () => openModal(table, STORE[table].find(x => x.id === b.dataset.edit)));
  $$("[data-del]").forEach(b => b.onclick = async () => {
    if (!confirm("এই এন্ট্রিটি মুছে ফেলবেন? এটা ফেরানো যাবে না।")) return;
    try {
      await DB.remove(table, b.dataset.del);
      await reloadStore();
      entityPage(table); toast("মুছে ফেলা হয়েছে");
    } catch (e) { toast("মুছতে ব্যর্থ: " + e.message, "err"); }
  });
}

/* =======================================================================
   PART 4 — modal form
   ======================================================================= */
const Modal = {
  open(title, bodyHTML, onSave) {
    $("#modal-title").textContent = title;
    $("#modal-form").innerHTML = bodyHTML;
    $("#modal-root").hidden = false;
    const form = $("#modal-form");
    form.onsubmit = async ev => {
      ev.preventDefault();
      const btn = $("#modal-save");
      btn.disabled = true; btn.textContent = "সেভ হচ্ছে…";
      try {
        const data = {};
        $$("[data-k]", form).forEach(el => {
          let v = el.value;
          if (el.dataset.type === "number") v = v === "" ? null : Number(v);
          if (el.dataset.type === "bool") v = v === "true";
          data[el.dataset.k] = v;
        });
        await onSave(data);
        Modal.close();
      } catch (e) {
        toast("সেভ ব্যর্থ: " + e.message, "err");
      } finally {
        btn.disabled = false; btn.textContent = "সেভ করুন";
      }
    };
    setTimeout(() => { const f = $("[data-k]", form); if (f) f.focus(); }, 40);
  },
  close() { $("#modal-root").hidden = true; $("#modal-form").innerHTML = ""; },
};

function openModal(table, row) {
  const def = ENTITIES[table];
  const isEdit = !!row;
  const d = row || {};
  const body = def.fields.map(f => {
    const val = d[f.k];
    const cls = f.full ? "full" : "";
    let input;
    if (f.type === "select") {
      const opts = typeof f.opts === "function" ? f.opts() : f.opts;
      input = `<select class="input" data-k="${f.k}" data-type="text" ${f.req ? "required" : ""}>
        <option value="">— নির্বাচন করুন —</option>
        ${opts.map(o => `<option value="${esc(o.v)}" ${String(val) === String(o.v) ? "selected" : ""}>${esc(o.l)}</option>`).join("")}
      </select>`;
    } else if (f.type === "textarea") {
      input = `<textarea class="input ${cls}" data-k="${f.k}" data-type="text" ${f.req ? "required" : ""}>${esc(val ?? "")}</textarea>`;
      return `<label class="field-label full">${f.l}</label>${input}`;
    } else {
      input = `<input class="input" type="${f.type || "text"}" data-k="${f.k}" data-type="${f.bool ? "bool" : f.type === "number" ? "number" : "text"}"
        value="${esc(val ?? (f.type === "date" && !isEdit ? todayISO() : ""))}" ${f.req ? "required" : ""} ${f.type === "number" ? 'step="any" min="0"' : ""} />`;
    }
    return `<label class="field-label ${cls}">${f.l}</label>${input}`;
  }).join("") + (DB.mode === "live" ? `<p class="full tiny muted" style="margin-top:12px">লাইভ মোডে RLS অনুযায়ী <code>user_id</code> আপনার নিজের আইডিতেই সীমাবদ্ধ থাকবে।</p>` : "");

  Modal.open(isEdit ? `${def.label} সম্পাদনা` : def.addLabel, body, async data => {
    if (DB.mode === "live") data.user_id = DB.userId;
    else if (!data.user_id) data.user_id = DB.userId || "u1";
    if (isEdit) {
      const patch = Object.assign({}, data);
      if ("user_id" in patch && DB.mode === "live") delete patch.user_id;
      await DB.update(table, row.id, patch);
    } else {
      await DB.insert(table, data);
    }
    await reloadStore();
    renderPage();
    toast(isEdit ? "আপডেট হয়েছে" : "যোগ হয়েছে");
  });
}

/* =======================================================================
   PART 5 — overview dashboard
   ======================================================================= */
function computeMetrics() {
  const b = STORE.batches;
  const live = id => {
    const batch = INDEX.batches[id];
    return batch ? (Number(batch.initial_birds) || 0) + (Number(batch.additional_birds) || 0) : 0;
  };
  const mortalityByBatch = {};
  STORE.daily_records.forEach(r => {
    mortalityByBatch[r.batch_id] = (mortalityByBatch[r.batch_id] || 0) + (Number(r.mortality) || 0);
  });
  const feedByBatch = {};
  STORE.daily_records.forEach(r => {
    feedByBatch[r.batch_id] = (feedByBatch[r.batch_id] || 0) + (Number(r.feed_kg) || 0);
  });

  const totalBirds = b.reduce((s, x) => s + live(x.id), 0);
  const totalMortality = Object.values(mortalityByBatch).reduce((s, v) => s + v, 0);
  const revenue = STORE.sales.reduce((s, x) => s + saleTotal(x), 0);
  const expense = STORE.expenses.reduce((s, x) => s + (Number(x.amount) || 0), 0);
  const feedKg = Object.values(feedByBatch).reduce((s, v) => s + v, 0);
  const eggs = STORE.daily_records.reduce((s, x) => s + (Number(x.eggs_collected) || 0), 0);
  const gainKg = STORE.sales.filter(s => s.sale_type === "Bird" && Number(s.weight_kg) > 0)
    .reduce((s, x) => s + Number(x.weight_kg), 0);
  const fcr = feedKg > 0 && gainKg > 0 ? feedKg / gainKg : 0;
  const mortalityRate = totalBirds > 0 ? (totalMortality / totalBirds) * 100 : 0;

  const monthly = {};
  STORE.sales.forEach(s => {
    const k = monthKey(s.sale_date);
    if (!k) return;
    monthly[k] = monthly[k] || { rev: 0, exp: 0 };
    monthly[k].rev += saleTotal(s);
  });
  STORE.expenses.forEach(e => {
    const k = monthKey(e.expense_date);
    if (!k) return;
    monthly[k] = monthly[k] || { rev: 0, exp: 0 };
    monthly[k].exp += Number(e.amount) || 0;
  });
  const months = Object.keys(monthly).sort().slice(-6);
  return { totalBirds, totalMortality, revenue, expense, profit: revenue - expense, feedKg, eggs, fcr, mortalityRate, months, monthly, mortalityByBatch, feedByBatch };
}

function kpiHTML(label, value, note, tone) {
  return `<div class="card kpi ${tone || ""}">
    <div class="k-label">${label}</div>
    <div class="k-value">${value}</div>
    <div class="k-note">${note || ""}</div>
  </div>`;
}

function pageOverview() {
  const m = computeMetrics();
  const top = STORE.batches.map(b => {
    const ids = b.id;
    const rev = STORE.sales.filter(s => s.batch_id === ids).reduce((s, x) => s + saleTotal(x), 0);
    const exp = STORE.expenses.filter(e => e.batch_id === ids).reduce((s, x) => s + (Number(x.amount) || 0), 0);
    return { b, rev, exp, net: rev - exp };
  }).sort((a, b) => b.net - a.net).slice(0, 6);
  const maxNet = Math.max(1, ...top.map(t => Math.abs(t.net)));

  const alerts = [];
  Object.entries(m.mortalityByBatch).forEach(([id, v]) => {
    const birds = (INDEX.batches[id] ? (Number(INDEX.batches[id].initial_birds) || 0) + (Number(INDEX.batches[id].additional_birds) || 0) : 0);
    if (birds > 0 && v / birds > 0.05) alerts.push({ tone: "red", t: "উচ্চ মড়ক", d: `${batchName(id)} — ${KM(v)} পাখি (${((v / birds) * 100).toFixed(1)}%)` });
  });
  STORE.weekly_weights.slice(-14).forEach(w => {
    const b = INDEX.batches[w.batch_id];
    if (!b) return;
    const age = Math.round((new Date(w.weight_date) - new Date(b.start_date)) / 864e5);
    const target = broilerTarget(age);
    if (target > 0 && Number(w.average_weight_kg) < target * 0.88) {
      alerts.push({ tone: "amber", t: "ওজন স্ট্যান্ডার্ডের নিচে", d: `${b.name} — ${num1(w.average_weight_kg)}kg বনাম ${target}kg` });
    }
  });
  STORE.batch_members.filter(x => x.status === "pending").forEach(x => {
    alerts.push({ tone: "blue", t: "অমীমাংসিত শেয়ার ইনভাইট", d: `${x.member_email} — ${batchName(x.batch_id)}` });
  });
  if (!alerts.length) alerts.push({ tone: "green", t: "কোনো সতর্কতা নেই", d: "সব ব্যাচ স্বাভাবিক সীমার মধ্যে আছে" });

  const maxMonthly = Math.max(1, ...m.months.map(k => Math.max(m.monthly[k].rev, m.monthly[k].exp)));
  const recent = STORE.sales.slice().sort((a, b) => String(b.sale_date).localeCompare(String(a.sale_date))).slice(0, 6);

  $("#page").innerHTML = `
    <div class="kpi-grid">
      ${kpiHTML("মোট ব্যাচ", KM(STORE.batches.length), `${KM(STORE.profiles.length)} জন খামারি`)}
      ${kpiHTML("জীবিত পাখি", KM(m.totalBirds), "সব ব্যাচ মিলিয়ে", "alt")}
      ${kpiHTML("মোট বিক্রয়", money(m.revenue), `${KM(STORE.sales.length)} টি লেনদেন`, "good")}
      ${kpiHTML("মোট খরচ", money(m.expense), `${KM(STORE.expenses.length)} টি এন্ট্রি`, "warn")}
      ${kpiHTML("নিট লাভ/ক্ষতি", money(m.profit), m.profit >= 0 ? "লাভে আছে" : "ক্ষতিতে আছে", m.profit >= 0 ? "good" : "bad")}
      ${kpiHTML("মড়ক হার", m.mortalityRate.toFixed(2) + "%", `${KM(m.totalMortality)} পাখি`, m.mortalityRate > 5 ? "bad" : "")}
      ${kpiHTML("মোট ফিড", KM(m.feedKg) + " kg", "দৈনিক রেকর্ড থেকে")}
      ${kpiHTML("FCR (আনুমানিক)", m.fcr ? m.fcr.toFixed(2) : "—", "ফিড ÷ বিক্রীত ওজন")}
    </div>

    <div class="split">
      <div class="card">
        <div class="card-head"><h3>মাসভিত্তিক বিক্রয় বনাম খরচ</h3><span class="chip grey">শেষ ৬ মাস</span></div>
        <div class="card-body">
          <div class="legend"><span><i class="dot" style="background:var(--brand)"></i>বিক্রয়</span><span><i class="dot" style="background:var(--danger)"></i>খরচ</span></div>
          <div class="chart">
            ${m.months.length ? m.months.map(k => `
              <div class="bar-col">
                <div class="bar-pair">
                  <div class="bar rev" style="height:${Math.max(3, (m.monthly[k].rev / maxMonthly) * 150)}px" title="বিক্রয় ${money(m.monthly[k].rev)}"></div>
                  <div class="bar exp" style="height:${Math.max(3, (m.monthly[k].exp / maxMonthly) * 150)}px" title="খরচ ${money(m.monthly[k].exp)}"></div>
                </div>
                <span class="bar-label">${k.slice(5)}/${k.slice(2, 4)}</span>
              </div>`).join("") : `<div class="empty">ডেটা নেই</div>`}
          </div>
        </div>
      </div>

      <div class="card">
        <div class="card-head"><h3>শীর্ষ ব্যাচ (নিট)</h3></div>
        <div class="card-body rank">
          ${top.length ? top.map(t => `
            <div class="rank-row">
              <span>${esc(t.b.name)} <span class="muted tiny">· ${esc(farmerName(t.b.user_id))}</span></span>
              <strong style="color:${t.net >= 0 ? "var(--success)" : "var(--danger)"}">${money(t.net)}</strong>
              <div class="rank-track"><div class="rank-fill" style="width:${(Math.abs(t.net) / maxNet) * 100}%"></div></div>
            </div>`).join("") : `<div class="empty">ব্যাচ নেই</div>`}
        </div>
      </div>
    </div>

    <div class="split">
      <div class="card">
        <div class="card-head"><h3>সাম্প্রতিক বিক্রয়</h3><div class="spacer" style="flex:1"></div>
          <button class="btn btn-ghost btn-sm" id="goto-sales">সব দেখুন</button></div>
        <div class="table-wrap">
          <table><thead><tr><th>তারিখ</th><th>ব্যাচ</th><th>ধরন</th><th class="num">পরিমাণ</th><th class="num">মোট</th></tr></thead>
          <tbody>${recent.length ? recent.map(s => `<tr>
            <td>${dshort(s.sale_date)}</td><td>${esc(batchName(s.batch_id))}</td>
            <td><span class="chip ${s.sale_type === "Bird" ? "green" : "blue"}">${esc(s.sale_type)}</span></td>
            <td class="num">${KM(s.quantity)}</td><td class="num">${money(saleTotal(s))}</td></tr>`).join("")
            : `<tr><td colspan="5"><div class="empty">বিক্রয় নেই</div></td></tr>`}</tbody></table>
        </div>
      </div>

      <div class="card">
        <div class="card-head"><h3>সতর্কতা</h3><span class="chip amber">${alerts.length}</span></div>
        <div class="card-body" style="display:grid;gap:10px">
          ${alerts.slice(0, 7).map(a => `<div class="note" style="border-color:var(--${a.tone === "red" ? "danger" : a.tone === "amber" ? "warning" : a.tone === "green" ? "success" : "info"});background:var(--${a.tone === "red" ? "danger-soft" : a.tone === "amber" ? "warning-soft" : a.tone === "green" ? "success-soft" : "info-soft"})">
            <strong>${a.t}</strong><br><span class="small">${esc(a.d)}</span></div>`).join("")}
        </div>
      </div>
    </div>`;

  $("#goto-sales").onclick = () => go("sales");
}

/* =======================================================================
   PART 6 — settings / integration
   ======================================================================= */
function pageSettings() {
  const s = DB.session || {};
  $("#page").innerHTML = `
    <div class="split">
      <div class="card">
        <div class="card-head"><h3>কানেকশন</h3><span class="chip ${DB.mode === "live" ? "green" : "amber"}">${DB.mode === "live" ? "লাইভ Supabase" : "ডেমো ডেটা"}</span></div>
        <div class="card-body info-list">
          <div><strong>মোড:</strong> <code>${DB.mode}</code></div>
          <div><strong>প্রজেক্ট URL:</strong> <code>${esc((CFG.SUPABASE_URL || "—").replace(/(https:\/\/[^.]{0,6}).*/, "$1…"))}</code></div>
          <div><strong>লগইন:</strong> <code>${esc((s.user && s.user.email) || "—")}</code></div>
          <div><strong>রোল যাচাই:</strong> <code>profiles(id).role = 'admin'</code> অথবা <code>ADMIN_EMAILS</code> তালিকা</div>
          <div><strong>টেবিল:</strong> profiles, batches, daily_records, expenses, sales, weekly_weights, market_prices, batch_members</div>
        </div>
      </div>

      <div class="card">
        <div class="card-head"><h3>লাইভ করতে ৩ ধাপ</h3></div>
        <div class="card-body info-list small">
          <div><strong>১.</strong> <code>admin/config.js</code>-এ <code>SUPABASE_URL</code> ও <code>SUPABASE_ANON_KEY</code> বসান (অ্যাপের <code>lib/supabase_config.dart</code>-এর একই মান)।</div>
          <div><strong>২.</strong> Supabase SQL Editor-এ নিচের রোল কলাম ও অ্যাডমিন পলিসি চালান।</div>
          <div><strong>৩.</strong> <code>admin/</code> ফোল্ডারটি <code>flutter build web</code> আউটপুটের পাশে হোস্ট করুন বা যেকোনো স্ট্যাটিক হোস্টে (Netlify/Vercel/Cloudflare Pages) দিন।</div>
          <div class="note">অ্যাপের <code>main.dart</code>-এ home ড্যাশবোর্ডের মেনু থেকে <code>/admin</code> পাথে লিংক দিলেই চলবে — কোনো বিল্ড স্টেপ লাগে না।</div>
        </div>
      </div>
    </div>

    <div class="card">
      <div class="card-head"><h3>Supabase SQL — অ্যাডমিন অ্যাক্সেস</h3>
        <button class="btn btn-ghost btn-sm" id="copy-sql">কপি</button></div>
      <div class="card-body">
        <pre id="sql-box" style="margin:0;overflow:auto;background:var(--soft);padding:14px;border-radius:12px;font-size:12.5px;line-height:1.6">${esc(`-- ১) প্রোফাইলে রোল কলাম
alter table public.profiles add column if not exists role text not null default 'farmer';
alter table public.profiles add column if not exists email text;

-- ২) নিজের অ্যাডমিন রোল সেট করুন
update public.profiles set role = 'admin' where id = auth.uid();
-- অথবা ইমেইল দিয়ে:
-- update public.profiles set role='admin'
--  where id = (select id from auth.users where email='admin@ratelyfarms.com');

-- ৩) অ্যাডমিন সব ডেটা পড়তে পারবে (রিপোর্টের জন্য)
create or replace function public.is_admin() returns boolean
language sql stable security definer set search_path = public as $$
  select exists(select 1 from public.profiles p where p.id = auth.uid() and p.role = 'admin');
$$;

create policy admin_read_batches on public.batches for select using (public.is_admin());
create policy admin_read_daily   on public.daily_records for select using (public.is_admin());
create policy admin_read_expenses on public.expenses for select using (public.is_admin());
create policy admin_read_sales   on public.sales for select using (public.is_admin());
create policy admin_read_weights on public.weekly_weights for select using (public.is_admin());
create policy admin_read_prices  on public.market_prices for select using (public.is_admin());
create policy admin_read_profiles on public.profiles for select using (public.is_admin());

-- ৪) অ্যাডমিন এডিট/ডিলিটও করতে চাইলে (ঐচ্ছিক)
-- for all using (public.is_admin()) with check (public.is_admin());`)}</pre>
      </div>
    </div>

    <div class="card">
      <div class="card-head"><h3>ডেঞ্জার জোন</h3></div>
      <div class="card-body" style="display:flex;gap:12px;flex-wrap:wrap;align-items:center">
        <button class="btn btn-ghost btn-sm" id="reseed">ডেমো ডেটা রিসেট</button>
        <span class="muted small">শুধু লোকাল ব্রাউজার স্টোরেজ মুছে নতুন স্যাম্পল তৈরি করবে। Supabase ডেটা ছোঁবে না।</span>
      </div>
    </div>`;

  $("#copy-sql").onclick = async () => {
    try { await navigator.clipboard.writeText($("#sql-box").textContent); toast("SQL কপি হয়েছে"); }
    catch { toast("কপি করা যায়নি — ম্যানুয়ালি সিলেক্ট করুন", "err"); }
  };
  $("#reseed").onclick = () => {
    if (!confirm("ডেমো ডেটা রিসেট করবেন?")) return;
    Demo.reset(); DEMO = Demo.load(); STORE = Object.assign({}, DEMO); rebuildIndex();
    toast("ডেমো ডেটা রিসেট হয়েছে"); renderPage();
  };
}

/* =======================================================================
   PART 7 — bootstrap
   ======================================================================= */
function showOnly(id) {
  ["login-view", "denied-view", "app-shell"].forEach(v => { $("#" + v).hidden = (v !== id); });
}

async function enterApp() {
  showOnly("app-shell");
  const s = DB.session || {};
  $("#user-mail").textContent = (s.user && s.user.email) || "admin";
  $("#user-avatar").textContent = ((s.user && s.user.email) || "A").slice(0, 1).toUpperCase();
  $("#demo-badge").hidden = DB.mode !== "demo";
  $("#app-shell").hidden = false;
  $("#page").innerHTML = `<div class="card"><div class="empty">ডেটা লোড হচ্ছে…</div></div>`;
  try {
    await reloadStore();
  } catch (e) {
    toast("ডেটা লোড ব্যর্থ: " + e.message, "err");
  }
  const hash = (location.hash || "").replace(/^#\//, "");
  ROUTE = PAGES.some(p => p.id === hash) ? hash : "overview";
  renderShellActive();
  renderPage();
}

async function boot() {
  const s = Session.get();
  if (DB.mode === "demo") { DEMO = Demo.load(); STORE = Object.assign({}, DEMO); rebuildIndex(); }
  else { STORE = Object.assign({}, STORE, { profiles: [] }); }

  $("#login-mode").textContent = DB.mode === "demo"
    ? "ডেমো মোড — যেকোনো ইমেইল/পাসওয়ার্ড দিয়ে ঢুকুন (কোনো ডেটা সার্ভারে যাবে না)।"
    : "লাইভ মোড — Supabase অ্যাকাউন্ট দিয়ে লগইন করুন।";

  if (s && (s.access_token || s.mode === "demo")) {
    if (DB.mode === "demo") { await enterApp(); return; }
    const chk = await checkAdmin(s);
    if (chk.ok) { await enterApp(); return; }
    showOnly("denied-view");
    $("#denied-text").innerHTML = (chk.msg || "এই অ্যাকাউন্টে অ্যাডমিন অ্যাক্সেস নেই।") +
      `<br><br><span class="tiny muted">profiles টেবিলে role='admin' সেট করুন, অথবা config.js-এর ADMIN_EMAILS-এ আপনার ইমেইল যোগ করুন।</span>`;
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
  err.hidden = true; btn.disabled = true; btn.textContent = "লগইন হচ্ছে…";
  try {
    const s = await DB.signIn(email, pass);
    if (DB.mode === "demo") { DEMO = Demo.load(); STORE = Object.assign({}, DEMO); rebuildIndex(); await enterApp(); }
    else {
      const chk = await checkAdmin(s);
      if (!chk.ok) {
        showOnly("denied-view");
        $("#denied-text").innerHTML = chk.msg || "এই অ্যাকাউন্টে অ্যাডমিন অ্যাক্সেস নেই।";
        return;
      }
      await enterApp();
    }
    toast("স্বাগতম!");
  } catch (e) {
    err.textContent = e.message; err.hidden = false;
  } finally {
    btn.disabled = false; btn.textContent = "লগইন করুন";
  }
});

$("#logout-btn").onclick = $("#denied-logout").onclick = async () => {
  await DB.signOut();
  showOnly("login-view");
  $("#login-password").value = "";
};

$("#refresh-btn").onclick = async () => {
  await reloadStore(); renderPage(); toast("রিফ্রেশ হয়েছে");
};

$("#theme-btn").onclick = () => {
  const cur = document.documentElement.getAttribute("data-theme");
  const next = cur === "dark" ? "light" : "dark";
  document.documentElement.setAttribute("data-theme", next);
  try { localStorage.setItem("rately_admin_theme", next); } catch (_) {}
};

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
