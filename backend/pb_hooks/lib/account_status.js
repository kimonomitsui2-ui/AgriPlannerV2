/// <reference path="../../pb_data/types.d.ts" />

var ACCOUNT_ACTIVE = "active";
var ACCOUNT_INACTIVE = "inactive";
var ACCOUNT_BANNED = "banned";
var ACCOUNT_STATUSES = [ACCOUNT_ACTIVE, ACCOUNT_INACTIVE, ACCOUNT_BANNED];

function nowISO() { return new Date().toISOString(); }
function safeString(value, max) { return String(value || "").replace(/[\u0000-\u001f\u007f]/g, " ").trim().slice(0, max || 200); }
function emailOf(rec) { try { return rec ? rec.email() : ""; } catch (_) { return ""; } }
function roleOf(rec) { return rec ? rec.getString("role") || "user" : ""; }
function actorTypeFor(rec) { return rec && rec.getString("role") === "admin" ? "admin" : "user"; }
function verifyPassword(rec, password) { try { return !!rec.validatePassword(String(password || "")); } catch (_) { return false; } }
function presenceTtlSeconds() {
  try { var raw=parseInt($os.getenv("AGRI_PRESENCE_TTL_SECONDS") || "120",10); return raw>0?raw:120; } catch (_) { return 120; }
}
function auditFailure(event, action, resource, rec, reason) {
  try {
    require(__hooks + "/lib/audit.js").recordAudit({ event:event||null, action:action, resource:resource, record:rec, resourceId:rec?rec.id:"", outcome:"failure", failureReason:reason });
  } catch (_) { /* never expose internals */ }
}
function nowUnix() { return Math.floor(Date.now() / 1000); }
function currentStatus(record) {
  var status = record ? record.getString("accountStatus") : "";
  return ACCOUNT_STATUSES.indexOf(status) >= 0 ? status : ACCOUNT_ACTIVE;
}
function inactiveAfterDays() {
  var raw = 0;
  try { raw = parseInt($os.getenv("AGRI_INACTIVE_AFTER_DAYS") || "365", 10); } catch (_) { raw = 365; }
  return raw > 0 ? raw : 365;
}
function lastLoginUnix(record) {
  var stamp = record.getDateTime("lastLoginAt");
  if (stamp && !stamp.isZero() && stamp.unix() > 0) return stamp.unix();
  var created = record.getDateTime("created");
  return created && !created.isZero() ? created.unix() : 0;
}
function noLoginExpired(record) {
  if (!record || currentStatus(record) !== ACCOUNT_ACTIVE) return false;
  var last = lastLoginUnix(record);
  if (last <= 0) return false;
  return last + inactiveAfterDays() * 86400 < nowUnix();
}
function clearSessionAndRevoke(record) {
  record.set("activeSessionId", "");
  record.set("lastSeenAt", null);
  try { record.refreshTokenKey(); } catch (_) { throw new Error("Could not revoke session."); }
}
function markNoLoginInactive(record, event) {
  if (!noLoginExpired(record)) return false;
  var before = currentStatus(record);
  var audit = require(__hooks + "/lib/audit.js");
  record.set("accountStatus", ACCOUNT_INACTIVE);
  record.set("inactiveSince", nowISO());
  record.set("inactiveReason", "no_login_1y");
  record.set("passwordChangeRequired", true);
  clearSessionAndRevoke(record);
  $app.save(record);
  audit.recordAudit({
    event: event || null,
    actorType: "system",
    action: "system.user_auto_inactive",
    resource: "users",
    record: record,
    resourceId: record.id,
    changedFields: ["accountStatus", "inactiveSince", "inactiveReason", "passwordChangeRequired", "activeSessionId", "lastSeenAt", "tokenKey"],
    diffs: [{ field: "accountStatus", before: before, after: ACCOUNT_INACTIVE }],
  });
  return true;
}
function setAccountStatus(record, status, event, reason) {
  if (ACCOUNT_STATUSES.indexOf(status) < 0) throw new BadRequestError("Unknown account status.");
  var audit = require(__hooks + "/lib/audit.js");
  var before = currentStatus(record);
  var now = nowISO();
  var actorId = event && event.auth ? event.auth.id : "";
  var banReason = String(reason || "").replace(/[\u0000-\u001f\u007f]/g, " ").trim().slice(0, 300);

  if (status === ACCOUNT_ACTIVE) {
    record.set("accountStatus", ACCOUNT_ACTIVE);
    record.set("inactiveSince", "");
    record.set("inactiveReason", "");
    record.set("bannedAt", "");
    record.set("bannedBy", "");
    record.set("bannedReason", "");
    record.set("activeSessionId", "");
    record.set("lastSeenAt", null);
    // preserve passwordChangeRequired when reactivating inactive; inactive
    // login itself requires a password change. Admin cannot clear it here.
    if (before !== ACCOUNT_INACTIVE && !record.getBool("passwordChangeRequired")) {
      record.set("passwordChangeRequired", false);
    }
  } else if (status === ACCOUNT_INACTIVE) {
    record.set("accountStatus", ACCOUNT_INACTIVE);
    record.set("inactiveSince", now);
    record.set("inactiveReason", "admin");
    record.set("passwordChangeRequired", true);
    clearSessionAndRevoke(record);
  } else {
    record.set("accountStatus", ACCOUNT_BANNED);
    record.set("bannedAt", now);
    record.set("bannedBy", actorId);
    record.set("bannedReason", banReason);
    clearSessionAndRevoke(record);
  }
  $app.save(record);

  var changedFields = audit.changedFieldNames(record, []);
  if (changedFields.length === 0) changedFields = ["accountStatus"];
  var diffs = [{ field: "accountStatus", before: before, after: status }];
  audit.recordAudit({
    event: event,
    action: status === ACCOUNT_BANNED ? "admin.user_ban" : status === ACCOUNT_INACTIVE ? "admin.user_inactivate" : before === ACCOUNT_BANNED ? "admin.user_unban" : "admin.user_activate",
    resource: "users",
    record: record,
    resourceId: record.id,
    changedFields: changedFields,
    diffs: diffs,
    outcome: "success",
  });
}
function activeAdminCount(exceptId, excludedStatusForId) {
  var users = $app.findAllRecords("users");
  var count = 0;
  for (var i = 0; i < users.length; i++) {
    var u = users[i];
    if (u.getString("role") !== "admin") continue;
    if (currentStatus(u) !== ACCOUNT_ACTIVE) continue;
    if (exceptId && u.id === exceptId && excludedStatusForId && excludedStatusForId !== ACCOUNT_ACTIVE) continue;
    count++;
  }
  return count;
}

module.exports = {
  safeString: safeString,
  emailOf: emailOf,
  roleOf: roleOf,
  actorTypeFor: actorTypeFor,
  verifyPassword: verifyPassword,
  presenceTtlSeconds: presenceTtlSeconds,
  auditFailure: auditFailure,
  ACCOUNT_ACTIVE: ACCOUNT_ACTIVE,
  ACCOUNT_INACTIVE: ACCOUNT_INACTIVE,
  ACCOUNT_BANNED: ACCOUNT_BANNED,
  ACCOUNT_STATUSES: ACCOUNT_STATUSES,
  currentStatus: currentStatus,
  inactiveAfterDays: inactiveAfterDays,
  lastLoginUnix: lastLoginUnix,
  noLoginExpired: noLoginExpired,
  markNoLoginInactive: markNoLoginInactive,
  setAccountStatus: setAccountStatus,
  clearSessionAndRevoke: clearSessionAndRevoke,
  activeAdminCount: activeAdminCount,
  nowISO: nowISO,
  nowUnix: nowUnix,
};
