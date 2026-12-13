/// <reference path="../pb_data/types.d.ts" />

migrate((app) => {
  // Livestock can now reflect injury / illness / surgery with a real sick status.
  const pigs = app.findCollectionByNameOrId("pigs");
  const status = pigs.fields.getByName("status");
  if (status && Array.isArray(status.values) && !status.values.includes("sick")) {
    status.values.push("sick");
    app.save(pigs);
  }

  // Keep existing hog-price rows intact while allowing verified records for
  // medicine, feed, and vet/pig-technician service in local/national scope.
  const prices = app.findCollectionByNameOrId("market_prices");
  function addField(field) {
    if (!prices.fields.getByName(field.name)) prices.fields.add(new Field(field));
  }
  addField({
    type: "select",
    name: "category",
    required: false,
    maxSelect: 1,
    values: [
      "market_hog_price",
      "medicine_price",
      "feed_price",
      "vet_pig_technician_service",
    ],
  });
  addField({
    type: "select",
    name: "scope",
    required: false,
    maxSelect: 1,
    values: ["local", "national"],
  });
  app.save(prices);

  // Only classify what existing records already say: hog/pork market-price
  // rows. Local/national is conservative backfill; no verified rows are added.
  try {
    const all = app.findAllRecords("market_prices");
    for (let i = 0; i < all.length; i++) {
      const rec = all[i];
      let changed = false;
      if (!rec.getString("category")) {
        rec.set("category", "market_hog_price");
        changed = true;
      }
      if (!rec.getString("scope")) {
        rec.set("scope", "local");
        changed = true;
      }
      if (changed) app.save(rec);
    }
  } catch (_) {}
}, (app) => {
  try {
    const prices = app.findCollectionByNameOrId("market_prices");
    prices.fields.removeByName("category");
    prices.fields.removeByName("scope");
    app.save(prices);
  } catch (_) {}
  // Keep `sick` on rollback if any hogs already use it.
});
