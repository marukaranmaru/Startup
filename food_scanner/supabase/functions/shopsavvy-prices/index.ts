// Prices for a scanned product from ShopSavvy (looked up by barcode), shown in the
// third section of the app's Prices card, next to Google Shopping (store-prices).
// Called by the app: POST { barcode, refresh?, cache_only? }.
// Secrets (Supabase > Edge Functions > Secrets):
//   SHOPSAVVY_API_KEY        required; without it the function answers "not_configured".
//   SHOPSAVVY_MONTHLY_LIMIT  optional, default 100 lookups a month (set it to your plan).
//   SHOPSAVVY_BASE_URL       optional, default https://api.shopsavvy.com/v1
// Results are saved in public.shopsavvy_prices and reused by every user for 7 days, and
// lookups stop at the monthly limit ("quota"), counted in public.api_usage.
// The response is read loosely (offers are looked for anywhere in it, under common field
// names). If nothing can be read, the function answers "failed" with a short sample of
// ShopSavvy's reply in `detail`, so the parsing can be adjusted to the real format.
import { createClient } from "npm:@supabase/supabase-js@2";

const CACHE_DAYS = 7;
const SERVICE = "shopsavvy";

const json = (body: unknown, status = 200) =>
  new Response(JSON.stringify(body), { status, headers: { "Content-Type": "application/json" } });

const num = (v: unknown): number | null => {
  if (typeof v === "number" && isFinite(v)) return v;
  if (typeof v === "string") {
    const n = parseFloat(v.replace(/[^0-9.]/g, ""));
    return isFinite(n) ? n : null;
  }
  if (v && typeof v === "object") return num((v as any).amount ?? (v as any).value);
  return null;
};
const str = (...vs: unknown[]): string | null => {
  for (const v of vs) {
    if (typeof v === "string" && v.trim()) return v.trim();
    if (v && typeof v === "object" && typeof (v as any).name === "string") return (v as any).name;
  }
  return null;
};

/** Every array called "offers" (or similar) anywhere in the reply, with the product title near it. */
function findOffers(node: any, title: string | null, out: { o: any; title: string | null }[], depth = 0) {
  if (!node || typeof node !== "object" || depth > 6) return;
  if (Array.isArray(node)) {
    for (const n of node) findOffers(n, title, out, depth + 1);
    return;
  }
  const t = str(node.title, node.name, node.product_title) ?? title;
  for (const [k, v] of Object.entries(node)) {
    if (Array.isArray(v) && /^(offers|prices|retailers|listings|stores)$/i.test(k)) {
      for (const o of v) if (o && typeof o === "object") out.push({ o, title: t });
    } else if (v && typeof v === "object") {
      findOffers(v, t, out, depth + 1);
    }
  }
}

function toResult({ o, title }: { o: any; title: string | null }) {
  const price = num(o.price ?? o.sale_price ?? o.current_price ?? o.amount ?? o.offer_price);
  if (price == null || price <= 0) return null;
  const old = num(o.list_price ?? o.regular_price ?? o.original_price ?? o.was_price);
  return {
    store: str(o.retailer, o.store, o.merchant, o.seller, o.retailer_name, o.store_name) ?? "Unknown store",
    title: str(o.title, o.name, o.product_title) ?? title ?? "",
    price,
    old_price: old != null && old > price ? old : null,
    link: str(o.URL, o.url, o.link, o.offer_url, o.product_url) ?? "",
    availability: str(o.availability, o.stock_status, o.in_stock === true ? "in stock" : null),
    condition: str(o.condition),
    delivery: str(o.shipping, o.delivery, o.shipping_info),
  };
}

Deno.serve(async (req) => {
  let body: any = {};
  try {
    body = await req.json();
  } catch { /* empty body */ }
  const barcode = String(body.barcode ?? "").replace(/\D/g, "");
  const refresh = body.refresh === true;
  const cacheOnly = body.cache_only === true;
  if (!barcode) return json({ status: "bad_request" }, 400);

  const db = createClient(Deno.env.get("SUPABASE_URL")!, Deno.env.get("SUPABASE_SERVICE_ROLE_KEY")!);

  // 1) Saved results less than 7 days old: free, no lookup spent.
  const { data: row } = await db.from("shopsavvy_prices").select("*").eq("barcode", barcode).maybeSingle();
  const fresh = row && Date.now() - new Date(row.fetched_at).getTime() < CACHE_DAYS * 864e5;
  if (row && (fresh && !refresh || cacheOnly)) {
    return json({ status: "ok", cached: true, fetched_at: row.fetched_at, results: row.results });
  }
  if (cacheOnly) return json({ status: "none" });

  const key = Deno.env.get("SHOPSAVVY_API_KEY");
  if (!key) return json({ status: "not_configured" });
  const base = (Deno.env.get("SHOPSAVVY_BASE_URL") ?? "https://api.shopsavvy.com/v1").replace(/\/+$/, "");

  // 2) Reserve one lookup from this month's allowance.
  const cap = parseInt(Deno.env.get("SHOPSAVVY_MONTHLY_LIMIT") ?? "100") || 100;
  const { data: used, error: usageErr } = await db.rpc("api_usage_add", { p_service: SERVICE, delta: 1, cap });
  if (usageErr) return json({ status: "failed", detail: usageErr.message }, 502);
  if (used === -1) {
    if (row) return json({ status: "ok", cached: true, stale: true, fetched_at: row.fetched_at, results: row.results });
    return json({ status: "quota", limit: cap });
  }

  try {
    const res = await fetch(`${base}/products/offers?${new URLSearchParams({ ids: barcode })}`, {
      headers: { Authorization: `Bearer ${key}`, Accept: "application/json" },
    });
    const text = await res.text();
    let data: any = {};
    try {
      data = JSON.parse(text);
    } catch { /* not JSON */ }

    if (res.status === 404) {
      // Product not known to ShopSavvy: a real answer, save it so it isn't asked again for 7 days.
      const fetched_at = new Date().toISOString();
      await db.from("shopsavvy_prices").upsert({ barcode, results: [], fetched_at });
      return json({ status: "ok", cached: false, fetched_at, results: [] });
    }
    if (!res.ok || data?.success === false) {
      await db.rpc("api_usage_add", { p_service: SERVICE, delta: -1, cap });
      const s = res.status === 401 || res.status === 403 ? "not_configured" : "failed";
      return json({ status: s, detail: `shopsavvy ${res.status}: ${text.slice(0, 300)}` }, 502);
    }

    const found: { o: any; title: string | null }[] = [];
    findOffers(data, null, found);
    const results = found.map(toResult).filter(Boolean).sort((a: any, b: any) => a.price - b.price);
    if (!results.length && found.length) {
      // Offers were there but none could be read: report the format instead of saving nothing.
      await db.rpc("api_usage_add", { p_service: SERVICE, delta: -1, cap });
      return json({ status: "failed", detail: `unreadable offers: ${JSON.stringify(found[0].o).slice(0, 300)}` }, 502);
    }

    const fetched_at = new Date().toISOString();
    await db.from("shopsavvy_prices").upsert({ barcode, results, fetched_at });
    return json({ status: "ok", cached: false, fetched_at, results, lookups_used: used, limit: cap });
  } catch (e) {
    await db.rpc("api_usage_add", { p_service: SERVICE, delta: -1, cap });
    return json({ status: "failed", detail: String(e) }, 502);
  }
});
