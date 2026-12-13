/// <reference path="../pb_data/types.d.ts" />

/// Single-device session enforcement.
///
/// Adds `activeSessionId` to users. On each password login the server stamps a
/// new random session id, so any previously logged-in device no longer matches.
/// The Flutter client stores the session id locally and signs out when the
/// server record's session id differs.
migrate((app) => {
  const users = app.findCollectionByNameOrId("users");
  if (!users.fields.getByName("activeSessionId")) {
    users.fields.add(
      new Field({
        type: "text",
        name: "activeSessionId",
        required: false,
        hidden: false,
        max: 64,
      })
    );
    app.save(users);
  }
}, (app) => {
  try {
    const users = app.findCollectionByNameOrId("users");
    users.fields.removeByName("activeSessionId");
    app.save(users);
  } catch (e) {
    // already gone
  }
});
