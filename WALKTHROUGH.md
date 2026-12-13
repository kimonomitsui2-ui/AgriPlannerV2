# Agri-Planner — System Walkthrough & Diagram Guide

This document is a guided walkthrough of the Agri-Planner system: how it is built,
how it runs, how data flows through it, and step-by-step instructions for producing
an **Entity-Relationship Diagram (ERD)** and **Data Flow Diagrams (DFD) Level 0 and
Level 1** that match the real system.

---

## 1. What is Agri-Planner?

Agri-Planner is a farm-management web/mobile app for **hog (pig) raisers in the
Philippines**. A farmer can:

- Register an account and **connect to their own farm server** (self-hosted
  PocketBase backend).
- Record **hogs** (pigs), **weigh-ins/growth records**, **feed types** and
  **feed stock movements**, **breeding events** (mating, farrowing, weaning, heat),
  **expenses**, and **budgets**.
- See a **dashboard** with herd stats, a budget-status bar, upcoming breeding
  dates, a market-price/news card, and an **Analytics Report** card.
- Open **Analytics Report** for herd KPIs, average-weight trends, weekly weight gain,
  and feed-in-vs-used charts.
- Open **News & Trends** to see localized (region/province/city) hog-market news
  and a price-per-kg trend chart, refreshed on demand or every 6 hours.
- Generate **reports**, record **sales** and **health events**, and adjust **settings**.

The stand-alone "Forecast & Planning" screen was removed; Analytics Report is now the
single insights destination. The small forecasting helpers still embedded in other
screens (e.g. monthly feed-cost estimate, budget projection, expected breeding
dates) remain.

---

## 2. Technology stack & project layout

| Layer | Technology |
| --- | --- |
| Client | Flutter (Dart), Material 3, `fl_chart`, PocketBase Dart SDK |
| Server / API | PocketBase 0.40.4 (self-contained Go binary, SQLite storage) |
| Automation | PocketBase **JS hooks** (JSVM) + **JS migrations** |
| Deployment today | `flutter build web` → copied into `backend/pb_public/`, served by PocketBase on `http://127.0.0.1:8090` (same origin → no CORS) |

```
agri_planner/
├── AGENTS.md            # guidelines for AI agents
├── CHANGELOG.md         # session-recoverable change log
├── TODO.md              # status board
├── WALKTHROUGH.md       # this document
├── backend/
│   ├── pocketbase.exe
│   ├── pb_data/         # data.db (SQLite), auxiliary db, generated types.d.ts
│   ├── pb_hooks/
│   │   ├── news.pb.js   # POST-route + cron registration
│   │   └── lib/news.js  # google-news fetch, dedupe, price extraction
│   ├── pb_migrations/   # schema + autodate + news migrations
│   └── pb_public/       # built Flutter web app (static files)
└── app/
    ├── lib/             # Flutter source
    ├── test/            # widget tests (cycle0–cycle7 + forecast_test.dart)
    └── pubspec.yaml
```

---

## 3. Walkthrough: end-to-end flows

### 3.1 Server & app startup
1. Start the backend detached: `.\pocketbase.exe serve` in a **different** console
   window or via WMI. It listens on `0.0.0.0:8090`, applies pending migrations on
   first boot, then hosts both the REST API (`/api/*`) and any static web build in
   `pb_public/`.
2. Build the web client: `flutter build web` (in `app/`), then copy
   `app/build/web/*` → `backend/pb_public/`. Open `http://127.0.0.1:8090/` in
   Chrome. Because the app and API share an origin, no CORS configuration is needed.
3. Windows note: **PocketBase does NOT hot-reload `pb_hooks/`** on Windows. After
   editing a hook you must restart the server.

### 3.2 Registration & farm setup
- The app reads the saved **server URL** (default `http://127.0.0.1:8090`) stored
  in settings. If none is set, it shows the *Connect to your farm server* dialog
  before sign-in.
- A new user registers with email/password, picks region, province and city from
  the PH locations asset (`app/assets/ph_locations.json`), and a **farm** record is
  created and owned by that user. `users.createRule` is open so anonymous signup works.
- Every private collection below `farms` is scoped by `farm.user.id = @request.auth.id`
  in its list/view/create/update/delete rules — one farmer can never see another
  farmer's data. See §6.

### 3.3 Day-to-day record keeping
Screens behind the bottom navigation (Home, Livestock, Feeds, Breeding) and the
More menu (Finances & Budget, News & Trends, Analytics Report, Reports, Settings):

- **Livestock:** add/edit/delete hogs; record a weigh-in (growth record); view
  details including birth/acquisition dates, target weight, and the embedded
  market-date estimate.
- **Feeds:** define feed types (`kg`, `sack`, or `bag` with `unitWeightKg`), stock
  level and reorder point; log stock **in/out movements**. Every movement also
  adjusts the feed's `stockUnits` atomically from the client (with compensation if
  the second write fails — see §5).
- **Breeding:** log mating / farrowing / weaning / heat events against a sow and
  optionally a boar; expected/outcome dates drive the dashboard upcoming-dates list.
- **Finances:** record expenses and define budgets; the dashboard shows "spent this
  month" and budget progress.

### 3.4 Analytics Report
The dashboard has an **Analytics Report** card (Active / Avg weight / Mortality preview)
that opens the Analytics screen: KPI grid + three `fl_chart` charts — 12-week
average-weight trend of active hogs (bold avg line plus up to 6 thin per-pig
lines), weekly weight gain (sum of positive consecutive weigh-in differences), and
feed in vs used per week (kg-aware via feed unit). Computations live in
`app/lib/services/analytics.dart`.

### 3.5 News & Trends (the only external integration)
1. The farmer's farm stores a location (`region`, `province`, `city` — plus a
   legacy `location` free-text column).
2. On demand (`GET /api/agri/news/refresh?region=&province=&city=&force=1`) or on
   a `0 */6 * * *` cron, `pb_hooks/lib/news.js`:
   - builds a `locationKey` like `central luzon|bulacan|malolos`,
   - queries Google News RSS for that area with a few key phrases,
   - classifies items into `market_price` / `disease` / `general`,
   - dedupes against already-seen URLs and `source|normalized-title` content keys,
   - stores `news_items`,
   - extracts a price-per-kg figure from market-price stories into `market_prices`.
3. The app lists news and renders a price chart; the dashboard shows the latest
   "hog price" with a day-over-day change chip.

---

## 4. Backend data model (the source of truth for the ERD)

PocketBase is schema-first: the collections below are defined in
`backend/pb_migrations/`. Each record automatically carries `id` (PK) and, for most
collections, `created`/`updated` autodate timestamps.

| Collection | Key fields | Key relationships |
| --- | --- | --- |
| `users` | email, password, name, avatar, **role** (`user` \| `admin`) | 1 farm per user; **admins have no farm** |
| `farms` | user (FK→users), name, currency, region, province, city | 1→many of most business tables |
| `pigs` | farm (FK), tag, name, breed, sex, pigType, status, pen, birthDate, acquisitionDate, initialWeight, targetWeight, notes | farm 1→N pigs; pig 1→N growth_records; pig 1→N breeding_events (sow/boar) |
| `growth_records` | farm (FK), pig (FK), date, weight, notes | pig 1→N growth_records |
| `feed_types` | farm (FK), name, unit, unitWeightKg, stockUnits, reorderLevel, unitCost, notes | farm 1→N feeds; feed 1→N stock_movements |
| `stock_movements` | farm (FK), feed (FK), date, movementType (in/out), quantity, costPerUnit, notes | feed 1→N movements |
| `expenses` | farm (FK), date, category, amount, description | farm 1→N expenses |
| `budgets` | farm (FK), name, startDate, endDate, amount | farm 1→N budgets |
| `breeding_events` | farm (FK), sowPig (FK→pigs), boarPig (FK→pigs, optional), eventType, date, expectedDate, outcome, notes | farm 1→N events |
| `news_items` | title, url, source, summary, category, locationKey, locationLabel, region, province, city, publishedDate, imageUrl, fetchedAt | **global/shared** — no farm FK (geo-keyed, not per-farm) |
| `market_prices` | locationKey, region, province, city, date, pricePerKg, commodity, source, sourceUrl, isManual, dedupeKey, createdBy, notes | **global/shared** — no farm FK |
| `sales` | farm (FK), pig (FK), date, weightKg, salePrice, buyer, notes | farm 1→N sales; pig 1→N sales |
| `pig_health_events` | farm (FK), pig (FK), eventType, date, symptom, medication, cost, outcome, notes | farm 1→N events; pig 1→N events |
| `news_fetch_state` | locationKey, lastAttemptAt, lastSuccessAt, ok, addedNews, addedPrices, consecutiveErrors | **internal** — per-location refresh throttle |

### Access model: roles, not sharing

`users.role ∈ {user, admin}`.

- **`user`** = hog farmer. Public self-registration always produces this role and
  creates one farm owned by that account. Every data rule keys off
  `farm.user.id = @request.auth.id`, so **one account owns one farm** and no two
  accounts share a farm.
- **`admin`** = console-only. Admins own **no farm**; the app routes them to the
  Admin Console instead of the farm dashboard. Admins list and create other
  admins through the server-side `/api/agri/admins` routes, which use `$app`
  directly — so `users.listRule` stays `id = @request.auth.id` and an admin
  cannot read any farmer's record.
- Enforcement lives in `backend/pb_hooks/users_role.pb.js`: public signup can
  never carry `role: admin`, only an admin may set the admin role, and a
  PocketBase superuser may bootstrap the very first admin
  (`tools/set_admin_role.ps1`).

Enums enforced in schema: `pigs.sex ∈ {male, female}`, `pigs.pigType ∈ {fattening,
breeder, piglet}`, `pigs.status ∈ {active, sold, died}`, feed `unit ∈ {kg, sack,
bag}`, `movementType ∈ {in, out}`, expense `category ∈ {feed, veterinary, labor,
utilities, transport, housing, breeding, other}`, `eventType ∈ {mating, farrowing,
weaning, heat}`, `outcome ∈ {planned, successful, failed, completed}`, news
`category ∈ {market_price, disease, general}`.

---

## 5. Interesting design details and known gotchas

- **Feed stock movement compensation (M1/M2).** Creating/editing/deleting a stock
  movement updates two rows (movement + `feed_types.stockUnits`). If the second
  write fails, the app rolls back the first write (restore old values / re-create
  the deleted movement), so the balance can't silently diverge.
- **Dedupe is enforced by unique indexes, not just application code.** Google News
  serves per-query redirect URLs, so URLs alone look unique every refresh. The hook
  stores a stable `source|normalized-title` key plus the URL, and *also* runs a
  `dedupeExisting()` cleanup each refresh (keeping the earliest row per content key).
  The real guarantee is the database: UNIQUE indexes `idx_news_items_dedupe` and
  `idx_market_prices_dedupe` on `(locationKey, dedupeKey)` (added by
  `1789700000_news_trends_hardening.js`) reject concurrent duplicates outright.
- **Residual gotcha — retention is per-location and skips manual prices.** The hook
  prunes to `MAX_NEWS_PER_LOCATION = 300` and `MAX_PRICES_PER_LOCATION = 500` **per
  location key**, so a system serving many locations can still grow large in total.
  User-entered prices are deliberately exempt from the cap, so `market_prices` has no
  effective ceiling.
- **`market_prices` write rules are deliberately asymmetric.** `createRule` is open to
  any authenticated user (`@request.auth.id != ""`) with no farm link — appropriate for
  a shared regional feed. But `updateRule` and `deleteRule` require
  `isManual = true && createdBy = @request.auth.id`, so server-fetched rows are
  immutable to users and a user can only edit the manual rows they created
  (`createdBy` is stamped by the hook on create).
- **`farms.user` has no `cascadeDelete` — account deletion is a two-step operation.**
  Every child collection (`pigs`, `sales`, `pig_health_events`, …) declares
  `cascadeDelete: true` on its `farm` FK, but `farms.user` does not. Deleting a user
  therefore fails with *"Failed to delete record. Make sure that the record is not part
  of a required relation reference"* until the farm is deleted first. Verified against
  the live backend. Nothing in the app deletes accounts today, so this is only a
  constraint to remember before building an account-removal feature.
- **Tenant isolation is ownership-based, not role-based.** `farms` keys off
  `user.id = @request.auth.id`; every other private collection keys off
  `farm.user.id = @request.auth.id`. Roles (`user` / `admin`) layer on top of this —
  they change *what an account may do*, never *whose rows it can see*. An admin has no
  farm at all, so admins never satisfy a `farm.user.id` rule and see nothing.

---

## 6. How to draw the ERD

An ERD shows **entities** (tables), their **attributes** (columns), and the
**relationships** between them (with cardinality). Follow these steps for this
system, then use the ready-made diagrams below as a starting point.

### Step-by-step method

1. **List the entities** — one per collection in §4 (14 entities). Put *users* and
   *farms* at the top because everything hangs off them.
2. **Pick the primary key (PK) for each** — PocketBase uses `id` (auto text id) for
   every collection. Mark it underlined.
3. **Draw attribute lists** — put the PK first; then every column that matters for
   the diagram (skip internal `created`/`updated` unless you want to show audit
   stamps). Mark FKs with `(FK)` next to the attribute.
4. **Decide relationships & cardinality** using the FKs:
   - `users` **1 — 1** `farms` (a farm belongs to exactly one user).
   - `farms` **1 — N** `pigs`, `feed_types`, `expenses`, `budgets`,
     `breeding_events` (via their `farm` FK).
   - `farms` **1 — N** `growth_records` and `stock_movements` (they carry both a
     `farm` FK and a child FK).
   - `pigs` **1 — N** `growth_records`.
   - `feed_types` **1 — N** `stock_movements`.
   - `pigs` **1 — N** `breeding_events` as `sowPig`; optionally **1 — N** more as
     `boarPig` (the sow relationship is the mandatory one).
   - `news_items` and `market_prices` are **stand-alone** — no FK to any private
     table. Mark them as a separate "shared/geo-keyed (no FK)" group.
5. **Sanity-check the rules**: every "one" side must be a PK or a UNIQUE FK; the
   "many" side stores the FK column. `cascadeDelete: true` on `farm`/`pig`/`feed`
   relationships is worth noting on the connecting line.

### ERD (mermaid — paste into any Markdown/mermaid renderer to visualize)

```mermaid
erDiagram
    users {
        string id PK
        string email
        string name
        string role "user | admin"
    }
    farms {
        string id PK
        string user FK "1 farm per user"
        string name
        string currency
        string region
        string province
        string city
    }
    pigs {
        string id PK
        string farm FK
        string tag
        string name
        string breed
        string sex
        string pigType
        string status
        string pen
        date birthDate
        date acquisitionDate
        number initialWeight
        number targetWeight
    }
    growth_records {
        string id PK
        string farm FK
        string pig FK
        date date
        number weight
    }
    feed_types {
        string id PK
        string farm FK
        string name
        string unit
        number unitWeightKg
        number stockUnits
        number reorderLevel
        number unitCost
    }
    stock_movements {
        string id PK
        string farm FK
        string feed FK
        date date
        string movementType
        number quantity
        number costPerUnit
    }
    expenses {
        string id PK
        string farm FK
        date date
        string category
        number amount
    }
    budgets {
        string id PK
        string farm FK
        string name
        date startDate
        date endDate
        number amount
    }
    breeding_events {
        string id PK
        string farm FK
        string sowPig FK "mandatory"
        string boarPig FK "optional"
        string eventType
        date date
        date expectedDate
        string outcome
    }
    news_items {
        string id PK
        string title
        string url
        string source
        string summary
        string category
        string locationKey
        string region
        string province
        string city
        date publishedDate
    }
    market_prices {
        string id PK
        string locationKey
        string region
        string province
        string city
        date date
        number pricePerKg
        string commodity
        string source
        bool isManual
    }
    sales {
        string id PK
        string farm FK
        string pig FK
        date date
        number weightKg
        number salePrice
        string buyer
    }
    pig_health_events {
        string id PK
        string farm FK
        string pig FK
        string eventType
        date date
        string symptom
        string medication
        number cost
    }
    news_fetch_state {
        string id PK
        string locationKey
        date lastSuccessAt
        bool ok
    }

    users ||--o| farms : "owns"
    farms ||--o{ pigs : "has"
    farms ||--o{ feed_types : "has"
    farms ||--o{ expenses : "records"
    farms ||--o{ budgets : "sets"
    farms ||--o{ breeding_events : "tracks"
    pigs ||--o{ growth_records : "weighed in"
    feed_types ||--o{ stock_movements : "sourced by"
    farms ||--o{ stock_movements : "has"
    farms ||--o{ growth_records : "has"
    pigs ||--o{ breeding_events : "sow of"
    pigs ||--o{ sales : "sold as"
    pigs ||--o{ pig_health_events : "health of"
    users ||--o{ sales : "records"
    users ||--o{ pig_health_events : "records"
```

> Notes: `news_items` and `market_prices` intentionally have **no relationships**
> drawn — they are shared geo-keyed data with no FK. If you want to be very
> literal, you can draw a dotted "derives from location (region/province/city)"
> connector to `farms.region/province/city` and label it "no FK — logical only".

### How to render it
- **Mermaid:** paste the block into GitHub, GitLab, mermaid.live, or any "Mermaid
  support" editor.
- **draw.io / Lucidchart / MySQL Workbench / ERDPlus:** re-draw the same entities
  as entity boxes and read the relationship lines from the cardinalities above. Use
  **crow's foot notation** (|| = exactly one, o{ = zero-or-many, }| etc.) or Chen
  notation (1, N, M) — both are acceptable; prefer crow's foot for modern tools.

---

## 7. How to draw the DFD

A DFD (Data Flow Diagram) shows **processes**, **data stores**, **external
entities**, and the **data flows** between them — it is about *movement of data*,
not tables. This document uses the **Gane & Sarson** notation:

- **Process** = a **rounded rectangle**, numbered (P0, P1, P2, …) with a short
  verb-phrase label inside (e.g. `P2 Livestock & Growth`).
- **Data store** = an **open-ended rectangle** (a rectangle with the right end
  open), labelled inside with a D-number and name (e.g. `D3 pigs`).
- **External entity** = a **plain square/rectangle** (the source or sink of data).
- **Data flow** = an **arrow**, labelled with *what* data moves (a noun).

Process numbers get more specific at each level: the whole system is **P0** at
Level 0; at Level 1 it splits into P1..P10; each of those can split further at
Level 2 (P2.1, P2.2, …).

### Step-by-step method

1. **Identify the external entities** (things outside your system that send/receive
   data): the **Farmer (User)**, the **Admin** (a console-only account that registers
   other admins), and **Google News RSS** (the only outside service).
2. **Level 0: draw one big process.** Draw the system as a single **rounded
   rectangle** "P0 — Agri-Planner System". Draw the three external entities around
   it. Draw **all primary flows across the system boundary**:
   - Farmer → P0: credentials, farm/location, hogs, weigh-ins, feeds, movements,
     expenses, budgets, breeding events, refresh request, settings.
   - P0 → Farmer: dashboards, lists/forms, stats, analytics, reports, news, prices.
   - Admin → P0: admin credentials, register another admin.
   - P0 → Admin: admin console, account list.
   - P0 → **D0 PocketBase DB**: all reads/writes (draw one arrow each way, label
     "records").
   - P0 → Google News RSS: "news query (region)" GET request; Google News → P0:
     "RSS items".
   Do **not** draw any processes/stores *inside* the P0 circle at this level.
3. **Level 1: decompose P0.** Split the single rounded rectangle into the
   numbered processes below, add the individual data stores (D1..D14), and
   connect only the flows those processes actually touch. Every flow must connect
   a process to an entity, a process to a store, or process to process — never
   entity-to-store directly.
4. **Balance the levels:** every flow that crossed the P0 boundary at Level 0 must
   still appear (attached to the right sub-process) at Level 1. This keeps the two
   levels consistent.

### DFD Level 0 (mermaid)

```mermaid
flowchart LR
    F[Farmer]
    A[Admin]
    G[Google News RSS]
    P0(["P0 Agri-Planner System"])
    D0[("D0 PocketBase Database")]

    F -->|"credentials, farm data, records, refresh request"| P0
    P0 -->|"UI screens, dashboards, stats, analytics, reports, news, prices"| F
    A -->|"admin credentials, register another admin"| P0
    P0 -->|"admin console, account list"| A
    G <-->|"location query / RSS items"| P0
    P0 -->|"read / write records"| D0
```

- **F** = Farmer (hog farmer, role=`user`, owns one farm), **A** = Admin
  (role=`admin`, console-only, no farm), **G** = Google News RSS,
  **P0** = Agri-Planner System, **D0** = PocketBase Database (SQLite).
- In the mermaid renderer a process shows as a stadium/pill and a store as a
  cylinder — those are the closest built-in shapes to the **Gane & Sarson**
  rounded-rectangle process and open-ended-rectangle store. When drawing for real
  (draw.io/Lucidchart/paper), use the literal Gane & Sarson shapes.

### DFD Level 1 (mermaid)

```mermaid
flowchart LR
    F[Farmer]
    A[Admin]
    G[Google News RSS]

    subgraph SYSTEM[Agri-Planner System P0]
        P1(["P1 Auth & Farm Setup"])
        P2(["P2 Livestock & Growth"])
        P3(["P3 Feed & Stock"])
        P4(["P4 Breeding"])
        P5(["P5 Finances & Budget"])
        P6(["P6 News & Trends Engine"])
        P7(["P7 Analytics Report"])
        P8(["P8 Reports"])
        P9(["P9 Sales & Health"])
        P10(["P10 Admin Console"])
    end

    D1[("D1 users")]
    D2[("D2 farms")]
    D3[("D3 pigs")]
    D4[("D4 growth_records")]
    D5[("D5 feed_types")]
    D6[("D6 stock_movements")]
    D7[("D7 expenses")]
    D8[("D8 budgets")]
    D9[("D9 breeding_events")]
    D10[("D10 news_items")]
    D11[("D11 market_prices")]
    D12[("D12 sales")]
    D13[("D13 pig_health_events")]
    D14[("D14 news_fetch_state")]

    F -->|"email + password / farm + location"| P1
    P1 -->|"session token / setup confirmation"| F
    P1 --> D1
    P1 --> D2

    F -->|"hog details"| P2
    P2 -->|"livestock list / detail"| F
    P2 --> D2
    P2 --> D3
    P2 --> D4

    F -->|"feed type + stock movement"| P3
    P3 -->|"stock levels / movement history"| F
    P3 --> D2
    P3 --> D5
    P3 --> D6

    F -->|"breeding events"| P4
    P4 -->|"upcoming breeding dates"| F
    P4 --> D2
    P4 --> D3
    P4 --> D9

    F -->|"expenses + budgets"| P5
    P5 -->|"spending views / projections"| F
    P5 --> D2
    P5 --> D7
    P5 --> D8

    G -->|"RSS feed data"| P6
    P6 --> D10
    P6 --> D11
    F -->|"refresh request (on demand)"| P6
    P6 -->|"news list / price trend"| F
    P6 --> D2

    P7 -->|"read pig/growth/feed/movement data"| D3
    P7 -->|"read growth data"| D4
    P7 -->|"read feed + movement data"| D5
    P7 -->|"read feed movement data"| D6
    P7 -->|"KPI cards + charts"| F

    P8 -->|"reports"| F

    F -->|"sale record / health event"| P9
    P9 -->|"income, FCR, health alerts"| F
    P9 --> D12
    P9 --> D13
    P9 --> D2
    P9 --> D3

    P6 --> D14

    A -->|"admin login + register another admin"| P10
    P10 -->|"admin list, confirmations"| A
    P10 --> D1
```

### Flow table (use this when drawing in a tool)

| Level 1 process | Reads stores | Writes stores | Receives from | Sends to |
| --- | --- | --- | --- | --- |
| P1 Auth & Farm Setup | D1, D2 | D1, D2 | Farmer | Farmer |
| P2 Livestock & Growth | D3, D4 | D3, D4 | Farmer | Farmer |
| P3 Feed & Stock | D5, D6 | D5, D6 | Farmer | Farmer |
| P4 Breeding | D3, D9 | D9, D3 | Farmer | Farmer |
| P5 Finances & Budget | D7, D8 | D7, D8 | Farmer | Farmer |
| P6 News & Trends | D10, D11, D14 | D10, D11, D14 | Google News RSS, Farmer | Farmer |
| P7 Analytics Report | D3, D4, D5, D6 | — | — | Farmer |
| P8 Reports | D2–D8, D12, D13 | — | — | Farmer |
| P9 Sales & Health | D12, D13 | D12, D13 | Farmer | Farmer |
| P10 Admin Console | D1 | D1 | Admin | Admin |

### How to draw it in a tool
- **draw.io / Lucidchart (Gane & Sarson shape set):**
  process = **rounded rectangle**, data store = **rectangle open on its right end**
  (number the name inside, e.g. `D4 growth_records`), external entity = **plain
  rectangle**. Arrange Level 1 in a grid: external entities on the left (Farmer)
  and right (Google), stores along the bottom, processes in the middle.
- Label every arrow with the data (noun), pipes are `|...|` in mermaid but
  plain text in GUI tools. Balance Level 0 ↔ Level 1 before submitting.

---

## 8. Glossary

| Term | Meaning |
| --- | --- |
| PK / FK | Primary key / Foreign key |
| ERD | Entity-Relationship Diagram — entities, attributes, relationships |
| DFD | Data Flow Diagram — processes, stores, entities, flows |
| Gane & Sarson | DFD notation used in this guide: rounded-rectangle processes (P#), open-ended-rectangle data stores (D#), rectangular external entities |
| Level 0 / Level 1 | Context diagram / first decomposition of the system |
| locationKey | Internal geo key, e.g. `central luzon\|bulacan\|malolos` |
| autodate | PocketBase field type that stamps `created`/`updated` automatically |
| pb_public | Static folder PocketBase serves as `http://host/` |

---

*Keep this walkthrough in sync with CHANGELOG.md and TODO.md — if a feature or a
collection changes, update §4–§7 so the ERD/DFD diagrams stay accurate.*