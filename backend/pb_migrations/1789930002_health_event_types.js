/// <reference path="../pb_data/types.d.ts" />

migrate((app) => {
  const health = app.findCollectionByNameOrId("pig_health_events");
  const eventType = health.fields.getByName("eventType");
  if (eventType && Array.isArray(eventType.values)) {
    const wanted = [
      "vaccination",
      "illness",
      "injury",
      "treatment",
      "surgery",
      "other",
      "checkup", // legacy recorded events remain valid
    ];
    for (let i = 0; i < wanted.length; i++) {
      if (eventType.values.indexOf(wanted[i]) === -1) {
        eventType.values.push(wanted[i]);
      }
    }
    // Remove accidental duplicate scan entries; preserve every existing value.
    eventType.values = eventType.values.filter((value, index, all) =>
      all.indexOf(value) === index
    );
    app.save(health);
  }
}, (app) => {
  // Rollback intentionally keeps added accepted values if records already use them.
});
