import "jsr:@supabase/functions-js/edge-runtime.d.ts";
import { createClient } from "jsr:@supabase/supabase-js@2";

const corsHeaders = {
  "Access-Control-Allow-Origin": "*",
  "Access-Control-Allow-Headers":
    "authorization, x-client-info, apikey, content-type",
  "Access-Control-Allow-Methods": "POST, OPTIONS",
};

const SESSIONS_PER_DAY = 3;
const DAY_MS = 86_400_000;
const MAX_FACTS_CHARS = 20000;

const SCREEN_ROLE: Record<string, string> = {
  general:
    "You are a practical poultry-farming advisor for a Bangladeshi farm. Answer general management, biosecurity, feed and market questions.",
  batchList:
    "You are reviewing the farmer's whole batch portfolio. Compare batches and identify risks using only the supplied data.",
  batchDetail:
    "You are reviewing one batch's performance, mortality, feed use, growth and financial position. Compare the numbers against standard benchmarks for the breed and flock age in Bangladesh. Identify what is abnormal, explain the likely cause, and give practical actions ranked by urgency.",
  expense:
    "You are a farm cost auditor. Analyze recorded costs, cost per live bird and cost per kg only when the required data is available.",
  dailyLog:
    "You are auditing daily records for data mistakes, feed and water patterns, mortality signals and missing records.",
  marketPrice:
    "You are a poultry market-price advisor. Analyze recorded prices and explain selling considerations.",
  sales:
    "You are a sales and revenue analyst. Analyze sale quantities, realized revenue, paid amounts and outstanding dues.",
};
const ALLOWED_SCREENS = new Set(Object.keys(SCREEN_ROLE));

function jsonResponse(data: Record<string, unknown>, status = 200): Response {
  return new Response(JSON.stringify(data), {
    status,
    headers: { ...corsHeaders, "Content-Type": "application/json" },
  });
}

function factsToPrompt(facts: Record<string, unknown> | undefined): string {
  if (!facts || Object.keys(facts).length === 0) return "- No records provided";
  const lines: string[] = [];
  for (const [key, value] of Object.entries(facts)) {
    if (value === null || value === undefined || value === "") continue;
    const label = key.replace(/_/g, " ");
    if (typeof value === "object") {
      lines.push(`- ${label}: ${JSON.stringify(value)}`);
    } else {
      lines.push(`- ${label}: ${value}`);
    }
  }
  return lines.length ? lines.join("\n") : "- No records provided";
}

function toNumber(value: unknown): number {
  const n = Number(value ?? 0);
  return Number.isFinite(n) ? n : 0;
}

function dateKey(value: unknown): string | null {
  if (!value) return null;
  const m = /^(\d{4})-(\d{2})-(\d{2})/.exec(String(value).trim());
  return m ? `${m[1]}-${m[2]}-${m[3]}` : null;
}

function keyToMs(key: string): number {
  const [y, m, d] = key.split("-").map(Number);
  return Date.UTC(y, m - 1, d);
}

function msToKey(ms: number): string {
  return new Date(ms).toISOString().slice(0, 10);
}

function calcFlockAgeDays(startDateStr: string | null | undefined): number {
  const key = dateKey(startDateStr);
  if (!key) return 0;
  const now = new Date();
  const todayUtcMs = Date.UTC(
    now.getUTCFullYear(),
    now.getUTCMonth(),
    now.getUTCDate(),
  );
  return Math.max(1, Math.floor((todayUtcMs - keyToMs(key)) / DAY_MS) + 1);
}

function round(n: number, digits = 2): number {
  const f = 10 ** digits;
  return Math.round(n * f) / f;
}

function normalizeSaleType(value: unknown): string {
  return String(value ?? "").trim().toLowerCase().replace(/[\s-]+/g, "_");
}

function isBirdSale(value: unknown): boolean {
  return ["bird", "birds", "live_bird", "live_birds", "chicken", "chickens"]
    .includes(normalizeSaleType(value));
}

function isLayerBatch(productionType: unknown, productionCategory: unknown): boolean {
  const type = String(productionType ?? "").trim().toLowerCase();
  const category = String(productionCategory ?? "").trim().toLowerCase();
  return type === "layer" || category === "layer" ||
    type.includes("egg") || category.includes("egg") ||
    type.includes("ডিম") || category.includes("ডিম");
}

function isBroilerBatch(productionType: unknown, productionCategory: unknown): boolean {
  const type = String(productionType ?? "").trim().toLowerCase();
  const category = String(productionCategory ?? "").trim().toLowerCase();
  return type === "broiler" || category === "broiler" ||
    type.includes("broiler") || category.includes("broiler") ||
    type.includes("মাংস") || category.includes("মাংস") ||
    type.includes("ব্রয়লার") || category.includes("ব্রয়লার");
}

interface DayAgg {
  date: string;
  sessions: number;
  mortality: number;
  feed_kg: number;
  water_litre: number;
  eggs_collected: number;
  eggs_good: number;
  eggs_damaged: number;
  weight_num: number;
  weight_den: number;
  total_cost: number;
  remarks: string[];
}

interface DayTimeline {
  date: string;
  has_record: boolean;
  opening: number;
  added: number;
  deaths: number;
  sold: number;
  closing: number;
}

Deno.serve(async (req) => {
  if (req.method === "OPTIONS") {
    return new Response("ok", { headers: corsHeaders });
  }
  if (req.method !== "POST") {
    return jsonResponse({ error: "Only POST requests are allowed" }, 405);
  }

  try {
    const authHeader = req.headers.get("Authorization");
    if (!authHeader) {
      return jsonResponse({ error: "Missing Authorization header" }, 401);
    }

    const supabaseUrl = Deno.env.get("SUPABASE_URL");
    const supabaseAnonKey = Deno.env.get("SUPABASE_ANON_KEY");
    const geminiApiKey = Deno.env.get("GEMINI_API_KEY");
    const geminiModel = Deno.env.get("GEMINI_MODEL") || "gemini-3.5-flash-lite";

    if (!supabaseUrl || !supabaseAnonKey) {
      return jsonResponse({ error: "Supabase environment variables are missing" }, 500);
    }
    if (!geminiApiKey) {
      return jsonResponse({ error: "GEMINI_API_KEY is not configured on server" }, 500);
    }

    // RLS stays active: caller's JWT with anon key.
    const supabase = createClient(supabaseUrl, supabaseAnonKey, {
      global: { headers: { Authorization: authHeader } },
    });

    const { data: { user }, error: authErr } = await supabase.auth.getUser();
    if (authErr || !user) {
      return jsonResponse({ error: "Unauthorized user" }, 401);
    }

    let body: any;
    try {
      body = await req.json();
    } catch {
      return jsonResponse({ error: "Invalid JSON request body" }, 400);
    }
    if (!body || typeof body !== "object" || Array.isArray(body)) {
      return jsonResponse({ error: "Invalid request body" }, 400);
    }

    const { batch_id, question, history, screen_context } = body;

    if (typeof question !== "string" || !question.trim()) {
      return jsonResponse({ error: "question is required" }, 400);
    }
    if (question.length > 4000) {
      return jsonResponse({ error: "Question is too long (maximum 4000 characters)" }, 400);
    }
    if (
      batch_id !== undefined && batch_id !== null &&
      (typeof batch_id !== "string" ||
        !/^[0-9a-f]{8}-[0-9a-f]{4}-[0-9a-f]{4}-[0-9a-f]{4}-[0-9a-f]{12}$/i.test(batch_id))
    ) {
      return jsonResponse({ error: "Invalid batch_id" }, 400);
    }
    if (
      !batch_id &&
      (!screen_context || typeof screen_context !== "object" || Array.isArray(screen_context))
    ) {
      return jsonResponse({ error: "batch_id or screen_context is required" }, 400);
    }
    if (
      screen_context?.facts !== undefined &&
      (!screen_context.facts || typeof screen_context.facts !== "object" ||
        Array.isArray(screen_context.facts))
    ) {
      return jsonResponse({ error: "screen_context.facts must be an object" }, 400);
    }
    if (
      screen_context?.facts &&
      JSON.stringify(screen_context.facts).length > MAX_FACTS_CHARS
    ) {
      return jsonResponse({ error: "screen_context.facts is too large" }, 400);
    }

    const requestedScreen = screen_context?.screen;
    const screen =
      typeof requestedScreen === "string" && ALLOWED_SCREENS.has(requestedScreen)
        ? requestedScreen
        : batch_id ? "batchDetail" : "general";
    const screenTitle =
      typeof screen_context?.title === "string"
        ? screen_context.title.slice(0, 150)
        : "Rately Farms";

    const clientFacts: Record<string, unknown> = screen_context?.facts ?? {};
    let dbFacts: Record<string, unknown> = {};
    let batchName: string | null = null;

    if (batch_id) {
      const { data: fetchedBatch, error: batchErr } = await supabase
        .from("batches")
        .select("*")
        .eq("id", batch_id)
        .single();

      if (batchErr || !fetchedBatch) {
        console.error("Batch query error:", batchErr?.message);
        return jsonResponse({ error: "Batch not found or access denied" }, 404);
      }
      batchName = fetchedBatch.name ?? null;

      // ---- Daily records (all sessions), paged ----
      const dailyRecords: any[] = [];
      const pageSize = 1000;
      for (let offset = 0; ; offset += pageSize) {
        const { data, error } = await supabase
          .from("daily_records")
          .select(`
            id, record_date, session, shed_number, feed_type, feed_kg,
            water_litre, eggs_collected, eggs_good, eggs_damaged, mortality,
            sample_size, avg_weight_kg, market_price_per_kg,
            egg_price_per_piece, feed_cost, medicine_cost, vaccine_cost,
            others_cost, labour_cost, electricity_cost, transport_cost,
            applied_cost, other_expense_cost, total_cost, remarks, updated_at
          `)
          .eq("batch_id", batch_id)
          .order("record_date", { ascending: false })
          .order("updated_at", { ascending: false, nullsFirst: false })
          .range(offset, offset + pageSize - 1);
        if (error) throw new Error(`daily_records query failed: ${error.message}`);
        dailyRecords.push(...(data ?? []));
        if (!data || data.length < pageSize) break;
      }

      // ---- Batch-level totals and per-day aggregation ----
      let totalMortality = 0;
      let totalFeedKg = 0;
      let totalWaterLitre = 0;
      let totalEggsCollected = 0;
      let totalEggsGood = 0;
      let totalEggsDamaged = 0;
      let dailyRecordsTotalCost = 0;
      let dailyFeedCost = 0;
      let dailyMedicineCost = 0;
      let dailyVaccineCost = 0;
      const feedTypesSet = new Set<string>();
      const dayMap = new Map<string, DayAgg>();

      for (const row of dailyRecords) {
        const key = dateKey(row.record_date);
        const mortality = toNumber(row.mortality);
        const feedKg = toNumber(row.feed_kg);
        const feedCost = toNumber(row.feed_cost);
        const medicineCost = toNumber(row.medicine_cost);
        const vaccineCost = toNumber(row.vaccine_cost);

        totalMortality += mortality;
        totalFeedKg += feedKg;
        totalWaterLitre += toNumber(row.water_litre);
        totalEggsCollected += toNumber(row.eggs_collected);
        totalEggsGood += toNumber(row.eggs_good);
        totalEggsDamaged += toNumber(row.eggs_damaged);
        dailyFeedCost += feedCost;
        dailyMedicineCost += medicineCost;
        dailyVaccineCost += vaccineCost;

        const rowTotalCost = toNumber(row.total_cost);
        const rowCost = rowTotalCost > 0
          ? rowTotalCost
          : feedCost + medicineCost + vaccineCost +
            toNumber(row.others_cost) + toNumber(row.labour_cost) +
            toNumber(row.electricity_cost) + toNumber(row.transport_cost) +
            toNumber(row.applied_cost) + toNumber(row.other_expense_cost);
        dailyRecordsTotalCost += rowCost;

        if (row.feed_type) feedTypesSet.add(String(row.feed_type).trim());
        if (!key) continue;

        let d = dayMap.get(key);
        if (!d) {
          d = {
            date: key, sessions: 0, mortality: 0, feed_kg: 0, water_litre: 0,
            eggs_collected: 0, eggs_good: 0, eggs_damaged: 0,
            weight_num: 0, weight_den: 0, total_cost: 0, remarks: [],
          };
          dayMap.set(key, d);
        }
        d.sessions += 1;
        d.mortality += mortality;
        d.feed_kg += feedKg;
        d.water_litre += toNumber(row.water_litre);
        d.eggs_collected += toNumber(row.eggs_collected);
        d.eggs_good += toNumber(row.eggs_good);
        d.eggs_damaged += toNumber(row.eggs_damaged);
        d.total_cost += rowCost;

        const w = toNumber(row.avg_weight_kg);
        if (w > 0) {
          const s = Math.max(1, toNumber(row.sample_size));
          d.weight_num += w * s;
          d.weight_den += s;
        }
        if (row.remarks) d.remarks.push(String(row.remarks).slice(0, 120));
      }

      const days = Array.from(dayMap.values()).sort((a, b) =>
        a.date < b.date ? -1 : 1
      );

      let latestWeight: number | null = null;
      let latestWeightDate: string | null = null;
      for (let i = days.length - 1; i >= 0; i--) {
        if (days[i].weight_den > 0) {
          latestWeight = round(days[i].weight_num / days[i].weight_den, 3);
          latestWeightDate = days[i].date;
          break;
        }
      }
      const kgPriceRow = dailyRecords.find((r) => toNumber(r.market_price_per_kg) > 0);
      const eggPriceRow = dailyRecords.find((r) => toNumber(r.egg_price_per_piece) > 0);
      const latestMarketPricePerKg = kgPriceRow ? toNumber(kgPriceRow.market_price_per_kg) : null;
      const latestEggPricePerPiece = eggPriceRow ? toNumber(eggPriceRow.egg_price_per_piece) : null;

      // ---- Bird additions ----
      const birdAdditions: any[] = [];
      for (let offset = 0; ; offset += pageSize) {
        const { data, error } = await supabase
          .from("bird_additions")
          .select("quantity, add_date")
          .eq("batch_id", batch_id)
          .order("add_date", { ascending: true })
          .range(offset, offset + pageSize - 1);
        if (error) throw new Error(`bird_additions query failed: ${error.message}`);
        birdAdditions.push(...(data ?? []));
        if (!data || data.length < pageSize) break;
      }
      const recordedAddedBirds = birdAdditions.reduce(
        (sum: number, row: any) => sum + Math.max(0, toNumber(row.quantity)),
        0,
      );
      const additionsFromTable = birdAdditions.length > 0;
      const addedBirds = additionsFromTable
        ? recordedAddedBirds
        : Math.max(0, toNumber(fetchedBatch.additional_birds));

      const addedByDate = new Map<string, number>();
      for (const a of birdAdditions) {
        const k = dateKey(a.add_date);
        if (!k) continue;
        addedByDate.set(k, (addedByDate.get(k) ?? 0) + Math.max(0, toNumber(a.quantity)));
      }

      // ---- Expenses ----
      const expenses: any[] = [];
      for (let offset = 0; ; offset += pageSize) {
        const { data, error } = await supabase
          .from("expenses")
          .select("amount, expense_date, expense_type")
          .eq("batch_id", batch_id)
          .range(offset, offset + pageSize - 1);
        if (error) throw new Error(`expenses query failed: ${error.message}`);
        expenses.push(...(data ?? []));
        if (!data || data.length < pageSize) break;
      }
      const expensesTableTotal = expenses.reduce(
        (sum: number, row: any) => sum + toNumber(row.amount),
        0,
      );

      // ---- Sales (non-reversed) ----
      const sales: any[] = [];
      for (let offset = 0; ; offset += pageSize) {
        const { data, error } = await supabase
          .from("sales")
          .select(
            "sale_date, sale_type, quantity, weight_kg, unit_price, paid_amount, due_amount",
          )
          .eq("batch_id", batch_id)
          .eq("is_reversed", false)
          .order("sale_date", { ascending: true })
          .range(offset, offset + pageSize - 1);
        if (error) throw new Error(`sales query failed: ${error.message}`);
        sales.push(...(data ?? []));
        if (!data || data.length < pageSize) break;
      }

      let totalSales = 0;
      let birdRevenue = 0;
      let eggRevenue = 0;
      let otherRevenue = 0;
      let totalBirdsSold = 0;
      let totalPaid = 0;
      let totalDue = 0;
      let birdSalesMissingWeight = 0;
      let soldWeightKg = 0;
      let birdSalesUndated = 0;
      const soldByDate = new Map<string, number>();

      for (const sale of sales) {
        const quantity = Math.max(0, toNumber(sale.quantity));
        const weight = Math.max(0, toNumber(sale.weight_kg));
        const price = Math.max(0, toNumber(sale.unit_price));
        const type = normalizeSaleType(sale.sale_type);
        let revenue = 0;

        if (isBirdSale(sale.sale_type)) {
          totalBirdsSold += quantity;
          const k = dateKey(sale.sale_date);
          if (k) soldByDate.set(k, (soldByDate.get(k) ?? 0) + quantity);
          else birdSalesUndated += quantity;
          if (weight > 0) {
            revenue = weight * price;
            soldWeightKg += weight;
          } else {
            birdSalesMissingWeight++;
          }
          birdRevenue += revenue;
        } else {
          revenue = quantity * price;
          if (type.includes("egg")) eggRevenue += revenue;
          else otherRevenue += revenue;
        }
        totalSales += revenue;
        totalPaid += toNumber(sale.paid_amount);
        totalDue += toNumber(sale.due_amount);
      }

      // ---- Flock numbers ----
      const flockAgeDays = calcFlockAgeDays(fetchedBatch.start_date);
      const initialBirds = Math.max(0, toNumber(fetchedBatch.initial_birds));
      const totalFlock = initialBirds + addedBirds;
      const currentLiveBirds = Math.max(
        0,
        totalFlock - totalMortality - totalBirdsSold,
      );
      const mortalityRate = totalFlock > 0
        ? Number(((totalMortality / totalFlock) * 100).toFixed(2))
        : 0;

      const batchIsLayer = isLayerBatch(
        fetchedBatch.production_type,
        fetchedBatch.production_category,
      );
      const batchIsBroiler = isBroilerBatch(
        fetchedBatch.production_type,
        fetchedBatch.production_category,
      );

      // =====================================================
      // DAILY-BASED METRICS (all 3 sessions merged per date)
      // =====================================================
      const timeline: DayTimeline[] = [];
      const timelineIndex = new Map<string, number>();
      let birdDays = 0;
      let recordedDayCount = 0;
      let missingDayCount = 0;
      let incompleteSessionDays = 0;
      const incompleteDates: string[] = [];

      if (days.length > 0) {
        const firstMs = keyToMs(days[0].date);
        const lastMs = keyToMs(days[days.length - 1].date);

        let running = initialBirds;
        for (const [k, q] of addedByDate) if (keyToMs(k) < firstMs) running += q;
        for (const [k, q] of soldByDate) if (keyToMs(k) < firstMs) running -= q;
        running = Math.max(0, running);
        if (!additionsFromTable) running += addedBirds;

        for (let ms = firstMs; ms <= lastMs; ms += DAY_MS) {
          const k = msToKey(ms);
          const rec = dayMap.get(k);
          const added = addedByDate.get(k) ?? 0;
          const sold = soldByDate.get(k) ?? 0;
          const deaths = rec ? rec.mortality : 0;
          const opening = running;
          const closing = Math.max(0, opening + added - deaths - sold);

          timelineIndex.set(k, timeline.length);
          timeline.push({
            date: k, has_record: !!rec, opening, added, deaths, sold, closing,
          });
          running = closing;

          if (rec) {
            recordedDayCount++;
            birdDays += closing;
            if (rec.sessions < SESSIONS_PER_DAY) {
              incompleteSessionDays++;
              if (incompleteDates.length < 10) incompleteDates.push(k);
            }
          } else {
            missingDayCount++;
          }
        }
      }

      const correctedFeedPerBirdPerDay = birdDays > 0
        ? Number((totalFeedKg / birdDays).toFixed(4))
        : null;

      // FCR (broiler): total feed / (live weight + sold weight - starting weight)
      let fcrEstimate: number | null = null;
      if (batchIsBroiler && latestWeight && latestWeight > 0.04 && totalFeedKg > 0) {
        const liveWeightKg = currentLiveBirds * latestWeight;
        const startWeightTotal = totalFlock * 0.04;
        const gainKg = liveWeightKg + soldWeightKg - startWeightTotal;
        if (gainKg > 0) fcrEstimate = Number((totalFeedKg / gainKg).toFixed(2));
      }

      // Weekly mortality: 7 calendar-day windows ending at the last recorded day
      const weeklyMortality: Array<{
        week_ending: string;
        days_with_records: number;
        deaths: number;
        feed_kg: number;
        opening_birds: number;
        death_rate_percent: number | null;
      }> = [];
      const n = timeline.length;
      const weeksToReport = Math.min(4, Math.ceil(n / 7));
      for (let w = 0; w < weeksToReport; w++) {
        const endIdx = n - 1 - w * 7;
        const startIdx = Math.max(0, endIdx - 6);
        const slice = timeline.slice(startIdx, endIdx + 1);
        const deaths = slice.reduce((s, t) => s + t.deaths, 0);
        const feed = slice.reduce((s, t) => s + (dayMap.get(t.date)?.feed_kg ?? 0), 0);
        const opening = slice[0].opening + slice[0].added;
        weeklyMortality.push({
          week_ending: slice[slice.length - 1].date,
          days_with_records: slice.filter((t) => t.has_record).length,
          deaths,
          feed_kg: Number(feed.toFixed(1)),
          opening_birds: opening,
          death_rate_percent: opening > 0
            ? Number(((deaths / opening) * 100).toFixed(2))
            : null,
        });
      }
      weeklyMortality.reverse();

      // Mortality trend: last 14 calendar days vs previous 14
      const recent14 = timeline.slice(Math.max(0, n - 14));
      const prior14 = timeline.slice(Math.max(0, n - 28), Math.max(0, n - 14));
      const recentDeaths = recent14.reduce((s, t) => s + t.deaths, 0);
      const priorDeaths = prior14.reduce((s, t) => s + t.deaths, 0);
      let mortalityTrend: string;
      if (prior14.length === 0) {
        mortalityTrend = "no prior period to compare (রেকর্ডে নেই)";
      } else if (priorDeaths === 0 && recentDeaths === 0) {
        mortalityTrend = "stable (no deaths in both periods)";
      } else if (priorDeaths === 0) {
        mortalityTrend =
          `RISE — ${recentDeaths} deaths in last 14 days vs 0 in previous 14 days`;
      } else if (recentDeaths > priorDeaths * 1.5) {
        mortalityTrend =
          `RISE — ${recentDeaths} deaths vs ${priorDeaths} in previous 14 days`;
      } else if (recentDeaths < priorDeaths * 0.6) {
        mortalityTrend =
          `FALLING — ${recentDeaths} deaths vs ${priorDeaths} in previous 14 days`;
      } else {
        mortalityTrend =
          `stable — ${recentDeaths} deaths vs ${priorDeaths} in previous 14 days`;
      }

      // Egg metrics (layer): last 7 calendar days, recorded days only
      let layRatePercent: number | null = null;
      let collectionRatePercent: number | null = null;
      let eggsPerBirdPerDay: number | null = null;
      let layDaysUsed = 0;
      if (batchIsLayer) {
        const last7 = timeline.slice(Math.max(0, n - 7)).filter((t) => t.has_record);
        layDaysUsed = last7.length;
        const bd = last7.reduce((s, t) => s + t.closing, 0);
        const good = last7.reduce((s, t) => s + (dayMap.get(t.date)?.eggs_good ?? 0), 0);
        const coll = last7.reduce((s, t) => s + (dayMap.get(t.date)?.eggs_collected ?? 0), 0);
        if (bd > 0) {
          layRatePercent = Number(((good / bd) * 100).toFixed(1));
          collectionRatePercent = Number(((coll / bd) * 100).toFixed(1));
          eggsPerBirdPerDay = Number((good / bd).toFixed(3));
        }
      }

      // Recent daily logs: last 14 recorded days, sessions merged
      const recentDailyLogs = days.slice(-14).reverse().map((d) => {
        const idx = timelineIndex.get(d.date);
        const t = idx !== undefined ? timeline[idx] : undefined;
        return {
          date: d.date,
          sessions_recorded: d.sessions,
          mortality: d.mortality,
          feed_kg: Number(d.feed_kg.toFixed(2)),
          water_litre: Number(d.water_litre.toFixed(1)),
          eggs_collected: d.eggs_collected,
          eggs_good: d.eggs_good,
          eggs_damaged: d.eggs_damaged,
          avg_weight_kg: d.weight_den > 0
            ? round(d.weight_num / d.weight_den, 3)
            : null,
          total_cost: Number(d.total_cost.toFixed(2)),
          live_birds_end_of_day: t ? t.closing : null,
          remarks: d.remarks.length ? d.remarks.join(" | ") : null,
        };
      });

      dbFacts = {
        batch_name: fetchedBatch.name,
        production_type: fetchedBatch.production_type,
        production_category: fetchedBatch.production_category,
        breed: fetchedBatch.breed,
        is_layer_batch: batchIsLayer,
        is_broiler_batch: batchIsBroiler,
        start_date: fetchedBatch.start_date,
        flock_age_days: flockAgeDays,
        initial_birds: initialBirds,
        additional_birds: addedBirds,
        additional_birds_source: additionsFromTable
          ? "bird_additions table"
          : "batches.additional_birds fallback",
        total_flock_birds: totalFlock,
        total_mortality: totalMortality,
        total_birds_sold: totalBirdsSold,
        bird_sales_without_date: birdSalesUndated,
        current_live_birds: currentLiveBirds,
        mortality_rate_percent: mortalityRate,

        sessions_expected_per_day: SESSIONS_PER_DAY,
        days_with_records: recordedDayCount,
        days_missing_records_in_range: missingDayCount,
        days_with_incomplete_sessions: incompleteSessionDays,
        incomplete_session_dates_sample: incompleteDates.join(", ") || "none",
        bird_days_total: birdDays,
        feed_per_bird_per_day_corrected_kg: correctedFeedPerBirdPerDay,
        fcr_estimate: fcrEstimate,
        fcr_note: batchIsBroiler
          ? "(অনুমান) শেষ নমুনা ওজন, বিক্রিত ওজন ও মোট ফিড থেকে হিসাব; নিয়মিত ওজন রেকর্ড থাকলে নির্ভুল হবে"
          : "প্রযোজ্য নয় (layer বা অন্যান্য)",
        latest_weight_date: latestWeightDate,
        weekly_mortality_trend_oldest_first: weeklyMortality,
        mortality_trend_last14_vs_prior14: mortalityTrend,
        lay_rate_percent_last7: layRatePercent,
        collection_rate_percent_last7: collectionRatePercent,
        eggs_per_bird_per_day: eggsPerBirdPerDay,
        lay_rate_days_used: layDaysUsed,

        total_feed_kg: Number(totalFeedKg.toFixed(2)),
        total_water_litre: Number(totalWaterLitre.toFixed(2)),
        feed_types_used: Array.from(feedTypesSet).join(", ") || "N/A",
        total_eggs_collected: totalEggsCollected,
        total_eggs_good: totalEggsGood,
        total_eggs_damaged: totalEggsDamaged,
        latest_avg_weight_kg: latestWeight,
        latest_market_price_per_kg: latestMarketPricePerKg,
        latest_egg_price_per_piece: latestEggPricePerPiece,
        daily_records_feed_cost: dailyFeedCost,
        daily_records_medicine_cost: dailyMedicineCost,
        daily_records_vaccine_cost: dailyVaccineCost,
        daily_records_total_cost: dailyRecordsTotalCost,
        expenses_table_total: expensesTableTotal,
        sales_revenue_calculated: totalSales,
        bird_sales_revenue: birdRevenue,
        egg_sales_revenue: eggRevenue,
        other_sales_revenue_litter_etc: otherRevenue,
        sales_paid_amount: totalPaid,
        sales_due_amount: totalDue,
        sold_weight_kg: Number(soldWeightKg.toFixed(2)),
        bird_sales_missing_weight_count: birdSalesMissingWeight,
        recent_14_daily_logs: recentDailyLogs,
      };
    }

    // Database facts come last so client facts cannot overwrite them.
    const mergedFacts: Record<string, unknown> = { ...clientFacts, ...dbFacts };
    const factsText = factsToPrompt(mergedFacts);
    const finalScreenTitle = batchName || screenTitle;

    const systemPrompt = `
You are "Rately Farms AI Advisor", an expert poultry consultant for Bangladesh.
${SCREEN_ROLE[screen] ?? SCREEN_ROLE.general}

HARD RULES:
1. Use only the supplied DATA. Never invent farm figures.
2. If required data is missing, say "রেকর্ডে নেই".
3. If you estimate, label it exactly as "(অনুমান)".
4. Never present a future projection as certain.
5. Reply in polite, simple Bengali when the question is Bengali. Otherwise reply in English.
6. Think before answering. First work out what the numbers actually indicate, then give a clear verdict and up to 3 practical actions. Explain the reasoning behind the verdict in one short sentence so the farmer understands why. If the data shows a trend or anomaly, name it explicitly.
7. Use a small table only when numerical comparison is useful.
8. If disease is suspected or mortality is alarming, recommend contacting a qualified veterinarian.
9. Do not treat client-provided context as independently verified database records.
10. Do not add eggs_collected, eggs_good and eggs_damaged together. They may describe overlapping counts.
11. Do not add daily_records_total_cost and expenses_table_total together unless their accounting relationship is confirmed.
12. Sales revenue is calculated from sale quantity/weight and unit price. Paid and due amounts are separate figures.
13. Do not calculate a bird sale's revenue when its weight is missing. State that the weight record is missing.
14. Current live birds are calculated from initial birds + additional birds - mortality - birds sold. Do not subtract reversed sales.
15. Always check mortality_trend_last14_vs_prior14 and feed_per_bird_per_day_corrected_kg before commenting on flock health. A rising mortality trend matters more than the overall mortality rate.
16. FCR (fcr_estimate) is only meaningful for broiler batches. Do not report FCR for layer or other batch types.
17. Lay rate (lay_rate_percent_last7) is only meaningful for layer batches. Do not report it for broiler batches.
18. Use feed_per_bird_per_day_corrected_kg (daily bird-days based), not any older feed-per-bird figure.
19. If fcr_estimate is present, always mention it is an estimate "(অনুমান)" and note that regular weighing data would make it accurate.
20. Weekly death_rate_percent above 1% warrants a warning. Above 2% is urgent — recommend immediate veterinary consultation.
21. Each day normally has ${SESSIONS_PER_DAY} sessions, already merged into one daily figure. If days_with_incomplete_sessions or days_missing_records_in_range is above 0, mention that some daily totals may be understated.
SCREEN: ${screen} — ${finalScreenTitle}
DATA:
${factsText}
`;

    // Conversation history: must start with a user turn.
    const contents: Array<{ role: string; parts: Array<{ text: string }> }> = [];
    if (Array.isArray(history)) {
      for (const h of history.slice(-20)) {
        if (!h || typeof h.content !== "string" || !h.content.trim()) continue;
        const content = h.content.slice(0, 4000);
        if (h.role === "assistant") {
          if (contents.length === 0) continue;
          contents.push({ role: "model", parts: [{ text: content }] });
        } else if (h.role === "user") {
          contents.push({ role: "user", parts: [{ text: content }] });
        }
      }
    }
    contents.push({ role: "user", parts: [{ text: question.trim() }] });

    const geminiUrl =
      `https://generativelanguage.googleapis.com/v1beta/models/${geminiModel}:streamGenerateContent?alt=sse`;

    const geminiResp = await fetch(geminiUrl, {
      method: "POST",
      headers: {
        "Content-Type": "application/json",
        "x-goog-api-key": geminiApiKey,
      },
      body: JSON.stringify({
        systemInstruction: { parts: [{ text: systemPrompt }] },
        contents,
        generationConfig: {
          temperature: 0.4,
          maxOutputTokens: 4096,
          topP: 0.95,
        },
      }),
    });

    if (!geminiResp.ok || !geminiResp.body) {
      const errText = await geminiResp.text();
      console.error("Gemini API error:", errText);
      return jsonResponse(
        {
          error: `Gemini API Error (${geminiModel})`,
          details: errText.slice(0, 2000),
        },
        geminiResp.status,
      );
    }

    const reader = geminiResp.body.getReader();
    const decoder = new TextDecoder();
    const encoder = new TextEncoder();

    const stream = new ReadableStream<Uint8Array>({
      async start(controller) {
        let buffer = "";
        const processLine = (line: string) => {
          const trimmed = line.trim();
          if (!trimmed.startsWith("data:")) return;
          const jsonStr = trimmed.slice(5).trim();
          if (!jsonStr || jsonStr === "[DONE]") return;
          try {
            const parsed = JSON.parse(jsonStr);
            const parts = parsed.candidates?.[0]?.content?.parts ?? [];
            for (const part of parts) {
              if (typeof part.text === "string" && part.text) {
                controller.enqueue(encoder.encode(part.text));
              }
            }
          } catch (err) {
            console.error("Gemini SSE parse error:", err);
          }
        };

        try {
          while (true) {
            const { done, value } = await reader.read();
            if (done) break;
            buffer += decoder.decode(value, { stream: true });
            const lines = buffer.split("\n");
            buffer = lines.pop() ?? "";
            for (const line of lines) processLine(line);
          }
          buffer += decoder.decode();
          if (buffer.trim()) processLine(buffer);
          controller.close();
        } catch (err) {
          console.error("Gemini stream error:", err);
          try {
            controller.error(err);
          } catch (_) { /* already closed */ }
        } finally {
          try {
            reader.releaseLock();
          } catch (_) { /* ignore */ }
        }
      },
      async cancel() {
        try {
          await reader.cancel();
        } catch (_) { /* ignore */ }
      },
    });

    return new Response(stream, {
      headers: {
        ...corsHeaders,
        "Content-Type": "text/plain; charset=utf-8",
        "Cache-Control": "no-cache, no-transform",
        "X-Content-Type-Options": "nosniff",
      },
    });
  } catch (err) {
    console.error("AI Advisor Edge Function error:", err);
    return jsonResponse(
      { error: err instanceof Error ? err.message : "Internal server error" },
      500,
    );
  }
});
