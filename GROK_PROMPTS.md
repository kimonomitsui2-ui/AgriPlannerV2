# Grok Visualization Prompts

Ready-to-paste prompts for rendering the Agri-Planner diagrams (ERD, DFD Level 0,
DFD Level 1) with Grok Imagine (or any image model). Paste one prompt at a time.

> Tip: image models render text imperfectly — the field lists are intentionally
> trimmed. If a label comes out garbled, ask Grok to refresh just that label or
> simplify further. Keep the style block at the top of each prompt so the three
> diagrams come out visually consistent.

---

## 1. ERD (Entity-Relationship Diagram)

```text
Draw a professional ERD (entity-relationship diagram) for a hog farm management app called Agri-Planner. Clean white background, flat modern style, crisp thin borders, dark gray text, high contrast, without a title banner at top so there is maximum room for the diagram.

Shapes: each entity = a rectangle with a colored header band (the header repeats the table name) and a tiny attribute list inside in small font. Relationships = straight lines with crow's foot notation at the "many" end, one-to-one shown as two ticks. Use these colors: users = blue, farms = green, pigs/growth/breeding = purple, feeds/stock = orange, expenses/budgets/sales/health = teal, news/prices/fetch-state = gray.

Entities (fields shown as: name : type):
- users (id PK, email, name, role [user|admin])
- farms (id PK, user FK, name, currency, region, province, city)
- pigs (id PK, farm FK, tag, status, pigType, targetWeight)
- growth_records (id PK, farm FK, pig FK, date, weight)
- feed_types (id PK, farm FK, name, unit, stockUnits, reorderLevel)
- stock_movements (id PK, farm FK, feed FK, date, movementType, quantity)
- expenses (id PK, farm FK, date, category, amount)
- budgets (id PK, farm FK, name, startDate, endDate, amount)
- breeding_events (id PK, farm FK, sowPig FK, boarPig FK, eventType, date, expectedDate)
- sales (id PK, farm FK, pig FK, date, weightKg, salePrice, buyer, notes)
- pig_health_events (id PK, farm FK, pig FK, eventType, date, symptom, medication, cost, outcome, notes)
- news_items (id PK, title, source, category, locationKey, publishedDate)
- market_prices (id PK, locationKey, date, pricePerKg, source, isManual)
- news_fetch_state (id PK, locationKey, lastSuccessAt, ok)

Relationships to connect:
- users 1 to 1 farms ("owns") — note: admins own NO farm
- farms 1 to many: pigs, feed_types, expenses, budgets, breeding_events, growth_records, stock_movements, sales, pig_health_events
- pigs 1 to many growth_records
- pigs 1 to many breeding_events (via sowPig)
- pigs 1 to many sales
- pigs 1 to many pig_health_events
- feed_types 1 to many stock_movements
- news_items, market_prices, and news_fetch_state get NO lines to any other entity; group them together in the gray corner with a dotted outline labeled "shared geo-keyed data (no FK)".

Layout: place users on top-left, farms directly under it, the main farm-owned entities in the middle, news+prices+fetch-state in the right-bottom gray block. Write relationship names on the lines. Keep the drawing clean and readable.
```

---

## 2. DFD Level 0 (context diagram) — Gane & Sarson

```text
Draw a DFD Level 0 context diagram in Gane & Sarson notation for "Agri-Planner", a hog farm management app backed by a PocketBase database. Clean white background, flat professional style, crisp arrows, dark labels, no title banner.

Shapes exactly as Gane & Sarson:
- Process = one large rounded rectangle labeled "P0 Agri-Planner System" in the center.
- External entities = three plain rectangles: "Farmer" on the left, "Admin" on the right, "Google News RSS" at the top-right.
- Data store = one open-ended rectangle (rectangle with the right end open) labeled "D0 PocketBase Database" directly below the process.
- Data flows = straight arrows with small text labels on each line.

Flows to draw:
- Farmer -> P0: "credentials, farm data, records, refresh request"
- P0 -> Farmer: "screens, dashboards, analytics, reports, news, prices"
- Admin -> P0: "admin credentials, register another admin"
- P0 -> Admin: "admin console, account list"
- P0 -> Google News RSS: "location query"
- Google News RSS -> P0: "RSS news items"
- P0 -> D0: "reads / writes" (draw the arrow from the bottom of P0 into the open end of the store)

Give the diagram generous spacing, no clutter, readable label font.
```

---

## 3. DFD Level 1 (decomposition) — Gane & Sarson

```text
Draw a DFD Level 1 diagram in Gane & Sarson notation for "Agri-Planner", a hog farm management app. Clean white background, flat professional style, crisp straight arrows, dark readable labels, no title banner. Organized layout: processes in a middle grid, external entities on the left and right edges, all data stores along the bottom, no arrow crossing through shapes.

Shapes:
- Processes = rounded rectangles, numbered, for example "P2 Livestock & Growth".
- External entities = plain rectangles: "Farmer" at left, "Admin" at right, "Google News RSS" at top-right.
- Data stores = open-ended rectangles (right end open) labeled with D-numbers: D1 users, D2 farms, D3 pigs, D4 growth_records, D5 feed_types, D6 stock_movements, D7 expenses, D8 budgets, D9 breeding_events, D10 news_items, D11 market_prices, D12 sales, D13 pig_health_events, D14 news_fetch_state. Place them along the bottom row.
- Put a thin dashed rounded rectangle around all ten processes labelled "Agri-Planner System P0 (system boundary)".

The ten processes (rounded rectangles with these labels):
P1 Auth & Farm Setup, P2 Livestock & Growth, P3 Feed & Stock, P4 Breeding, P5 Finances & Budget, P6 News & Trends Engine, P7 AI Analytics, P8 Reports, P9 Sales & Health, P10 Admin Console.

Flows (draw these, label each arrow with its short text):
- Farmer -> P1 "email/password + farm location"; P1 -> Farmer "session token"; P1 -> D1, D1 -> P1; P1 -> D2, D2 -> P1. Public sign-up always yields role=user.
- Farmer -> P2 "hog details"; P2 -> Farmer "livestock list"; P2 -> D3 (read+write), P2 -> D4 (read+write); P2 -> D2 (read).
- Farmer -> P3 "feed + stock movement"; P3 -> Farmer "stock levels"; P3 -> D5 (read+write), P3 -> D6 (read+write); P3 -> D2 (read).
- Farmer -> P4 "breeding events"; P4 -> Farmer "upcoming dates"; P4 -> D9 (write), P4 -> D3 (read), P4 -> D2 (read).
- Farmer -> P5 "expenses + budgets"; P5 -> Farmer "spending views"; P5 -> D7 (write), P5 -> D8 (write/read); P5 -> D2 (read).
- Google News RSS -> P6 "RSS items"; P6 -> D10 (write), P6 -> D11 (write), P6 -> D14 (write); Farmer -> P6 "refresh request"; P6 -> Farmer "news + price trend"; P6 -> D2 (read locations).
- P7 reads from D3, D4, D5, D6 only; P7 -> Farmer "KPI cards + charts".
- P8 reads from D2, D3, D5, D6, D7, D12, D13; P8 -> Farmer "reports".
- Farmer -> P9 "sale record / health event"; P9 -> Farmer "income, FCR, health alerts"; P9 -> D12 (read+write), P9 -> D13 (read+write), P9 -> D2 (read), P9 -> D3 (read).
- Admin -> P10 "admin login + register another admin"; P10 -> Admin "admin list, confirmations"; P10 -> D1 (read+write). Admins own no farm and never touch D2.

No other flows. Keep the diagram balanced, spacious and legible.
```