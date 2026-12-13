/// <reference path="../pb_data/types.d.ts" />

/// Conditional medication projection: actual recorded + prescribed schedule.
/// `cost` remains numeric storage; `costKnown` records unknown vs explicitly
/// recorded PHP 0 / positive amounts. No medication or schedule is inferred.
migrate((app) => {
  const health = app.findCollectionByNameOrId("pig_health_events");
  function addField(collection, field) {
    if (!collection.fields.getByName(field.name)) {
      collection.fields.add(new Field(field));
    }
  }

  addField(health, { type: "bool", name: "costKnown", required: false });
  addField(health, {
    type: "select",
    name: "schedule",
    required: false,
    maxSelect: 1,
    values: [
      "unknown",
      "one_time_to_target",
      "actual_log",
      "weekly",
      "monthly",
      "prescribed_frequency",
    ],
  });
  addField(health, { type: "number", name: "frequencyPerMonth", required: false, min: 0 });
  app.save(health);

  let medication = null;
  try { medication = app.findCollectionByNameOrId("medication_catalog"); } catch (_) {}
  if (medication) {
    addField(medication, {
      type: "select",
      name: "schedule",
      required: false,
      maxSelect: 1,
      values: [
        "one_time_to_target",
        "monthly",
        "weekly",
        "prescribed_frequency",
        "actual_log",
        "unknown",
      ],
    });
    addField(medication, { type: "number", name: "frequencyPerMonth", required: false, min: 0 });
    app.save(medication);
  }

  // Backfill only what can be known. Previously recorded positive event costs
  // were explicitly recorded amounts; old `0` may mean unknown and remains
  // unknown. No conditional medication/schedule is invented for old records.
  try {
    const all = app.findAllRecords("pig_health_events");
    for (let i = 0; i < all.length; i++) {
      const rec = all[i];
      const data = rec.toJSON ? rec.toJSON() : {};
      if (data.costKnown === undefined || data.costKnown === null) {
        rec.set("costKnown", rec.getFloat("cost") > 0);
      }
      if (!rec.getString("schedule")) rec.set("schedule", "unknown");
      app.save(rec);
    }
  } catch (_) {}
}, (app) => {
  try {
    const health = app.findCollectionByNameOrId("pig_health_events");
    health.fields.removeByName("costKnown");
    health.fields.removeByName("schedule");
    health.fields.removeByName("frequencyPerMonth");
    app.save(health);
  } catch (_) {}
  try {
    const medication = app.findCollectionByNameOrId("medication_catalog");
    medication.fields.removeByName("schedule");
    medication.fields.removeByName("frequencyPerMonth");
    app.save(medication);
  } catch (_) {}
});
