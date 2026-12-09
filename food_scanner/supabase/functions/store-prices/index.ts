// Prices for a scanned product across many stores, from Google Shopping via SerpApi (free plan).
// Called by the app when the user taps "Compare across stores": POST { barcode, name, brand, quantity, refresh? }.
// Secrets (Supabase > Edge Functions > Secrets):
//   SERPAPI_KEY            required; without it the function answers "not_configured".
//   SERPAPI_MONTHLY_LIMIT  optional, default 240 (the free plan has 250 searches a month).
// To make the free searches last, results are saved in public.shopping_prices and reused by every
// user for 7 days, and the function stops searching once the month's limit is reached ("quota").
// Google Shopping can't look up a barcode, so it searches by brand + name + size; every result is
// returned (cheapest first; the app re-orders them best match first) with size_match telling whether the size in its title matches the product.
import { createClient } from "npm:@supabase/supabase-js@2";

const CACHE_DAYS = 7;

const json = (body: unknown, status = 200) =>
  new Response(JSON.stringify(body), { status, headers: { "Content-Type": "application/json" } });

// Size in a common unit: grams for weight, millilitres for volume, count for "ct".
type Size = { amount: number; kind: "g" | "ml" | "ct" };
const UNITS: Record<string, [number, Size["kind"]]> = {
  g: [1, "g"], gr: [1, "g"], gram: [1, "g"], grams: [1, "g"], kg: [1000, "g"],
  oz: [28.3495, "g"], ounce: [28.3495, "g"], ounces: [28.3495, "g"], lb: [453.592, "g"], lbs: [453.592, "g"],
  ml: [1, "ml"], l: [1000, "ml"], liter: [1000, "ml"], litre: [1000, "ml"], "fl oz": [29.5735, "ml"],
  "fl. oz": [29.5735, "ml"], "fl.oz": [29.5735, "ml"], floz: [29.5735, "ml"], gal: [3785.41, "ml"],
  ct: [1, "ct"], count: [1, "ct"],
};
const SIZE_RE = /(\d+(?:\.\d+)?)\s*(fl\.?\s?oz|floz|ounces?|oz|lbs?|kg|grams?|gr|g|ml|liter|litre|l|gal|ct|count)\b/gi;

function sizes(text: string): Size[] {
  const out: Size[] = [];
  for (const m of (text ?? "").matchAll(SIZE_RE)) {
    const unit = m[2].toLowerCase().replace(/\s+/g, " ");
    const u = UNITS[unit] ?? UNITS[unit.replace(/\s/g, "")];
    if (u) out.push({ amount: parseFloat(m[1]) * u[0], kind: u[1] });
  }
  return out;
}

/** true / false when both have a size we can compare, null when we can't tell. */
function sizeMatch(product: Size[], title: string): boolean | null {
  const t = sizes(title);
  if (!product.length || !t.length) return null;
  let comparable = false;
  for (const a of product) {
    for (const b of t) {
      // oz on a drink label is often fluid ounces: compare g and ml as roughly equal.
      const sameKind = a.kind === b.kind || (a.kind !== "ct" && b.kind !== "ct");
      if (!sameKind) continue;
      comparable = true;
      if (Math.abs(a.amount - b.amount) <= Math.max(a.amount, b.amount) * 0.06) return true;
    }
  }
  return comparable ? false : null;
}

Deno.serve(async (req) => {
  let body: any = {};
  try {
    body = await req.json();
  } catch { /* empty body */ }
  const barcode = String(body.barcode ?? "").replace(/\D/g, "");
  const name = String(body.name ?? "").trim();
  const brand = String(body.brand ?? "").trim();
  const quantity = String(body.quantity ?? "").trim();
  const refresh = body.refresh === true;
  const cacheOnly = body.cache_only === true;
  if (!barcode) return json({ status: "bad_request" }, 400);

  const db = createClient(Deno.env.get("SUPABASE_URL")!, Deno.env.get("SUPABASE_SERVICE_ROLE_KEY")!);

  // 1) Saved results less than 7 days old: free, no search spent.
  const { data: row } = await db.from("shopping_prices").select("*").eq("barcode", barcode).maybeSingle();
  const fresh = row && Date.now() - new Date(row.fetched_at).getTime() < CACHE_DAYS * 864e5;
  if (row && (fresh && !refresh || cacheOnly)) {
    return json({ status: "ok", cached: true, query: row.query, fetched_at: row.fetched_at, results: row.results });
  }
  if (cacheOnly) return json({ status: "none" });

  const key = Deno.env.get("SERPAPI_KEY");
  if (!key) return json({ status: "not_configured" });

  // Brand + name + size, without repeating the brand when the name already starts with it.
  const nm = brand && name.toLowerCase().startsWith(brand.toLowerCase()) ? name : [brand, name].filter(Boolean).join(" ");
  const query = [nm, quantity].filter(Boolean).join(" ").replace(/\s+/g, " ").trim().slice(0, 120) || barcode;

  // 2) Reserve one search from this month's allowance.
  const cap = parseInt(Deno.env.get("SERPAPI_MONTHLY_LIMIT") ?? "240") || 240;
  const { data: used, error: usageErr } = await db.rpc("serpapi_usage_add", { delta: 1, cap });
  if (usageErr) return json({ status: "failed", detail: usageErr.message }, 502);
  if (used === -1) {
    // Out of free searches: older saved results are still better than nothing.
    if (row) return json({ status: "ok", cached: true, stale: true, query: row.query, fetched_at: row.fetched_at, results: row.results });
    return json({ status: "quota", limit: cap });
  }

  try {
    const res = await fetch(`https://serpapi.com/search.json?${new URLSearchParams({
      engine: "google_shopping",
      q: query,
      gl: "us",
      hl: "en",
      api_key: key,
    })}`);
    const data = await res.json().catch(() => ({}));
    if (!res.ok || data.error) {
      // "hasn't returned any results" is a successful search with no hits; anything else isn't counted.
      const empty = String(data.error ?? "").toLowerCase().includes("hasn't returned any results");
      if (!empty) {
        await db.rpc("serpapi_usage_add", { delta: -1, cap });
        return json({ status: "failed", detail: data.error ?? `serpapi ${res.status}` }, 502);
      }
    }
    const productSizes = sizes(quantity);
    const results = [...(data.shopping_results ?? []), ...(data.inline_shopping_results ?? [])]
      .filter((r: any) => typeof r?.extracted_price === "number" && r.extracted_price > 0)
      .map((r: any) => ({
        store: String(r.source ?? "Unknown store"),
        title: String(r.title ?? ""),
        price: r.extracted_price as number,
        old_price: typeof r.extracted_old_price === "number" ? r.extracted_old_price : null,
        link: String(r.product_link ?? r.link ?? ""),
        thumbnail: r.thumbnail ? String(r.thumbnail) : null,
        delivery: r.delivery ? String(r.delivery) : null,
        size_match: sizeMatch(productSizes, String(r.title ?? "")),
      }))
      .sort((a: any, b: any) => a.price - b.price);

    const fetched_at = new Date().toISOString();
    await db.from("shopping_prices").upsert({ barcode, query, results, fetched_at });
    return json({ status: "ok", cached: false, query, fetched_at, results, searches_used: used, limit: cap });
  } catch (e) {
    await db.rpc("serpapi_usage_add", { delta: -1, cap });
    return json({ status: "failed", detail: String(e) }, 502);
  }
});
