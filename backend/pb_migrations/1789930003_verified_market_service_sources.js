/// <reference path="../pb_data/types.d.ts" />

migrate(
  (app) => {
    const news = app.findCollectionByNameOrId("news_items");

    // Backwards-compatible expansion. Existing news stays intact; scope is
    // conservative `local`, and no verified service/source rows are invented.
    const category = news.fields.getByName("category");
    if (
      category &&
      Array.isArray(category.values) &&
      !category.values.includes("service")
    ) {
      category.values.push("service");
    }
    if (!news.fields.getByName("scope")) {
      news.fields.add(
        new Field({
          type: "select",
          name: "scope",
          required: false,
          maxSelect: 1,
          values: ["local", "national"],
        }),
      );
    }
    app.save(news);

    try {
      const existing = app.findAllRecords("news_items");
      for (let i = 0; i < existing.length; i++) {
        const rec = existing[i];
        if (!rec.getString("scope")) {
          rec.set("scope", "local");
          app.save(rec);
        }
      }
    } catch (_) {}
  },
  (app) => {
    try {
      const news = app.findCollectionByNameOrId("news_items");
      news.fields.removeByName("scope");
      // Keep `service` if service rows already exist; rollback must not invalidate data.
      app.save(news);
    } catch (_) {}
  },
);
