// Setup type definitions for Deno runtime
import "jsr:@supabase/functions-js/edge-runtime.d.ts";
import { createClient } from "jsr:@supabase/supabase-js@2";

const corsHeaders = {
  "Access-Control-Allow-Origin": "*",
  "Access-Control-Allow-Headers":
    "authorization, x-client-info, apikey, content-type",
  "Access-Control-Allow-Methods": "POST, OPTIONS",
};

const SCREEN_ROLE: Record<string, string> = {
  general:
    "You are a practical poultry-farming advisor for a Bangladeshi farm. Answer general management, biosecurity, feed and market questions.",

  batchList:
    "You are reviewing the farmer's whole batch portfolio. Compare batches and identify risks using only the supplied data.",

  batchDetail:
    "You are reviewing one batch's performance, mortality, feed use, growth and financial position. Give practical actions.",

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

function jsonResponse(
  data: Record<string, unknown>,
  status = 200,
): Response {
  return new Response(JSON.stringify(data), {
    status,
    headers: {
      ...corsHeaders,
      "Content-Type": "application/json",
    },
  });
}

function factsToPrompt(
  facts: Record<string, unknown> | undefined,
): string {
  if (!facts || Object.keys(facts).length === 0) {
    return "- No records provided";
  }

  const lines: string[] = [];

  for (const [key, value] of Object.entries(facts)) {
    if (
      value === null ||
      value === undefined ||
      value === ""
    ) {
      continue;
    }

    const label = key.replace(/_/g, " ");

    if (typeof value === "object") {
      lines.push(`- ${label}: ${JSON.stringify(value)}`);
    } else {
      lines.push(`- ${label}: ${value}`);
    }
  }

  return lines.length
    ? lines.join("\n")
    : "- No records provided";
}

function calcFlockAgeDays(
  startDateStr: string | null | undefined,
): number {
  if (!startDateStr) return 0;

  const match = /^(\d{4})-(\d{2})-(\d{2})/.exec(
    startDateStr.trim(),
  );

  if (!match) return 0;

  const year = Number(match[1]);
  const month = Number(match[2]) - 1;
  const day = Number(match[3]);

  const startMs = Date.UTC(year, month, day);

  const now = new Date();

  const todayUtcMs = Date.UTC(
    now.getUTCFullYear(),
    now.getUTCMonth(),
    now.getUTCDate(),
  );

  return Math.max(
    1,
    Math.floor((todayUtcMs - startMs) / 86_400_000) + 1,
  );
}

function toNumber(value: unknown): number {
  const n = Number(value ?? 0);
  return Number.isFinite(n) ? n : 0;
}

function normalizeSaleType(value: unknown): string {
  return String(value ?? "")
    .trim()
    .toLowerCase()
    .replace(/[\s-]+/g, "_");
}

function isBirdSale(value: unknown): boolean {
  const type = normalizeSaleType(value);

  return [
    "bird",
    "birds",
    "live_bird",
    "live_birds",
    "chicken",
    "chickens",
  ].includes(type);
}

Deno.serve(async (req) => {
  // 1. CORS
  if (req.method === "OPTIONS") {
    return new Response("ok", {
      headers: corsHeaders,
    });
  }

  if (req.method !== "POST") {
    return jsonResponse(
      { error: "Only POST requests are allowed" },
      405,
    );
  }

  try {
    // 2. Authentication
    const authHeader = req.headers.get("Authorization");

    if (!authHeader) {
      return jsonResponse(
        { error: "Missing Authorization header" },
        401,
      );
    }

    // 3. Environment variables
    const supabaseUrl = Deno.env.get("SUPABASE_URL");
    const supabaseAnonKey = Deno.env.get("SUPABASE_ANON_KEY");
    const geminiApiKey = Deno.env.get("GEMINI_API_KEY");

    const geminiModel =
      Deno.env.get("GEMINI_MODEL") ||
      "gemini-3.5-flash-lite";

    if (!supabaseUrl || !supabaseAnonKey) {
      return jsonResponse(
        { error: "Supabase environment variables are missing" },
        500,
      );
    }

    if (!geminiApiKey) {
      return jsonResponse(
        { error: "GEMINI_API_KEY is not configured on server" },
        500,
      );
    }

    // 4. Supabase client using the caller's JWT.
    // RLS remains active. Do not replace anon key with service role.
    const supabase = createClient(
      supabaseUrl,
      supabaseAnonKey,
      {
        global: {
          headers: {
            Authorization: authHeader,
          },
        },
      },
    );

    const {
      data: { user },
      error: authErr,
    } = await supabase.auth.getUser();

    if (authErr || !user) {
      return jsonResponse(
        { error: "Unauthorized user" },
        401,
      );
    }

    // 5. Request body
    let body: any;

    try {
      body = await req.json();
    } catch {
      return jsonResponse(
        { error: "Invalid JSON request body" },
        400,
      );
    }

    if (!body || typeof body !== "object" || Array.isArray(body)) {
      return jsonResponse(
        { error: "Invalid request body" },
        400,
      );
    }

    const {
      batch_id,
      question,
      history,
      screen_context,
    } = body;

    if (
      typeof question !== "string" ||
      !question.trim()
    ) {
      return jsonResponse(
        { error: "question is required" },
        400,
      );
    }

    if (question.length > 4000) {
      return jsonResponse(
        { error: "Question is too long (maximum 4000 characters)" },
        400,
      );
    }

    if (
      batch_id !== undefined &&
      batch_id !== null &&
      (
        typeof batch_id !== "string" ||
        !/^[0-9a-f]{8}-[0-9a-f]{4}-[0-9a-f]{4}-[0-9a-f]{4}-[0-9a-f]{12}$/i.test(batch_id)
      )
    ) {
      return jsonResponse(
        { error: "Invalid batch_id" },
        400,
      );
    }

    if (
      !batch_id &&
      (
        !screen_context ||
        typeof screen_context !== "object" ||
        Array.isArray(screen_context)
      )
    ) {
      return jsonResponse(
        { error: "batch_id or screen_context is required" },
        400,
      );
    }

    if (
      screen_context?.facts !== undefined &&
      (
        !screen_context.facts ||
        typeof screen_context.facts !== "object" ||
        Array.isArray(screen_context.facts)
      )
    ) {
      return jsonResponse(
        { error: "screen_context.facts must be an object" },
        400,
      );
    }

    // 6. Screen selection
    const requestedScreen = screen_context?.screen;

    const screen =
      typeof requestedScreen === "string" &&
      ALLOWED_SCREENS.has(requestedScreen)
        ? requestedScreen
        : batch_id
          ? "batchDetail"
          : "general";

    const screenTitle =
      typeof screen_context?.title === "string"
        ? screen_context.title.slice(0, 150)
        : "Rately Farms";

    // Client-provided facts are context, not verified database records.
    const clientFacts: Record<string, unknown> =
      screen_context?.facts ?? {};

    let dbFacts: Record<string, unknown> = {};
    let batchName: string | null = null;

    // 7. Fetch batch data
    if (batch_id) {
      const { data: fetchedBatch, error: batchErr } =
        await supabase
          .from("batches")
          .select("*")
          .eq("id", batch_id)
          .single();

      if (batchErr || !fetchedBatch) {
        console.error("Batch query error:", batchErr?.message);

        return jsonResponse(
          { error: "Batch not found or access denied" },
          404,
        );
      }

      batchName = fetchedBatch.name ?? null;

      // 8. Fetch all daily records in pages
      const dailyRecords: any[] = [];
      const pageSize = 1000;

      for (let offset = 0; ; offset += pageSize) {
        const { data, error } = await supabase
          .from("daily_records")
          .select(`
            id,
            record_date,
            session,
            shed_number,
            feed_type,
            feed_kg,
            water_litre,
            eggs_collected,
            eggs_good,
            eggs_damaged,
            mortality,
            sample_size,
            avg_weight_kg,
            market_price_per_kg,
            egg_price_per_piece,
            feed_cost,
            medicine_cost,
            vaccine_cost,
            others_cost,
            labour_cost,
            electricity_cost,
            transport_cost,
            applied_cost,
            other_expense_cost,
            total_cost,
            remarks,
            updated_at
          `)
          .eq("batch_id", batch_id)
          .order("record_date", { ascending: false })
          .order("updated_at", {
            ascending: false,
            nullsFirst: false,
          })
          .range(offset, offset + pageSize - 1);

        if (error) {
          throw new Error(
            `daily_records query failed: ${error.message}`,
          );
        }

        dailyRecords.push(...(data ?? []));

        if (!data || data.length < pageSize) break;
      }

      // 9. Daily record calculations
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

      for (const row of dailyRecords) {
        totalMortality += toNumber(row.mortality);
        totalFeedKg += toNumber(row.feed_kg);
        totalWaterLitre += toNumber(row.water_litre);

        totalEggsCollected += toNumber(row.eggs_collected);
        totalEggsGood += toNumber(row.eggs_good);
        totalEggsDamaged += toNumber(row.eggs_damaged);

        const feedCost = toNumber(row.feed_cost);
        const medicineCost = toNumber(row.medicine_cost);
        const vaccineCost = toNumber(row.vaccine_cost);

        dailyFeedCost += feedCost;
        dailyMedicineCost += medicineCost;
        dailyVaccineCost += vaccineCost;

        const rowTotalCost = toNumber(row.total_cost);

        if (rowTotalCost > 0) {
          dailyRecordsTotalCost += rowTotalCost;
        } else {
          dailyRecordsTotalCost +=
            feedCost +
            medicineCost +
            vaccineCost +
            toNumber(row.others_cost) +
            toNumber(row.labour_cost) +
            toNumber(row.electricity_cost) +
            toNumber(row.transport_cost) +
            toNumber(row.applied_cost) +
            toNumber(row.other_expense_cost);
        }

        if (row.feed_type) {
          feedTypesSet.add(String(row.feed_type).trim());
        }
      }

      // Latest available weight and prices
      const weightRow = dailyRecords.find(
        (r) => toNumber(r.avg_weight_kg) > 0,
      );

      const kgPriceRow = dailyRecords.find(
        (r) => toNumber(r.market_price_per_kg) > 0,
      );

      const eggPriceRow = dailyRecords.find(
        (r) => toNumber(r.egg_price_per_piece) > 0,
      );

      const latestWeight = weightRow
        ? toNumber(weightRow.avg_weight_kg)
        : null;

      const latestMarketPricePerKg = kgPriceRow
        ? toNumber(kgPriceRow.market_price_per_kg)
        : null;

      const latestEggPricePerPiece = eggPriceRow
        ? toNumber(eggPriceRow.egg_price_per_piece)
        : null;

      // 10. Bird additions
      const birdAdditions: any[] = [];

      for (let offset = 0; ; offset += pageSize) {
        const { data, error } = await supabase
          .from("bird_additions")
          .select("quantity, add_date")
          .eq("batch_id", batch_id)
          .order("add_date", { ascending: true })
          .range(offset, offset + pageSize - 1);

        if (error) {
          throw new Error(
            `bird_additions query failed: ${error.message}`,
          );
        }

        birdAdditions.push(...(data ?? []));

        if (!data || data.length < pageSize) break;
      }

      const recordedAddedBirds = birdAdditions.reduce(
        (sum: number, row: any) =>
          sum + Math.max(0, toNumber(row.quantity)),
        0,
      );

      // If addition records exist, use their sum.
      // Otherwise use the batch's stored fallback value.
      const addedBirds =
        birdAdditions.length > 0
          ? recordedAddedBirds
          : Math.max(0, toNumber(fetchedBatch.additional_birds));

      // 11. Expenses
      let expenses: any[] = [];

      for (let offset = 0; ; offset += pageSize) {
        const { data, error } = await supabase
          .from("expenses")
          .select("amount, expense_date, expense_type")
          .eq("batch_id", batch_id)
          .range(offset, offset + pageSize - 1);

        if (error) {
          throw new Error(
            `expenses query failed: ${error.message}`,
          );
        }

        expenses.push(...(data ?? []));

        if (!data || data.length < pageSize) break;
      }

      const expensesTableTotal = expenses.reduce(
        (sum: number, row: any) =>
          sum + toNumber(row.amount),
        0,
      );

      // 12. Sales (ignore reversed sales)
      const sales: any[] = [];

      for (let offset = 0; ; offset += pageSize) {
        const { data, error } = await supabase
          .from("sales")
          .select(`
            sale_type,
            quantity,
            weight_kg,
            unit_price,
            paid_amount,
            due_amount,
            is_reversed
          `)
          .eq("batch_id", batch_id)
          .or("is_reversed.is.null,is_reversed.eq.false")
          .range(offset, offset + pageSize - 1);

        if (error) {
          throw new Error(
            `sales query failed: ${error.message}`,
          );
        }

        sales.push(...(data ?? []));

        if (!data || data.length < pageSize) break;
      }

      let totalSales = 0;
      let totalBirdsSold = 0;
      let totalPaid = 0;
      let totalDue = 0;
      let birdSalesMissingWeight = 0;

      for (const sale of sales) {
        const quantity = Math.max(0, toNumber(sale.quantity));
        const weight = Math.max(0, toNumber(sale.weight_kg));
        const price = Math.max(0, toNumber(sale.unit_price));

        const birdSale = isBirdSale(sale.sale_type);

        let revenue = 0;

        if (birdSale) {
          totalBirdsSold += quantity;

          if (weight > 0) {
            revenue = weight * price;
          } else {
            birdSalesMissingWeight++;
          }
        } else {
          revenue = quantity * price;
        }

        totalSales += revenue;
        totalPaid += toNumber(sale.paid_amount);
        totalDue += toNumber(sale.due_amount);
      }

      // 13. Flock calculations
      const flockAgeDays = calcFlockAgeDays(
        fetchedBatch.start_date,
      );

      const initialBirds = Math.max(
        0,
        toNumber(fetchedBatch.initial_birds),
      );

      const totalFlock = initialBirds + addedBirds;

      const currentLiveBirds = Math.max(
        0,
        totalFlock - totalMortality - totalBirdsSold,
      );

      const mortalityRate =
        totalFlock > 0
          ? Number(
              ((totalMortality / totalFlock) * 100).toFixed(2),
            )
          : 0;

      // 14. Recent daily logs
      const recentDailyLogs = dailyRecords
        .slice(0, 5)
        .map((r: any) => ({
          date: r.record_date,
          session: r.session,
          mortality: toNumber(r.mortality),
          feed_kg: toNumber(r.feed_kg),
          water_litre: toNumber(r.water_litre),
          eggs_collected: toNumber(r.eggs_collected),
          eggs_good: toNumber(r.eggs_good),
          eggs_damaged: toNumber(r.eggs_damaged),
          avg_weight_kg: toNumber(r.avg_weight_kg),
          sample_size: toNumber(r.sample_size),
          total_cost: toNumber(r.total_cost),
          remarks: r.remarks ?? null,
        }));

      // 15. Verified database facts
      dbFacts = {
        batch_name: fetchedBatch.name,
        production_type: fetchedBatch.production_type,
        production_category: fetchedBatch.production_category,
        breed: fetchedBatch.breed,

        start_date: fetchedBatch.start_date,
        flock_age_days: flockAgeDays,

        initial_birds: initialBirds,
        additional_birds: addedBirds,
        additional_birds_source:
          birdAdditions.length > 0
            ? "bird_additions table"
            : "batches.additional_birds fallback",

        total_flock_birds: totalFlock,
        total_mortality: totalMortality,
        total_birds_sold: totalBirdsSold,
        current_live_birds: currentLiveBirds,
        mortality_rate_percent: mortalityRate,

        total_feed_kg: Number(totalFeedKg.toFixed(2)),
        total_water_litre: Number(totalWaterLitre.toFixed(2)),
        feed_types_used:
          Array.from(feedTypesSet).join(", ") || "N/A",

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
        sales_paid_amount: totalPaid,
        sales_due_amount: totalDue,
        bird_sales_missing_weight_count: birdSalesMissingWeight,

        recent_5_daily_logs: recentDailyLogs,
      };
    }

    // 16. Merge facts.
    // Database facts come last, so client facts cannot overwrite them.
    const mergedFacts: Record<string, unknown> = {
      ...clientFacts,
      ...dbFacts,
    };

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
6. Keep answers concise: one-line verdict followed by up to 3 practical actions.
7. Use a small table only when numerical comparison is useful.
8. If disease is suspected or mortality is alarming, recommend contacting a qualified veterinarian.
9. Do not treat client-provided context as independently verified database records.
10. Do not add eggs_collected, eggs_good and eggs_damaged together. They may describe overlapping counts.
11. Do not add daily_records_total_cost and expenses_table_total together unless their accounting relationship is confirmed.
12. Sales revenue is calculated from sale quantity/weight and unit price. Paid and due amounts are separate figures.
13. Do not calculate a bird sale's revenue when its weight is missing. State that the weight record is missing.
14. Current live birds are calculated from initial birds + additional birds - mortality - birds sold. Do not subtract reversed sales.

SCREEN: ${screen} — ${finalScreenTitle}

DATA:
${factsText}
`;

    // 17. Conversation history validation
    const contents: Array<{
      role: string;
      parts: Array<{ text: string }>;
    }> = [];

    if (Array.isArray(history)) {
      for (const h of history.slice(-20)) {
        if (
          !h ||
          typeof h.content !== "string" ||
          !h.content.trim()
        ) {
          continue;
        }

        const content = h.content.slice(0, 4000);

        if (h.role === "assistant") {
          contents.push({
            role: "model",
            parts: [{ text: content }],
          });
        } else if (h.role === "user") {
          contents.push({
            role: "user",
            parts: [{ text: content }],
          });
        }
      }
    }

    contents.push({
      role: "user",
      parts: [{ text: question.trim() }],
    });

    // 18. Gemini streaming request
    const geminiUrl =
      `https://generativelanguage.googleapis.com/v1beta/models/${geminiModel}:streamGenerateContent?alt=sse`;

    const geminiResp = await fetch(geminiUrl, {
      method: "POST",
      headers: {
        "Content-Type": "application/json",
        "x-goog-api-key": geminiApiKey,
      },
      body: JSON.stringify({
        systemInstruction: {
          parts: [{ text: systemPrompt }],
        },
        contents,
        generationConfig: {
          temperature: 0.3,
          maxOutputTokens: 1024,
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

    // 19. Transform Gemini SSE into plain text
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

            const parts =
              parsed.candidates?.[0]?.content?.parts ?? [];

            for (const part of parts) {
              if (typeof part.text === "string" && part.text) {
                controller.enqueue(
                  encoder.encode(part.text),
                );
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

            buffer += decoder.decode(value, {
              stream: true,
            });

            const lines = buffer.split("\n");

            buffer = lines.pop() ?? "";

            for (const line of lines) {
              processLine(line);
            }
          }

          // Flush remaining decoder bytes
          buffer += decoder.decode();

          // Process the final incomplete line
          if (buffer.trim()) {
            processLine(buffer);
          }

          controller.close();
        } catch (err) {
          console.error("Gemini stream error:", err);

          try {
            controller.error(err);
          } catch (_) {
            // Stream already closed or cancelled
          }
        } finally {
          try {
            reader.releaseLock();
          } catch (_) {
            // Ignore release errors
          }
        }
      },

      async cancel() {
        try {
          await reader.cancel();
        } catch (_) {
          // Ignore cancellation errors
        }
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
      {
        error: err instanceof Error
          ? err.message
          : "Internal server error",
      },
      500,
    );
  }
});
