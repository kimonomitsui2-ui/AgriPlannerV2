/// <reference path="../pb_data/types.d.ts" />

migrate(
  (app) => {
    // ------------------------------ audit_logs ------------------------------
    var auditExists = true;
    try { app.findCollectionByNameOrId("audit_logs"); } catch (_) { auditExists = false; }
    if (!auditExists) {
      var audit = new Collection({
        type: "base",
        name: "audit_logs",
        listRule: "",
        viewRule: "",
        createRule: "",
        updateRule: "",
        deleteRule: "",
        fields: [
          { type: "text", name: "actorId", required: false, max: 120 },
          { type: "text", name: "actorEmail", required: false, max: 320 },
          { type: "text", name: "actorRole", required: false, max: 32 },
          {
            type: "select",
            name: "actorType",
            required: false,
            maxSelect: 1,
            values: ["user", "admin", "system", "anonymous"],
          },
          { type: "text", name: "action", required: true, max: 100 },
          { type: "text", name: "resource", required: true, max: 100 },
          { type: "text", name: "resourceId", required: false, max: 120 },
          { type: "text", name: "farmId", required: false, max: 120 },
          { type: "json", name: "changedFields", required: false },
          { type: "json", name: "diffs", required: false },
          {
            type: "select",
            name: "outcome",
            required: true,
            maxSelect: 1,
            values: ["success", "failure"],
          },
          { type: "text", name: "failureReason", required: false, max: 120 },
          { type: "text", name: "requestId", required: false, max: 120 },
        ],
      });
      app.save(audit);
    }

    // -------------------------- account status + presence -------------------
    var users = app.findCollectionByNameOrId("users");
    function ensureField(name, field) {
      if (users.fields.getByName(name)) return;
      field.name = name;
      field.required = false;
      users.fields.add(new Field(field));
    }

    ensureField("accountStatus", {
      type: "select",
      maxSelect: 1,
      values: ["active", "inactive", "banned"],
    });
    ensureField("lastLoginAt", { type: "date" });
    ensureField("lastSeenAt", { type: "date" });
    ensureField("inactiveSince", { type: "date" });
    ensureField("inactiveReason", { type: "text", max: 80 });
    ensureField("passwordChangeRequired", { type: "bool" });
    ensureField("bannedAt", { type: "date" });
    ensureField("bannedBy", { type: "text", max: 120 });
    ensureField("bannedReason", { type: "text", max: 300 });
    app.save(users);

    // Backfill only lifecycle fields, never invent hog/farm data.
    var now = new Date().toISOString();
    var existing = app.findAllRecords("users");
    for (var i = 0; i < existing.length; i++) {
      var rec = existing[i];
      var changed = false;
      if (rec.getString("accountStatus") !== "inactive" && rec.getString("accountStatus") !== "banned") {
        if (rec.getString("accountStatus") !== "active") {
          rec.set("accountStatus", "active");
          changed = true;
        }
      }
      // Conservative rollout: start the one-year no-login clock at migration,
      // rather than claiming historical logins that were never recorded.
      if (rec.getDateTime("lastLoginAt").isZero()) {
        rec.set("lastLoginAt", now);
        changed = true;
      }
      if (rec.getString("accountStatus") === "active" && !rec.getString("inactiveSince")) {
        // leave inactiveSince empty
      }
      if (changed) app.save(rec);
    }
  },
  (app) => {
    try {
      var audit = app.findCollectionByNameOrId("audit_logs");
      if (audit) app.delete(audit);
    } catch (_) {}

    try {
      var users = app.findCollectionByNameOrId("users");
      var fields = [
        "accountStatus",
        "lastLoginAt",
        "lastSeenAt",
        "inactiveSince",
        "inactiveReason",
        "passwordChangeRequired",
        "bannedAt",
        "bannedBy",
        "bannedReason",
      ];
      for (var i = 0; i < fields.length; i++) users.fields.removeByName(fields[i]);
      app.save(users);
    } catch (_) {}
  }
);
