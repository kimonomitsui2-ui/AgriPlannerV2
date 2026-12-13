/// <reference path="../pb_data/types.d.ts" />

var PRESENCE_TTL_SECONDS = 120;

function presenceTtlSeconds() {
  try {
    var raw = parseInt($os.getenv("AGRI_PRESENCE_TTL_SECONDS") || String(PRESENCE_TTL_SECONDS), 10);
    return raw > 0 ? raw : PRESENCE_TTL_SECONDS;
  } catch (_) { return PRESENCE_TTL_SECONDS; }
}
function roleOf(rec) { return rec ? rec.getString("role") || "user" : ""; }
function emailOf(rec) { try { return rec ? rec.email() : ""; } catch (_) { return ""; } }
function safeString(value, max) { return String(value || "").replace(/[\u0000-\u001f\u007f]/g, " ").trim().slice(0, max || 200); }
function auditFailure(event, action, resource, rec, reason) {
  try {
    require(__hooks + "/lib/audit.js").recordAudit({
      event: event,
      action: action,
      resource: resource,
      record: rec,
      resourceId: rec ? rec.id : "",
      outcome: "failure",
      failureReason: reason,
    });
  } catch (_) { /* audit failure must not leak internals */ }
}
function verifyPassword(rec, password) {
  try { return !!rec.validatePassword(String(password || "")); } catch (_) { return false; }
}
function loginRequiredStatus(rec) {
  var accounts = require(__hooks + "/lib/account_status.js");
  return accounts.currentStatus(rec) === accounts.ACCOUNT_ACTIVE;
}

// ------------------------------- presence ------------------------------------

routerAdd(
  "POST",
  "/api/agri/presence/heartbeat",
  (e) => {
    var roles = require(__hooks + "/lib/users_role.js");
    var accounts = require(__hooks + "/lib/account_status.js");
    var body = roles.requestBodyObj(e);
    var sid = accounts.safeString(body["sessionId"], 64);
    if (!e.auth || !e.auth.id) return e.json(401, { success: false, code: "unauthorized" });
    if (accounts.currentStatus(e.auth) !== accounts.ACCOUNT_ACTIVE) return e.json(403, { success: false, code: "account_" + accounts.currentStatus(e.auth) });
    if (!sid || e.auth.getString("activeSessionId") !== sid) {
      accounts.auditFailure(e, "auth.session_conflict", "users", e.auth, "session_conflict");
      return e.json(403, { success: false, code: "session_conflict", message: "This account was signed in on another device. Please sign in again." });
    }

    // Re-read so heartbeat cannot accidentally overwrite concurrent fields.
    var rec = $app.findRecordById("users", e.auth.id);
    if (accounts.currentStatus(rec) !== accounts.ACCOUNT_ACTIVE) return e.json(403, { success: false, code: "account_" + accounts.currentStatus(rec) });
    if (rec.getString("activeSessionId") !== sid) return e.json(403, { success: false, code: "session_conflict" });
    rec.set("lastSeenAt", accounts.nowISO());
    $app.save(rec);
    return e.json(200, { success: true, presence: "online", ttlSeconds: accounts.presenceTtlSeconds() });
  },
  $apis.requireAuth()
);

routerAdd(
  "POST",
  "/api/agri/presence/logout",
  (e) => {
    var roles = require(__hooks + "/lib/users_role.js");
    var audit = require(__hooks + "/lib/audit.js");
    var accounts = require(__hooks + "/lib/account_status.js");
    var body = roles.requestBodyObj(e);
    var sid = accounts.safeString(body["sessionId"], 64);
    var reason = accounts.safeString(body["reason"] || "explicit", 40);
    if (!e.auth || !e.auth.id) return e.json(200, { success: true }); // local logout still succeeds
    var rec = $app.findRecordById("users", e.auth.id);
    var sessionMatches = !!sid && rec.getString("activeSessionId") === sid;
    if (sessionMatches) {
      rec.set("activeSessionId", "");
      rec.set("lastSeenAt", null);
    }
    $app.save(rec);
    if (reason === "session_conflict") {
      audit.recordAudit({ event: e, action: "auth.session_conflict", resource: "users", record: rec, resourceId: rec.id, outcome: "failure", failureReason: "session_conflict" });
    } else if (reason === "session_revoked" || reason === "account_revoked") {
      audit.recordAudit({ event: e, action: "auth.session_revoked", resource: "users", record: rec, resourceId: rec.id, outcome: "failure", failureReason: reason });
    } else {
      audit.recordAudit({ event: e, action: "auth.logout", resource: "users", record: rec, resourceId: rec.id });
    }
    return e.json(200, { success: true, sessionReleased: sessionMatches });
  },
  $apis.requireAuth()
);

// --------------------------- admin status changes ----------------------------

routerAdd(
  "POST",
  "/api/agri/admins/users/{id}/status",
  (e) => {
    var roles = require(__hooks + "/lib/users_role.js");
    var accounts = require(__hooks + "/lib/account_status.js");
    var audit = require(__hooks + "/lib/audit.js");
    var event = e;
    if (!roles.isAdmin(e)) {
      accounts.auditFailure(e, "admin.user_status_failed", "users", null, "forbidden");
      return e.json(403, { success: false, message: "Admins only." });
    }

    var id = accounts.safeString(e.request.pathValue("id"), 120);
    var body = roles.requestBodyObj(e);
    var status = accounts.safeString(body["status"], 20);
    var reason = accounts.safeString(body["reason"], 300);
    var rec = null;
    try { rec = $app.findRecordById("users", id); } catch (_) { rec = null; }
    if (!rec) {
      accounts.auditFailure(e, "admin.user_status_failed", "users", null, "not_found");
      return e.json(404, { success: false, message: "Account not found." });
    }

    if (accounts.ACCOUNT_STATUSES.indexOf(status) < 0) {
      accounts.auditFailure(e, "admin.user_status_failed", "users", rec, "invalid_status");
      return e.json(400, { success: false, message: "Choose active, inactive, or banned." });
    }
    var before = accounts.currentStatus(rec);
    if (before === status) {
      return e.json(200, { success: true, id: rec.id, accountStatus: status, unchanged: true });
    }

    var selfId = e.auth ? e.auth.id : "";
    if (selfId === rec.id && status !== accounts.ACCOUNT_ACTIVE) {
      accounts.auditFailure(e, "admin.user_status_failed", "users", rec, "cannot_disable_self");
      return e.json(400, { success: false, message: "You cannot inactivate or ban your own admin account." });
    }

    // Protect the last remaining active registered admin.
    if (rec.getString("role") === "admin" && before === accounts.ACCOUNT_ACTIVE && status !== accounts.ACCOUNT_ACTIVE) {
      var otherActiveAdmins = 0;
      var users = $app.findAllRecords("users");
      for (var i = 0; i < users.length; i++) {
        if (users[i].id === rec.id) continue;
        if (users[i].getString("role") !== "admin") continue;
        if (accounts.currentStatus(users[i]) === accounts.ACCOUNT_ACTIVE) otherActiveAdmins++;
      }
      if (otherActiveAdmins === 0) {
        accounts.auditFailure(e, "admin.user_status_failed", "users", rec, "last_active_admin");
        return e.json(400, { success: false, message: "Cannot remove the last active admin." });
      }
    }

    try {
      accounts.setAccountStatus(rec, status, event, reason);
      return e.json(200, { success: true, id: rec.id, accountStatus: status, previousStatus: before });
    } catch (err) {
      accounts.auditFailure(e, "admin.user_status_failed", "users", rec, "save_failed");
      return e.json(400, { success: false, message: "Could not change account status." });
    }
  },
  $apis.requireAuth()
);

// ------------------------------- password login ------------------------------

onRecordAuthWithPasswordRequest(
  (e) => {
    var accounts = require(__hooks + "/lib/account_status.js");
    var audit = require(__hooks + "/lib/audit.js");
    var rec = e.record || null;
    var actorId = rec ? rec.id : "";
    var actorEmail = accounts.emailOf(rec);
    var actorRole = accounts.roleOf(rec);
    var actorType = actorRole === "admin" ? "admin" : "user";

    function authFailure(reason, message, error) {
      accounts.auditFailure(e, "auth.login_failed", "users", rec, reason);
      throw error || new BadRequestError(message || "Invalid credentials.");
    }

    if (rec && rec.getString("accountStatus") === accounts.ACCOUNT_BANNED) {
      authFailure("account_banned", "Account is banned. Contact an admin.", new ForbiddenError("Account is banned. Contact an admin."));
    }

    // A lazy check supplements the scheduled daily scan.
    if (rec) accounts.markNoLoginInactive(rec, e);

    var status = rec ? accounts.currentStatus(rec) : accounts.ACCOUNT_ACTIVE;
    var requiresPasswordChange = status === accounts.ACCOUNT_INACTIVE || (rec ? rec.getBool("passwordChangeRequired") : false);

    if (requiresPasswordChange) {
      if (!accounts.verifyPassword(rec, e.password)) authFailure("invalid_credentials", "Invalid credentials.");
      audit.recordAudit({
        event: e,
        actorId: actorId,
        actorEmail: actorEmail,
        actorRole: actorRole,
        actorType: actorType,
        action: "auth.password_change_required",
        resource: "users",
        record: rec,
        resourceId: actorId,
        changedFields: ["accountStatus", "passwordChangeRequired"],
        outcome: "success",
      });
      throw new BadRequestError("Password change required.", {
        code: "password_change_required",
        requiresPasswordChange: true,
        accountStatus: status,
      });
    }

    // A record that was unknown to PocketBase will fail e.next(); audit it.
    try {
      e.next();
    } catch (err) {
      authFailure("invalid_credentials_or_session", "Invalid credentials.", err);
    }

    var now = accounts.nowISO();
    try {
      if (rec) {
        rec.set("lastLoginAt", now);
        rec.set("lastSeenAt", now);
        rec.set("inactiveSince", "");
        rec.set("inactiveReason", "");
        rec.set("passwordChangeRequired", false);
        rec.set("accountStatus", accounts.ACCOUNT_ACTIVE);
        $app.save(rec);
      }
    } catch (err) {
      authFailure("session_stamp_failed", "Could not start session.", err);
    }

    audit.recordAudit({
      event: e,
      actorId: actorId || (rec ? rec.id : ""),
      actorEmail: actorEmail || accounts.emailOf(rec),
      actorRole: actorRole || accounts.roleOf(rec),
      actorType: actorType,
      action: "auth.login",
      resource: "users",
      record: rec,
      resourceId: rec ? rec.id : "",
      changedFields: ["lastLoginAt", "lastSeenAt", "activeSessionId", "sessionId"],
      outcome: "success",
    });
  },
  "users"
);

onRecordAuthRefreshRequest(
  (e) => {
    var accounts = require(__hooks + "/lib/account_status.js");
    if (!e.record || accounts.currentStatus(e.record) !== accounts.ACCOUNT_ACTIVE) {
      accounts.auditFailure(e, "auth.refresh_failed", "users", e.record || null, "account_not_active_or_session_invalid");
      throw new ForbiddenError("Account is inactive, banned, or session revoked.");
    }
    try { e.next(); } catch (err) { accounts.auditFailure(e, "auth.refresh_failed", "users", e.record, "refresh_failed"); throw err; }
    var audit = require(__hooks + "/lib/audit.js");
    audit.recordAudit({ event: e, action: "auth.refresh", resource: "users", record: e.record, resourceId: e.record.id });
  },
  "users"
);

onRecordAuthRequest(
  (e) => {
    var accounts = require(__hooks + "/lib/account_status.js");
    if (!e.record || accounts.currentStatus(e.record) !== accounts.ACCOUNT_ACTIVE) throw new ForbiddenError("Account is not active.");
    e.next();
  },
  "users"
);

onRecordAuthWithOAuth2Request(
  (e) => {
    var accounts = require(__hooks + "/lib/account_status.js");
    if (e.record && accounts.currentStatus(e.record) !== accounts.ACCOUNT_ACTIVE) throw new ForbiddenError("Account is not active.");
    e.next();
  },
  "users"
);

onRecordAuthWithOTPRequest(
  (e) => {
    var accounts = require(__hooks + "/lib/account_status.js");
    if (e.record && accounts.currentStatus(e.record) !== accounts.ACCOUNT_ACTIVE) throw new ForbiddenError("Account is not active.");
    e.next();
  },
  "users"
);

onRecordRequestPasswordResetRequest(
  (e) => {
    var accounts = require(__hooks + "/lib/account_status.js");
    if (e.record && accounts.currentStatus(e.record) !== accounts.ACCOUNT_ACTIVE) throw new ForbiddenError("Account is not active.");
    e.next();
  },
  "users"
);

onRecordConfirmPasswordResetRequest(
  (e) => {
    var accounts = require(__hooks + "/lib/account_status.js");
    if (e.record && accounts.currentStatus(e.record) !== accounts.ACCOUNT_ACTIVE) throw new ForbiddenError("Account is not active.");
    e.next();
  },
  "users"
);

// ------------------------- inactive password change --------------------------

routerAdd(
  "POST",
  "/api/agri/auth/reactivate-inactive",
  (e) => {
    var roles = require(__hooks + "/lib/users_role.js");
    var accounts = require(__hooks + "/lib/account_status.js");
    var audit = require(__hooks + "/lib/audit.js");
    var body = roles.requestBodyObj(e);
    var email = roles.cleanEmail(body["email"]);
    var currentPassword = (body["currentPassword"] || "").toString();
    var newPassword = (body["newPassword"] || "").toString();
    var newPasswordConfirm = (body["newPasswordConfirm"] || body["confirmPassword"] || "").toString();

    var rec = null;
    try { rec = $app.findAuthRecordByEmail("users", email); } catch (_) { rec = null; }

    function reject(code, message) {
      accounts.auditFailure(e, "auth.password_change_failed", "users", rec, code);
      return e.json(400, { success: false, code: code, message: message });
    }

    if (!rec || !accounts.verifyPassword(rec, currentPassword)) return reject("invalid_credentials", "Current password is incorrect.");
    if (accounts.currentStatus(rec) === accounts.ACCOUNT_BANNED) return reject("account_banned", "Account is banned. Contact an admin.");
    if (accounts.currentStatus(rec) !== accounts.ACCOUNT_INACTIVE && !rec.getBool("passwordChangeRequired")) {
      return reject("not_inactive", "Password change is not required for this account.");
    }
    if (!roles.isStrongPassword(newPassword)) return reject("weak_password", "Password needs unique + 8+ chars + uppercase + number + special.");
    if (newPasswordConfirm !== newPassword) return reject("confirm_mismatch", "Confirm password must match.");
    if (newPassword === currentPassword) return reject("same_password", "Choose a new password different from your current password.");
    if (roles.isPasswordInUse(newPassword, rec.id)) return reject("password_not_unique", "Password must not match another account.");

    try {
      rec.setPassword(newPassword);
      rec.refreshTokenKey();
      rec.set("activeSessionId", "");
      rec.set("lastSeenAt", null);
      rec.set("accountStatus", accounts.ACCOUNT_ACTIVE);
      rec.set("passwordChangeRequired", false);
      rec.set("inactiveSince", "");
      rec.set("inactiveReason", "");
      rec.set("lastLoginAt", accounts.nowISO());
      $app.save(rec);
    } catch (err) {
      return reject("save_failed", "Could not change password. No changes were saved.");
    }

    audit.recordAudit({
      event: e,
      actorId: rec.id,
      actorEmail: accounts.emailOf(rec),
      actorRole: accounts.roleOf(rec),
      actorType: accounts.actorTypeFor(rec),
      action: "auth.password_change",
      resource: "users",
      record: rec,
      resourceId: rec.id,
      changedFields: ["password", "accountStatus", "passwordChangeRequired", "inactiveSince", "inactiveReason", "activeSessionId", "lastSeenAt", "lastLoginAt", "tokenKey"],
      diffs: [{ field: "accountStatus", before: accounts.ACCOUNT_INACTIVE, after: accounts.ACCOUNT_ACTIVE }],
    });
    audit.recordAudit({
      event: e,
      actorId: rec.id,
      actorEmail: accounts.emailOf(rec),
      actorRole: accounts.roleOf(rec),
      actorType: accounts.actorTypeFor(rec),
      action: "auth.reactivate",
      resource: "users",
      record: rec,
      resourceId: rec.id,
      changedFields: ["accountStatus", "passwordChangeRequired"],
      diffs: [{ field: "accountStatus", before: accounts.ACCOUNT_INACTIVE, after: accounts.ACCOUNT_ACTIVE }],
    });
    return e.json(200, { success: true, requiresLogin: true, accountStatus: accounts.ACCOUNT_ACTIVE });
  }
);

function actorTypeFor(rec) { return rec && rec.getString("role") === "admin" ? "admin" : "user"; }

// ----------------------------- scheduled inactive ----------------------------

function autoInactiveSweep() {
  var accounts = require(__hooks + "/lib/account_status.js");
  var users = $app.findAllRecords("users");
  for (var i = 0; i < users.length; i++) {
    try { accounts.markNoLoginInactive(users[i], null); } catch (_) { /* one bad row must not stop sweep; no secrets logged */ }
  }
}

cronAdd("agriOneYearInactive", "15 3 * * *", autoInactiveSweep);
