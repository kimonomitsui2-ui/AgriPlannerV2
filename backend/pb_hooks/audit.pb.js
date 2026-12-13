/// <reference path="../pb_data/types.d.ts" />

// Generic audit: explicit top-level registrations (PocketBase JSVM does not capture hooks registered inside helper functions).
onRecordCreateRequest((e)=>{var audit=require(__hooks+"/lib/audit.js");var submitted=audit.requestKeys(e);try{e.next();audit.auditRequestMutation(e,"farms","create","success",null,{},null,audit.sanitizeFieldNames(submitted.concat(audit.fieldsData(e.record)?Object.keys(audit.fieldsData(e.record)):[])));}catch(err){try{audit.auditRequestMutation(e,"farms","create","failure",err,{},null,audit.sanitizeFieldNames(submitted));}catch(_){}throw err;}},"farms");
onRecordUpdateRequest((e)=>{var audit=require(__hooks+"/lib/audit.js");var original=audit.originalFields(e.record);try{e.next();audit.auditRequestMutation(e,"farms","update","success",null,original);}catch(err){try{audit.auditRequestMutation(e,"farms","update","failure",err,original);}catch(_){}throw err;}},"farms");
onRecordDeleteRequest((e)=>{var audit=require(__hooks+"/lib/audit.js");var original=audit.originalFields(e.record);try{e.next();audit.auditRequestMutation(e,"farms","delete","success",null,original,null,Object.keys(original));}catch(err){try{audit.auditRequestMutation(e,"farms","delete","failure",err,original,null,Object.keys(original));}catch(_){}throw err;}},"farms");
onRecordCreateRequest((e)=>{var audit=require(__hooks+"/lib/audit.js");var submitted=audit.requestKeys(e);try{e.next();audit.auditRequestMutation(e,"pigs","create","success",null,{},null,audit.sanitizeFieldNames(submitted.concat(audit.fieldsData(e.record)?Object.keys(audit.fieldsData(e.record)):[])));}catch(err){try{audit.auditRequestMutation(e,"pigs","create","failure",err,{},null,audit.sanitizeFieldNames(submitted));}catch(_){}throw err;}},"pigs");
onRecordUpdateRequest((e)=>{var audit=require(__hooks+"/lib/audit.js");var original=audit.originalFields(e.record);try{e.next();audit.auditRequestMutation(e,"pigs","update","success",null,original);}catch(err){try{audit.auditRequestMutation(e,"pigs","update","failure",err,original);}catch(_){}throw err;}},"pigs");
onRecordDeleteRequest((e)=>{var audit=require(__hooks+"/lib/audit.js");var original=audit.originalFields(e.record);try{e.next();audit.auditRequestMutation(e,"pigs","delete","success",null,original,null,Object.keys(original));}catch(err){try{audit.auditRequestMutation(e,"pigs","delete","failure",err,original,null,Object.keys(original));}catch(_){}throw err;}},"pigs");
onRecordCreateRequest((e)=>{var audit=require(__hooks+"/lib/audit.js");var submitted=audit.requestKeys(e);try{e.next();audit.auditRequestMutation(e,"pig_health_events","create","success",null,{},null,audit.sanitizeFieldNames(submitted.concat(audit.fieldsData(e.record)?Object.keys(audit.fieldsData(e.record)):[])));}catch(err){try{audit.auditRequestMutation(e,"pig_health_events","create","failure",err,{},null,audit.sanitizeFieldNames(submitted));}catch(_){}throw err;}},"pig_health_events");
onRecordUpdateRequest((e)=>{var audit=require(__hooks+"/lib/audit.js");var original=audit.originalFields(e.record);try{e.next();audit.auditRequestMutation(e,"pig_health_events","update","success",null,original);}catch(err){try{audit.auditRequestMutation(e,"pig_health_events","update","failure",err,original);}catch(_){}throw err;}},"pig_health_events");
onRecordDeleteRequest((e)=>{var audit=require(__hooks+"/lib/audit.js");var original=audit.originalFields(e.record);try{e.next();audit.auditRequestMutation(e,"pig_health_events","delete","success",null,original,null,Object.keys(original));}catch(err){try{audit.auditRequestMutation(e,"pig_health_events","delete","failure",err,original,null,Object.keys(original));}catch(_){}throw err;}},"pig_health_events");
onRecordCreateRequest((e)=>{var audit=require(__hooks+"/lib/audit.js");var submitted=audit.requestKeys(e);try{e.next();audit.auditRequestMutation(e,"growth_records","create","success",null,{},null,audit.sanitizeFieldNames(submitted.concat(audit.fieldsData(e.record)?Object.keys(audit.fieldsData(e.record)):[])));}catch(err){try{audit.auditRequestMutation(e,"growth_records","create","failure",err,{},null,audit.sanitizeFieldNames(submitted));}catch(_){}throw err;}},"growth_records");
onRecordUpdateRequest((e)=>{var audit=require(__hooks+"/lib/audit.js");var original=audit.originalFields(e.record);try{e.next();audit.auditRequestMutation(e,"growth_records","update","success",null,original);}catch(err){try{audit.auditRequestMutation(e,"growth_records","update","failure",err,original);}catch(_){}throw err;}},"growth_records");
onRecordDeleteRequest((e)=>{var audit=require(__hooks+"/lib/audit.js");var original=audit.originalFields(e.record);try{e.next();audit.auditRequestMutation(e,"growth_records","delete","success",null,original,null,Object.keys(original));}catch(err){try{audit.auditRequestMutation(e,"growth_records","delete","failure",err,original,null,Object.keys(original));}catch(_){}throw err;}},"growth_records");
onRecordCreateRequest((e)=>{var audit=require(__hooks+"/lib/audit.js");var submitted=audit.requestKeys(e);try{e.next();audit.auditRequestMutation(e,"expenses","create","success",null,{},null,audit.sanitizeFieldNames(submitted.concat(audit.fieldsData(e.record)?Object.keys(audit.fieldsData(e.record)):[])));}catch(err){try{audit.auditRequestMutation(e,"expenses","create","failure",err,{},null,audit.sanitizeFieldNames(submitted));}catch(_){}throw err;}},"expenses");
onRecordUpdateRequest((e)=>{var audit=require(__hooks+"/lib/audit.js");var original=audit.originalFields(e.record);try{e.next();audit.auditRequestMutation(e,"expenses","update","success",null,original);}catch(err){try{audit.auditRequestMutation(e,"expenses","update","failure",err,original);}catch(_){}throw err;}},"expenses");
onRecordDeleteRequest((e)=>{var audit=require(__hooks+"/lib/audit.js");var original=audit.originalFields(e.record);try{e.next();audit.auditRequestMutation(e,"expenses","delete","success",null,original,null,Object.keys(original));}catch(err){try{audit.auditRequestMutation(e,"expenses","delete","failure",err,original,null,Object.keys(original));}catch(_){}throw err;}},"expenses");
onRecordCreateRequest((e)=>{var audit=require(__hooks+"/lib/audit.js");var submitted=audit.requestKeys(e);try{e.next();audit.auditRequestMutation(e,"budgets","create","success",null,{},null,audit.sanitizeFieldNames(submitted.concat(audit.fieldsData(e.record)?Object.keys(audit.fieldsData(e.record)):[])));}catch(err){try{audit.auditRequestMutation(e,"budgets","create","failure",err,{},null,audit.sanitizeFieldNames(submitted));}catch(_){}throw err;}},"budgets");
onRecordUpdateRequest((e)=>{var audit=require(__hooks+"/lib/audit.js");var original=audit.originalFields(e.record);try{e.next();audit.auditRequestMutation(e,"budgets","update","success",null,original);}catch(err){try{audit.auditRequestMutation(e,"budgets","update","failure",err,original);}catch(_){}throw err;}},"budgets");
onRecordDeleteRequest((e)=>{var audit=require(__hooks+"/lib/audit.js");var original=audit.originalFields(e.record);try{e.next();audit.auditRequestMutation(e,"budgets","delete","success",null,original,null,Object.keys(original));}catch(err){try{audit.auditRequestMutation(e,"budgets","delete","failure",err,original,null,Object.keys(original));}catch(_){}throw err;}},"budgets");
onRecordCreateRequest((e)=>{var audit=require(__hooks+"/lib/audit.js");var submitted=audit.requestKeys(e);try{e.next();audit.auditRequestMutation(e,"feed_types","create","success",null,{},null,audit.sanitizeFieldNames(submitted.concat(audit.fieldsData(e.record)?Object.keys(audit.fieldsData(e.record)):[])));}catch(err){try{audit.auditRequestMutation(e,"feed_types","create","failure",err,{},null,audit.sanitizeFieldNames(submitted));}catch(_){}throw err;}},"feed_types");
onRecordUpdateRequest((e)=>{var audit=require(__hooks+"/lib/audit.js");var original=audit.originalFields(e.record);try{e.next();audit.auditRequestMutation(e,"feed_types","update","success",null,original);}catch(err){try{audit.auditRequestMutation(e,"feed_types","update","failure",err,original);}catch(_){}throw err;}},"feed_types");
onRecordDeleteRequest((e)=>{var audit=require(__hooks+"/lib/audit.js");var original=audit.originalFields(e.record);try{e.next();audit.auditRequestMutation(e,"feed_types","delete","success",null,original,null,Object.keys(original));}catch(err){try{audit.auditRequestMutation(e,"feed_types","delete","failure",err,original,null,Object.keys(original));}catch(_){}throw err;}},"feed_types");
onRecordCreateRequest((e)=>{var audit=require(__hooks+"/lib/audit.js");var submitted=audit.requestKeys(e);try{e.next();audit.auditRequestMutation(e,"breeding_events","create","success",null,{},null,audit.sanitizeFieldNames(submitted.concat(audit.fieldsData(e.record)?Object.keys(audit.fieldsData(e.record)):[])));}catch(err){try{audit.auditRequestMutation(e,"breeding_events","create","failure",err,{},null,audit.sanitizeFieldNames(submitted));}catch(_){}throw err;}},"breeding_events");
onRecordUpdateRequest((e)=>{var audit=require(__hooks+"/lib/audit.js");var original=audit.originalFields(e.record);try{e.next();audit.auditRequestMutation(e,"breeding_events","update","success",null,original);}catch(err){try{audit.auditRequestMutation(e,"breeding_events","update","failure",err,original);}catch(_){}throw err;}},"breeding_events");
onRecordDeleteRequest((e)=>{var audit=require(__hooks+"/lib/audit.js");var original=audit.originalFields(e.record);try{e.next();audit.auditRequestMutation(e,"breeding_events","delete","success",null,original,null,Object.keys(original));}catch(err){try{audit.auditRequestMutation(e,"breeding_events","delete","failure",err,original,null,Object.keys(original));}catch(_){}throw err;}},"breeding_events");
onRecordCreateRequest((e)=>{var audit=require(__hooks+"/lib/audit.js");var submitted=audit.requestKeys(e);try{e.next();audit.auditRequestMutation(e,"sales","create","success",null,{},null,audit.sanitizeFieldNames(submitted.concat(audit.fieldsData(e.record)?Object.keys(audit.fieldsData(e.record)):[])));}catch(err){try{audit.auditRequestMutation(e,"sales","create","failure",err,{},null,audit.sanitizeFieldNames(submitted));}catch(_){}throw err;}},"sales");
onRecordUpdateRequest((e)=>{var audit=require(__hooks+"/lib/audit.js");var original=audit.originalFields(e.record);try{e.next();audit.auditRequestMutation(e,"sales","update","success",null,original);}catch(err){try{audit.auditRequestMutation(e,"sales","update","failure",err,original);}catch(_){}throw err;}},"sales");
onRecordDeleteRequest((e)=>{var audit=require(__hooks+"/lib/audit.js");var original=audit.originalFields(e.record);try{e.next();audit.auditRequestMutation(e,"sales","delete","success",null,original,null,Object.keys(original));}catch(err){try{audit.auditRequestMutation(e,"sales","delete","failure",err,original,null,Object.keys(original));}catch(_){}throw err;}},"sales");
onRecordCreateRequest((e)=>{var audit=require(__hooks+"/lib/audit.js");var submitted=audit.requestKeys(e);try{e.next();audit.auditRequestMutation(e,"stock_movements","create","success",null,{},null,audit.sanitizeFieldNames(submitted.concat(audit.fieldsData(e.record)?Object.keys(audit.fieldsData(e.record)):[])));}catch(err){try{audit.auditRequestMutation(e,"stock_movements","create","failure",err,{},null,audit.sanitizeFieldNames(submitted));}catch(_){}throw err;}},"stock_movements");
onRecordUpdateRequest((e)=>{var audit=require(__hooks+"/lib/audit.js");var original=audit.originalFields(e.record);try{e.next();audit.auditRequestMutation(e,"stock_movements","update","success",null,original);}catch(err){try{audit.auditRequestMutation(e,"stock_movements","update","failure",err,original);}catch(_){}throw err;}},"stock_movements");
onRecordDeleteRequest((e)=>{var audit=require(__hooks+"/lib/audit.js");var original=audit.originalFields(e.record);try{e.next();audit.auditRequestMutation(e,"stock_movements","delete","success",null,original,null,Object.keys(original));}catch(err){try{audit.auditRequestMutation(e,"stock_movements","delete","failure",err,original,null,Object.keys(original));}catch(_){}throw err;}},"stock_movements");
onRecordCreateRequest((e)=>{var audit=require(__hooks+"/lib/audit.js");var submitted=audit.requestKeys(e);try{e.next();audit.auditRequestMutation(e,"feed_catalog","create","success",null,{},null,audit.sanitizeFieldNames(submitted.concat(audit.fieldsData(e.record)?Object.keys(audit.fieldsData(e.record)):[])));}catch(err){try{audit.auditRequestMutation(e,"feed_catalog","create","failure",err,{},null,audit.sanitizeFieldNames(submitted));}catch(_){}throw err;}},"feed_catalog");
onRecordUpdateRequest((e)=>{var audit=require(__hooks+"/lib/audit.js");var original=audit.originalFields(e.record);try{e.next();audit.auditRequestMutation(e,"feed_catalog","update","success",null,original);}catch(err){try{audit.auditRequestMutation(e,"feed_catalog","update","failure",err,original);}catch(_){}throw err;}},"feed_catalog");
onRecordDeleteRequest((e)=>{var audit=require(__hooks+"/lib/audit.js");var original=audit.originalFields(e.record);try{e.next();audit.auditRequestMutation(e,"feed_catalog","delete","success",null,original,null,Object.keys(original));}catch(err){try{audit.auditRequestMutation(e,"feed_catalog","delete","failure",err,original,null,Object.keys(original));}catch(_){}throw err;}},"feed_catalog");
onRecordCreateRequest((e)=>{var audit=require(__hooks+"/lib/audit.js");var submitted=audit.requestKeys(e);try{e.next();audit.auditRequestMutation(e,"medication_catalog","create","success",null,{},null,audit.sanitizeFieldNames(submitted.concat(audit.fieldsData(e.record)?Object.keys(audit.fieldsData(e.record)):[])));}catch(err){try{audit.auditRequestMutation(e,"medication_catalog","create","failure",err,{},null,audit.sanitizeFieldNames(submitted));}catch(_){}throw err;}},"medication_catalog");
onRecordUpdateRequest((e)=>{var audit=require(__hooks+"/lib/audit.js");var original=audit.originalFields(e.record);try{e.next();audit.auditRequestMutation(e,"medication_catalog","update","success",null,original);}catch(err){try{audit.auditRequestMutation(e,"medication_catalog","update","failure",err,original);}catch(_){}throw err;}},"medication_catalog");
onRecordDeleteRequest((e)=>{var audit=require(__hooks+"/lib/audit.js");var original=audit.originalFields(e.record);try{e.next();audit.auditRequestMutation(e,"medication_catalog","delete","success",null,original,null,Object.keys(original));}catch(err){try{audit.auditRequestMutation(e,"medication_catalog","delete","failure",err,original,null,Object.keys(original));}catch(_){}throw err;}},"medication_catalog");
onRecordCreateRequest((e)=>{var audit=require(__hooks+"/lib/audit.js");var submitted=audit.requestKeys(e);try{e.next();audit.auditRequestMutation(e,"market_prices","create","success",null,{},null,audit.sanitizeFieldNames(submitted.concat(audit.fieldsData(e.record)?Object.keys(audit.fieldsData(e.record)):[])));}catch(err){try{audit.auditRequestMutation(e,"market_prices","create","failure",err,{},null,audit.sanitizeFieldNames(submitted));}catch(_){}throw err;}},"market_prices");
onRecordUpdateRequest((e)=>{var audit=require(__hooks+"/lib/audit.js");var original=audit.originalFields(e.record);try{e.next();audit.auditRequestMutation(e,"market_prices","update","success",null,original);}catch(err){try{audit.auditRequestMutation(e,"market_prices","update","failure",err,original);}catch(_){}throw err;}},"market_prices");
onRecordDeleteRequest((e)=>{var audit=require(__hooks+"/lib/audit.js");var original=audit.originalFields(e.record);try{e.next();audit.auditRequestMutation(e,"market_prices","delete","success",null,original,null,Object.keys(original));}catch(err){try{audit.auditRequestMutation(e,"market_prices","delete","failure",err,original,null,Object.keys(original));}catch(_){}throw err;}},"market_prices");
onRecordCreateRequest((e)=>{var audit=require(__hooks+"/lib/audit.js");var submitted=audit.requestKeys(e);try{e.next();audit.auditRequestMutation(e,"news_items","create","success",null,{},null,audit.sanitizeFieldNames(submitted.concat(audit.fieldsData(e.record)?Object.keys(audit.fieldsData(e.record)):[])));}catch(err){try{audit.auditRequestMutation(e,"news_items","create","failure",err,{},null,audit.sanitizeFieldNames(submitted));}catch(_){}throw err;}},"news_items");
onRecordUpdateRequest((e)=>{var audit=require(__hooks+"/lib/audit.js");var original=audit.originalFields(e.record);try{e.next();audit.auditRequestMutation(e,"news_items","update","success",null,original);}catch(err){try{audit.auditRequestMutation(e,"news_items","update","failure",err,original);}catch(_){}throw err;}},"news_items");
onRecordDeleteRequest((e)=>{var audit=require(__hooks+"/lib/audit.js");var original=audit.originalFields(e.record);try{e.next();audit.auditRequestMutation(e,"news_items","delete","success",null,original,null,Object.keys(original));}catch(err){try{audit.auditRequestMutation(e,"news_items","delete","failure",err,original,null,Object.keys(original));}catch(_){}throw err;}},"news_items");
onRecordCreateRequest((e)=>{var audit=require(__hooks+"/lib/audit.js");var submitted=audit.requestKeys(e);try{e.next();audit.auditRequestMutation(e,"news_fetch_state","create","success",null,{},null,audit.sanitizeFieldNames(submitted.concat(audit.fieldsData(e.record)?Object.keys(audit.fieldsData(e.record)):[])));}catch(err){try{audit.auditRequestMutation(e,"news_fetch_state","create","failure",err,{},null,audit.sanitizeFieldNames(submitted));}catch(_){}throw err;}},"news_fetch_state");
onRecordUpdateRequest((e)=>{var audit=require(__hooks+"/lib/audit.js");var original=audit.originalFields(e.record);try{e.next();audit.auditRequestMutation(e,"news_fetch_state","update","success",null,original);}catch(err){try{audit.auditRequestMutation(e,"news_fetch_state","update","failure",err,original);}catch(_){}throw err;}},"news_fetch_state");
onRecordDeleteRequest((e)=>{var audit=require(__hooks+"/lib/audit.js");var original=audit.originalFields(e.record);try{e.next();audit.auditRequestMutation(e,"news_fetch_state","delete","success",null,original,null,Object.keys(original));}catch(err){try{audit.auditRequestMutation(e,"news_fetch_state","delete","failure",err,original,null,Object.keys(original));}catch(_){}throw err;}},"news_fetch_state");

// News/feed automated refresh churn uses `system`-level explicit events only
// when emitted; the request hooks above still audit verified human edits.
// `audit_logs` itself is intentionally excluded to prevent recursion.

// ------------------------------- users --------------------------------------

// (Per-handler JSVM contexts: helpers live in lib/, required inside handlers.)

onRecordCreateRequest(
  (e) => {
    var audit = require(__hooks + "/lib/audit.js");
    var submitted = audit.requestKeys(e);
    try {
      e.next();
      var rec = e.record;
      audit.recordAudit({
        event: e,
        actor: rec,
        actorId: rec ? rec.id : "",
        actorEmail: rec && typeof rec.email === "function" ? rec.email() : "",
        actorRole: rec ? rec.getString("role") : "user",
        actorType: e.auth ? (e.auth.getString("role") === "admin" ? "admin" : "user") : "user",
        action: e.auth && e.auth.getString("role") === "admin" ? "admin.user_create" : "auth.register",
        resource: "users",
        record: rec,
        resourceId: rec ? rec.id : "",
        changedFields: audit.sanitizeFieldNames(submitted.concat(Object.keys(audit.fieldsData(rec)))),
        diffs: [],
      });
    } catch (err) {
      try {
        audit.recordAudit({
          event: e,
          action: "auth.register_failed",
          resource: "users",
          record: e.record,
          changedFields: audit.sanitizeFieldNames(submitted),
          outcome: "failure",
          error: err,
        });
      } catch (_) {}
      throw err;
    }
  },
  "users"
);

onRecordUpdateRequest(
  (e) => {
    var audit = require(__hooks + "/lib/audit.js");
    var original = audit.originalFields(e.record);
    var submitted = audit.requestKeys(e);
    try {
      e.next();
      var changed = audit.changedFieldNames(e.record, submitted);
      var filtered = [];
      for (var i = 0; i < changed.length; i++) {
        if (!audit.isUserPresenceOnlyField(changed[i])) filtered.push(changed[i]);
      }
      if (filtered.length === 0) return;
      var diffs = audit.safeDiffs("users", e.record, original, filtered);
      audit.recordAudit({
        event: e,
        action: "users.record.update",
        resource: "users",
        record: e.record,
        changedFields: filtered,
        diffs: diffs,
      });
    } catch (err) {
      try {
        audit.recordAudit({
          event: e,
          action: "users.record.update_failed",
          resource: "users",
          record: e.record,
          changedFields: audit.sanitizeFieldNames(submitted),
          outcome: "failure",
          error: err,
        });
      } catch (_) {}
      throw err;
    }
  },
  "users"
);

onRecordDeleteRequest(
  (e) => {
    var audit = require(__hooks + "/lib/audit.js");
    var original = audit.originalFields(e.record);
    try {
      e.next();
      audit.recordAudit({
        event: e,
        action: "users.record.delete",
        resource: "users",
        record: e.record,
        changedFields: Object.keys(original),
        diffs: [],
      });
    } catch (err) {
      try {
        audit.recordAudit({
          event: e,
          action: "users.record.delete_failed",
          resource: "users",
          record: e.record,
          outcome: "failure",
          error: err,
        });
      } catch (_) {}
      throw err;
    }
  },
  "users"
);

// ----------------------- append-only API protection --------------------------

onRecordCreateRequest((_e) => { throw new ForbiddenError("Audit logs are server-written only."); }, "audit_logs");
onRecordUpdateRequest((_e) => { throw new ForbiddenError("Audit logs cannot be edited."); }, "audit_logs");
onRecordDeleteRequest((_e) => { throw new ForbiddenError("Audit logs cannot be deleted."); }, "audit_logs");

// ------------------------------- query/export --------------------------------

function auditPayload(rec) {
  var diffs = rec.getRaw("diffs") || rec.get("diffs") || [];
  if (typeof diffs === "string") {
    try { diffs = JSON.parse(diffs); } catch (_) { diffs = []; }
  }
  if (!Array.isArray(diffs)) diffs = [];
  return {
    id: rec.id,
    created: rec.getString("created"),
    actorId: rec.getString("actorId"),
    actorEmail: rec.getString("actorEmail"),
    actorRole: rec.getString("actorRole"),
    actorType: rec.getString("actorType"),
    action: rec.getString("action"),
    resource: rec.getString("resource"),
    resourceId: rec.getString("resourceId"),
    farmId: rec.getString("farmId"),
    changedFields: rec.getStringSlice("changedFields"),
    diffs: diffs,
    outcome: rec.getString("outcome"),
    failureReason: rec.getString("failureReason"),
    requestId: rec.getString("requestId"),
  };
}

function queryString(e, key) {
  try { return String((e.requestInfo().query || {})[key] || ""); } catch (_) { return ""; }
}

function requireAdmin(e) {
  var roles = require(__hooks + "/lib/users_role.js");
  return roles.isAdmin(e);
}

function filteredAuditLogs(e) {
  var action = queryString(e, "action");
  var resource = queryString(e, "resource");
  var actor = queryString(e, "actor");
  var outcome = queryString(e, "outcome");
  var since = queryString(e, "since");
  var until = queryString(e, "until");
  var search = queryString(e, "search").toLowerCase();
  var sinceUnix = since ? Math.floor(new Date(since).getTime() / 1000) : 0;
  var untilUnix = until ? Math.floor(new Date(until).getTime() / 1000) : 0;
  var all = $app.findAllRecords("audit_logs");
  var logs = [];
  for (var i = 0; i < all.length; i++) {
    var p = auditPayload(all[i]);
    if (action && p.action !== action) continue;
    if (resource && p.resource !== resource) continue;
    if (outcome && p.outcome !== outcome) continue;
    if (actor && p.actorId !== actor && p.actorEmail !== actor) continue;
    var createdUnix = all[i].getDateTime("created").unix();
    if (sinceUnix > 0 && createdUnix < sinceUnix) continue;
    if (untilUnix > 0 && createdUnix > untilUnix) continue;
    if (search) {
      var haystack = [p.actorEmail, p.action, p.resource, p.resourceId, p.farmId, p.changedFields.join(" "), p.failureReason].join(" ").toLowerCase();
      if (haystack.indexOf(search) < 0) continue;
    }
    logs.push(p);
  }
  logs.sort((a, b) => (b.created || "").localeCompare(a.created || ""));
  return logs;
}

routerAdd(
  "GET",
  "/api/agri/audit-logs",
  (e) => {
    var query = require(__hooks + "/lib/audit_query.js");
    var roles = require(__hooks + "/lib/users_role.js");
    if (!roles.isAdmin(e)) return e.json(403, { success: false, message: "Admins only." });
    var pageRaw = parseInt(query.queryString(e, "page") || "1", 10);
    var perPageRaw = parseInt(query.queryString(e, "perPage") || "50", 10);
    var page = pageRaw > 0 ? pageRaw : 1;
    var perPage = perPageRaw > 0 ? Math.min(perPageRaw, 200) : 50;
    var logs = query.filteredAuditLogs(e);
    var start = (page - 1) * perPage;
    return e.json(200, {
      success: true,
      logs: logs.slice(start, start + perPage),
      total: logs.length,
      page: page,
      perPage: perPage,
      totalPages: Math.max(1, Math.ceil(logs.length / perPage)),
    });
  },
  $apis.requireAuth()
);

routerAdd(
  "GET",
  "/api/agri/audit-logs/export",
  (e) => {
    var query = require(__hooks + "/lib/audit_query.js");
    var roles = require(__hooks + "/lib/users_role.js");
    if (!roles.isAdmin(e)) return e.json(403, { success: false, message: "Admins only." });
    var audit = require(__hooks + "/lib/audit.js");
    audit.recordAudit({ event: e, action: "audit.export", resource: "audit_logs", changedFields: [] });
    return e.json(200, { success: true, exportedAt: new Date().toISOString(), logs: query.filteredAuditLogs(e) });
  },
  $apis.requireAuth()
);

// ------------------------------- retention -----------------------------------

function retentionDays() {
  var raw = parseInt($os.getenv("AUDIT_RETENTION_DAYS") || "90", 10);
  return raw > 0 ? raw : 90;
}

function archiveOnPurge() {
  return String($os.getenv("AUDIT_ARCHIVE_ON_PURGE") || "").toLowerCase() === "true";
}

function backupStamp() {
  var d = new Date();
  function two(n) { return String(n).padStart(2, "0"); }
  return d.getUTCFullYear() + two(d.getUTCMonth() + 1) + two(d.getUTCDate()) + "_" + two(d.getUTCHours()) + two(d.getUTCMinutes()) + two(d.getUTCSeconds());
}

function purgeExpiredAudit() {
  var audit = require(__hooks + "/lib/audit.js");
  var days = retentionDays();
  var cutoff = Math.floor(Date.now() / 1000) - days * 86400;
  var all = $app.findAllRecords("audit_logs");
  var expired = [];
  for (var i = 0; i < all.length; i++) {
    var created = all[i].getDateTime("created").unix();
    if (created > 0 && created < cutoff) expired.push(all[i]);
  }
  if (expired.length === 0) return;

  if (archiveOnPurge()) {
    var name = "audit_retention_" + backupStamp() + ".zip";
    // Full PocketBase backup includes safe audit events + app data; restrict
    // backup access. Do not purge unless archive creation succeeds.
    $app.createBackup(null, name);
    audit.recordAudit({ actorType: "system", action: "audit.archive", resource: "audit_logs", changedFields: ["archive"], diffs: [] });
  }

  for (var j = 0; j < expired.length; j++) $app.delete(expired[j]);
  audit.recordAudit({
    actorType: "system",
    action: "system.audit_retention_purge",
    resource: "audit_logs",
    changedFields: ["created"],
    diffs: [],
    // count is intentionally not included as a diff; event metadata only
  });
}

cronAdd("agriAuditRetention", "30 3 * * *", function () {
  require(__hooks + "/lib/audit_query.js").purgeExpiredAudit();
});

