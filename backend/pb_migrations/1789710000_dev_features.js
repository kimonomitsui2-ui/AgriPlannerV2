/// <reference path="../pb_data/types.d.ts" />

/// Sandbox (agri_planner_v2) dev features:
///   - sales: revenue tracking per pig (income side of the ledger)
///   - pig_health_events: vaccinations / treatments / check-ups per pig
migrate((app) => {
  const farmsId = app.findCollectionByNameOrId("farms").id
  const pigsId = app.findCollectionByNameOrId("pigs").id

  let sales = new Collection({
    type: "base",
    name: "sales",
    listRule: "farm.user.id = @request.auth.id",
    viewRule: "farm.user.id = @request.auth.id",
    createRule: "@request.auth.id != \"\" && farm.user.id = @request.auth.id",
    updateRule: "farm.user.id = @request.auth.id",
    deleteRule: "farm.user.id = @request.auth.id",
    fields: [
      { type: "relation", name: "farm", required: true, maxSelect: 1, collectionId: farmsId, cascadeDelete: true },
      { type: "relation", name: "pig", required: true, maxSelect: 1, collectionId: pigsId, cascadeDelete: true },
      { type: "date", name: "date", required: true },
      { type: "number", name: "weightKg", required: false, min: 0 },
      { type: "number", name: "salePrice", required: true, min: 0 },
      { type: "text", name: "buyer", required: false, max: 200 },
      { type: "editor", name: "notes", required: false },
    ],
  })
  app.save(sales)

  let health = new Collection({
    type: "base",
    name: "pig_health_events",
    listRule: "farm.user.id = @request.auth.id",
    viewRule: "farm.user.id = @request.auth.id",
    createRule: "@request.auth.id != \"\" && farm.user.id = @request.auth.id",
    updateRule: "farm.user.id = @request.auth.id",
    deleteRule: "farm.user.id = @request.auth.id",
    fields: [
      { type: "relation", name: "farm", required: true, maxSelect: 1, collectionId: farmsId, cascadeDelete: true },
      { type: "relation", name: "pig", required: true, maxSelect: 1, collectionId: pigsId, cascadeDelete: true },
      { type: "select", name: "eventType", required: true, maxSelect: 1, values: ["vaccination", "treatment", "checkup"] },
      { type: "date", name: "date", required: true },
      { type: "text", name: "symptom", required: false, max: 300 },
      { type: "text", name: "medication", required: false, max: 200 },
      { type: "number", name: "cost", required: false, min: 0 },
      { type: "text", name: "outcome", required: false, max: 300 },
      { type: "editor", name: "notes", required: false },
    ],
  })
  app.save(health)
}, (app) => {
  for (const name of ["pig_health_events", "sales"]) {
    try {
      app.delete(app.findCollectionByNameOrId(name))
    } catch (e) {
      // already deleted
    }
  }
})