/// <reference path="../pb_data/types.d.ts" />

// Hardening for the News & Trends collections (findings from the session audit):
//  - DB-level unique indexes so concurrent refreshes cannot re-insert dupes
//    (the in-memory dedupe alone races across isolated JSVM contexts).
//  - manual prices can no longer be deleted/tampered by dedupe or by other
//    users: they get an owner (createdBy) and a unique dedupeKey.
//  - fetched market_prices rows are immutable to normal users.
//  - news_fetch_state gives a per-location rate limit / serialization slot.
migrate((app) => {
  function normTitle(v) {
    return ("" + (v || ""))
      .replace(/[\u0000-\u001f]/g, " ")
      .replace(/\s+/g, " ")
      .trim()
      .slice(0, 120)
      .toLowerCase()
      .replace(/[^a-z0-9]+/g, " ")
      .trim()
  }
  function hasField(col, name) {
    try { return !!col.fields.getByName(name) } catch (e) { return false }
  }
  // PH local calendar day (Asia/Manila, UTC+8, no DST) - matches lib/news.js.
  function dayKey(iso) {
    if (!iso) return ""
    var t = new Date(iso)
    if (isNaN(t.getTime())) return ("" + iso).slice(0, 10)
    return new Date(t.getTime() + 8 * 60 * 60 * 1000).toISOString().slice(0, 10)
  }
  // Repairs rows written while the schema used type:"date" for created/updated.
  function backfillCreated(rec) {
    if (!rec.getString("created")) {
      var u = rec.getString("updated")
      if (u) rec.set("created", u)
    }
  }
  function addIndex(col, name, table, columns, unique) {
    var sql = (unique ? "CREATE UNIQUE INDEX " : "CREATE INDEX ") +
      "`" + name + "` ON `" + table + "` (" + columns + ")"
    var list = []
    var present = false
    for (var i = 0; i < col.indexes.length; i++) {
      var ix = "" + col.indexes[i]
      if (ix.indexOf("`" + name + "`") >= 0) present = true
      list.push(ix)
    }
    if (!present) list.push(sql)
    col.indexes = list
    app.save(col)
  }

  // ============================ news_items ============================
  var news = app.findCollectionByNameOrId("news_items")
  if (!hasField(news, "dedupeKey")) {
    news.fields.add(new Field({ type: "text", name: "dedupeKey", required: false, max: 300 }))
  }
  // fetchedAt duplicated created/updated and nothing reads it.
  if (hasField(news, "fetchedAt")) {
    news.fields.removeByName("fetchedAt")
  }
  app.save(news)
  var newsRecords = app.findAllRecords("news_items")
  var keepNews = {}
  for (var i = 0; i < newsRecords.length; i++) {
    var rec = newsRecords[i]
    var key = rec.getString("source") + "|" + normTitle(rec.getString("title"))
    if (key === "|") key = "id|" + rec.id
    var ck = rec.getString("locationKey") + "||" + key
    if (keepNews[ck]) {
      app.delete(rec)
      continue
    }
    keepNews[ck] = true
    rec.set("dedupeKey", key)
    backfillCreated(rec)
    app.save(rec)
  }
  addIndex(
    app.findCollectionByNameOrId("news_items"),
    "idx_news_items_dedupe",
    "news_items",
    "`locationKey`, `dedupeKey`",
    true
  )

  // ========================== market_prices ===========================
  var prices = app.findCollectionByNameOrId("market_prices")
  if (!hasField(prices, "dedupeKey")) {
    prices.fields.add(new Field({ type: "text", name: "dedupeKey", required: false, max: 300 }))
  }
  if (!hasField(prices, "createdBy")) {
    prices.fields.add(new Field({
      type: "relation",
      name: "createdBy",
      required: false,
      maxSelect: 1,
      collectionId: app.findCollectionByNameOrId("users").id,
      cascadeDelete: false,
    }))
  }
  // Fetched rows are server-owned and immutable; users may only create manual
  // rows (the onRecordCreateRequest hook stamps isManual + createdBy).
  prices.createRule = "@request.auth.id != \"\""
  prices.updateRule = "@request.auth.id != \"\" && isManual = true && createdBy = @request.auth.id"
  prices.deleteRule = "@request.auth.id != \"\" && isManual = true && createdBy = @request.auth.id"
  app.save(prices)

  var priceRecords = app.findAllRecords("market_prices")
  var keepPrice = {}
  for (var k = 0; k < priceRecords.length; k++) {
    var p = priceRecords[k]
    var loc = p.getString("locationKey")
    var pkey
    if (p.get("isManual") === true) {
      // never delete a user's manual price; give it a collision-proof key
      pkey = "manual|" + p.id
    } else {
      var day = dayKey(p.getString("date"))
      pkey = day + "|" + (Number(p.get("pricePerKg")) || 0)
      var group = loc + "||" + pkey
      if (keepPrice[group]) {
        app.delete(p)
        continue
      }
      keepPrice[group] = true
    }
    p.set("dedupeKey", pkey)
    backfillCreated(p)
    app.save(p)
  }
  addIndex(
    app.findCollectionByNameOrId("market_prices"),
    "idx_market_prices_dedupe",
    "market_prices",
    "`locationKey`, `dedupeKey`",
    true
  )

  // ========================= news_fetch_state =========================
  var stateExists = true
  try { app.findCollectionByNameOrId("news_fetch_state") } catch (e) { stateExists = false }
  if (!stateExists) {
    var state = new Collection({
      type: "base",
      name: "news_fetch_state",
      listRule: null,
      viewRule: null,
      createRule: null,
      updateRule: null,
      deleteRule: null,
      fields: [
        { type: "text", name: "locationKey", required: true, max: 200 },
        { type: "date", name: "lastRefreshAt", required: false },
        { type: "date", name: "lastSuccessAt", required: false },
      ],
    })
    state.indexes = [
      "CREATE UNIQUE INDEX `idx_news_fetch_state_key` ON `news_fetch_state` (`locationKey`)",
    ]
    app.save(state)
  } else {
    var existing = app.findCollectionByNameOrId("news_fetch_state")
    if (!hasField(existing, "lastSuccessAt")) {
      existing.fields.add(new Field({ type: "date", name: "lastSuccessAt", required: false }))
      app.save(existing)
    }
  }
}, (app) => {
  // ---- down ----
  function dropIndex(col, name) {
    var list = []
    for (var i = 0; i < col.indexes.length; i++) {
      var ix = "" + col.indexes[i]
      if (ix.indexOf("`" + name + "`") < 0) list.push(ix)
    }
    col.indexes = list
    app.save(col)
  }
  try { dropIndex(app.findCollectionByNameOrId("news_items"), "idx_news_items_dedupe") } catch (e) {}
  try {
    var prices = app.findCollectionByNameOrId("market_prices")
    dropIndex(prices, "idx_market_prices_dedupe")
    if (prices.fields.getByName("dedupeKey")) prices.fields.removeByName("dedupeKey")
    if (prices.fields.getByName("createdBy")) prices.fields.removeByName("createdBy")
    prices.updateRule = "@request.auth.id != \"\""
    prices.deleteRule = "@request.auth.id != \"\""
    app.save(prices)
  } catch (e) {}
  try {
    var news = app.findCollectionByNameOrId("news_items")
    if (news.fields.getByName("dedupeKey")) news.fields.removeByName("dedupeKey")
    app.save(news)
  } catch (e) {}
  try { app.delete(app.findCollectionByNameOrId("news_fetch_state")) } catch (e) {}
})
