/// <reference path="../pb_data/types.d.ts" />

/// Adds PH location fields to farms and creates the news/price-trend
/// collections used by the "News & Trends" feature.
migrate((app) => {
  // ---- farms: structured PH location ----
  const farms = app.findCollectionByNameOrId("farms")
  const farmFields = [
    { name: "region", max: 120 },
    { name: "province", max: 120 },
    { name: "city", max: 120 },
  ]
  for (const f of farmFields) {
    let exists = false
    try {
      exists = !!farms.fields.getByName(f.name)
    } catch (e) {
      exists = false
    }
    if (!exists) {
      farms.fields.add(new Field({
        type: "text",
        name: f.name,
        required: false,
        max: f.max,
      }))
    }
  }
  app.save(farms)

  // ---- news_items ----
  const news = new Collection({
    type: "base",
    name: "news_items",
    listRule: "@request.auth.id != \"\"",
    viewRule: "@request.auth.id != \"\"",
    fields: [
      { type: "text", name: "title", required: true, max: 500 },
      { type: "text", name: "url", required: false, max: 1000 },
      { type: "text", name: "source", required: false, max: 200 },
      { type: "text", name: "summary", required: false, max: 1200 },
      { type: "select", name: "category", required: false, maxSelect: 1, values: ["market_price", "disease", "general"] },
      { type: "text", name: "locationKey", required: false, max: 200 },
      { type: "text", name: "locationLabel", required: false, max: 300 },
      { type: "text", name: "region", required: false, max: 120 },
      { type: "text", name: "province", required: false, max: 120 },
      { type: "text", name: "city", required: false, max: 120 },
      { type: "date", name: "publishedDate", required: false },
      { type: "text", name: "imageUrl", required: false, max: 1000 },
      { type: "autodate", name: "fetchedAt", required: false, onCreate: true, onUpdate: true },
      { type: "autodate", name: "created", required: false, presentable: false, system: false, onCreate: true, onUpdate: false, hidden: false },
      { type: "autodate", name: "updated", required: false, presentable: false, system: false, onCreate: true, onUpdate: true, hidden: false },
    ],
  })
  app.save(news)

  // ---- market_prices ----
  const prices = new Collection({
    type: "base",
    name: "market_prices",
    listRule: "@request.auth.id != \"\"",
    viewRule: "@request.auth.id != \"\"",
    createRule: "@request.auth.id != \"\"",
    updateRule: "@request.auth.id != \"\"",
    deleteRule: "@request.auth.id != \"\"",
    fields: [
      { type: "text", name: "locationKey", required: false, max: 200 },
      { type: "text", name: "region", required: false, max: 120 },
      { type: "text", name: "province", required: false, max: 120 },
      { type: "text", name: "city", required: false, max: 120 },
      { type: "date", name: "date", required: true },
      { type: "number", name: "pricePerKg", required: true, min: 0 },
      { type: "text", name: "commodity", required: false, max: 120 },
      { type: "text", name: "source", required: false, max: 200 },
      { type: "text", name: "sourceUrl", required: false, max: 1000 },
      { type: "bool", name: "isManual", required: false },
      { type: "text", name: "notes", required: false, max: 500 },
      { type: "autodate", name: "created", required: false, presentable: false, system: false, onCreate: true, onUpdate: false, hidden: false },
      { type: "autodate", name: "updated", required: false, presentable: false, system: false, onCreate: true, onUpdate: true, hidden: false },
    ],
  })
  app.save(prices)
}, (app) => {
  for (const name of ["news_items", "market_prices"]) {
    try {
      app.delete(app.findCollectionByNameOrId(name))
    } catch (e) {
      // already deleted
    }
  }
  const farms = app.findCollectionByNameOrId("farms")
  for (const name of ["region", "province", "city"]) {
    farms.fields.removeByName(name)
  }
  app.save(farms)
})
