// Real shelf price for a scanned product from the Kroger Public API (free developer account).
// Called by the app from the result screen: POST { barcode, name, brand, zip }.
// Secrets (Supabase > Edge Functions > Secrets):
//   KROGER_CLIENT_ID, KROGER_CLIENT_SECRET  required; without them the function answers "not_configured".
// Kroger prices are per store, so it uses the nearest Kroger-family store (Kroger, Ralphs, Fred Meyer,
// King Soopers, Harris Teeter...) within 100 miles of the ZIP. With no ZIP, or no store that close
// (e.g. New Jersey has none), it uses a reference store near Cincinnati (ZIP 45202) and says so.

const API = "https://api.kroger.com/v1";
const REFERENCE_ZIP = "45202";

const json = (body: unknown, status = 200) =>
  new Response(JSON.stringify(body), { status, headers: { "Content-Type": "application/json" } });

let token: { value: string; expires: number } | null = null;
const storeByZip = new Map<string, Store | null>();

type Store = { id: string; name: string; city: string; state: string };

async function accessToken(id: string, secret: string): Promise<string> {
  if (token && token.expires > Date.now() + 60_000) return token.value;
  const res = await fetch(`${API}/connect/oauth2/token`, {
    method: "POST",
    headers: {
      Authorization: `Basic ${btoa(`${id}:${secret}`)}`,
      "Content-Type": "application/x-www-form-urlencoded",
    },
    body: "grant_type=client_credentials&scope=product.compact",
  });
  if (!res.ok) throw new Error(`token ${res.status}: ${await res.text()}`);
  const t = await res.json();
  token = { value: t.access_token, expires: Date.now() + (t.expires_in ?? 1800) * 1000 };
  return token.value;
}

async function get(path: string, params: Record<string, string>, auth: string) {
  const res = await fetch(`${API}${path}?${new URLSearchParams(params)}`, {
    headers: { Authorization: `Bearer ${auth}`, Accept: "application/json" },
  });
  if (res.status === 404) return null;
  if (!res.ok) throw new Error(`${path} ${res.status}: ${await res.text()}`);
  return await res.json();
}

async function nearestStore(zip: string, auth: string): Promise<Store | null> {
  if (storeByZip.has(zip)) return storeByZip.get(zip)!;
  const r = await get("/locations", {
    "filter.zipCode.near": zip,
    "filter.radiusInMiles": "100",
    "filter.limit": "1",
  }, auth);
  const l = r?.data?.[0];
  const store = l
    ? { id: l.locationId, name: l.name ?? l.chain ?? "Kroger", city: l.address?.city ?? "", state: l.address?.state ?? "" }
    : null;
  storeByZip.set(zip, store);
  return store;
}

/** Kroger product ids are the UPC without its check digit, padded to 13 digits. */
function krogerId(barcode: string): string | null {
  const d = barcode.replace(/\D/g, "");
  if (d.length !== 12 && d.length !== 13) return null;
  return d.slice(0, -1).padStart(13, "0");
}

function priced(p: any) {
  const item = (p?.items ?? []).find((i: any) => i?.price?.regular > 0);
  if (!item) return null;
  return {
    price: item.price.regular as number,
    promo: item.price.promo > 0 && item.price.promo < item.price.regular ? item.price.promo as number : null,
    size: (item.size ?? "") as string,
    description: (p.description ?? "") as string,
    brand: (p.brand ?? "") as string,
  };
}

Deno.serve(async (req) => {
  const id = Deno.env.get("KROGER_CLIENT_ID");
  const secret = Deno.env.get("KROGER_CLIENT_SECRET");
  if (!id || !secret) return json({ status: "not_configured" });

  let body: any = {};
  try {
    body = await req.json();
  } catch { /* empty body */ }
  const barcode = String(body.barcode ?? "");
  const name = String(body.name ?? "").trim();
  const brand = String(body.brand ?? "").trim();
  const zip = /^\d{5}$/.test(String(body.zip ?? "")) ? String(body.zip) : "";

  try {
    const auth = await accessToken(id, secret);
    let store = zip ? await nearestStore(zip, auth) : null;
    const nearby = store != null;
    store ??= await nearestStore(REFERENCE_ZIP, auth);
    if (!store) return json({ status: "no_store" });

    // 1) Exact product by barcode.
    const pid = krogerId(barcode);
    if (pid) {
      const r = await get(`/products/${pid}`, { "filter.locationId": store.id }, auth);
      const hit = priced(r?.data);
      if (hit) return json({ status: "ok", match: "barcode", nearby, store, ...hit });
    }
    // 2) Closest match by brand and name (may be a different size or flavour).
    const term = [brand, name].filter(Boolean).join(" ").slice(0, 80);
    if (term.length >= 3) {
      const r = await get("/products", {
        "filter.term": term,
        "filter.locationId": store.id,
        "filter.limit": "5",
      }, auth);
      for (const p of r?.data ?? []) {
        const hit = priced(p);
        if (hit) return json({ status: "ok", match: "name", nearby, store, ...hit });
      }
    }
    return json({ status: "not_found", nearby, store });
  } catch (e) {
    return json({ status: "failed", detail: String(e) }, 502);
  }
});
