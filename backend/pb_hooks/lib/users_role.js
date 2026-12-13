/// <reference path="../../pb_data/types.d.ts" />

// ===========================================================================
// Helpers for the "Users & Roles" hook.
//
// NOTE(PocketBase JSVM): every route/record hook handler runs in its OWN
// isolated JSVM context, so top-level functions and constants in a .pb.js file
// are NOT visible inside a handler. Shared helpers must live in lib/ and be
// pulled in with require() from inside each handler — the same pattern
// pb_hooks/news.pb.js uses for lib/news.js.
// ===========================================================================

const ROLE_USER = "user";
const ROLE_ADMIN = "admin";

function isAdmin(e) {
  try {
    // PocketBase superusers are not `users` records, so e.auth is nil for
    // them. They already have full DB access, and the bootstrap helper needs
    // to mint the very first admin.
    if (typeof e.hasSuperuserAuth === "function" && e.hasSuperuserAuth()) {
      return true;
    }
    if (!e.auth || !e.auth.id) return false;
    if (e.auth.getString("role") !== ROLE_ADMIN) return false;
    var accountStatus = e.auth.getString("accountStatus") || "active";
    return accountStatus === "active";
  } catch (err) {
    return false;
  }
}

function hasProtectedUserField(body) {
  var protectedFields = ["accountStatus","passwordChangeRequired","lastLoginAt","lastSeenAt","inactiveSince","inactiveReason","bannedAt","bannedBy","bannedReason","tokenKey"];
  if (!body) return false;
  for (var i = 0; i < protectedFields.length; i++) {
    if (Object.prototype.hasOwnProperty.call(body, protectedFields[i])) return true;
  }
  return false;
}

function cleanEmail(value) {
  return (value || "").toString().trim().toLowerCase();
}

function isStrongPassword(value) {
  const password = (value || "").toString();
  return (
    password.length >= 8 &&
    /[A-Z]/.test(password) &&
    /[0-9]/.test(password) &&
    /[^A-Za-z0-9]/.test(password)
  );
}

function isPasswordInUse(password, exceptId) {
  const all = $app.findAllRecords("users");
  for (let i = 0; i < all.length; i++) {
    if (exceptId && all[i].id === exceptId) continue;
    try {
      if (all[i].validatePassword(password)) return true;
    } catch (_) {
      // Skip records whose legacy password cannot be checked safely.
    }
  }
  return false;
}

/// Returns the request body as an object regardless of whether this
/// PocketBase version hands the hook an object or the raw JSON string.
function requestBodyObj(e) {
  const candidates = [];
  try {
    candidates.push(e.requestBody());
  } catch (err) {
    /* not available on this event */
  }
  try {
    const info = e.requestInfo() || {};
    candidates.push(info.body);
    candidates.push(info.raw);
  } catch (err) {
    /* not available on this event */
  }

  for (let i = 0; i < candidates.length; i++) {
    let body = candidates[i];
    if (body === null || body === undefined || body === "") continue;
    if (typeof body === "string") {
      try {
        body = JSON.parse(body);
      } catch (err) {
        continue;
      }
    }
    if (typeof body === "object" && !Array.isArray(body)) return body;
  }
  return {};
}

/// Reads the role the client asked for. Tries the pending record first (which
/// already has the submitted body applied), then the raw request body.
function requestedRole(e) {
  try {
    const fromRecord = (e.record.getString("role") || "").toString().trim();
    if (fromRecord !== "") return fromRecord;
  } catch (err) {
    // fall through to the raw body
  }
  const body = requestBodyObj(e);
  return (body["role"] || "").toString().trim();
}

function adminListPayload() {
  const all = $app.findAllRecords("users");
  const admins = [];
  for (let i = 0; i < all.length; i++) {
    const u = all[i];
    if (u.getString("role") !== ROLE_ADMIN) continue;
    // NB: Record.created() is not exposed in this PocketBase version — read
    // the autodate field through getString() instead.
    admins.push({
      id: u.id,
      email: u.email(),
      created: u.getString("created"),
    });
  }
  admins.sort((a, b) => (a.created || "").localeCompare(b.created || ""));
  return admins;
}

module.exports = {
  ROLE_USER,
  ROLE_ADMIN,
  hasProtectedUserField,
  isAdmin,
  cleanEmail,
  isStrongPassword,
  isPasswordInUse,
  requestBodyObj,
  requestedRole,
  adminListPayload,
};