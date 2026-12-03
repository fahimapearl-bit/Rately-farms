// Setup type definitions for Deno runtime
import "jsr:@supabase/functions-js/edge-runtime.d.ts";
import { createClient } from "jsr:@supabase/supabase-js@2";

const corsHeaders = {
  "Access-Control-Allow-Origin": "*",
  "Access-Control-Allow-Headers":
    "authorization, x-client-info, apikey, content-type",
};

Deno.serve(async (req) => {
  // 1. Handle CORS preflight
  if (req.method === "OPTIONS") {
    return new Response("ok", { headers: corsHeaders });
  }

  try {
    const authHeader = req.headers.get("Authorization");
    if (!authHeader) {
      return new Response(
        JSON.stringify({ error: "Missing Authorization header" }),
        {
          status: 401,
          headers: { ...corsHeaders, "Content-Type": "application/json" },
        }
      );
    }

    // 2. Initialize Supabase Client & Environment Variables
    const supabaseUrl = Deno.env.get("SUPABASE_URL") ?? "";
    const supabaseAnonKey = Deno.env.get("SUPABASE_ANON_KEY") ?? "";
    const geminiApiKey = Deno.env.get("GEMINI_API_KEY");
    const geminiModel = Deno.env.get("GEMINI_MODEL") || "gemini-3.5-flash-lite";

    if (!geminiApiKey) {
      return new Response(
        JSON.stringify({ error: "GEMINI_API_KEY is not configured on server" }),
        {
          status: 500,
          headers: { ...corsHeaders, "Content-Type": "application/json" },
        }
      );
    }

    const supabase = createClient(supabaseUrl, supabaseAnonKey, {
      global: { headers: { Authorization: authHeader } },
    });

    // Verify authenticated user
    const {
      data: { user },
      error: authErr,
    } = await supabase.auth.getUser();
    if (authErr || !user) {
      return new Response(JSON.stringify({ error: "Unauthorized user" }), {
        status: 401,
        headers: { ...corsHeaders, "Content-Type": "application/json" },
      });
    }

    // 3. Parse Request
    const { batch_id, question, history } = await req.json();
    if (!batch_id || !question) {
      return new Response(
        JSON.stringify({ error: "batch_id and question are required" }),
        {
          status: 400,
          headers: { ...corsHeaders, "Content-Type": "application/json" },
        }
      );
    }

    // 4. Fetch Real Batch Data
    const { data: batch, error: batchErr } = await supabase
      .from("batches")
      .select("*")
      .eq("id", batch_id)
      .single();

    if (batchErr || !batch) {
      return new Response(
        JSON.stringify({
          error: "Batch not found or access denied",
          details: batchErr?.message ?? null,
        }),
        {
          status: 404,
          headers: { ...corsHeaders, "Content-Type": "application/json" },
        }
      );
    }

    const isLayer = (batch.production_type || "").toLowerCase().includes("egg");
    let totalMortality = 0;
    let totalFeedKg = 0;
    let totalWaterLitre = 0;
    let totalEggs = 0;

    if (isLayer) {
      const { data: layerLogs } = await supabase
        .from("layer_daily_logs")
        .select("mortality_count, culling_count, total_eggs, good_eggs")
        .eq("batch_id", batch_id);

      (layerLogs || []).forEach((row: any) => {
        totalMortality += (row.mortality_count || 0) + (row.culling_count || 0);
        totalEggs += row.total_eggs || row.good_eggs || 0;
      });
    } else {
      const { data: dailyRecords } = await supabase
        .from("daily_records")
        .select("mortality, feed_kg, water_litre")
        .eq("batch_id", batch_id);

      (dailyRecords || []).forEach((row: any) => {
        totalMortality += row.mortality || 0;
        totalFeedKg += Number(row.feed_kg || 0);
        totalWaterLitre += Number(row.water_litre || 0);
      });
    }

    // Latest weight record
    const { data: weights } = await supabase
      .from("weekly_weights")
      .select("average_weight_kg, weight_date")
      .eq("batch_id", batch_id)
      .order("weight_date", { ascending: false })
      .limit(1);
    const latestWeight = weights?.[0]?.average_weight_kg ?? "N/A";

    // Financials
    const { data: expenses } = await supabase
      .from("expenses")
      .select("amount")
      .eq("batch_id", batch_id);
    const totalExpenses = (expenses || []).reduce(
      (acc: number, r: any) => acc + Number(r.amount || 0),
      0
    );

    const { data: sales } = await supabase
      .from("sales")
      .select("quantity, unit_price")
      .eq("batch_id", batch_id);
    const totalSales = (sales || []).reduce(
      (acc: number, r: any) =>
        acc + Number(r.quantity || 0) * Number(r.unit_price || 0),
      0
    );

    // Calculate flock age in days
    const startDate = batch.start_date ? new Date(batch.start_date) : null;
    const flockAgeDays = startDate
      ? Math.floor((Date.now() - startDate.getTime()) / (1000 * 60 * 60 * 24)) + 1
      : 0;

    const initialBirds = batch.initial_birds || 0;
    const addedBirds = batch.additional_birds || 0;
    const totalFlock = initialBirds + addedBirds;
    const currentLiveBirds = Math.max(0, totalFlock - totalMortality);
    const mortalityRate =
      totalFlock > 0 ? ((totalMortality / totalFlock) * 100).toFixed(2) : "0";

    // 5. System Prompt & Context
    const systemPrompt = `You are "Rately Farms AI Advisor", an expert poultry farming consultant.
Your role is to help the farmer manage their flock profitability, health, bio-security, feed efficiency, and egg production.

RULES:
1. Ground your answers strictly in the real batch metrics provided below.
2. If the user asks in Bengali, reply in polite, actionable Bengali (বাংলা). If English, reply in English.
3. Be concise, direct, practical, and encourage good farm hygiene and veterinary consults when mortality is alarming.
4. Do NOT hallucinate future projections as definite facts.

CURRENT BATCH REAL-TIME DATA:
- Batch Name: ${batch.name}
- Production Type: ${batch.production_type} (${batch.breed || "Standard"})
- Shed: ${batch.shed || "N/A"}
- Flock Age: ${flockAgeDays} days (Started: ${batch.start_date})
- Initial Birds: ${initialBirds} | Total In: ${totalFlock}
- Current Live Birds: ${currentLiveBirds}
- Total Mortality/Culled: ${totalMortality} (${mortalityRate}%)
- Total Feed Consumed: ${totalFeedKg.toFixed(1)} kg
- Total Water: ${totalWaterLitre.toFixed(1)} L
- Total Eggs Collected: ${totalEggs}
- Latest Sample Average Weight: ${latestWeight} kg
- Total Expenses: ৳${totalExpenses.toFixed(2)}
- Total Sales: ৳${totalSales.toFixed(2)}
- Net Cashflow: ৳${(totalSales - totalExpenses).toFixed(2)}`;

    // 6. Format History for Gemini
    const contents: any[] = [];
    if (Array.isArray(history)) {
      for (const h of history) {
        contents.push({
          role: h.role === "assistant" ? "model" : "user",
          parts: [{ text: h.content }],
        });
      }
    }
    contents.push({
      role: "user",
      parts: [{ text: question }],
    });

    // 7. Request Streaming from Google Gemini API
    const geminiUrl = `https://generativelanguage.googleapis.com/v1beta/models/${geminiModel}:streamGenerateContent?alt=sse`;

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
          temperature: 0.3,
          maxOutputTokens: 1024,
        },
      }),
    });

    if (!geminiResp.ok || !geminiResp.body) {
      const errText = await geminiResp.text();
      return new Response(
        JSON.stringify({
          error: `Gemini API Error (${geminiModel}): ${errText}`,
        }),
        {
          status: geminiResp.status,
          headers: { ...corsHeaders, "Content-Type": "application/json" },
        }
      );
    }

    // 8. Transform SSE Chunks into Plain Text Stream for Flutter
    const reader = geminiResp.body.getReader();
    const decoder = new TextDecoder();
    const encoder = new TextEncoder();

    const stream = new ReadableStream({
      async start(controller) {
        let buffer = "";
        try {
          while (true) {
            const { done, value } = await reader.read();
            if (done) break;

            buffer += decoder.decode(value, { stream: true });
            const lines = buffer.split("\n");
            buffer = lines.pop() ?? "";

            for (const line of lines) {
              const trimmed = line.trim();
              if (trimmed.startsWith("data: ")) {
                const jsonStr = trimmed.slice(6);
                if (jsonStr === "[DONE]") continue;
                try {
                  const parsed = JSON.parse(jsonStr);
                  const text = parsed.candidates?.[0]?.content?.parts?.[0]?.text;
                  if (text) {
                    controller.enqueue(encoder.encode(text));
                  }
                } catch (_) {
                  // Ignore parse error on partial SSE ping
                }
              }
            }
          }
        } catch (err) {
          controller.error(err);
        } finally {
          controller.close();
        }
      },
    });

    return new Response(stream, {
      headers: {
        ...corsHeaders,
        "Content-Type": "text/plain; charset=utf-8",
        "Cache-Control": "no-cache",
      },
    });
  } catch (err: any) {
    return new Response(
      JSON.stringify({ error: err.message || "Internal server error" }),
      {
        status: 500,
        headers: { ...corsHeaders, "Content-Type": "application/json" },
      }
    );
  }
});
