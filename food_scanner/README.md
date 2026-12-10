# Food Scanner

A Yuka-style Flutter app (Android first). Scan a food barcode and it shows:

- the **ingredient list**
- a **health score out of 100** (Excellent / Good / Poor / Bad)
- **suggestions**: what's high or low, which additives to watch, and **healthier products** from the same category
- **warnings** when a product clashes with your diet or allergy settings (vegan, no palm oil, no gluten, no nuts…)

Product data comes from [Open Food Facts](https://world.openfoodfacts.org), which is free with no API key.

> **Features and competitors:** see [FEATURES_AND_COMPETITORS.md](FEATURES_AND_COMPETITORS.md), every current feature, similar apps (Yuka, Fig, Open Food Facts, Bobby Approved...) with their numbers, and ideas to borrow.

> **To revisit before the app is stable:** see [TODO.md](TODO.md), the list of things skipped or put off on purpose (for example, Android release lint is switched off in the build for now).

**Business plan:** how the app will make money (freemium subscription, affiliate links, data later) is in [PREMIUM_MODEL.md](PREMIUM_MODEL.md).

## Screenshots

These are taken automatically by GitHub Actions from the demo build, which uses sample products.

| Welcome | Sign up | Sign in |
|---|---|---|
| ![](docs/screenshots/01-welcome.png) | ![](docs/screenshots/02-sign-up.png) | ![](docs/screenshots/03-sign-in.png) |

| Home | Guest mode | History |
|---|---|---|
| ![](docs/screenshots/04-home.png) | ![](docs/screenshots/13-guest-home.png) | ![](docs/screenshots/11-history.png) |

| Result: spread | Suggestions and nutrition | Additives, ingredients and swaps |
|---|---|---|
| ![](docs/screenshots/05-result-spread.png) | ![](docs/screenshots/06-result-spread-details.png) | ![](docs/screenshots/07-result-spread-more.png) |

| Dark mode: Home | Dark mode: Result | Dark mode: Profile (Appearance) |
|---|---|---|
| ![](docs/screenshots/15-dark-home.png) | ![](docs/screenshots/16-dark-result.png) | ![](docs/screenshots/17-dark-profile.png) |

| Result: oats | Result: cola | Result: ham |
|---|---|---|
| ![](docs/screenshots/08-result-oats.png) | ![](docs/screenshots/09-result-cola.png) | ![](docs/screenshots/10-result-ham.png) |

| Profile: diet and allergies | Food Explorer | Every food in our database: foods people scanned plus popular US foods imported from Open Food Facts. Each shows its score and verdict, brand, category, Nutri-Score, NOVA group, vegan/vegetarian, palm oil and scan count. **Search** (name, brand, category or barcode, searched in the database), **category chips** with counts and a **Categories** grid, **sort** (most scanned, healthiest, least healthy, recently added), pull to refresh, and foods **load 30 at a time as you scroll**. Tap a food for its full details (nutrition per serving and per 100 g, ingredients, additives, alternatives), read from our saved copy. The **+** button (on each food and on its details page) adds it to your history: in your account when signed in, on the phone as a guest. Opened from the list icon on Home or the Food Explorer card |
|---|---|
| ![](docs/screenshots/12-profile.png) | ![](docs/screenshots/14-food-explorer.png) |

The camera scanner screen isn't shown because it needs a real phone camera.

## Screens

| Screen | What it does |
|---|---|
| Welcome | **Sign in with Google** (with a small *New here? Your account will be created automatically.* line under it), create an account, sign in, or **continue as guest** |
| Sign in / Sign up | **Sign in with Google** (same button and *New here?* line, `lib/widgets/google_button.dart`), or email and password, through Supabase Auth. **Sign up asks for first name, last name, email and password (required) and a phone number (optional).** When a phone number is entered it is checked for 10 to 15 digits but not verified by SMS (that would need a paid SMS service). Email confirmation is turned off in the Supabase project, so new accounts are signed in straight away |
| Finish your profile | Shown **once after a first Google sign-in** (and once for any older account with no phone number). First and last name are filled in from Google; **phone number is optional**. **Continue** saves them, **Skip for now** saves just the names; either way it doesn't come back (`profiles.profile_prompted_at`) and the welcome notification and one-time welcome email go out. If Google sent no name, the names must be filled in (or the user signs out). Email sign-ups never see it, since their form already asks (`lib/screens/complete_profile_screen.dart`) (`lib/screens/complete_profile_screen.dart`) |
| Home | Big **Scan** card. Then the app's main feature, a large **My Ingredient Rules** card: white (dark grey in dark mode) with a soft shadow, a purple gradient icon tile, the title with *N lists · N with alerts* under it, *Choose the ingredients you avoid, and we'll flag them on every scan.*, and the user's lists as soft pills with a colour dot (first 6, then *+N more*); tap to open them. Then guest note, Food Explorer, recent scans. **Recent scans show each product once**, at its latest scan time: scanning again moves it to the top with the new time (the older rows for that product are deleted from `scans` when the new one is saved, and history loaded from the account is de-duplicated too). Typing a barcode is rare, so it's a small grey **Type a barcode number instead** link at the very bottom that opens a dialog (demo chips sit there too). Bottom right: two small floating buttons, right-aligned (not stretched to full width), that stay visible while scrolling: **No barcode** (camera icon, opens the label camera) just above **Scan**. The No barcode card was removed from Home; the floating button and the scanner's button are the ways in |
| Scanner | Camera barcode reader (EAN-13, EAN-8, UPC-A/E, Code 128), torch, camera switch, and a **No Barcode? Take a Photo of Ingredients** button sitting right above the barcode frame (same width and white outline as the frame) |
| Scan Ingredients (label camera) | Opens straight from **Scan Ingredients** (Home floating button), the scanner's no-barcode button, or a barcode that isn't found (`openLabelScan` in `lib/screens/label_camera_screen.dart`, `camera` package). **1. Ingredients photo:** the camera asks for a picture of the **Ingredients** (big bold prompt, torch button). **2. Your Ingredients page** (`lib/screens/ingredient_match_screen.dart`): the photo is read on the phone (ML Kit) and checked against the user's ingredient lists. It shows *N of M ingredients are on your lists*, Alert list banners on top (the phone buzzes once), then **On Your Lists**: every ingredient that is on one of the user's lists, grouped by list in the list's colour (tap one to see what it is). Silent lists and Unlisted don't count. The rest are folded under **Not on your lists (N)**. A **Raw Ingredient Text** row opens the text exactly as the phone read it (selectable, so it can be copied). **My lists** opens the lists; the page updates if they're changed. Two buttons at the bottom: **Retake** goes back to the camera for a new ingredients photo; **Next** opens the camera again for **Step 2: Nutrition Facts** (take it or **Skip**), then **Step 3: Product** (take it or **Skip**; **Retake** on step 3 goes back to step 2). Backing out of that camera returns to the Your Ingredients page. **3. Enter product name** (optional, **Skip** or **Check how healthy it is**): after this flow it shows only the name and the **Raw Ingredient Text** link, not the ingredient list again (already shown on the Your Ingredients page). The text already read is reused, not read twice. Then the *Reading your photos…* screen saves the submission (photos, text and name) and opens the **result** in its place, so Back returns to where the scan started. Only if nothing can be read from the photos does the No barcode form open. If the camera can't start (no permission, web demo) the No barcode page opens on its own |
| No barcode | For packages without a barcode, when the camera can't be used or the photos couldn't be read (the label camera normally skips this page and goes straight to the result). Photos from the label camera are read as soon as it opens; the buttons here retake them (camera or gallery). **1.** The ingredients list; the text the phone reads is shown so you can fix mistakes or type it. **2.** Optionally photograph the Nutrition Facts panel; the values read are shown, with the serving size in grams. **3.** Optionally a photo of the product itself (camera or gallery, **Remove** to drop it); it becomes the product's picture on the result (a local file on the phone, shown by `ProductThumb` with `Image.file`). Add a name if you like, then **Check how healthy it is** opens the usual result (score, suggestions, nutrition facts, additives, ingredients, diet and allergy warnings). Not saved to history or the catalogue, since there is no barcode |
| Result | **Tile order (barcode scans and photo products alike, Dec 2026):** **product card** (name, score ring, score bars, short suggestions, diet warnings), then **Nutrition facts** (if any), **Ingredients**, **Additives**, **Prices** (barcode scans only), then **Healthier alternatives** (barcode scans only). Score ring, **estimated price** with a **Compare prices** button (see *Prices* below), score breakdown bars and a **short suggestions list** inside the main product card (first 2 lines, **+N more** shows the rest; no separate Suggestions tile since Dec 2026), **healthier alternatives** (with why each is better), nutrition facts shown **per serving by default** (matches the US label), with a **Per serving | Per 100 g** switch (only per 100 g/ml when there's no serving data), listed **worst first: red, then orange, then green**, **ingredients sorted into your lists** (an ingredient in several lists shows under each; tap one to see **what it is**). Allergens the label declares ("Contains: eggs", or Open Food Facts' allergen tags) that the ingredient list doesn't name are added as e.g. **Eggs (allergen)**, so they land in your lists (a *Don't buy* list with *egg* catches them). When a scanned product has **no ingredient list**, a **Take a picture of the ingredients** button opens the camera; you check the text read, the score is redone, and the ingredients are saved to the catalogue for the next scan, **additives in plain words**, grouped under their concern level (High, Moderate, Limited, None) with the level shown once as the group heading, not repeated on every additive; each shows code and name, what it does and a one-line note, and only additives the user set themselves are marked **Your setting**. There's no legend under the list (to keep the page short): **tap a level heading** (it has an ⓘ) to see what it means in a tooltip, ingredients |
| Food Explorer | Every product anyone has scanned (from the shared `products` table), with its score and verdict, brand, category, Nutri-Score, NOVA group, vegan/vegetarian, palm oil and how often it was scanned. Search by name, brand, category or barcode; filter by food group (Drinks, Dairy, Snacks, Sweets...); sort by most scanned, healthiest, least healthy or most recent; pull to refresh. Tap a food to open its full result. Opened from the list icon on Home or the Food Explorer card |
| History | All your scans with their scores and your average score |
| Profile | **First name, last name and phone number (optional)** (editable), plus diet and allergy settings that drive the warnings, **My Ingredient Rules**. Sign out |
| My Ingredient Rules | The user's own lists for sorting ingredients: **Non-Veg, Egg, Dairy, Vegetarian** (from animals but not meat, egg or dairy: honey, beeswax, shellac, lanolin...) **Vegan** (a normal list of about 150 known plant ingredients: water, salt, sugar, flours, oils, spices, fruit, nuts...) and **Unlisted** (every ingredient no list names, so nothing is assumed vegan) to start, plus any they add (e.g. *Onion & garlic*, *Gluten*). **Search box with a mic** at the top: type or say an ingredient and every list that has it is shown, with the matching words highlighted; tap one to open that list with the word highlighted. Open a list: its box **filters the words as you type** (e.g. *sun* shows only *sunflower oil*, *sunflower lecithin*..., with "3 of 120 words match"), and **+** adds what's typed to the list (**type or tap the mic and say it**); *All* in Move/Copy picks just the words shown, remove words, **pick its colour**, rename it, reset a built-in list or delete your own. **Move** and **Copy** buttons: tap one, tick the ingredients you want (or *All*), tap **Next**, then pick where they go. **Tap a word to see what it is.** **Alert level per list** (*When I scan a product with these*): **Alert** puts a banner at the very top of the result: a solid header in the list's colour with a warning icon (*Contains 2 from Don't buy* / *On your Don't buy alert list*; dark text on light colours, white on dark ones), then each matching ingredient as a tappable chip (tap to see what it is), on a light tint of the colour with a soft shadow. An **X** on the header closes the banner; it comes back whenever the product page is opened again. The phone gives a clear **double vibration** (400 ms, pause, 400 ms) using the `vibration` package and the `VIBRATE` permission, falling back to a strong haptic tap on phones without a vibration motor. The ingredients are highlighted as well; **Highlight** colours the ingredients in that list's group and shows them in **bold** with a stronger tint and border (Alert lists' ingredients are bold too; only a Silent list shown as Unlisted stays plain); **Silent** keeps the list for reference and it doesn't show on scans. The user's own lists, templates and shared lists start as Alert; the built-in lists start as Highlight; Unlisted has an alert level too and starts as **Silent** (its ingredients are hidden on products; pick Alert to be warned about anything no list covers). Saved with the lists (`alert` in each list's JSON). **Reset lists** (restore icon at the top of My Ingredient Rules): one checkbox per app list (Non-veg, Egg, Dairy, Vegetarian, Vegan; Unlisted has no words, so it isn't offered) plus each template list the user has (matched by name), and *All*. An app list the user still has goes back to how it came (words, name, colour, alert level); one that's missing is **added back as a new list**. Template lists go back to their template. The user's own lists are never touched. **Renaming an app list** (e.g. Non-veg to *XYZ*) makes it the user's own list with a new id, so Reset can add Non-veg back without changing *XYZ*. Unlisted (the catch-all) stays the app's list when renamed; Vegan now behaves like the other app lists. A single built-in list can still be reset from its own page. **Drag lists to set their order**: products show the groups in this order. Also opened from Home and from **My lists** under a product's ingredients |

**Product catalogue:** every product anyone scans (guests too) is saved once per barcode in the `products` table, with the full Open Food Facts record, a scan count, and first/last scan times. Its ingredients go into an `ingredients` table (one row per ingredient, with diet: vegan / vegetarian / non-vegetarian / unknown, palm oil, additive and E-number, added sugar, likely allergens, product count) linked through `product_ingredients`. It is all written in one background call, so scanning never waits on it.

**Splitting ingredients:** `Product.splitIngredients` splits the ingredients text at every comma and semicolon. A short bracket stays with its ingredient ("Enriched flour (wheat flour, niacin, iron)"), but a long sub-list (more than 3 items, e.g. "Frosting (sugar, palm oil, water, corn syrup, ...)") or a bracket that never closes (common when a photo is read) is split into its own ingredients, so a whole list never shows as one piece. "Contains 2% or less of" is dropped from the ingredient. If Open Food Facts' English ingredients field is empty, the main field, another language, or its parsed `ingredients` list is used instead.

**Healthier alternatives:** searches Open Food Facts for products in the same category (most specific first, US products preferred, then any country, then the parent category) rated Nutri-Score A–C, and keeps up to 3 that beat the scanned product's score and have nutrition facts. Each shows why it is better (less sugar, fewer additives, more fibre...).

**Auto-update on the phone (Obtainium):** every build also publishes a GitHub Release named **Food Scanner build N** (tag `food-scanner-v0.1.N`, N = the workflow run number) with `food-scanner.apk`; older `food-scanner-v*` releases are deleted, so there is only ever one. The APK's build number is N, so each build counts as an update (still one APK, no hand-made versions). The repo is private, so the release is only visible to people with access. Setup once on the phone:
1. On GitHub: Settings > Developer settings > Personal access tokens > **Fine-grained tokens** > Generate: only the **Startup** repo, permission **Contents: Read-only**. Copy the token.
2. Install **Obtainium** (from its GitHub releases page or F-Droid) and open Settings > **GitHub personal access token**, paste the token.
3. Add app: URL `https://github.com/marukaranmaru/Startup`. Set **Filter release titles by regular expression** to `Food Scanner build` (the repo also builds Tumble Rush). Leave the rest as is. Save, then install.
4. Obtainium checks in the background and notifies when a new build is out; tap it, then confirm Android's install prompt. The first install from Obtainium may ask to replace the app if it was installed another way (keep data: same signing key, so it updates in place).
**Signing key:** every build signs the APK with the same key, so a new build installs over the old one (Android refuses an update signed with a different key; before this, each CI run made a new throwaway key). The workflow uses the repo secret **ANDROID_DEBUG_KEYSTORE_B64** if set (base64 of a JKS keystore, alias `androiddebugkey`, passwords `android`); otherwise it makes the key once and keeps it in the GitHub Actions cache (`food-scanner-signing-key-v1`). The cache is dropped if no build runs for 7 days, which would mean one more uninstall; adding the secret avoids that. The build log prints the key's SHA-256 so you can check it stays the same. **The first build with the fixed key needs one uninstall of the old app** (it was signed with a different key); after that, updates install in place.
The fixed **food-scanner-latest** release (direct download link) is still updated too. The APK is called **food-scanner.apk** everywhere: that release, the build releases and the build artifact.

**Prices:** after a barcode scan the result shows an **Estimated price** card (`lib/services/price_lookup.dart`). It asks **Open Prices** (`prices.openfoodfacts.org/api/v1/prices?product_code=<barcode>&currency=USD`), the free, no-key, crowdsourced price database from Open Food Facts, for US-dollar prices reported in the last two years. It shows the typical (median) price, the range, the number of shopper reports and the latest report's month and store; with 10+ reports the cheapest and dearest 10% are dropped. If no one has reported a price yet it says *No price reported yet*. Results are cached for the session; it runs in the background, so the result never waits. **Compare prices** opens a list of stores (Google Shopping, Walmart, Target, Amazon, Kroger, Instacart); tapping one opens that store's search for the product's brand and name in the browser (`url_launcher`; the Android manifest has a `<queries>` entry for https links). Not shown for No barcode checks. **Kroger shelf price:** the same card also shows a real price from the **Kroger Public API**, e.g. *Kroger: $3.49 · 16 oz* with the store under it (a sale price shows as *$2.99 on sale (was $3.49)*). The app calls the **`kroger-price` Supabase Edge Function** (`supabase/functions/kroger-price/index.ts`, deployed to the food-scanner project), which keeps the Kroger keys off the phone. It finds the nearest Kroger-family store (Kroger, Ralphs, Fred Meyer, King Soopers, Harris Teeter...) within 100 miles of the user's ZIP code, then looks the product up by barcode (Kroger's product id is the UPC without its check digit, padded to 13 digits); if that misses, it takes the closest match by brand and name and says *closest match: ...*. With no ZIP set, or no Kroger store within 100 miles (New Jersey and New York have none), it uses a **reference store near Cincinnati (45202)** and says *no Kroger store near you, reference price*. **ZIP code:** set it from **Compare prices > Set your ZIP code for Kroger prices** (saved on the phone). Results are cached for the session. **Setup:** create a free account at developer.kroger.com, register an application (Production environment, scope *Products*), then add its **Client ID** and **Client Secret** in Supabase > Edge Functions > Secrets as `KROGER_CLIENT_ID` and `KROGER_CLIENT_SECRET`. Until then the function answers `not_configured` and the Kroger line is simply not shown.

**Prices at other stores (Google Shopping via SerpApi, free plan):** inside the same **Prices** card as the price estimate (one card, split by a line: estimate and Compare prices on top, **Prices at other stores** below; merged Dec 2026 to keep the page shorter), the stores part lists **every** Google Shopping result for the product, **best match first**, then cheapest: price, store, the listing's title, *was $x* for sales, and delivery notes; tapping a row opens the listing. **Collapsible:** the card shows the **first 3 results** with **Show all N results** / **Show less** under them, and a chevron next to the refresh icon hides or shows the whole list. **Best match first:** each result gets a relevance score from its title: the share of the product's name words it contains, +0.3 when the brand is in it (−0.3 when it isn't), +0.2 for the same size (−0.2 for a different size). Plural/singular count as a match, and words like *oz*, *pack* and numbers are ignored. Results with about the same score (within 0.1) are ordered cheapest first, so random cheap items no longer sit at the top (`relevanceOf` / `sortByRelevance` in `lib/services/price_lookup.dart`; done in the app, so saved results are re-ordered too). Nothing is cut or hidden; a result whose title shows a different size from the product (e.g. a 6-pack, or 12 oz vs 18 oz) is greyed and marked **different size?** (sizes are compared across g/kg/oz/lb, ml/l/fl oz and ct, within 6%). Google Shopping can't look up a barcode, so it searches by **brand + name + size** from Open Food Facts. It runs in the **`store-prices` Supabase Edge Function** (`supabase/functions/store-prices/index.ts`), which keeps the SerpApi key off the phone. **Saving the free searches** (the free plan is 250 searches a month, 50 an hour): opening a product only shows results already saved (free); a search is spent only when someone taps **Search** (or the refresh icon). Results are saved per barcode in the `shopping_prices` table and reused by **every user for 7 days**. The `serpapi_usage` table counts this month's searches and the function stops at **240** (`SERPAPI_MONTHLY_LIMIT` secret to change it); past that it shows older saved results if any, otherwise *This month's free store-price searches are used up*. Failed searches are not counted. The Open Prices estimate and the Kroger line stay as they are, so all three sources can be compared. **Setup:** sign up free at serpapi.com, copy the **API key** from the dashboard, and add it in Supabase > Edge Functions > Secrets as `SERPAPI_KEY`. Until then **Search** says *Store prices aren't set up yet*. No new build is needed after adding the key.

**No barcode (photos):** the phone reads the text with Google ML Kit text recognition (free, on the phone, works offline, Latin script). `services/label_reader.dart` then cuts out the ingredients (from "Ingredients:" up to "Contains:" / "May contain" / other label text), reads the **"Contains: ..." allergen statement** separately (it counts for allergens, diet and your lists), finds additives by E-number or US name (Red 40, sodium benzoate, BHT, sucralose...), guesses allergens and vegan/vegetarian/palm oil from ingredient names, and reads the Nutrition Facts panel: US labels per serving (scaled to 100 g using the serving size, e.g. "(55g)") or EU labels per 100 g. With ingredients only, the nutrition part of the score is neutral (50) and the additive and organic parts still count. Healthier alternatives are not shown, since there is no category. Release builds keep `android/app/proguard-rules.pro`, which lets R8 ignore ML Kit's unused Chinese/Japanese/Korean/Devanagari models.

**Product submissions:** every time **Check how healthy it is** is tapped on the No barcode page (guests too), `lib/services/product_submission.dart` uploads the photos taken (ingredients, nutrition facts, product) to the private Supabase Storage bucket **`label-photos`** (`<user id or guest>/<timestamp>/ingredients.jpg`, `nutrition.jpg`, `product.jpg`) and adds a row to the **`product_submissions`** table (was `label_scans`) with status **pending**: photo paths, everything the phone read from the photos (`ingredients_raw_text`, `nutrition_raw_text`), the ingredients as checked, the "Contains:" statement, the nutrition values read, serving size, product name and user. It runs in the background, so the result never waits. **A barcode scan that finds nothing** opens the camera straight away (no tap needed) with "No product found. Barcode <number> isn't in our database yet. Please take a picture of the ingredients to add this product.", then runs the same photo flow; that submission also saves the `barcode`. If the user backs out, the not-found page has an **Add this product** button to start again. Only the ingredients photo is needed; nutrition facts, product photo and name are optional.

**Reviewing submissions:** admins open **Admin > Submissions** (Pending / Approved / Rejected). A submission shows its photos and the text read; the admin can fix the ingredients, name, brand and Contains line, add a note, then **Approve** or **Reject**. Only the ingredients are required to approve. Approving (`admin_approve_submission`) copies the product photo to the public **`product-photos`** bucket and writes the product into **`products`** with `source = 'user_submission'` (its ingredients are filed into `ingredients` / `product_ingredients` as usual). It is saved under its barcode, or under `sub-<id>` when it had none (found through Food Explorer search). From then on everyone who scans that barcode gets it from the table. If it has a real barcode, the app checks Open Food Facts at most once every 30 days in case they've added it since: if they have, their data is shown and saved (the product becomes `source = 'open_food_facts'`); if not, the saved copy is shown and `mark_product_checked` stamps `last_fetched_at` so it isn't checked again for 30 days. Products with a `sub-` code are never checked. `products.source` is `open_food_facts` for everything else.

**Admin screen** (`lib/screens/admin_screen.dart`): an **Admin** shield icon shows on Home's top bar **only for admins**. Admins are listed by email in the `admins` table, which the app can't read or change; the database checks it on every admin call (`is_admin()`, `admin_stats()`, `admin_users()` and the admin read policies on `product_submissions` and the `label-photos` bucket), so hiding the icon isn't the only protection. Three tabs, all pull to refresh: **Overview** (users, new today / in 7 days, Google sign-ins, users who gave a phone number, products, barcode scans, product submissions (and how many wait for review), ingredients, and a last-14-days table of sign-ups, history scans and submissions); **Users** (every account, newest first, with name, email, phone, Google or email, joined and last sign-in, scan counts; search box); **Submissions** (product submissions by status; see Reviewing submissions above). Add an admin in the Supabase SQL editor: `insert into public.admins (email) values ('you@gmail.com') on conflict do nothing;` then sign out and back in.

**Ingredient lists:** every product's ingredients are shown grouped into the user's lists. Groups appear in the user's order and colours. Each ingredient goes into **every list that names it** (shown in your list order); anything not named goes to **Unlisted**. A word inside a longer phrase from any list doesn't count, so *peanut butter* and *cocoa butter* (in Vegan) aren't Dairy *butter*, and *egg yolk* stays in Egg even if *egg* is moved. **One ingredient can be in several lists** (e.g. *whey* in Dairy and in a list of your own called *Avoid*); on a product it shows under each of its lists. Inside a list, **Move** and **Copy** buttons put the words in select mode: tick one or more ingredients (*All* / *None*), tap **Next**, then choose where they go. **Move** shows **every list with a radio button**, including the list the words are in now (marked *Current list* and selected to start with); move the radio button to another list or **New list** (asks for a name and creates it on the spot) and tap **Move to <list>** (the button stays off while the current list is selected) and takes the words out of this list only (other lists keep them). **Copy** shows **every list with a checkbox**: the list the words are in now is ticked and can't be unticked (*Current list*), so at least one box is always ticked; tick **one or more other lists** (and/or New list) and keeps the words where they are. A message then confirms it, e.g. *"whey" copied to Avoid. Now in 2 lists: Dairy, Avoid.* or *3 ingredients moved from Dairy to Avoid: cream, milk, whey.* **Tapping an ingredient** (on a product or inside a list) opens a **view-only description**: the lists it is in, its additive details if it is an E-number or named additive, and a short summary from Wikipedia (`lib/services/ingredient_info.dart`, the free Wikipedia page-summary API, cached per session; not shown in the demo build). No actions on that screen. Changes apply to every product, for that user only. Adding a word to a list no longer takes it out of other lists. **Words are saved as their cleaned-up singular** (`IngredientFilters.canonical`): lower case, single spaces, last word made singular (*Eggs* -> *egg*, *Tomatoes* -> *tomato*, *Berries* -> *berry*, *Egg Whites* -> *egg white*; *molasses*, *hummus*, *oats*, *cookies* -> *cookie* and a few others are handled as exceptions). When what was typed changes, it is added straight away and the message says so (FYI only, no choice): *"eggs" was cleaned up to "egg" and linked to the existing ingredient "egg". "egg" added to Don't buy* (or *(a new ingredient)* when the database doesn't have it yet). If the list already has the word in any form, nothing is added: *"egg" is already in Don't buy and covers "eggs" too*. Copy and Move use the same rule, and scans still match both forms (*berry* matches *berries*). **Each list word is linked to one ingredient in the database** (see *Ingredient links* under Database). **Vegan is a normal list:** an ingredient is Vegan only if Vegan names it, and never when Non-veg, Egg, Dairy or Vegetarian also names it (*chicken broth (water, salt)* is Non-veg only). Anything no list names goes to **Unlisted**, which has no words of its own (alert level: Silent by default, changeable like any list): you can't add words to it, and it isn't offered as a Move/Copy target; to sort an Unlisted ingredient, add its word to a list or move it from the product. **Older saved lists** (where Vegan was the catch-all) are converted when loaded: Vegan keeps the user's words plus the known vegan ingredients, and Unlisted is added at the end. **Voice input:** the add-word box and the search box have a mic button (`lib/widgets/mic_button.dart`, the `speech_to_text` package, the phone's own speech recognition; asks for microphone permission the first time; tap again to stop). Defaults are in `lib/services/ingredient_filters.dart`. Lists are saved in the account (`profiles.ingredient_filters`, JSON; empty means the defaults) or on the phone for guests; changes made as a guest are kept on first sign-in.

**Nutrition facts:** Open Food Facts stores values per 100 g/ml; US labels show them per serving. The app shows **per serving by default**, with a switch to per 100 g/ml, using Open Food Facts' per-serving values or scaling by the serving size. The score itself is still worked out per 100 g.

**Food Explorer data and the import:** the list, search, categories and paging all run in the database (`products.food_group`, `products.search_text` with a trigram index, `food_group_counts()`), so the phone only downloads one page of list columns at a time. To fill it beyond what users have scanned, run the **Food Scanner import** workflow (GitHub > Actions > Food Scanner import > Run workflow). It runs `tool/import_off_test.dart`, which pages through Open Food Facts' classic search (`cgi/search.pl`; products sold in the US with nutrition facts completed, most scanned first, falling back to the v2 search API), scores each product with the app's own scoring code, and saves them through `import_products()` together with their ingredients. Default 20,000 products, about 25 minutes (Open Food Facts allows about 10 searches a minute); if it stops, rerun with the page it printed as the start page. Imported foods have a scan count of 0, and an import never overwrites a product someone has scanned. 20,000 foods use roughly 150 MB of the 500 MB free Supabase database.

Opening a food from Food Explorer or History does not count as a scan and does not add it to history again; only the + button does.

**Guest vs signed in:** guests can scan everything; their history and diet preferences are saved on the phone and survive closing the app. Signing in moves that history into the account. Signed-in users get history and profile saved in Supabase, so they come back on any device.

## Product lookups (our table first)

When a barcode is scanned, the app looks in our own `products` table first:

- **Found:** the product is shown straight from the table, with no Open Food Facts call, and the scan is counted (`record_product_hit`).
- **Found but over 30 days old:** the saved copy may be out of date, so the app fetches the latest from Open Food Facts and shows that, then updates the same row in the background (`refresh_product`, no extra scan counted). If Open Food Facts can't be reached, the saved copy is shown instead.
- **Not found:** the app asks Open Food Facts and saves the product to the table (`record_product_scan`).

`products.last_fetched_at` records when each product was last pulled from Open Food Facts; every save (scan, refresh or import) sets it to now. The 30 days lives in the app (`CatalogApi.refreshAfter` in `lib/services/catalog.dart`), so it can change without touching the database.

## Ingredient links (lists <-> ingredients table)

Every word in a signed-in user's ingredient lists points to exactly one row in `ingredients`, so there is only one *egg* however many lists or users have it.

- `ingredients.match_key`: the name cleaned up the same way as the app (`ingredient_match_key()` / `ingredient_singular()` in `supabase/schema.sql`, same rules as `IngredientFilters.canonical`). Set by a trigger on every insert/rename; filled in for existing rows.
- `ingredients.user_defined` / `created_by`: set when a user adds a word no ingredient has yet. The new ingredient is named by its key (e.g. *abc*), keyed `user:abc`, and only one user-made ingredient can exist per word. A second user adding *abc* (or *ABC*, *abcs*) links to that same row.
- `list_ingredients (user_id, list_id, list_name, ingredient_id, term)`: the links. Rebuilt by a trigger whenever `profiles.ingredient_filters` changes, so adding, copying, moving, resetting, importing a shared list and saving guest lists at sign-in are all covered. Users can read only their own links. Existing users' lists were linked when this was added.
- Lookup order when several scanned rows share a word (e.g. `en:egg` and `text:egg` from Open Food Facts): Open Food Facts taxonomy rows first, then the most used.
- Guests' lists stay on the phone and are linked when they sign in. A user who never changed the default lists has no saved lists, so nothing is linked until their first change.

## How the score works

`lib/services/scoring.dart`

| Part | Weight | Based on |
|---|---|---|
| Nutrition | 60% | Nutri-Score style points per 100 g: calories, sugar, saturated fat and salt count against; fibre, protein and fruit/veg/nuts count for. Drinks use stricter limits. |
| Additives | 30% | Starts at 100: minus 35 for each **High concern** additive, 15 for each **Moderate concern** one and 5 for each **Limited concern** or not-yet-rated one. **No concern** additives cost nothing. Uses the user's own levels where they set them |
| Organic | 10% | Organic label |

The per-part score breakdown (Nutrition / Additives / Organic bars) sits inside the **main product card**, under the name and score ring, in a compact form; there is no separate Score breakdown tile (Dec 2026), to keep the page shorter.

Any high-concern additive caps the total at 49. **Additives** are listed with their plain name, what they are used for, a one-line note and a concern level: **No concern** (safe at food amounts), **Limited concern** (safe in normal amounts; some may want to limit it), **Moderate concern** (allowed, but studies raise questions) and **High concern** (linked to health concerns; best avoided). On a product they are **grouped by level**, highest first. **Tap an additive to set your own level** (e.g. make E332 a high concern for you): it is used on every product and in your score, shown as *Your setting* with the app's level beside it, and listed under **My additive levels** on the My Ingredient Rules page (tap x to go back to the app's level). Saved in the account (`profiles.additive_levels`, e.g. `{"e332": "high"}`) or on the phone for guests. The shared product catalogue always stores the app's own score. The table of about 160 common E-numbers is in `lib/services/additives.dart` (based on general EU/US food-safety assessments; editable, not medical advice). Sub-types count once (E336 and E336i show as one, *Potassium tartrates (cream of tartar)*). Codes not in the table show as **Not rated** and count as limited concern.

## Dark mode

**Profile > Appearance** has three choices: **Light** (the default), **Dark**, and **Phone** (follows the phone's own dark mode setting). It applies straight away and is saved on the phone (`theme_mode` in shared_preferences), so it stays after closing the app.
Both themes are in `lib/theme.dart` (`AppTheme.light()` / `AppTheme.dark()`: dark background `#111512`, cards `#1D231F`, a brighter brand green for contrast). Screens don't use fixed greys or white any more: they use `context.muted`, `context.faint`, `context.card`, `context.orangeTint`... from the `AppColors` extension in the same file, which switch with the theme. Use those for any new screen. The camera screens stay black in both modes; the QR code and Google button stay white. The demo build shows dark mode with `?theme=dark` (screenshots 15-17).

## App icon

A white leaf inside green scan-frame corners, with a yellow scan line across it, on the brand green (`#1E9E4A` gradient). It replaces Flutter's default blue icon.
Sources are in `assets/icon/`: `full.svg`/`full.png` (whole icon, older Android and web), and `fg` + `bg` (Android adaptive icon: the foreground sits inside the safe zone so circle, squircle and rounded-square masks all show it whole).
The icon is set by **flutter_launcher_icons** (config under `flutter_launcher_icons:` in `pubspec.yaml`); the build workflow runs `dart run flutter_launcher_icons` after `flutter create`. To change it, edit the SVGs, export them to 1024x1024 PNGs (`rsvg-convert -w 1024 -h 1024 fg.svg -o fg.png`) and push. Locally, run `dart run flutter_launcher_icons` once after `flutter create`.
After installing the update, some launchers keep the old icon cached for a while; restarting the phone or removing and re-adding the home-screen shortcut shows the new one.

## Project layout

```
food_scanner/
  lib/
    main.dart               app start, theme, demo routing
    config.dart             build settings (Supabase keys, DEMO)
    models/product.dart     Product, ScanEntry, diet options
    services/
      off_api.dart          Open Food Facts lookup + healthier alternatives
      catalog.dart          reads the shared product catalogue for Food Explorer; food groups
      scoring.dart          health score, nutrient levels, suggestions, diet warnings
      additives.dart        additive concern table
      ingredient_filters.dart  the user's ingredient lists: defaults, sorting, moving/copying words, search
      label_reader.dart     no-barcode photos: ingredients, additives, allergens and nutrition facts from label text
      ocr.dart              reads text in a photo (ML Kit on Android; stub on web)
      app_state.dart        login, guest mode, profile, history (Supabase; guest history on the phone), product catalogue saves
      demo_data.dart        sample products for DEMO builds
    screens/                welcome, login, home, scanner, label_camera (Scan Ingredients camera), ingredient_match (Your Ingredients page), label_scan (no barcode), filters (ingredient lists), result, foods (Food Explorer), history, profile
    widgets/score_badge.dart
    services/ingredient_info.dart  short ingredient descriptions from Wikipedia
    services/notifications.dart  welcome notification on the phone (stub on web)
    services/shared_lists.dart  share/import lists by code or QR
    services/list_templates.dart  ready-made lists (9 allergens, Halal, Jain, Gluten...)
    widgets/mic_button.dart   mic button for text boxes (speak instead of type)
  android/app/src/main/AndroidManifest.xml   camera + internet permissions
  supabase/schema.sql       tables + row-level security
  test/widget_test.dart     score tests
  test/label_reader_test.dart   reading labels from photo text; additive names
  test/ingredients_split_test.dart  splitting ingredients at commas, declared allergens, Contains statement
  test/ingredient_filters_test.dart   sorting ingredients into lists
  tool/screenshots.mjs      README screenshots (used by CI)
```

## Install on your phone

**Download link:** https://github.com/marukaranmaru/Startup/releases/tag/food-scanner-latest

1. Open that link in Chrome on your Android phone (sign in to GitHub first, since the repo is private).
2. Tap **app-release.apk** to download it.
3. Open the download. When Android asks, allow **Install unknown apps** for Chrome, then tap **Install**.

Every push to `main` that changes `food_scanner/` rebuilds the APK with GitHub Actions (**Food Scanner (APK + screenshots)**)
and replaces the file on that page, so the link always has the newest version. The same APK is also attached to each run
under **Artifacts** as `food-scanner-apk` (a zip).

## Turn on login (Supabase)

The app is already linked to the `food-scanner` Supabase project (URL and anon key in `lib/config.dart`; the schema below has been applied). To point it at a different project:

1. Create a free project at [supabase.com](https://supabase.com).
2. Open **SQL Editor**, paste in `supabase/schema.sql`, and click **Run**. (Run it again after updates; it only adds what is missing.)
3. Under **Project Settings > API**, copy the **Project URL** and the **anon public** key.
4. On GitHub, go to this repo's **Settings > Secrets and variables > Actions** and add `SUPABASE_URL` and `SUPABASE_ANON_KEY`. The next APK build will include them.
5. To let people sign in straight after signing up, turn off **Authentication > Sign In / Providers > Email > Confirm email** (done for the food-scanner project).

## Google sign-in (one-time setup)

The app opens Google sign-in in the browser through Supabase (`signInWithOAuth`), and Google sends the user back to the app at `com.karanmaru.foodscanner://login-callback` (intent filter in `android/app/src/main/AndroidManifest.xml`). Guest scans move into the account, as with email sign-in. This works with any APK signing key, so the CI builds need nothing extra. It needs three settings outside the code:

1. **Google Cloud Console** (console.cloud.google.com): create a project, set up the **OAuth consent screen** (External, app name "Food Scanner", your email), then **Credentials > Create credentials > OAuth client ID > Web application**. Under *Authorized redirect URIs* add `https://muurlgguetdnscnxvoxx.supabase.co/auth/v1/callback`. Copy the **Client ID** and **Client secret**.
2. **Supabase > Authentication > Sign In / Providers > Google**: turn it on, paste the Client ID and Client secret, save.
3. **Supabase > Authentication > URL Configuration**: add `com.karanmaru.foodscanner://login-callback` under *Redirect URLs*, and set *Site URL* to the same value (the default `http://localhost:3000` is why old confirmation links opened localhost).

Until step 2 is done, the button shows "Google sign-in is not switched on in Supabase yet."

## Run it on Windows (IntelliJ)

1. Install Flutter and Android Studio, and add the Flutter and Dart plugins to IntelliJ. Then run `flutter doctor`.
2. In a terminal:
   ```
   git clone https://github.com/marukaranmaru/startup
   cd startup\food_scanner
   flutter create --platforms=android,ios,web --project-name food_scanner --org com.karanmaru .
   flutter pub get
   flutter run --dart-define=SUPABASE_URL=https://xxxx.supabase.co --dart-define=SUPABASE_ANON_KEY=your-anon-key
   ```
   The `flutter create .` step only adds the missing platform folders. It keeps `lib/`, `pubspec.yaml` and the Android manifest.
3. To try it with no internet or Supabase, use the sample products: `flutter run --dart-define=DEMO=true`.
4. In IntelliJ, open `startup/food_scanner` (the folder inside your clone), then put the same `--dart-define` flags in **Run > Edit Configurations > Additional run args**.

### One click: `run_on_phone.bat`

Double-click `food_scanner\run_on_phone.bat` to build and run the app on the phone over USB, in debug mode with hot reload. This is much faster than waiting for the GitHub APK.

- The device id of Karan's Pixel 9a (`54081JEBF17643`) is set in the file. For another phone, run `run_on_phone.bat <device-id>`; `flutter devices` lists the ids.
- Before the first run, plug the phone in, turn on **Developer options > USB debugging**, and tap **Allow** on the phone.
- It does every setup step itself, and they are safe to repeat:
  1. `flutter create` adds the Android project files, the first time only. Without them the build fails with "deleted Android v1 embedding".
  2. `tool\prepare_android.ps1` turns on desugaring, the same as the GitHub build. It also adds `androidx.concurrent:concurrent-futures` to the `camera_android_camerax` plugin. Without that, the newer Java bundled with Android Studio stops with "CallbackToFutureAdapter not found". The GitHub build uses Java 17 and doesn't need it.
  3. `flutter pub get`.
  4. `flutter run -d <device>`. The Supabase URL and key come from `lib/config.dart`, so no `--dart-define` is needed.
- While it runs, type `r` in the window to hot reload, `R` to restart, and `q` to quit.

## Ideas for later

- Your own differentiating features
- Offline cache of scanned products
- Search by product name
- Scan photos of ingredient labels (OCR) when a product isn't in the database
- iPhone build (needs a Mac or a cloud build service)

## Builds (GitHub Actions)

**Only one build runs at a time:** a new push to `main` cancels the Food Scanner build that is still running (`concurrency` with `cancel-in-progress` in `.github/workflows/food-scanner.yml`), so the newest code is always the one being built.

Every push to `main` that touches `food_scanner/` runs `.github/workflows/food-scanner.yml`: analyze, tests, release APK, then demo screenshots. The APK replaces the single `app-release.apk` on the **Food Scanner (latest build)** release (no versioning while in development). Each run also keeps the APK as a zipped artifact for about 90 days. Dart packages, Gradle downloads and the Playwright browser are cached between runs, so later builds are a few minutes faster than the first. Android's release lint check is switched off for now (it crashes on the image_picker plugin); see [TODO.md](TODO.md).

**User details:** stored in the `profiles` table (one row per account, created by the `handle_new_user()` sign-up trigger): `first_name`, `last_name`, `full_name`, `email`, `phone`, plus `diet_prefs`, `ingredient_filters` and `additive_levels`. Email sign-ups pass first name, last name and phone as sign-up metadata, which the trigger copies into the row; Google sign-ups get their name and email from Google and add the phone on the *Finish your profile* screen. Changes on the Profile page update the same row.

**Welcome after sign-up:** when someone signs up with email, or a Google user finishes their profile (adds their phone), the app:
1. Shows a **welcome notification** on the phone ("Welcome to Food Scanner, <first name>!"). It's a local notification from the app itself (`flutter_local_notifications`, `lib/services/notifications*.dart`), so it's free and needs no Firebase or server. Android 13+ asks for notification permission the first time. The CI workflow turns on Java library desugaring in the generated Android build, which this plugin needs.
2. Calls the **`welcome-email` Supabase Edge Function** (`supabase/functions/welcome-email/index.ts`, deployed to the food-scanner project). It sends a one-time welcome email through **Resend** (free tier, about 3,000 emails a month) and records `profiles.welcome_email_sent_at`, so the email only goes out once. **Setup:** create a free account at resend.com, make an API key, and add it in Supabase > Edge Functions > Secrets as `RESEND_API_KEY`. Until then the function does nothing (`not_configured`). Without a verified domain, Resend only delivers to your own Resend account email (sender `onboarding@resend.dev`). To email real users, verify a domain in Resend and set the secret `WELCOME_FROM`, e.g. `Food Scanner <hello@yourdomain.com>`. Real SMS texts would need a paid service (e.g. Twilio), so they aren't used.

**Sharing lists and templates:**
- **Share a list:** open a list and tap the **share** icon. The app saves a copy online and shows a **6-character code** and a **QR code**, with a **Share** button (WhatsApp, SMS, email... through the phone's share sheet).
- **Import a list:** on My Ingredient Rules, tap the **download** icon, then type the code or **Scan QR code**. Scanning a list's QR code with the normal barcode scanner on Home works too. You see what's in the list first, then **Add list** makes your own copy (renamed if you already have a list with that name). Your changes never affect the original, and theirs don't affect yours.
- **Ready-made lists:** at the top of My Ingredient Rules, an **Add ready-made lists** card (or the library icon in the top bar) opens lists to add with one tap, in three sections (`lib/services/list_templates.dart`): **Allergies (the 9 major US allergens)**: Milk, Eggs, Fish, Shellfish, Tree nuts, Peanuts, Wheat, Soy, Sesame, each its own list with hidden names (whey and casein in Milk, albumin in Eggs, tahini in Sesame...), with an **Add all 9** button (or *Add the other N*); **Religion & diet**: Not halal (pork, alcohol, blood, gelatin, rennet, l-cysteine...), Not Jain, Onion & garlic; **Health & lifestyle**: Gluten, Artificial colours, Artificial sweeteners, Seed oils. A list already added shows **Added**. Allergy lists sit alongside the diet lists, so one ingredient can be in both (whey in Dairy and in Milk); the allergens the label declares ("Contains: milk") land in them too. They're starting points, not religious or medical rulings. (The old *Nuts & peanuts* and *Soy* templates were replaced by the allergen lists; lists people already added are kept.)
- **Storage:** `shared_lists` table (code, name, colour, ingredients, who shared it, import count). The app can't read the table directly, only through `create_shared_list()` (makes a unique code without 0/O/1/I) and `import_shared_list(code)` (returns the list and counts the import). These are in `supabase/schema.sql` and applied to the food-scanner project. Works for guests and signed-in users; needs internet.
- **Later idea:** a public library where users publish their own lists, sorted by import count.

## Text style

Titles and headings use **Title Case** (e.g. *Scan a Product* on Home, *Healthier Alternatives*, *Nutrition Facts*, *Prices at Other Stores*, dialog and page titles). Short words like *a*, *at*, *of*, *and* stay lower case unless first. Buttons and sentences keep normal sentence case. List names from the app and the ready-made templates are Title Case too (*Non-Veg*, *Tree Nuts*, *Not Halal*, *Onion & Garlic*, *Artificial Colours*, *Seed Oils*; template groups *Religion & Diet*, *Health & Lifestyle*). Lists saved before this change are renamed on load when the name matches the app's or a template's name ignoring case (`IngredientFilters._canonicalName`); names the user typed for their own lists stay as typed. The Home greeting always capitalises the first letter of the first name (*Hi Karan*), whatever case was typed at sign-up.

The ingredient lists page (opened from **My Ingredient Rules** on Home) is titled **Manage Ingredient Rules** (the title shrinks slightly on narrow phones instead of being cut off); its top bar has only **Import** and **Reset** buttons (Ready-made lists open from the green card at the top of the page).

The Home floating button for the no-barcode photo flow is labelled **Scan Ingredients** (was *No barcode*); it sits just above **Scan**. It opens the camera for the ingredients, then the **Your Ingredients** page (ingredients on your lists, Raw Ingredient Text, **Retake** / **Next**); **Next** takes the Nutrition Facts and product photos (both optional) and goes on to the result. See *Scan Ingredients (label camera)* under Screens.

**Enter Product Name step (photo flow):** after the ingredients, nutrition and product photos, the *Enter Product Name (optional)* box (buttons **Skip**, which goes on without a name, and **Check how healthy it is**, which uses the name typed; both open the result) also shows an **Ingredients** section: the ingredients read from the photo, sorted into the user's **ingredient rule lists** (same coloured groups as on the product page; tap one for its description). Any **Alert** list the ingredients break shows its red banner on top and the phone buzzes once (the result page then doesn't buzz again; `ResultScreen.alertBuzzed`). A **Raw Ingredient Text** link under the groups opens the text exactly as the phone read it from the ingredients photo (selectable, so it can be copied). The same link is in the **Ingredients** section of the result page for products from photos (`ResultScreen.rawIngredientsText`); admins also see it in the submission review. It shows *Reading the ingredients…* until the photo has been read, then fills in by itself (`_askName` in `lib/screens/label_scan_screen.dart`, using `GroupedIngredients` from `result_screen.dart`).

## Menu, Help & Support, bug reports

**Home menu (☰, top left, or swipe from the left edge):** Profile (or Sign In for guests), Manage Ingredient Rules, History, Food Explorer, then Help & Support, Report a Bug, About Us, and Admin for admins. The Home top bar keeps only Food Explorer and History; Admin and Profile moved into the menu.

**Help & Support** (`lib/screens/support_screen.dart`, from the menu and from Profile): **Submit a Query** (subject + message; saved to the `support_queries` table, then the phone's email app opens addressed to `AppConfig.supportEmail` with it filled in, ready to send), **Report a Bug**, **About Us** (what the app does, data from Open Food Facts and user submissions, not medical advice), the contact email and app version.

**Report a Bug** (`lib/services/bug_report.dart`): a bug icon in the top bar of the product page, Food Explorer, History, Manage Ingredient Rules and the photo (No Barcode) form, plus the menu and Help & Support. The user describes the problem; it's saved to the `bug_reports` table with the page it came from and context (barcode, product name, score, ingredient text, raw text read from the photo, platform, app version). Guests can report too.

**Admin > Feedback** tab: open / fixed / closed bug reports (buttons to change the status) and support queries. Both tables are insert-only for users; only admins can read them (`supabase/schema.sql`, applied to the food-scanner project).

