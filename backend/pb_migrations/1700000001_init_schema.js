/// <reference path="../pb_data/types.d.ts" />

migrate((app) => {
  const authCol = app.findCollectionByNameOrId("users")

  let farms = new Collection({
    type: "base",
    name: "farms",
    listRule: "user.id = @request.auth.id",
    viewRule: "user.id = @request.auth.id",
    createRule: "@request.auth.id != \"\" && user.id = @request.auth.id",
    updateRule: "user.id = @request.auth.id",
    deleteRule: "user.id = @request.auth.id",
    fields: [
      { type: "relation", name: "user", required: true, maxSelect: 1, collectionId: authCol.id },
      { type: "text", name: "name", required: true, max: 200 },
      { type: "text", name: "location", required: false, max: 300 },
      { type: "text", name: "currency", required: false, max: 10 },
    ],
  })
  app.save(farms)
  const farmsId = farms.id

  let pigs = new Collection({
    type: "base",
    name: "pigs",
    listRule: "farm.user.id = @request.auth.id",
    viewRule: "farm.user.id = @request.auth.id",
    createRule: "@request.auth.id != \"\" && farm.user.id = @request.auth.id",
    updateRule: "farm.user.id = @request.auth.id",
    deleteRule: "farm.user.id = @request.auth.id",
    fields: [
      { type: "relation", name: "farm", required: true, maxSelect: 1, collectionId: farmsId, cascadeDelete: true },
      { type: "text", name: "tag", required: true, max: 50 },
      { type: "text", name: "name", required: false, max: 100 },
      { type: "text", name: "breed", required: false, max: 100 },
      { type: "select", name: "sex", required: true, maxSelect: 1, values: ["male", "female"] },
      { type: "select", name: "pigType", required: true, maxSelect: 1, values: ["fattening", "breeder", "piglet"] },
      { type: "date", name: "birthDate", required: false },
      { type: "date", name: "acquisitionDate", required: false },
      { type: "text", name: "pen", required: false, max: 50 },
      { type: "select", name: "status", required: true, maxSelect: 1, values: ["active", "sold", "died"] },
      { type: "number", name: "initialWeight", required: false, min: 0 },
      { type: "number", name: "targetWeight", required: false, min: 0 },
      { type: "editor", name: "notes", required: false },
    ],
  })
  app.save(pigs)
  const pigsId = pigs.id

  let growth = new Collection({
    type: "base",
    name: "growth_records",
    listRule: "farm.user.id = @request.auth.id",
    viewRule: "farm.user.id = @request.auth.id",
    createRule: "@request.auth.id != \"\" && farm.user.id = @request.auth.id",
    updateRule: "farm.user.id = @request.auth.id",
    deleteRule: "farm.user.id = @request.auth.id",
    fields: [
      { type: "relation", name: "farm", required: true, maxSelect: 1, collectionId: farmsId, cascadeDelete: true },
      { type: "relation", name: "pig", required: true, maxSelect: 1, collectionId: pigsId, cascadeDelete: true },
      { type: "date", name: "date", required: true },
      { type: "number", name: "weight", required: true, min: 0 },
      { type: "editor", name: "notes", required: false },
    ],
  })
  app.save(growth)

  let feeds = new Collection({
    type: "base",
    name: "feed_types",
    listRule: "farm.user.id = @request.auth.id",
    viewRule: "farm.user.id = @request.auth.id",
    createRule: "@request.auth.id != \"\" && farm.user.id = @request.auth.id",
    updateRule: "farm.user.id = @request.auth.id",
    deleteRule: "farm.user.id = @request.auth.id",
    fields: [
      { type: "relation", name: "farm", required: true, maxSelect: 1, collectionId: farmsId, cascadeDelete: true },
      { type: "text", name: "name", required: true, max: 120 },
      { type: "select", name: "unit", required: true, maxSelect: 1, values: ["kg", "sack", "bag"] },
      { type: "number", name: "unitWeightKg", required: false, min: 0 },
      { type: "number", name: "stockUnits", required: true, min: 0 },
      { type: "number", name: "reorderLevel", required: false, min: 0 },
      { type: "number", name: "unitCost", required: false, min: 0 },
      { type: "editor", name: "notes", required: false },
    ],
  })
  app.save(feeds)
  const feedsId = feeds.id

  let stock = new Collection({
    type: "base",
    name: "stock_movements",
    listRule: "farm.user.id = @request.auth.id",
    viewRule: "farm.user.id = @request.auth.id",
    createRule: "@request.auth.id != \"\" && farm.user.id = @request.auth.id",
    updateRule: "farm.user.id = @request.auth.id",
    deleteRule: "farm.user.id = @request.auth.id",
    fields: [
      { type: "relation", name: "farm", required: true, maxSelect: 1, collectionId: farmsId, cascadeDelete: true },
      { type: "relation", name: "feed", required: true, maxSelect: 1, collectionId: feedsId, cascadeDelete: true },
      { type: "date", name: "date", required: true },
      { type: "select", name: "movementType", required: true, maxSelect: 1, values: ["in", "out"] },
      { type: "number", name: "quantity", required: true, min: 0 },
      { type: "number", name: "costPerUnit", required: false, min: 0 },
      { type: "editor", name: "notes", required: false },
    ],
  })
  app.save(stock)

  let expenses = new Collection({
    type: "base",
    name: "expenses",
    listRule: "farm.user.id = @request.auth.id",
    viewRule: "farm.user.id = @request.auth.id",
    createRule: "@request.auth.id != \"\" && farm.user.id = @request.auth.id",
    updateRule: "farm.user.id = @request.auth.id",
    deleteRule: "farm.user.id = @request.auth.id",
    fields: [
      { type: "relation", name: "farm", required: true, maxSelect: 1, collectionId: farmsId, cascadeDelete: true },
      { type: "date", name: "date", required: true },
      { type: "select", name: "category", required: true, maxSelect: 1, values: ["feed", "veterinary", "labor", "utilities", "transport", "housing", "breeding", "other"] },
      { type: "number", name: "amount", required: true, min: 0 },
      { type: "editor", name: "description", required: false },
    ],
  })
  app.save(expenses)

  let budgets = new Collection({
    type: "base",
    name: "budgets",
    listRule: "farm.user.id = @request.auth.id",
    viewRule: "farm.user.id = @request.auth.id",
    createRule: "@request.auth.id != \"\" && farm.user.id = @request.auth.id",
    updateRule: "farm.user.id = @request.auth.id",
    deleteRule: "farm.user.id = @request.auth.id",
    fields: [
      { type: "relation", name: "farm", required: true, maxSelect: 1, collectionId: farmsId, cascadeDelete: true },
      { type: "text", name: "name", required: true, max: 120 },
      { type: "date", name: "startDate", required: true },
      { type: "date", name: "endDate", required: true },
      { type: "number", name: "amount", required: true, min: 0 },
    ],
  })
  app.save(budgets)

  let breeding = new Collection({
    type: "base",
    name: "breeding_events",
    listRule: "farm.user.id = @request.auth.id",
    viewRule: "farm.user.id = @request.auth.id",
    createRule: "@request.auth.id != \"\" && farm.user.id = @request.auth.id",
    updateRule: "farm.user.id = @request.auth.id",
    deleteRule: "farm.user.id = @request.auth.id",
    fields: [
      { type: "relation", name: "farm", required: true, maxSelect: 1, collectionId: farmsId, cascadeDelete: true },
      { type: "relation", name: "sowPig", required: true, maxSelect: 1, collectionId: pigsId, cascadeDelete: true },
      { type: "relation", name: "boarPig", required: false, maxSelect: 1, collectionId: pigsId },
      { type: "select", name: "eventType", required: true, maxSelect: 1, values: ["mating", "farrowing", "weaning", "heat"] },
      { type: "date", name: "date", required: true },
      { type: "date", name: "expectedDate", required: false },
      { type: "select", name: "outcome", required: false, maxSelect: 1, values: ["planned", "successful", "failed", "completed"] },
      { type: "editor", name: "notes", required: false },
    ],
  })
  app.save(breeding)
}, (app) => {
  let names = ["breeding_events", "budgets", "expenses", "stock_movements", "feed_types", "growth_records", "pigs", "farms"]
  for (let name of names) {
    try {
      let c = app.findCollectionByNameOrId(name)
      app.delete(c)
    } catch (e) {
      // already deleted
    }
  }
})