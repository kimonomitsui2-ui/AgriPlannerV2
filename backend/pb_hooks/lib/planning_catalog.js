// Shared verified planning-price ingestion helpers (PocketBase JSVM).

var BAYAWAN_PRICE_WATCH = "https://bayawancity.gov.ph/business/prices.php";
var BAYAWAN_SOURCE_NAME = "Bayawan City Price Watch";
var BAYAWAN_LOCATION = {
  region: "Central Visayas",
  province: "Negros Oriental",
  city: "Bayawan (Tulong)",
};
var BAYAWAN_LOCATION_KEY =
  "central visayas|negros oriental|bayawan (tulong)";
var BAYAWAN_LOCATION_LABEL =
  "Bayawan (Tulong), Negros Oriental, Central Visayas";

function log(msg) {
  try { if (console && console.log) console.log("[agri-planning] " + msg); } catch (_) {}
}

function env(name) {
  try { return ($os.getenv(name) || "").toString().trim(); } catch (_) { return ""; }
}

function clean(value, max) {
  var s = (value === null || value === undefined ? "" : "" + value)
    .replace(/[\u0000-\u001f]/g, " ")
    .replace(/\s+/g, " ")
    .trim();
  return s.slice(0, max || 300);
}

function stripTags(value) {
  var s = "" + (value || "");
  s = s.replace(/<br\s*\/?\s*>/gi, " ");
  s = s.replace(/<[^>]*>/g, " ");
  s = s.replace(/&nbsp;/gi, " ")
    .replace(/&amp;/gi, "&")
    .replace(/&quot;/gi, '"')
    .replace(/&#39;/gi, "'")
    .replace(/&lt;/gi, "<")
    .replace(/&gt;/gi, ">");
  return clean(s, 1000);
}

function lower(value) { return ("" + (value || "")).toLowerCase(); }

function pbDate(date) {
  if (!date || isNaN(date.getTime())) return "";
  return date.toISOString();
}

function addDays(date, days) {
  return new Date(date.getTime() + days * 24 * 60 * 60 * 1000);
}

function parseDate(value) {
  if (!value) return null;
  var d = new Date(value);
  return isNaN(d.getTime()) ? null : d;
}

function httpGet(url, timeout) {
  var res = $http.send({
    url: url,
    method: "GET",
    timeout: timeout || 20,
    headers: { "User-Agent": "Mozilla/5.0 (compatible; AgriPlanner/1.0)" },
  });
  if (!res || res.statusCode !== 200) {
    throw new Error("Source returned " + (res ? res.statusCode : "no response") + " for " + url);
  }
  return res;
}

function responseText(res) {
  if (!res || res.body === null || res.body === undefined) return "";
  if (typeof res.body === "string") return res.body;
  // PocketBase JSVM exposes byte slices; its global toString() decodes them.
  try { return toString(res.body); } catch (_) { return "" + res.body; }
}

function tableCells(rowHtml) {
  var cells = [];
  var re = /<td\b[^>]*>([\s\S]*?)<\/td>/gi;
  var m;
  while ((m = re.exec(rowHtml)) !== null) cells.push(m[1]);
  return cells;
}

function tableRows(html) {
  var rows = [];
  var re = /<tr\b[^>]*>([\s\S]*?)<\/tr>/gi;
  var m;
  while ((m = re.exec(html)) !== null) rows.push(m[0]);
  return rows;
}

function extractPrice(value) {
  var text = stripTags(value);
  var m = /(?:PHP|Php|php|P|₱)\s*([0-9,]+(?:\.[0-9]+)?)/.exec(text);
  if (!m) m = /([0-9,]+(?:\.[0-9]+)?)\s*(?:PHP|Php|php|pesos?)/.exec(text);
  if (!m) return 0;
  var n = parseFloat(m[1].replace(/,/g, ""));
  return isNaN(n) ? 0 : n;
}

function isFeedCommodity(name) {
  var n = lower(name);
  if (n.indexOf("category") < 0 && n.indexOf("feeds") < 0 && n.indexOf("feed") < 0 &&
      n.indexOf("pellet") < 0 && n.indexOf("mash") < 0 && n.indexOf("bran") < 0 &&
      n.indexOf("ultra pack") < 0) return false;

  // Require a feed product marker, not live-hog `Hog Grower`, `Hog Finisher`,
  // `Hog Starter`, or other animal prices which are also quoted per kg.
  return n.indexOf("feed") >= 0 ||
    n.indexOf("pellet") >= 0 ||
    n.indexOf("mash") >= 0 ||
    n.indexOf("bran") >= 0 ||
    n.indexOf("ultra pack") >= 0 ||
    (n.indexOf("pigrolac") >= 0 &&
      (n.indexOf("starter") >= 0 || n.indexOf("booster") >= 0));
}

function sourceAsOf(html, fallback) {
  var text = stripTags(html);
  var m = /Prices as of\s+([A-Za-z]+\s+[0-9]{1,2},\s+[0-9]{4})/i.exec(text);
  if (m) {
    var d = new Date(m[1]);
    if (!isNaN(d.getTime())) return d;
  }
  return fallback;
}

function discoveredPages(html) {
  var pages = { 1: true };
  var re = /[?&]page=([0-9]+)/g;
  var m;
  while ((m = re.exec(html)) !== null) pages[parseInt(m[1], 10)] = true;
  var nums = [];
  for (var p in pages) if (pages[p]) nums.push(parseInt(p, 10));
  nums.sort(function (a, b) { return a - b; });
  var last = nums.length ? nums[nums.length - 1] : 1;
  if (last > 20) last = 20;
  if (last < 1) last = 1;
  return last;
}

function findByName(app, collection, name) {
  var needle = lower(clean(name, 160));
  var all = app.findAllRecords(collection);
  for (var i = 0; i < all.length; i++) {
    if (lower(all[i].getString("name")) === needle) return all[i];
  }
  return null;
}

function findFeed(app, name, locationKey, source) {
  var needle = lower(clean(name, 120));
  var all = app.findAllRecords("feed_catalog");
  for (var i = 0; i < all.length; i++) {
    var rec = all[i];
    if (lower(rec.getString("name")) !== needle) continue;
    if (rec.getString("locationKey") !== locationKey) continue;
    if (rec.getString("source") !== source) continue;
    return rec;
  }
  return null;
}

function refreshFeedPrices(app, force) {
  // `force` is accepted for an explicit admin refresh; scheduled refresh always
  // reads the source. No client-side price value is accepted.
  var retrievedAt = new Date();
  var firstPage = responseText(httpGet(BAYAWAN_PRICE_WATCH + "?page=1", 30));
  var lastPage = discoveredPages(firstPage);
  var asOf = sourceAsOf(firstPage, retrievedAt);
  var pages = [{ number: 1, html: firstPage }];

  for (var p = 2; p <= lastPage; p++) {
    try {
      var html = responseText(httpGet(BAYAWAN_PRICE_WATCH + "?page=" + p, 30));
      pages.push({ number: p, html: html });
    } catch (err) {
      log("feed source page " + p + " skipped: " + err);
    }
  }

  var col = app.findCollectionByNameOrId("feed_catalog");
  var seen = {};
  var added = 0;
  var updated = 0;
  var skipped = 0;
  var scanned = 0;

  for (var pageIndex = 0; pageIndex < pages.length; pageIndex++) {
    var page = pages[pageIndex];
    var rows = tableRows(page.html);
    for (var r = 0; r < rows.length; r++) {
      var rawRow = rows[r];
      var cells = tableCells(rawRow);
      if (cells.length < 4) { skipped++; continue; }

      var renderedCommodity = stripTags(cells[1]);
      var name = renderedCommodity
        .replace(/\s*Category:\s*Agrivet Supply\s*$/i, "")
        .replace(/\s*Category\s+Agrivet Supply\s*$/i, "");
      name = clean(name, 120);
      var unit = lower(stripTags(cells[2]));
      var price = extractPrice(cells[3]);
      scanned++;

      if (!name || !isFeedCommodity(renderedCommodity)) { skipped++; continue; }
      if (unit !== "kg") { skipped++; continue; }
      if (!(price > 0)) { skipped++; continue; }

      // The commodity cell contains `Category: Agrivet Supply`, or its rendered
      // stripped form `Category Agrivet Supply`.
      var categoryCell = stripTags(cells[1]);
      if (!/Category:\s*Agrivet Supply|Category\s+Agrivet Supply/i.test(categoryCell)) {
        skipped++;
        continue;
      }

      var key = lower(name);
      if (seen[key]) continue;
      seen[key] = true;

      var priceTypeMatch = /(Prevailing Price|Median Price)/i.exec(stripTags(cells[3]));
      var idMatch = /data-id="([0-9]+)"/.exec(rawRow);
      var sourceUrl = BAYAWAN_PRICE_WATCH + "?page=" + page.number;
      var sourceDetailUrl = idMatch
        ? BAYAWAN_PRICE_WATCH.replace(/prices\.php$/, "pmodal.php?commodity_id=" + idMatch[1])
        : "";
      // `pmodal` lives beside prices.php, not under /business/business.
      sourceDetailUrl = idMatch
        ? "https://bayawancity.gov.ph/business/pmodal.php?commodity_id=" + idMatch[1]
        : "";

      var rec = findFeed(app, name, BAYAWAN_LOCATION_KEY, BAYAWAN_SOURCE_NAME);
      var isNew = !rec;
      if (isNew) rec = new Record(col);

      rec.set("name", name);
      rec.set("unit", "kg");
      rec.set("unitWeightKg", 1);
      rec.set("unitCost", price); // source explicitly quotes PHP per kg
      rec.set("currency", "PHP");
      rec.set("source", BAYAWAN_SOURCE_NAME);
      rec.set("sourceUrl", sourceUrl);
      rec.set("sourceDetailUrl", sourceDetailUrl);
      rec.set("sourceTrader", "");
      rec.set("priceType", priceTypeMatch ? priceTypeMatch[1] : "retail");
      rec.set("locationKey", BAYAWAN_LOCATION_KEY);
      rec.set("locationLabel", BAYAWAN_LOCATION_LABEL);
      rec.set("region", BAYAWAN_LOCATION.region);
      rec.set("province", BAYAWAN_LOCATION.province);
      rec.set("city", BAYAWAN_LOCATION.city);
      rec.set("observedAt", pbDate(retrievedAt));
      rec.set("retrievedAt", pbDate(retrievedAt));
      rec.set("sourceAsOf", pbDate(asOf));
      rec.set("staleAfter", pbDate(addDays(retrievedAt, 45)));
      rec.set("priceVerified", true);
      rec.set("isManual", false);
      rec.set("isShared", true);
      rec.set("notes", "Verified PHP per kilogram retail price; source-specific, not a universal local quote.");

      app.save(rec);
      if (isNew) added++; else updated++;
    }
  }

  return {
    source: BAYAWAN_SOURCE_NAME,
    sourceUrl: BAYAWAN_PRICE_WATCH,
    locationKey: BAYAWAN_LOCATION_KEY,
    pagesRead: pages.length,
    scannedRows: scanned,
    added: added,
    updated: updated,
    skippedRows: skipped,
    productsSeen: Object.keys(seen).length,
  };
}

function validHttpsUrl(value) {
  try {
    var u = new URL(value);
    return u.protocol === "https:";
  } catch (_) { return false; }
}

function normalizeMedicationItems(payload) {
  if (!payload) return [];
  if (Object.prototype.toString.call(payload) === "[object Array]") return payload;
  if (payload.medications && Object.prototype.toString.call(payload.medications) === "[object Array]") return payload.medications;
  if (payload.prices && Object.prototype.toString.call(payload.prices) === "[object Array]") return payload.prices;
  return [];
}

function refreshMedicationPrices(app) {
  // Accept only admin-approved, verified JSON sources. Required payload fields
  // are explicit; no dosage, product match, concentration, or price is inferred.
  var endpoint = env("MEDICATION_PRICE_SOURCE_URL");
  if (!endpoint) {
    return { updated: 0, added: 0, skipped: 0, reason: "no verified medication price source configured" };
  }
  if (!validHttpsUrl(endpoint)) throw new Error("MEDICATION_PRICE_SOURCE_URL must be HTTPS");

  var retrievedAt = new Date();
  var response = httpGet(endpoint, 30);
  var payload;
  try { payload = JSON.parse(responseText(response)); } catch (err) { throw new Error("Medication source did not return valid JSON: " + err); }
  var items = normalizeMedicationItems(payload);
  var col = app.findCollectionByNameOrId("medication_catalog");
  var added = 0;
  var updated = 0;
  var skipped = 0;

  for (var i = 0; i < items.length; i++) {
    var item = items[i] || {};
    var name = clean(item.name || item.productName || "", 160);
    var cost = Number(item.costPerTreatment);
    var sourceUrl = clean(item.sourceUrl || item.priceSourceUrl || "", 1000);
    var observedAt = parseDate(item.observedAt || item.priceObservedAt);
    var currency = (item.currency || "PHP").toString().toUpperCase();
    var verified = item.priceVerified === true || item.verified === true;
    var productMatch = item.productMatch === true;

    if (!name || !(cost > 0) || !verified || !productMatch || currency !== "PHP" || !validHttpsUrl(sourceUrl) || !observedAt) {
      skipped++;
      continue;
    }

    var rec = findByName(app, "medication_catalog", name);
    if (rec && rec.getBool("isManual")) { skipped++; continue; }
    var isNew = !rec;
    if (isNew) rec = new Record(col);

    rec.set("name", name);
    rec.set("genericName", clean(item.genericName || "", 160));
    rec.set("brandName", clean(item.brandName || "", 160));
    rec.set("indication", clean(item.indication || "general", 100));
    rec.set("dosageMgPerKg", Number(item.dosageMgPerKg) || 0);
    rec.set("costPerTreatment", cost);
    rec.set("currency", "PHP");
    rec.set("priceSource", clean(item.priceSource || item.source || "Verified veterinary price source", 200));
    rec.set("priceSourceUrl", sourceUrl);
    rec.set("priceType", clean(item.priceType || "retail", 100));
    rec.set("locationKey", clean(item.locationKey || "", 300));
    rec.set("locationLabel", clean(item.locationLabel || "", 300));
    rec.set("priceObservedAt", pbDate(observedAt));
    rec.set("priceRetrievedAt", pbDate(retrievedAt));
    rec.set("staleAfter", pbDate(addDays(observedAt, 45)));
    rec.set("productMatchKey", clean(item.productMatchKey || lower(name), 200));
    rec.set("concentration", clean(item.concentration || "", 120));
    rec.set("formulation", clean(item.formulation || "", 120));
    rec.set("packageSize", clean(item.packageSize || "", 120));
    rec.set("packagePrice", Number(item.packagePrice) || 0);
    rec.set("withdrawalPeriod", clean(item.withdrawalPeriod || "", 300));
    rec.set("prescriptionRequired", item.prescriptionRequired !== false);
    rec.set("priceVerified", true);
    rec.set("productMatch", true);
    rec.set("isManual", false);

    app.save(rec);
    if (isNew) added++; else updated++;
  }

  return { added: added, updated: updated, skipped: skipped, sourceConfigured: true };
}

module.exports = {
  refreshFeedPrices,
  refreshMedicationPrices,
};
