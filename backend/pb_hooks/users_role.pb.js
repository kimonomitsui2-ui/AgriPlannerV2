/// <reference path="../pb_data/types.d.ts" />

// ===========================================================================
// Agri-Planner "Users & Roles" backend hook
//
// Enforces the two-role model (user = hog farmer, admin) on `users`:
//
//   1. Public signup can never claim the admin role.
//   2. Only an authenticated admin may set the admin role.
//   3. Admins are created/listed through server-side routes that use $app
//      directly, so users.listRule never has to be widened (which would
//      otherwise let an admin read every farmer's record).
//
// NOTE(PocketBase JSVM): every handler runs in its own isolated JSVM context,
// so all helpers live in lib/users_role.js and are require()d inside each
// handler. Declaring them at the top of this file does NOT work — it raises
// "ReferenceError: isAdmin is not defined" and PocketBase masks that as a
// generic 400 "Something went wrong while processing your request.".
//
// NOTE(Windows): PocketBase does NOT hot-reload pb_hooks on Unix platforms.
// Restart the server after editing this file.
// ===========================================================================

// ---- public signup: never let a client claim the admin role -----------
//
// An absent/empty role means a plain hog farmer: the app treats anything that
// is not exactly "admin" as a farmer, and the migration backfilled every
// pre-existing account to "user". We deliberately do not e.record.set("role",
// ...) — that aborts the whole request with a jsontext error on this select
// field.

onRecordCreateRequest(
  (e) => {
    const r = require(`${__hooks}/lib/users_role.js`);
    const wants = r.requestedRole(e);
    if (!r.isAdmin(e) && wants !== "" && wants !== r.ROLE_USER) {
      throw new ForbiddenError("You cannot register as an admin.");
    }
    if (!r.isAdmin(e)) {
      e.record.set("accountStatus", "active");
      e.record.set("passwordChangeRequired", false);
      e.record.set("lastLoginAt", null);
      e.record.set("lastSeenAt", null);
      e.record.set("inactiveSince", "");
      e.record.set("inactiveReason", "");
      e.record.set("bannedAt", "");
      e.record.set("bannedBy", "");
      e.record.set("bannedReason", "");
    }
    e.next();
  },
  "users"
);

// ---- strong passwords for public/account registration -------------------

onRecordCreateRequest(
  (e) => {
    const r = require(`${__hooks}/lib/users_role.js`);
    const body = r.requestBodyObj(e);
    const password = (body["password"] || "").toString();
    if (!r.isStrongPassword(password)) {
      throw new BadRequestError(
        "Password needs unique + 8+ chars + uppercase + number + special."
      );
    }
    if (r.isPasswordInUse(password, e.record ? e.record.id : "")) {
      throw new BadRequestError("Password must not match another account.");
    }
    e.next();
  },
  "users"
);

// ---- role changes require an admin ---------------------------------------

onRecordUpdateRequest(
  (e) => {
    const r = require(`${__hooks}/lib/users_role.js`);
    const submitted = r.requestBodyObj(e);
    if (!r.isAdmin(e)) {
      if (r.hasProtectedUserField(submitted)) {
        throw new ForbiddenError("Protected account fields cannot be changed.");
      }
      if (Object.prototype.hasOwnProperty.call(submitted, "role")) throw new ForbiddenError("Only an admin can change roles.");
    }
    const wants = r.requestedRole(e);
    if (wants === "" || wants === r.ROLE_USER) {
      e.next(); // no elevation requested
      return;
    }
    if (!r.isAdmin(e)) {
      throw new ForbiddenError("Only an admin can change roles.");
    }
    if (wants !== r.ROLE_ADMIN) {
      throw new ValidationError("Unknown role.", {
        role: { code: "invalid_role" },
      });
    }
    e.next();
  },
  "users"
);

// ---- admin routes (server-side, admin-only) ------------------------------

routerAdd(
  "GET",
  "/api/agri/admins",
  (e) => {
    const r = require(`${__hooks}/lib/users_role.js`);
    if (!r.isAdmin(e)) {
      return e.json(403, { success: false, message: "Admins only." });
    }
    const admins = r.adminListPayload();
    let farmers = 0;
    const all = $app.findAllRecords("users");
    for (let i = 0; i < all.length; i++) {
      if (all[i].getString("role") !== r.ROLE_ADMIN) farmers++;
    }
    return e.json(200, {
      success: true,
      admins: admins,
      adminCount: admins.length,
      farmerCount: farmers,
    });
  },
  $apis.requireAuth()
)

routerAdd(
  "POST",
  "/api/agri/admins",
  (e) => {
    const r = require(`${__hooks}/lib/users_role.js`);
    if (!r.isAdmin(e)) {
      return e.json(403, { success: false, message: "Admins only." });
    }
    const body = r.requestBodyObj(e);
    const email = r.cleanEmail(body["email"]);
    const password = (body["password"] || "").toString();
    const name = (body["name"] || "").toString().trim();

    if (!email || email.indexOf("@") === -1) {
      return e.json(400, { success: false, message: "Enter a valid email." });
    }
    if (!r.isStrongPassword(password)) {
      return e.json(400, {
        success: false,
        message:
          "Password needs unique + 8+ chars + uppercase + number + special.",
      });
    }
    if (r.isPasswordInUse(password, "")) {
      return e.json(400, {
        success: false,
        message: "Password must not match another account.",
      });
    }

    let existing = null;
    try {
      existing = $app.findAuthRecordByEmail("users", email);
    } catch (err) {
      existing = null;
    }
    if (existing) {
      return e.json(400, {
        success: false,
        message: "That email is already registered.",
      });
    }

    try {
      const rec = new Record($app.findCollectionByNameOrId("users"));
      // NB: on this PocketBase version rec.email(...) is the getter; the
      // setter is setEmail(...). Calling rec.email(v) left the field blank
      // and $app.save failed with "email: cannot be blank".
      rec.setEmail(email);
      rec.setPassword(password);
      if (name) rec.set("name", name);
      rec.set("role", r.ROLE_ADMIN);
      rec.set("accountStatus", "active");
      rec.set("passwordChangeRequired", false);
      rec.set("lastLoginAt", null);
      rec.set("lastSeenAt", null);
      rec.set("inactiveSince", "");
      rec.set("inactiveReason", "");
      rec.set("bannedAt", "");
      rec.set("bannedBy", "");
      rec.set("bannedReason", "");
      $app.save(rec);
      try {
        require(__hooks + "/lib/audit.js").recordAudit({
          event: e,
          action: "admin.create",
          resource: "users",
          record: rec,
          resourceId: rec.id,
          changedFields: ["email", "name", "role", "accountStatus", "password"],
          diffs: [{ field: "role", before: null, after: r.ROLE_ADMIN }],
        });
      } catch (_) { /* audit insertion failure should not expose internals */ }
      return e.json(200, {
        success: true,
        admin: {
          id: rec.id,
          email: rec.email(),
          created: rec.getString("created"),
        },
      });
    } catch (err) {
      return e.json(400, { success: false, message: "" + err });
    }
  },
  $apis.requireAuth()
)