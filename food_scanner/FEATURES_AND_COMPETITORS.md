# Food Scanner: Features and Competitors

What the app does today, how it compares with similar apps, and ideas worth borrowing.
Keep this updated as features change. Competitor numbers are from public store pages and change often. Each has its source and when it was checked.

*Last updated: 7 Dec 2026*

---

## 1. Our key differentiator

**Your own ingredient lists.** Users build and name their own lists (e.g. *Don't buy*, *Danger*, *Avoid*, *Onion & garlic*, *Gluten*) on top of the built-in Non-veg / Egg / Dairy / Vegetarian / Vegan lists. They pick colours and order, and **move, copy and search** ingredients across lists, by typing or by voice. One ingredient can sit in several lists. Every product's ingredients are then shown grouped into *the user's* lists.

Most scanner apps give a **fixed verdict** (Yuka: a score; Bobby Approved: approved or not; EWG: 1-10). Fig lets users pick from preset diets and allergens. As far as we found, **none let users build several free-form, named ingredient lists** the way we do.

---

## 2. Current features

### Scanning and results
- **Barcode scanner**: EAN-13, EAN-8, UPC-A/E, Code 128, with torch and camera switch; or type a barcode by hand.
- **No barcode? Photograph the label**: on-phone text recognition (Google ML Kit, free, offline) reads the ingredients and the Nutrition Facts panel; the user can fix the text before scoring.
- **Health score out of 100** (Excellent / Good / Poor / Bad) with a score breakdown: nutrition, additives, processing (NOVA), and more.
- **Suggestions**: what's high or low and which additives to watch.
- **Healthier alternatives**: up to 3 better products from the same category (US first), each with why it's better.
- **Nutrition facts per serving** (matches the US label) and per 100 g/ml, **worst first** (red, then orange, then green).
- **Additives in plain words**: code, name, purpose, one-line note and concern level (No / Limited / Moderate / High), grouped by level.
- **Your own additive levels**: set your own concern level for any additive; it's used in your score on every product.
- **Diet and allergy warnings**: vegan, vegetarian, no palm oil, gluten, nuts and more, from profile settings.

### Ingredient lists (key feature)
- Built-in lists: Non-veg, Egg, Dairy, Vegetarian, Vegan (catch-all for plant foods).
- **Create your own lists**, rename, choose a colour, delete, and **drag to reorder**.
- **One ingredient can be in several lists**; products show it under each.
- **Move / Copy** buttons with **multi-select**: move to one list, copy to one or more lists, or straight into a **new list**.
- **Confirmation message** naming every list the ingredient is now in.
- **Search across all lists** with **voice input (mic)**; results show every list that has the ingredient, highlighted.
- **Add ingredients by typing or speaking**.
- **Tap an ingredient** for a view-only description: its lists, additive details, and a Wikipedia summary.
- **Share a list** by 6-character code or QR code (WhatsApp, SMS... via the share sheet); others **import a copy**.
- **Templates**: Gluten, Not halal, Not Jain, Onion & garlic, Artificial colours, Artificial sweeteners, Seed oils, Nuts & peanuts, Soy.
- Smart matching: *peanut butter* and *cocoa butter* are not Dairy *butter*; *egg yolk* stays in Egg.

### Food Explorer (product database)
- Every product anyone scanned plus popular US foods imported from Open Food Facts.
- Search (name, brand, category, barcode), **category chips and grid**, sort (most scanned, healthiest, least healthy, newest), loads 30 at a time.
- **+** adds a food to your history.

### Accounts and data
- **Sign in with Google** (new users get an account automatically), **email sign-up** (first name, last name, email, **phone required**, password), or **guest mode** (no login, data stays on the phone).
- *Finish your profile* step for Google users without a phone number.
- **History** of scans with average score; saved to the account, or on the phone for guests (moved into the account on first sign-in).
- **Welcome notification** after sign-up (free, on the phone). **Welcome email** through Resend is ready but needs an API key, plus a domain to reach real users.
- Our own **product and ingredient database** (Supabase, free tier) grows with every scan.

### Platform
- Flutter, Android first; APK built automatically on every push (GitHub Actions); free stack (Open Food Facts, Supabase free tier, ML Kit, Wikipedia).

---

## 3. Similar apps

| App | Downloads / users | Rating | What it does | Price | Custom ingredient lists? |
|---|---|---|---|---|---|
| **Yuka** | 10M+ on Google Play; claims **80 million users**, 4M food + 2M beauty products | 4.7 (~189K reviews, Play) | Scores food and cosmetics (excellent / good / mediocre / poor) on nutrition, additives and organic; suggests healthier alternatives; no ads | Free; yearly subscription for extras | No (fixed score) |
| **Fig** | 500K+ on Google Play; claims **1M+ members** | 4.6 (~8.1K reviews, Play) | Checks ingredients against **2,800+ dietary options** (allergies, low-FODMAP, etc.); lists of compatible foods at 100+ grocery stores and restaurants; **profiles for multiple people**; shopping lists | Free with a few scans a month; Fig+ subscription (a user reported about $10/month or $50/year) | Partly: preset diets and allergens, not free-form named lists |
| **Open Food Facts** | ~2.8M Android installs (AppBrain); **3.6M+ products** in its open database, 180+ countries | 4.2 (~7.2K ratings) | Nutri-Score (A-E), NOVA processing (1-4), allergen alerts, carbon footprint and packaging, Open Prices; open source, free, no ads, can be used anonymously | Free | Basic food preferences only |
| **Bobby Approved** | iPhone only; **168K ratings** on the App Store | 4.9 | "Approved" / not approved by a list of **100+ flagged ingredients** (artificial flavours, sweeteners, dyes, seed oils); flagged ingredients highlighted in red, tap for why; alternatives; search by store; shopping lists; share custom lists | Free | Fixed flag list; can share lists but not define the rules |
| **Fooducate** | ~3.1M Android installs (AppGoblin) | 2.8 on Play (~18.2K ratings) | Calorie and diet tracker with barcode scanner (350K+ products), A-D grades, healthier alternatives, recipes, community | Free with ads; Pro subscription | Pro has diet filters (keto, vegan, gluten-free) |
| **EWG's Healthy Living** | App Store: 3.9K ratings | 4.2 | 1-10 safety scores for 200K+ food, cosmetics and cleaning products; comparisons and safer alternatives | Free; premium $19.99 | No |
| **Underneath** | 50K+ on Google Play | 4.6 (~1.8K reviews) | 0-100 score (additives, processing, nutrition), plain-language additive notes, cleaner swaps, ingredient-photo scan, history | Underneath Plus subscription (a 2026 user reported €54.99/year) | No |
| **Spokin** | App Store: 905 ratings | 4.6 | Food-allergy community: hidden-allergen help, reviews of restaurants, hotels and allergists from people with the same allergies, safe products and recipes, travel guides | Free | Allergy profile, not ingredient lists |

---

## 4. Ideas to borrow (and how we'd do it)

| Idea | Seen in | How it fits us | Effort |
|---|---|---|---|
| **Cosmetics and personal care scanning** | Yuka, EWG | Same scanner; Open Beauty Facts (sister of Open Food Facts) is free. Lists could cover cosmetic ingredients too | Medium |
| **Profiles for family members** | Fig | Each family member gets their own lists (e.g. kid's allergies, partner's vegan); scan shows a warning per person | Medium |
| ~~Shareable lists / templates~~ **Done (Dec 2026)** | Bobby Approved | Share by code/QR and ready-made templates are built. Next: a public library of user-published lists, and share links that open the app | Medium; strengthens our key feature |
| **Shopping list** | Fig, Bobby Approved | Add a scanned or Explorer product to a shopping list | Small |
| **Search by store / where to buy** | Fig, Bobby Approved | Needs store data; Open Food Facts has some *stores* info | Medium-Large |
| **Nutri-Score and NOVA badges on results** | Open Food Facts | We already store them (Explorer); show them on the result page too | Small |
| **Eco / packaging info** | Open Food Facts | Eco-Score and packaging are in Open Food Facts data | Small |
| **Recall alerts** | Spokin (user reported) | FDA/USDA recall feeds; notify if a scanned product is recalled | Medium |
| **Restaurant checks** | Fig, Spokin | Out of scope for now | Large |
| **Plain-language "why" for each flagged ingredient** | Bobby Approved, Underneath | We have it for additives and Wikipedia text for ingredients; could add a short "why it's on your list" note per list | Small |
| **Calorie and meal tracking** | Fooducate | Different product; probably skip | Large |
| **Price logging** | Open Food Facts (Open Prices) | Let users add the price they paid; Open Prices API is free | Medium |

### Where we can be better
- **Flexibility**: free-form named lists with move, copy, search and voice. Others give fixed verdicts or preset diets.
- **Free**: Fig, Underneath and Yuka put key features behind subscriptions; our stack is free.
- **No-barcode photo scan** built in (Underneath has it; most others don't).
- **Personal additive levels**: users can disagree with the app's rating, which fixed-score apps don't allow.
- **Transparent score**: we show the score breakdown; Bobby Approved is only yes/no.

### Risks to watch
- Yuka has a huge head start (80M users) and a large product database; our coverage depends on Open Food Facts.
- Fig is closest to our idea (diet profiles); if it adds free-form lists the gap narrows.

---

## Sources
- Yuka: [Google Play listing](https://play.google.com/store/apps/details?id=io.yuka.android)
- Fig: [Google Play listing](https://play.google.com/store/apps/details?id=com.fig)
- Open Food Facts: [AppBrain stats](https://www.appbrain.com/app/org.openfoodfacts.scanner), [Open Food Facts press page](https://sg.openfoodfacts.org/press)
- Bobby Approved: [App Store listing](https://apps.apple.com/us/app/-/id1571725006)
- Fooducate: [AppGoblin stats](https://appgoblin.info/apps/com.fooducate.nutritionapp)
- EWG's Healthy Living: [App Store listing](https://apps.apple.com/us/app/ewgs-healthy-living/id703155791)
- Underneath: [Google Play listing](https://play.google.com/store/apps/details?id=com.underneath.v2)
- Spokin: [App Store listing](https://apps.apple.com/us/app/-/id1201909035)
