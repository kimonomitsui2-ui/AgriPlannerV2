/// <reference path="../../pb_data/types.d.ts" />

var USER_PRESENCE_ONLY_FIELDS = {
  lastSeenAt: true,
  lastLoginAt: true,
  activeSessionId: true,
  inactiveSince: true,
  inactiveReason: true,
  passwordChangeRequired: true,
  accountStatus: true,
  bannedAt: true,
  bannedBy: true,
  bannedReason: true,
  tokenKey: true,
  created: true,
  updated: true,
};

var SAFE_DIFF_FIELDS = {
  "users.role": true,
  "users.accountStatus": true,
  "users.verified": true,
  "users.passwordChangeRequired": true,
  "users.inactiveReason": true,
  "pigs.status": true,
};

var SECRET_FIELD_NAMES = {
  password: true,
  passwordconfirm: true,
  currentpassword: true,
  newpassword: true,
  oldpassword: true,
  token: true,
  tokenkey: true,
  accesstoken: true,
  refreshtoken: true,
  sessionid: true,
  activesessionid: true,
  secret: true,
  apikey: true,
  authorization: true,
};

function stable(value) {
  if (value === undefined) return "";
  try {
    return JSON.stringify(value);
  } catch (_) {
    return String(value);
  }
}

function safeString(value, max) {
  return String(value || "")
    .replace(/[\u0000-\u001f\u007f]/g, " ")
    .slice(0, max || 200);
}

function isUserPresenceOnlyField(name) { return !!USER_PRESENCE_ONLY_FIELDS[name]; }

function safeDiffValue(value) {
  if (value === null || value === undefined) return null;
  if (typeof value === "boolean") return value;
  if (typeof value === "number") return isFinite(value) ? value : null;
  if (typeof value === "string") return safeString(value, 240);
  return safeString(stable(value), 240);
}

function fieldsData(record) {
  if (!record) return {};
  try {
    return record.fieldsData() || {};
  } catch (_) {
    return {};
  }
}

function originalFields(record) {
  if (!record) return {};
  try {
    return record.original().fieldsData() || {};
  } catch (_) {
    return {};
  }
}

function requestKeys(event) {
  var keys = [];
  try {
    var info = event.requestInfo() || {};
    var body = info.body || info.raw || {};
    if (typeof body === "string") {
      try { body = JSON.parse(body); } catch (_) { body = {}; }
    }
    if (body && typeof body === "object" && !Array.isArray(body)) {
      keys = Object.keys(body);
    }
  } catch (_) {
    // Request body is unavailable on some hooks; field data still suffices.
  }
  return keys;
}

function sanitizeFieldNames(fields) {
  var out = [];
  var seen = {};
  for (var i = 0; i < (fields || []).length; i++) {
    var name = String(fields[i] || "").trim();
    if (!name || name.length > 80) continue;
    if (!/^[A-Za-z0-9_.:-]+$/.test(name)) continue;
    var key = name.toLowerCase();
    if (key === "id" || key === "created" || key === "updated") continue;
    if (SECRET_FIELD_NAMES[key] && key !== "password") continue;
    if (seen[name]) continue;
    seen[name] = true;
    out.push(name);
  }
  return out.sort();
}

function changedFieldNames(record, extraKeys) {
  var names = [];
  var before = originalFields(record);
  var after = fieldsData(record);
  var key;
  for (key in before) names.push(key);
  for (key in after) names.push(key);
  for (var i = 0; i < (extraKeys || []).length; i++) names.push(extraKeys[i]);
  var changed = [];
  var seen = {};
  for (var j = 0; j < names.length; j++) {
    var name = names[j];
    if (seen[name]) continue;
    seen[name] = true;
    if (stable(before[name]) === stable(after[name]) && (extraKeys || []).indexOf(name) < 0) continue;
    changed.push(name);
  }
  return sanitizeFieldNames(changed);
}

function safeDiffs(resource, record, original, changedFields) {
  var before = original || originalFields(record);
  var after = fieldsData(record);
  var diffs = [];
  for (var i = 0; i < (changedFields || []).length; i++) {
    var field = changedFields[i];
    if (!SAFE_DIFF_FIELDS[resource + "." + field]) continue;
    var oldValue = before[field];
    var newValue = after[field];
    if (stable(oldValue) === stable(newValue)) continue;
    diffs.push({
      field: field,
      before: safeDiffValue(oldValue),
      after: safeDiffValue(newValue),
    });
  }
  return diffs;
}

function actorFromEvent(event, override) {
  var actor = (override && override.actor) || (event ? event.auth : null);
  var actorId = "";
  var actorEmail = "";
  var actorRole = "";
  try {
    if (actor && actor.id) actorId = actor.id;
    if (actor && typeof actor.email === "function") actorEmail = actor.email();
    else if (actor && actor.email) actorEmail = actor.email;
    if (actor && typeof actor.getString === "function") actorRole = actor.getString("role");
  } catch (_) {
    // Keep safe empty attribution rather than exposing internals.
  }
  var actorType = (override && override.actorType) || (actor ? (actorRole === "admin" ? "admin" : "user") : "anonymous");
  if (event && typeof event.hasSuperuserAuth === "function" && event.hasSuperuserAuth()) actorType = "admin";
  return {
    actorId: (override && override.actorId) || actorId || "",
    actorEmail: (override && override.actorEmail) || actorEmail || "",
    actorRole: (override && override.actorRole) || actorRole || "",
    actorType: actorType,
  };
}

function resourceId(record, explicitId) {
  if (explicitId !== undefined && explicitId !== null) return safeString(explicitId, 120);
  if (!record) return "";
  return safeString(record.id || record.getString("id") || "", 120);
}

function safeFailureReason(error, explicit) {
  if (explicit) return safeString(explicit, 120);
  var name = error && error.name ? String(error.name) : "operation_failed";
  name = name.replace(/[^A-Za-z0-9_.-]/g, "");
  return name || "operation_failed";
}

function recordAudit(options) {
  var opts = options || {};
  var event = opts.event || null;
  var actor = actorFromEvent(event, opts);
  var rec = new Record($app.findCollectionByNameOrId("audit_logs"));
  rec.set("actorId", actor.actorId);
  rec.set("actorEmail", actor.actorEmail);
  rec.set("actorRole", actor.actorRole);
  rec.set("actorType", actor.actorType);
  rec.set("action", safeString(opts.action || "record.update", 100));
  rec.set("resource", safeString(opts.resource || "unknown", 100));
  rec.set("resourceId", resourceId(opts.record || null, opts.resourceId));
  rec.set("farmId", safeString(opts.farmId || "", 120));
  rec.set("changedFields", sanitizeFieldNames(opts.changedFields || []));
  rec.set("diffs", opts.diffs || []);
  rec.set("outcome", opts.outcome === "failure" ? "failure" : "success");
  rec.set("failureReason", opts.outcome === "failure" ? safeFailureReason(opts.error, opts.failureReason) : "");
  rec.set("requestId", safeString(opts.requestId || "", 120));
  $app.save(rec);
}

function auditRequestMutation(event, resource, verb, outcome, error, original, actionOverride, changedOverride) {
  var rec = event ? event.record : null;
  var before = original || originalFields(rec);
  var changed = changedOverride !== undefined ? changedOverride : changedFieldNames(rec, requestKeys(event));
  var suffix = outcome === "failure" ? "_failed" : "";
  var action = actionOverride || "record." + verb + suffix;
  var diffs = outcome === "failure" ? [] : safeDiffs(resource, rec, before, changed);
  recordAudit({
    event: event,
    action: action,
    resource: resource,
    record: rec,
    changedFields: changed,
    diffs: diffs,
    outcome: outcome,
    error: error,
    failureReason: outcome === "failure" ? safeFailureReason(error) : "",
  });
}

function safeErrorCode(error) { return safeFailureReason(error); }

module.exports = {
  stable: stable,
  safeString: safeString,
  safeDiffValue: safeDiffValue,
  fieldsData: fieldsData,
  originalFields: originalFields,
  requestKeys: requestKeys,
  sanitizeFieldNames: sanitizeFieldNames,
  changedFieldNames: changedFieldNames,
  isUserPresenceOnlyField: isUserPresenceOnlyField,
  safeDiffs: safeDiffs,
  recordAudit: recordAudit,
  auditRequestMutation: auditRequestMutation,
  safeErrorCode: safeErrorCode,
};
