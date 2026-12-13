/// <reference path="../pb_data/types.d.ts" />

/// Adds the two-role access model to `users` and enables public signup.
///
/// Roles are `user` (hog farmer) and `admin`. Public registration always
/// yields `user`; `admin` can only be granted by an existing admin through the
/// `/api/agri/admins` routes (see pb_hooks/users_role.pb.js) or by the
/// `tools/set_admin_role.ps1` superuser bootstrap helper.
///
/// NOTE: enabling signup opens account creation to anyone who can reach this
/// PocketBase instance. That is intended for the LAN sandbox; add rate
/// limiting or a captcha before exposing this publicly.

migrate(
  (app) => {
    const users = app.findCollectionByNameOrId("users")

    // --- role field -------------------------------------------------------
    // `hidden` is deliberately false: the client must be able to read its own
    // role in order to decide whether to show the admin console.
    //
    // `required` is false on purpose. A required field added to a collection
    // that already has records fails validation on backfill, so we add it
    // optional, backfill every existing account to "user" below, and let
    // pb_hooks/users_role.pb.js keep stamping "user" on every new signup.
    if (!users.fields.getByName("role")) {
      users.fields.add(
        new Field({
          type: "select",
          name: "role",
          required: false,
          hidden: false,
          maxSelect: 1,
          values: ["user", "admin"],
        })
      )
    }

    // --- public signup ----------------------------------------------------
    // Was "" (superuser-only), which silently disabled the app's
    // "Create an account" flow. `@request.auth.id = ""` means "only when
    // nobody is authenticated", i.e. open self-registration.
    //
    // Role is NOT trusted from the client: pb_hooks/users_role.pb.js forces
    // `user` on create unless the requester is already an admin, and blocks
    // role changes on update.
    users.createRule = '@request.auth.id = ""'

    // A user may still only edit their own record (an admin editing someone
    // else goes through the server-side admin routes, not this rule).
    users.updateRule = "id = @request.auth.id"
    users.listRule = "id = @request.auth.id"
    users.viewRule = "id = @request.auth.id"

    // Nobody may delete accounts through the API; keep this superuser-only.
    users.deleteRule = ""

    app.save(users)

    // --- backfill ---------------------------------------------------------
    // Every pre-existing account becomes a plain hog farmer. The bootstrap
    // helper (tools/set_admin_role.ps1) promotes the first admin afterwards.
    // NOTE: inside migrate() we use the injected `app`, not the global $app.
    const existing = app.findAllRecords("users")
    for (let i = 0; i < existing.length; i++) {
      const u = existing[i]
      const role = u.getString("role")
      if (role === "admin" || role === "user") continue
      u.set("role", "user")
      app.save(u)
    }
  },
  (app) => {
    const users = app.findCollectionByNameOrId("users")
    try {
      users.fields.removeByName("role")
      users.createRule = ""
      app.save(users)
    } catch (e) {
      // collection or field already gone
    }
  }
)
