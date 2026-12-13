/// <reference path="../../pb_data/types.d.ts" />

// ===========================================================================
// Shared "News & Trends" library for the Agri-Planner backend.
//
// PocketBase executes each router/cron handler in its own isolated JSVM
// context, so file-scope helpers are NOT visible inside handlers. Everything
// shared therefore lives in this module and is pulled in with:
//
//     const news = require(`${__hooks}/lib/news.js`)
// ===========================================================================

// Skip live fetching when the location was refreshed within this window.
var FRESH_MINUTES = 60;

// Hard age limit for ingested stories. Google ignores `when:` on some local
// queries and returns multi-year-old articles; without this guard those would
// be stored as if they were current. National queries already use when:21d.
var MAX_ITEM_AGE_DAYS = 120;

// Hard floor between two *actual* network fetches for the same location, even
// when the caller passes force=1. Stops a client from hammering Google News.
var MIN_REFRESH_SECONDS = 60;

// Retention caps per location so a feed cannot grow without bound. Manual
// prices are exempt from the price cap (user-entered data is never pruned).
var MAX_NEWS_PER_LOCATION = 300;
var MAX_PRICES_PER_LOCATION = 500;

// The app groups prices by the PH local calendar day (Asia/Manila, UTC+8, no
// DST), so ingest must key on the same day. The old code sliced the UTC ISO
// string, which split/merged signals near local midnight.
function dayKey(iso) {
  if (!iso) return "";
  var t = new Date(iso);
  if (isNaN(t.getTime())) return ("" + iso).slice(0, 10);
  return new Date(t.getTime() + 8 * 60 * 60 * 1000).toISOString().slice(0, 10);
}

// Real PH per-kg hog floor (PSA/DA Bantay-Presyo 2026). Bona fide farmgate
// hogs sit ~180-210; boned pork w/ bones ~258-310; liempo ~370-420. Nothing
// real in the Philippines is under PHP 40/kg â€” the old loop accepted the
// range [40,600], which (a) lets a stray digit like "62" (a headline date or
// a demo placeholder) get stored as if it were a real price and (b) feeds the
// Home price card a made-up number. We now refuse anything under the floor.

// ===========================================================================
// ONE per-kg hog/pork floor for the entire ingest path (PSA/DA Bantay-
// Presyo 2026). Bona fide live-hog farmgate sits ~P180-210, boned pork w/
// bones ~P258-310, liempo ~P370-420. Nothing real in the Philippines is
// under P170/kg. The duration of the old code kept THREE competing floors
// (HOG_PRICE_FLOOR=120, PRICE_FLOOR=170, PH_SAFE_FLOOR=40) and the single
// ingest gate at extractPrices() still referenced PH_SAFE_FLOOR=40 -- the
// loosest -- which is exactly what let a stray digit like "62" (a headline
// date or a perfect demo placeholder row) get stored as if it were a real
// price and fed the Home card a made-up number. We now use ONE floor:
// anything under PRICE_FLOOR is refused on ingest, purged on refresh, and
// rendered as "awaiting live price" by the phone.
// ===========================================================================
var PRICE_FLOOR = 170;

// Fewer, broader queries = fewer blocking HTTP round-trips. $http.send is
// synchronous, so every request is serial; keeping this list small matters.
var QUERIES = [
  // Market: local + Philippines-wide / national reliable internet results.
  // Google's `when:` operator returns 0 results for the local price query, so
  // it runs without a date window and relies on MAX_ITEM_AGE_DAYS instead.
  { q: "presyo ng baboy hog price", bucket: "market", scope: "local", days: 0 },
  { q: "pork hog price", bucket: "market", scope: "national" },
  // Services: registered vet / pig-technician + swine-service sources.
  // Prefer official agency + registered-directory sources; never fabricate
  // service listings, prices, providers, or verification.
  {
    q: "(site:thefilipinovet.com OR site:bai.gov.ph OR site:da.gov.ph OR site:bafs.da.gov.ph) pig veterinarian pig technician",
    bucket: "service",
    scope: "local",
    days: 0
  },
  {
    q: "(site:thefilipinovet.com OR site:bai.gov.ph OR site:da.gov.ph OR site:bafs.da.gov.ph) pig veterinarian pig technician",
    bucket: "service",
    scope: "national"
  },
  // 60d works for local disease/industry; 21d returned almost nothing.
  { q: "ASF hog fever", bucket: "disease", scope: "local", days: 60 },
  { q: "hog industry", bucket: "general", scope: "local", days: 60 }
];

var DISEASE_KEYWORDS = [
  "asf", "african swine fever", "swine fever", "hog cholera", "prrs",
  "pig disease", "disease outbreak", "outbreak", "quarantine", "culling",
  "culled", "virus", "influenza", "foot and mouth", "epidemic", "infected"
];

var MARKET_KEYWORDS = [
  "price", "presyo", "farmgate", "retail", "per kilo", "per kg",
  "kilo", "hog", "pork", "baboy", "market", "palengke"
];

function clean(value, max) {
  if (value === null || value === undefined) return "";
  var limit = max || 120;
  return ("" + value)
    .replace(/[\u0000-\u001f]/g, " ")
    .replace(/\s+/g, " ")
    .trim()
    .slice(0, limit);
}

// PocketBase JSVM provides console.log; guard so a missing console never
// breaks a refresh. Logging failures was one of the audit findings.
function log(msg) {
  try {
    if (typeof console !== "undefined" && console.log) {
      console.log("[agri-news] " + msg);
    }
  } catch (e) {
    // no console
  }
}

function hasField(col, name) {
  try {
    return !!col.fields.getByName(name);
  } catch (e) {
    return false;
  }
}

// Bounded, paginated loader. The old single-shot limit of 500 silently missed
// older rows (so dedupe let them back in) while limit 0 loaded the entire
// collection (memory growth on a busy location). This walks pages up to `cap`.
function loadAll(app, collection, locationKey, cap) {
  var out = [];
  var page = 200;
  var max = cap || 2000;
  for (var offset = 0; offset < max; offset += page) {
    var batch;
    try {
      batch = app.findRecordsByFilter(
        collection,
        "locationKey = {:k}",
        "-created",
        page,
        offset,
        { k: locationKey }
      );
    } catch (e) {
      break;
    }
    if (!batch || batch.length === 0) break;
    for (var i = 0; i < batch.length; i++) out.push(batch[i]);
    if (batch.length < page) break;
  }
  return out;
}

// Normalized heading used as a stable content key. Google News serves the same
// story under different per-query redirect URLs, so URL-only dedupe misses.
function normTitle(value) {
  return clean(value).toLowerCase().replace(/[^a-z0-9]+/g, " ").trim();
}

function decodeEntities(value) {
  var out = "" + (value || "");
  out = out.replace(/<!\[CDATA\[([\s\S]*?)\]\]>/g, "$1");
  out = out.replace(/&lt;/g, "<").replace(/&gt;/g, ">");
  out = out.replace(/&quot;/g, '"').replace(/&#39;/g, "'").replace(/&apos;/g, "'");
  out = out.replace(/&nbsp;/g, " ");
  out = out.replace(/&#(\d+);/g, function (_m, d) {
    return String.fromCharCode(parseInt(d, 10));
  });
  out = out.replace(/&amp;/g, "&");
  return out.trim();
}

function stripTags(value) {
  return decodeEntities(("" + (value || "")).replace(/<[^>]*>/g, " "));
}

function pickTag(block, tag) {
  var match = block.match(new RegExp("<" + tag + "[^>]*>([\\s\\S]*?)<\\/" + tag + ">"));
  return match ? match[1] : "";
}

function buildLocation(region, province, city) {
  var r = clean(region);
  var p = clean(province);
  var c = clean(city);
  return {
    region: r,
    province: p,
    city: c,
    label: c || p || r,
    key: (r + "|" + p + "|" + c).toLowerCase()
  };
}

function newsUrl(query, days) {
  var q = query + (days > 0 ? " when:" + days + "d" : "");
  return "https://news.google.com/rss/search?q=" + encodeURIComponent(q) + "&hl=en-PH&gl=PH&ceid=PH:en";
}

function hostnameOf(value) {
  var match = ("" + (value || "")).match(/^https?:\/\/([^\/?#]+)/i);
  if (!match) return "";
  var host = match[1].toLowerCase();
  var at = host.indexOf("@");
  if (at >= 0) host = host.slice(at + 1);
  var port = host.indexOf(":");
  if (port >= 0) host = host.slice(0, port);
  return host;
}

function domainMatches(host, domain) {
  return host === domain || host.slice(-(domain.length + 1)) === "." + domain;
}

// Services require an identifiable reliable origin, not merely a matching
// search query. Government agency domains + registered-directory sources are
// accepted; commercial claims alone do not make a service verified.
function isReliableSource(item) {
  var host = hostnameOf(item.sourceOrigin || "");
  var reliableDomains = [
    "da.gov.ph",
    "bai.gov.ph",
    "bafs.da.gov.ph",
    "bantay-presyo.da.gov.ph",
    "psa.gov.ph",
    "pcaarrd.dost.gov.ph",
    "thefilipinovet.com",
    "uplb.edu.ph"
  ];
  for (var i = 0; i < reliableDomains.length; i++) {
    if (domainMatches(host, reliableDomains[i])) return true;
  }
  var source = ("" + (item.source || "")).toLowerCase();
  return source.indexOf("department of agriculture") >= 0 ||
    source.indexOf("bureau of animal industry") >= 0 ||
    source.indexOf("philippine statistics authority") >= 0 ||
    source.indexOf("bantay-presyo") >= 0 ||
    source.indexOf("bantay presyo") >= 0 ||
    source.indexOf("da bantay presyo") >= 0 ||
    source.indexOf("the filipino vet") >= 0 ||
    source.indexOf("pcaarrd") >= 0 ||
    source === "da" || source === "bai";
}

function isRelevantServiceItem(item) {
  var text = (" " + (item.title || "") + " " + (item.summary || "") + " ").toLowerCase();
  var relevantTerms = [
    "pig", "pigs", "piglet", "pork", "hog", "swine", "baboy", "piggery",
    "veterinarian", "veterinary", "vet", "pig technician", "livestock",
    "animal health", "feed", "medicine", "medication", "service"
  ];
  for (var i = 0; i < relevantTerms.length; i++) {
    if (text.indexOf(relevantTerms[i]) >= 0) return true;
  }
  return false;
}

// Market results are news stories, not service providers, so the government /
// registered-directory allowlist above does not apply. Keep only headlines
// that actually mention price/hog terms; this also drops unrelated keyword
// hits Google sometimes returns for broad queries.
function isMarketRelevant(item) {
  var text = (" " + (item.title || "") + " " + (item.summary || "") + " ").toLowerCase();
  for (var i = 0; i < MARKET_KEYWORDS.length; i++) {
    if (text.indexOf(MARKET_KEYWORDS[i]) >= 0) return true;
  }
  return false;
}

function parseRss(xml) {
  var items = [];
  var re = /<item>([\s\S]*?)<\/item>/g;
  var m;
  while ((m = re.exec(xml)) !== null) {
    var block = m[1];
    var title = stripTags(pickTag(block, "title"));
    if (!title) continue;
    var img = "";
    var im = block.match(/<media:content[^>]*url="([^"]+)"/);
    if (im) img = im[1];
    var sourceTagMatch = block.match(/<source\b[^>]*>/i);
    var sourceOriginMatch = sourceTagMatch
      ? sourceTagMatch[0].match(/url=["']([^"']+)["']/i)
      : null;
    items.push({
      title: title,
      link: stripTags(pickTag(block, "link")),
      pubDate: stripTags(pickTag(block, "pubDate")),
      source: stripTags(pickTag(block, "source")),
      sourceOrigin: sourceOriginMatch ? decodeEntities(sourceOriginMatch[1]) : "",
      summary: stripTags(pickTag(block, "description")),
      imageUrl: img
    });
  }
  return items;
}

function parseDate(pubDate) {
  if (!pubDate) return "";
  var d = new Date(pubDate);
  if (isNaN(d.getTime())) return "";
  return d.toISOString();
}

function inferCategory(text, bucket) {
  var t = (" " + (text || "").toLowerCase() + " ");
  if (bucket === "service") return "service";
  for (var i = 0; i < DISEASE_KEYWORDS.length; i++) {
    if (t.indexOf(DISEASE_KEYWORDS[i]) >= 0) return "disease";
  }
  if (bucket === "market") return "market_price";
  for (var j = 0; j < MARKET_KEYWORDS.length; j++) {
    if (t.indexOf(MARKET_KEYWORDS[j]) >= 0) return "market_price";
  }
  return "general";
}

// Extracts plausible price-per-kg figures (PHP) from a headline/summary.
function extractPrices(text) {
  var t = "" + (text || "");
  var out = [];
  function add(raw) {
    var n = parseFloat(raw);
    if (!isNaN(n) && n >= PRICE_FLOOR && n <= 600) out.push(n);
  }
  var patterns = [
    /(?:PHP|Php|php|P|â‚±)\s*([0-9]{2,4}(?:\.[0-9]{1,2})?)\s*(?:\/|per\s*)?\s*(?:kilo|kg|kilos)\b/g,
    /([0-9]{2,4}(?:\.[0-9]{1,2})?)\s*(?:pesos?|php|â‚±)\s*(?:\/|per\s*)?\s*(?:kilo|kg|kilos)\b/g,
    /([0-9]{2,4}(?:\.[0-9]{1,2})?)\s*(?:\/|per\s*)\s*(?:kilo|kg|kilos)\b/g
  ];
  for (var i = 0; i < patterns.length; i++) {
    var m;
    while ((m = patterns[i].exec(t)) !== null) add(m[1]);
  }
  return out;
}

// Seed dedupe keys for news: exact url AND a stable source|title key, so the
// same story served under per-query Google redirect URLs is not re-inserted.
function loadSeenNews(app, locationKey) {
  var seen = {};
  var records = loadAll(app, "news_items", locationKey, 2000);
  for (var i = 0; i < records.length; i++) {
    var url = records[i].getString("url");
    var titleKey = normNewsKey(records[i].getString("source"), records[i].getString("title"));
    if (url) seen[url] = true;
    seen[titleKey] = true;
  }
  return seen;
}

// Seed dedupe keys for prices: exact sourceUrl AND location|yyyy-mm-dd|price,
// so the same market signal from two different feeds/corrected URLs is unique.
function loadSeenPrices(app, locationKey) {
  var seen = {};
  var records = loadAll(app, "market_prices", locationKey, 2000);
  for (var i = 0; i < records.length; i++) {
    var url = records[i].getString("sourceUrl");
    var day = dayKey(records[i].getString("date"));
    var price = priceValue(records[i]);
    var scope = records[i].getString("scope") || "local";
    var contentKey = locationKey + "|" + day + "|" + price;
    if (url) seen[url] = true;
    if (day) {
      seen[contentKey + "|" + scope] = true;
      if (scope === "local") seen[contentKey] = true; // legacy local key
    }
  }
  return seen;
}

function normNewsKey(source, title) {
  return (source || "") + "|" + normTitle(title);
}

function priceValue(record) {
  var v = record.get("pricePerKg");
  var n = Number(v);
  return isNaN(n) ? 0 : n;
}

function isFresh(app, locationKey) {
  // Prefer the recorded last *successful* fetch. A failed fetch must not read
  // as fresh just because some older row exists.
  try {
    var st = app.findRecordsByFilter(
      "news_fetch_state", "locationKey = {:k}", "", 1, 0, { k: locationKey }
    );
    if (st && st.length > 0) {
      var last = new Date(st[0].getString("lastSuccessAt"));
      if (!isNaN(last.getTime())) {
        return (new Date().getTime() - last.getTime()) < FRESH_MINUTES * 60 * 1000;
      }
    }
  } catch (e) {
    // state collection missing (older backend) -> fall through
  }
  try {
    var records = app.findRecordsByFilter("news_items", "locationKey = {:k}", "-created", 1, 0, { k: locationKey });
    if (!records || records.length === 0) return false;
    var created = new Date(records[0].getString("created"));
    if (isNaN(created.getTime())) return false;
    return (new Date().getTime() - created.getTime()) < FRESH_MINUTES * 60 * 1000;
  } catch (e) {
    return false;
  }
}

function markSuccess(app, key) {
  try {
    var now = new Date().toISOString();
    var existing = app.findRecordsByFilter(
      "news_fetch_state", "locationKey = {:k}", "", 1, 0, { k: key }
    );
    if (existing && existing.length > 0) {
      existing[0].set("lastSuccessAt", now);
      app.save(existing[0]);
      return;
    }
    var col = app.findCollectionByNameOrId("news_fetch_state");
    var rec = new Record(col);
    rec.set("locationKey", key);
    rec.set("lastRefreshAt", now);
    rec.set("lastSuccessAt", now);
    app.save(rec);
  } catch (e) {
    log("mark success failed: " + e);
  }
}

function saveNewsItem(app, item, loc, seenNews) {
  var url = clean(item.link || "", 1000);
  var title = clean(item.title || "", 500);
  var src = clean(item.source || "", 200);
  var titleKey = normNewsKey(src, title);
  if (url && seenNews[url]) return false;
  if (seenNews[titleKey]) return false;
  var col = app.findCollectionByNameOrId("news_items");
  var rec = new Record(col);
  rec.set("title", title);
  rec.set("url", url);
  rec.set("source", src);
  rec.set("summary", clean(item.summary || "", 1200));
  rec.set("category", item.category || "general");
  if (hasField(col, "scope")) rec.set("scope", item.scope === "national" ? "national" : "local");
  rec.set("locationKey", loc.key);
  rec.set("locationLabel", clean(loc.label, 300));
  rec.set("region", loc.region);
  rec.set("province", loc.province);
  rec.set("city", loc.city);
  if (item.published) rec.set("publishedDate", item.published);
  if (item.imageUrl) rec.set("imageUrl", clean(item.imageUrl, 1000));
  if (hasField(col, "dedupeKey")) {
    var dk = titleKey && titleKey !== "|" ? titleKey : "id|" + $security.randomString(20);
    rec.set("dedupeKey", dk);
  }
  try {
    app.save(rec);
  } catch (e) {
    // Unique index hit (duplicate) or validation error: skip this row but keep
    // the rest of the refresh alive. Previously an over-long field 500'd the
    // whole location.
    log("news save skipped: " + e);
    return false;
  }
  if (url) seenNews[url] = true;
  seenNews[titleKey] = true;
  return true;
}

function savePrice(app, loc, price, source, sourceUrl, dateStr, seenPrices, scope) {
  var day = dayKey(dateStr);
  var url = clean(sourceUrl || "", 1000);
  var outputScope = scope === "national" ? "national" : "local";
  var contentKey = loc.key + "|" + day + "|" + price;
  var scopedContentKey = contentKey + "|" + outputScope;
  if (url && seenPrices[url]) return false;
  if (seenPrices[scopedContentKey]) return false;
  if (outputScope === "local" && seenPrices[contentKey]) return false; // legacy local key
  var col = app.findCollectionByNameOrId("market_prices");
  var rec = new Record(col);
  rec.set("locationKey", loc.key);
  rec.set("region", loc.region);
  rec.set("province", loc.province);
  rec.set("city", loc.city);
  rec.set("date", dateStr);
  rec.set("pricePerKg", price);
  rec.set("commodity", "hog/pork");
  if (hasField(col, "category")) rec.set("category", "market_hog_price");
  if (hasField(col, "scope")) rec.set("scope", outputScope);
  rec.set("source", clean(source || "News", 200));
  rec.set("sourceUrl", url);
  rec.set("isManual", false);
  if (hasField(col, "dedupeKey")) rec.set("dedupeKey", day + "|" + price + "|" + outputScope);
  try {
    app.save(rec);
  } catch (e) {
    log("price save skipped: " + e);
    return false;
  }
  if (url) seenPrices[url] = true;
  seenPrices[scopedContentKey] = true;
  if (outputScope === "local") seenPrices[contentKey] = true;
  return true;
}

// Removes legacy duplicates (per-query redirect URLs) left behind by the old
// URL-only dedupe. Keeps the earliest row for each content key. Manual prices
// are user-entered and are NEVER touched here (the old version could delete
// them); the sub-floor purge applies only to fetched rows.
function dedupeExisting(app, loc) {
  var prices = loadAll(app, "market_prices", loc.key, 2000);
  var keepPrice = {};
  for (var i = 0; i < prices.length; i++) {
    var rec = prices[i];
    if (rec.get("isManual") === true) continue;
    var stored = priceValue(rec);
    if (stored > 0 && stored < PRICE_FLOOR) {
      app.delete(rec);
      continue;
    }
    var day = dayKey(rec.getString("date"));
    if (!day) continue;
    var scope = rec.getString("scope") || "local";
    var pkey = loc.key + "|" + day + "|" + stored + "|" + scope;
    if (keepPrice[pkey]) {
      app.delete(rec);
    } else {
      keepPrice[pkey] = true;
    }
  }
  var news = loadAll(app, "news_items", loc.key, 2000);
  var keepNews = {};
  for (var j = 0; j < news.length; j++) {
    var n = news[j];
    var url = n.getString("url");
    var nkey = normNewsKey(n.getString("source"), n.getString("title"));
    if (url && keepNews[url]) {
      app.delete(n);
      continue;
    }
    if (keepNews[nkey]) {
      app.delete(n);
      continue;
    }
    if (url) keepNews[url] = true;
    keepNews[nkey] = true;
  }
}

// Retention: keep only the newest `cap` rows per location. Manual prices are
// never pruned. Loops because a single query only returns cap+1 rows.
function pruneCollection(app, collection, locationKey, cap, sort, keepManual) {
  var guard = 0;
  while (guard++ < 50) {
    var rows;
    try {
      rows = app.findRecordsByFilter(collection, "locationKey = {:k}", sort, cap + 1, 0, { k: locationKey });
    } catch (e) {
      return;
    }
    if (!rows || rows.length <= cap) return;
    var deletedAny = false;
    for (var i = cap; i < rows.length; i++) {
      if (keepManual && rows[i].get("isManual") === true) continue;
      try {
        app.delete(rows[i]);
        deletedAny = true;
      } catch (e) {
        log("prune delete failed: " + e);
      }
    }
    if (!deletedAny) return;
  }
}

function pruneLocation(app, loc) {
  pruneCollection(app, "news_items", loc.key, MAX_NEWS_PER_LOCATION, "-created", false);
  pruneCollection(app, "market_prices", loc.key, MAX_PRICES_PER_LOCATION, "-date", true);
}

// Coarse rate limit + serialization guard. force-refresh used to bypass the
// 60-minute cache entirely, so a client could hammer Google News with no limit.
// We now require MIN_REFRESH_SECONDS between *actual* fetches per location,
// tracked in the news_fetch_state collection. Fails open if the collection is
// missing so an older backend still works.
function acquireFetchSlot(app, key) {
  try {
    var col = app.findCollectionByNameOrId("news_fetch_state");
    var existing = app.findRecordsByFilter(
      "news_fetch_state", "locationKey = {:k}", "", 1, 0, { k: key }
    );
    var now = new Date();
    if (existing && existing.length > 0) {
      var last = new Date(existing[0].getString("lastRefreshAt"));
      if (!isNaN(last.getTime()) && (now.getTime() - last.getTime()) < MIN_REFRESH_SECONDS * 1000) {
        return false;
      }
      existing[0].set("lastRefreshAt", now.toISOString());
      app.save(existing[0]);
      return true;
    }
    var rec = new Record(col);
    rec.set("locationKey", key);
    rec.set("lastRefreshAt", now.toISOString());
    app.save(rec);
    return true;
  } catch (e) {
    log("fetch-slot check failed (failing open): " + e);
    return true;
  }
}

function refreshLocation(app, loc, force) {
  dedupeExisting(app, loc);
  if (!force && isFresh(app, loc.key)) {
    return { addedNews: 0, addedPrices: 0, queriesFetched: 0, cached: true, ok: true };
  }
  if (!acquireFetchSlot(app, loc.key)) {
    return { addedNews: 0, addedPrices: 0, queriesFetched: 0, cached: true, rateLimited: true, ok: false };
  }

  var seenNews = loadSeenNews(app, loc.key);
  var seenPrices = loadSeenPrices(app, loc.key);
  var broad = loc.province || loc.region || loc.city || loc.label;

  var addedNews = 0;
  var addedPrices = 0;
  var queriesFetched = 0;
  var errors = 0;
  var cutoff = new Date().getTime() - MAX_ITEM_AGE_DAYS * 24 * 60 * 60 * 1000;

  for (var i = 0; i < QUERIES.length; i++) {
    var def = QUERIES[i];
    var query = def.q;
    if (def.scope === "local") query += " " + broad;
    if (def.scope === "national") query += " Philippines";
    var days = typeof def.days === "number" ? def.days : 21;
    var res = null;
    try {
      res = $http.send({
        url: newsUrl(query, days),
        method: "GET",
        timeout: 10,
        headers: { "User-Agent": "Mozilla/5.0 (compatible; AgriPlanner/1.0)" }
      });
    } catch (e) {
      res = null;
      log("fetch failed for query '" + def.q + "': " + e);
      errors++;
    }
    if (!res || res.statusCode !== 200) {
      if (res) log("fetch status " + res.statusCode + " for query '" + def.q + "'");
      errors++;
      continue;
    }
    queriesFetched++;

    var bodyText = toString(res.body);
    var items = parseRss(bodyText);
    var parsedCount = items.length;
    // Services stay gated on an identifiable agency/directory origin; market
    // news only needs topical relevance (mainstream PH outlets are legitimate
    // sources and were previously rejected by the service allowlist).
    if (def.bucket === "service") {
      var reliableItems = [];
      for (var r = 0; r < items.length; r++) {
        if (isReliableSource(items[r]) && isRelevantServiceItem(items[r])) {
          reliableItems.push(items[r]);
        }
      }
      items = reliableItems;
    } else if (def.bucket === "market") {
      var marketItems = [];
      for (var m = 0; m < items.length; m++) {
        if (isMarketRelevant(items[m])) marketItems.push(items[m]);
      }
      items = marketItems;
    }
    // Google ignores when: on some local queries; drop anything too old.
    var freshItems = [];
    for (var s = 0; s < items.length; s++) {
      var pub = items[s].pubDate ? new Date(items[s].pubDate) : null;
      if (pub && !isNaN(pub.getTime()) && pub.getTime() < cutoff) continue;
      freshItems.push(items[s]);
    }
    items = freshItems;
    log(
      "news q='" + def.q + "' status=" + res.statusCode +
      " parsed=" + parsedCount + " kept=" + items.length
    );
    var cap = items.length < 15 ? items.length : 15;
    for (var j = 0; j < cap; j++) {
      var item = items[j];
      try {
        item.category = inferCategory(item.title + " " + item.summary, def.bucket);
        item.published = parseDate(item.pubDate);
        item.scope = def.scope === "national" ? "national" : "local";
        if (saveNewsItem(app, item, loc, seenNews)) addedNews++;

        if (item.category === "market_price" && item.published) {
          var prices = extractPrices(item.title + " " + item.summary);
          for (var k = 0; k < prices.length; k++) {
            if (savePrice(app, loc, prices[k], item.source, item.link, item.published, seenPrices, item.scope)) {
              addedPrices++;
            }
          }
        }
      } catch (e) {
        errors++;
        log("item skipped: " + e);
      }
    }
  }
  if (queriesFetched > 0) {
    markSuccess(app, loc.key);
  }
  try {
    pruneLocation(app, loc);
  } catch (e) {
    log("prune failed: " + e);
  }
  if (errors > 0) log("refresh " + loc.key + " finished with " + errors + " error(s)");
  return {
    addedNews: addedNews,
    addedPrices: addedPrices,
    queriesFetched: queriesFetched,
    cached: false,
    ok: queriesFetched > 0,
    errors: errors
  };
}

module.exports = {
  buildLocation: buildLocation,
  isFresh: isFresh,
  refreshLocation: refreshLocation
};
