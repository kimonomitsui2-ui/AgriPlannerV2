/// <reference path="../pb_data/types.d.ts" />

// ===========================================================================
// Agri-Planner "News & Trends" backend hook
//
// Fetches localized pig market / disease news from Google News RSS, caches it
// in `news_items`, and extracts price-per-kg figures into `market_prices` for
// the app's trend chart.
//
// NOTE (Windows): PocketBase only hot-reloads pb_hooks on Unix platforms.
// Restart the server after editing this file.
//
// NOTE: each handler runs in its own isolated JSVM context, so all helpers
// live in lib/news.js and are pulled in with require() inside the handlers.
// ===========================================================================

// ---- on-demand refresh route (authenticated) ----
routerAdd("GET", "/api/agri/news/refresh", (e) => {
  const news = require(`${__hooks}/lib/news.js`);
  const q = e.requestInfo().query || {};
  const loc = news.buildLocation(q["region"], q["province"], q["city"]);
  if (!loc.label) {
    return e.json(400, { success: false, message: "Missing location" });
  }
  const force = q["force"] === "1" || q["force"] === "true";
  try {
    const result = news.refreshLocation($app, loc, force);
    return e.json(200, {
      success: true,
      location: loc.label,
      cached: result.cached,
      ok: result.ok !== false,
      rateLimited: result.rateLimited === true,
      addedNews: result.addedNews,
      addedPrices: result.addedPrices,
      queriesFetched: result.queriesFetched,
      errors: result.errors || 0
    });
  } catch (err) {
    return e.json(500, { success: false, message: "" + err });
  }
}, $apis.requireAuth());

// ---- market_prices: user-created rows are always manual + owned ----
// Normal users may only add manual prices; they cannot forge a fetched row,
// and fetched rows are immutable to them (see collection rules). The unique
// dedupeKey keeps two identical manual entries from colliding.
onRecordCreateRequest((e) => {
  try {
    if (e.auth && e.auth.id) {
      e.record.set("isManual", true);
      e.record.set("createdBy", e.auth.id);
      if (e.record.getString("dedupeKey") === "") {
        e.record.set("dedupeKey", "manual|" + $security.randomString(20));
      }
    }
  } catch (err) {
    // never block the write on a stamping failure
  }
  e.next();
}, "market_prices");

// ---- periodic refresh for every distinct farm location ----
cronAdd("agri_news_fetch", "0 */6 * * *", () => {
  const news = require(`${__hooks}/lib/news.js`);
  try {
    const farms = $app.findAllRecords("farms");
    const seen = {};
    for (let i = 0; i < farms.length; i++) {
      const farm = farms[i];
      const loc = news.buildLocation(
        farm.getString("region"),
        farm.getString("province"),
        farm.getString("city")
      );
      if (!loc.label || seen[loc.key]) continue;
      seen[loc.key] = true;
      try {
        news.refreshLocation($app, loc);
      } catch (e) {
        // ignore individual location failures
      }
    }
  } catch (e) {
    // ignore
  }
});
