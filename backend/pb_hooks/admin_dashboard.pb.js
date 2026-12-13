/// <reference path="../pb_data/types.d.ts" />

routerAdd(
  "GET",
  "/api/agri/accounts",
  (e) => {
    const roles = require(__hooks + "/lib/users_role.js");
    const accountsState = require(__hooks + "/lib/account_status.js");
    if (!roles.isAdmin(e)) return e.json(403, { success: false, message: "Admins only." });

    let presenceTtlSeconds = 120;
    try { presenceTtlSeconds = parseInt($os.getenv("AGRI_PRESENCE_TTL_SECONDS") || "120", 10) || 120; } catch (_) {}
    const nowUnix = Math.floor(Date.now() / 1000);

    const users = $app.findAllRecords("users");
    let farms = [];
    try { farms = $app.findAllRecords("farms"); } catch (_) { farms = []; }
    const farmByUser = {};
    for (let i = 0; i < farms.length; i++) {
      const farm = farms[i];
      const userId = farm.getString("user");
      if (!farmByUser[userId]) farmByUser[userId] = farm;
    }

    const accounts = [];
    let adminCount = 0;
    let onlineCount = 0;
    let activeCount = 0;
    let inactiveCount = 0;
    let bannedCount = 0;

    for (let i = 0; i < users.length; i++) {
      const user = users[i];
      const id = user.id;
      const role = user.getString("role") === roles.ROLE_ADMIN ? roles.ROLE_ADMIN : roles.ROLE_USER;
      if (role === roles.ROLE_ADMIN) adminCount++;
      const accountStatus = accountsState.currentStatus(user);
      if (accountStatus === accountsState.ACCOUNT_ACTIVE) activeCount++;
      if (accountStatus === accountsState.ACCOUNT_INACTIVE) inactiveCount++;
      if (accountStatus === accountsState.ACCOUNT_BANNED) bannedCount++;

      const lastSeenAt = user.getDateTime("lastSeenAt");
      const lastSeenUnix = lastSeenAt ? lastSeenAt.unix() : 0;
      const online =
        accountStatus === accountsState.ACCOUNT_ACTIVE &&
        !!user.getString("activeSessionId") &&
        lastSeenUnix > 0 &&
        nowUnix - lastSeenUnix <= presenceTtlSeconds;
      if (online) onlineCount++;

      const farm = farmByUser[id] || null;
      accounts.push({
        id: id,
        email: user.email(),
        name: user.getString("name"),
        role: role,
        created: user.getString("created"),
        updated: user.getString("updated"),
        verified: user.getBool("verified"),
        farmName: farm ? farm.getString("name") : "",
        location: farm ? farm.getString("location") : "",
        accountStatus: accountStatus,
        online: online,
        presence: online ? "online" : "offline",
        lastLoginAt: user.getString("lastLoginAt"),
        lastSeenAt: user.getString("lastSeenAt"),
        inactiveSince: user.getString("inactiveSince"),
        inactiveReason: user.getString("inactiveReason"),
        passwordChangeRequired: user.getBool("passwordChangeRequired"),
        bannedAt: user.getString("bannedAt"),
        bannedReason: user.getString("bannedReason"),
        // Never return activeSessionId, password, token, tokenKey, or secrets.
      });
    }

    accounts.sort((a, b) => (b.created || "").localeCompare(a.created || ""));
    const totalCount = users.length;
    return e.json(200, {
      success: true,
      accounts: accounts,
      totalCount: totalCount,
      registeredCount: totalCount,
      adminCount: adminCount,
      farmerCount: totalCount - adminCount,
      onlineCount: onlineCount,
      offlineCount: totalCount - onlineCount,
      activeCount: activeCount,
      inactiveCount: inactiveCount,
      bannedCount: bannedCount,
    });
  },
  $apis.requireAuth()
);
