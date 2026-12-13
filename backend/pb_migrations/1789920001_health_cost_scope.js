/// <reference path="../pb_data/types.d.ts" />

/// Record what an explicitly recorded health-log `cost` covers. Existing
/// `costKnown` amounts remain scope=unknown rather than assuming per-pig,
/// package, course, or event-total cost. No amount or scope is invented.
migrate((app) => {
  const health = app.findCollectionByNameOrId("pig_health_events");
  if (!health.fields.getByName("costScope")) {
    health.fields.add(new Field({
      type: "select",
      name: "costScope",
      required: false,
      maxSelect: 1,
      values: ["unknown", "per_pig_treatment", "package", "course", "event_total"],
    }));
  }
  app.save(health);

  try {
    const all = app.findAllRecords("pig_health_events");
    for (let i = 0; i < all.length; i++) {
      const rec = all[i];
      if (!rec.getString("costScope")) {
        rec.set("costScope", "unknown");
        app.save(rec);
      }
    }
  } catch (_) {}
}, (app) => {
  try {
    const health = app.findCollectionByNameOrId("pig_health_events");
    health.fields.removeByName("costScope");
    app.save(health);
  } catch (_) {}
});
