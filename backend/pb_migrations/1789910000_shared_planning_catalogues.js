/// <reference path="../pb_data/types.d.ts" />

/// Shared, verified internet-priced planning catalogues.
/// Farm-specific `feed_types` remain as per-farm / manual overrides.
migrate((app) => {
  function collection(name) {
    try {
      return app.findCollectionByNameOrId(name);
    } catch (_) {
      return null;
    }
  }

  function addFields(col, fields) {
    for (let i = 0; i < fields.length; i++) {
      if (!col.fields.getByName(fields[i].name)) {
        col.fields.add(new Field(fields[i]));
      }
    }
  }

  // ------------------------------ shared feeds ------------------------------
  if (!collection("feed_catalog")) {
    const feed = new Collection({
      type: "base",
      name: "feed_catalog",
      listRule: '@request.auth.id != ""',
      viewRule: '@request.auth.id != ""',
      createRule: null,
      updateRule: null,
      deleteRule: null,
      fields: [
        { type: "text", name: "name", required: true, max: 120 },
        {
          type: "select",
          name: "unit",
          required: true,
          maxSelect: 1,
          values: ["kg", "sack", "bag"],
        },
        { type: "number", name: "unitWeightKg", required: false, min: 0 },
        { type: "number", name: "unitCost", required: false, min: 0 },
        { type: "text", name: "notes", required: false, max: 1000 },
        { type: "text", name: "currency", required: false, max: 12 },
        { type: "text", name: "source", required: false, max: 200 },
        { type: "text", name: "sourceUrl", required: false, max: 1000 },
        { type: "text", name: "sourceDetailUrl", required: false, max: 1000 },
        { type: "text", name: "sourceTrader", required: false, max: 200 },
        { type: "text", name: "priceType", required: false, max: 100 },
        { type: "text", name: "locationKey", required: false, max: 300 },
        { type: "text", name: "locationLabel", required: false, max: 300 },
        { type: "text", name: "region", required: false, max: 120 },
        { type: "text", name: "province", required: false, max: 120 },
        { type: "text", name: "city", required: false, max: 120 },
        { type: "date", name: "observedAt", required: false },
        { type: "date", name: "retrievedAt", required: false },
        { type: "date", name: "sourceAsOf", required: false },
        { type: "date", name: "staleAfter", required: false },
        { type: "bool", name: "priceVerified", required: false },
        { type: "bool", name: "isManual", required: false },
        { type: "bool", name: "isShared", required: false },
      ],
    });
    app.save(feed);
  } else {
    const feed = collection("feed_catalog");
    addFields(feed, []);
    app.save(feed);
  }

  // -------------------------- shared medication ----------------------------
  if (!collection("medication_catalog")) {
    const medication = new Collection({
      type: "base",
      name: "medication_catalog",
      listRule: '@request.auth.id != ""',
      viewRule: '@request.auth.id != ""',
      createRule: null,
      updateRule: null,
      deleteRule: null,
      fields: [
        { type: "text", name: "name", required: true, max: 160 },
        { type: "text", name: "genericName", required: false, max: 160 },
        { type: "text", name: "brandName", required: false, max: 160 },
        { type: "text", name: "indication", required: false, max: 100 },
        { type: "number", name: "dosageMgPerKg", required: false, min: 0 },
        { type: "number", name: "costPerTreatment", required: false, min: 0 },
        { type: "text", name: "currency", required: false, max: 12 },
        { type: "text", name: "priceSource", required: false, max: 200 },
        { type: "text", name: "priceSourceUrl", required: false, max: 1000 },
        { type: "text", name: "priceType", required: false, max: 100 },
        { type: "text", name: "locationKey", required: false, max: 300 },
        { type: "text", name: "locationLabel", required: false, max: 300 },
        { type: "date", name: "priceObservedAt", required: false },
        { type: "date", name: "priceRetrievedAt", required: false },
        { type: "date", name: "staleAfter", required: false },
        { type: "text", name: "productMatchKey", required: false, max: 200 },
        { type: "text", name: "concentration", required: false, max: 120 },
        { type: "text", name: "formulation", required: false, max: 120 },
        { type: "text", name: "packageSize", required: false, max: 120 },
        { type: "number", name: "packagePrice", required: false, min: 0 },
        { type: "text", name: "withdrawalPeriod", required: false, max: 300 },
        { type: "bool", name: "prescriptionRequired", required: false },
        { type: "bool", name: "priceVerified", required: false },
        { type: "bool", name: "productMatch", required: false },
        { type: "bool", name: "isManual", required: false },
      ],
    });
    app.save(medication);
  }
}, (app) => {
  // Leave verified cached data alone on rollback; remove only shared schemas
  // when explicitly reverting this migration.
  try {
    const feed = app.findCollectionByNameOrId("feed_catalog");
    app.delete(feed);
  } catch (_) {}
  try {
    const medication = app.findCollectionByNameOrId("medication_catalog");
    app.delete(medication);
  } catch (_) {}
});
