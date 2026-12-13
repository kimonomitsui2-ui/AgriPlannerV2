/// <reference path="../pb_data/types.d.ts" />

// Shared verified feed + medication price refresh.
// Feed source: City of Bayawan Price Watch (official LGU), explicit PHP/kg rows.
// Medication source: optional admin-approved verified JSON endpoint; nothing is
// scraped or invented when no source is configured.

routerAdd(
  "GET",
  "/api/agri/feed-prices/refresh",
  (e) => {
    const roles = require(`${__hooks}/lib/users_role.js`);
    const admin = roles.isAdmin(e);
    if (!admin) return e.json(403, { success: false, message: "Admins only." });
    const catalog = require(`${__hooks}/lib/planning_catalog.js`);
    try {
      const result = catalog.refreshFeedPrices($app, true);
      return e.json(200, { success: true, result });
    } catch (err) {
      try { console.log("[agri-planning] feed refresh error: " + err); } catch (_) {}
      return e.json(500, { success: false, message: "" + err });
    }
  },
  $apis.requireAuth()
);

routerAdd(
  "GET",
  "/api/agri/medication-prices/refresh",
  (e) => {
    const roles = require(`${__hooks}/lib/users_role.js`);
    if (!roles.isAdmin(e)) return e.json(403, { success: false, message: "Admins only." });
    const catalog = require(`${__hooks}/lib/planning_catalog.js`);
    try {
      const result = catalog.refreshMedicationPrices($app);
      return e.json(200, { success: true, result });
    } catch (err) {
      return e.json(500, { success: false, message: "" + err });
    }
  },
  $apis.requireAuth()
);

cronAdd("agri_feed_prices_daily", "0 6 * * *", () => {
  const catalog = require(`${__hooks}/lib/planning_catalog.js`);
  try {
    catalog.refreshFeedPrices($app, false);
  } catch (err) {
    try { console.log("[agri-planning] feed refresh failed: " + err); } catch (_) {}
  }
});

cronAdd("agri_medication_prices_daily", "0 7 * * *", () => {
  const catalog = require(`${__hooks}/lib/planning_catalog.js`);
  try {
    catalog.refreshMedicationPrices($app);
  } catch (err) {
    try { console.log("[agri-planning] medication refresh failed: " + err); } catch (_) {}
  }
});
