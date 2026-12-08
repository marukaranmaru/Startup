# Food Scanner: premium model (how the app makes money)

The plan: **freemium**, the way Yuka does it. Scanning stays free for everyone; a small subscription unlocks the extras. Built around **My Ingredient Rules**, the app's main differentiator.

## 1. Premium subscription (main revenue)

**Free:**
- Barcode scanning, health score, ingredients, additives, suggestions
- No barcode (label photo) checks
- A few personal ingredient lists (for example up to 3)
- Food Explorer, scan history

**Premium:**
- Unlimited **My Ingredient Rules** lists
- Ready-made templates (Halal, Jain, the 9 allergens, health & lifestyle)
- Sharing lists, and family / live-synced lists later
- **Prices at other stores** (price comparison across stores)
- Offline mode
- No ads, if ads are ever added to the free tier

**Price range to test:** about **$2-3 a month** or **$15-20 a year**, with the yearly plan pushed as the better deal. A free trial (for example 7 days) helps people see the value.

Payments go through **Google Play Billing** (and Apple in-app purchase on iOS); the stores take 15% on subscriptions for small developers.

## 2. Ads: avoid, or keep very light

Junk-food ads in a health app hurt trust. If ads are used at all, keep them small, never food or drink ads that clash with the score, and make **removing ads** part of Premium. Subscriptions earn more than ads anyway.

## 3. Affiliate links (once price comparison works)

When the app shows a product's price at a store, or suggests a healthier alternative, the "buy" link can be an affiliate link (for example Amazon, Walmart or Instacart programs) that earns a commission. Mark these links clearly.

## 4. Data, later on

The product and ingredient database built from scans could become an **API** sold to brands, retailers or other apps. Only product data, never anything about users unless it is anonymous, aggregated and covered by the privacy policy.

## Start with

The subscription built around ingredient rules. Then affiliate links once store prices are reliable. Data/API much later, when the database is large.

## Costs to cover (for reference)

- Supabase Pro: about $25 a month (8 GB database, 100 GB file storage)
- Google Play developer account: $25 once
- Apple Developer account (iOS): $99 a year
- SerpApi: paid plan only if price search gets real use

## Not built yet

No payments or Premium limits are in the app yet. When this is built: add Play Billing (for example the `in_app_purchase` package or RevenueCat), a `premium` flag on the user's profile checked by the database, and the free-tier limits above.
