/// A console-only admin account, as returned by `GET /api/agri/admins`.
class AdminAccount {
  final String id;
  final String email;
  final String created;

  const AdminAccount({
    required this.id,
    required this.email,
    this.created = '',
  });
}

/// The admin list plus how many hog-farmer accounts exist.
class AdminDirectory {
  final List<AdminAccount> admins;
  final int farmerCount;

  const AdminDirectory({this.admins = const [], this.farmerCount = 0});
}

/// One registered app account. Contains no passwords, tokens, or session data.
class RegisteredAccount {
  final String id;
  final String email;
  final String name;
  final String role; // user | admin
  final String created;
  final String updated;
  final bool verified;
  final String farmName;
  final String location;
  final String accountStatus; // active | inactive | banned
  final bool online;
  final String presence; // online | offline
  final String lastLoginAt;
  final String lastSeenAt;
  final String inactiveSince;
  final String inactiveReason;
  final bool passwordChangeRequired;
  final String bannedAt;
  final String bannedReason;

  const RegisteredAccount({
    required this.id,
    required this.email,
    this.name = '',
    this.role = 'user',
    this.created = '',
    this.updated = '',
    this.verified = false,
    this.farmName = '',
    this.location = '',
    this.accountStatus = 'active',
    this.online = false,
    this.presence = 'offline',
    this.lastLoginAt = '',
    this.lastSeenAt = '',
    this.inactiveSince = '',
    this.inactiveReason = '',
    this.passwordChangeRequired = false,
    this.bannedAt = '',
    this.bannedReason = '',
  });

  bool get isAdmin => role == 'admin';
  bool get isActive => accountStatus == 'active';
  bool get isInactive => accountStatus == 'inactive';
  bool get isBanned => accountStatus == 'banned';

  factory RegisteredAccount.fromJson(Map<String, dynamic> json) =>
      RegisteredAccount(
        id: (json['id'] ?? '').toString(),
        email: (json['email'] ?? '').toString(),
        name: (json['name'] ?? '').toString(),
        role: (json['role'] ?? 'user').toString(),
        created: (json['created'] ?? '').toString(),
        updated: (json['updated'] ?? '').toString(),
        verified: json['verified'] == true,
        farmName: (json['farmName'] ?? '').toString(),
        location: (json['location'] ?? '').toString(),
        accountStatus: (json['accountStatus'] ?? 'active').toString(),
        online: json['online'] == true,
        presence:
            (json['presence'] ??
                    (json['online'] == true ? 'online' : 'offline'))
                .toString(),
        lastLoginAt: (json['lastLoginAt'] ?? '').toString(),
        lastSeenAt: (json['lastSeenAt'] ?? '').toString(),
        inactiveSince: (json['inactiveSince'] ?? '').toString(),
        inactiveReason: (json['inactiveReason'] ?? '').toString(),
        passwordChangeRequired: json['passwordChangeRequired'] == true,
        bannedAt: (json['bannedAt'] ?? '').toString(),
        bannedReason: (json['bannedReason'] ?? '').toString(),
      );
}

/// Shared account-directory dashboard counts + all registered accounts.
class AccountDirectory {
  final List<RegisteredAccount> accounts;
  final int totalCount;
  final int registeredCount;
  final int adminCount;
  final int farmerCount;
  final int onlineCount;
  final int offlineCount;
  final int activeCount;
  final int inactiveCount;
  final int bannedCount;

  const AccountDirectory({
    this.accounts = const [],
    this.totalCount = 0,
    this.registeredCount = 0,
    this.adminCount = 0,
    this.farmerCount = 0,
    this.onlineCount = 0,
    this.offlineCount = 0,
    this.activeCount = 0,
    this.inactiveCount = 0,
    this.bannedCount = 0,
  });

  factory AccountDirectory.fromJson(Map<String, dynamic> json) {
    final rawAccounts = (json['accounts'] as List? ?? const [])
        .whereType<Map>()
        .map((a) => RegisteredAccount.fromJson(a.cast<String, dynamic>()))
        .toList();
    final total = (json['totalCount'] as num?)?.toInt() ?? rawAccounts.length;
    return AccountDirectory(
      accounts: rawAccounts,
      totalCount: total,
      registeredCount: (json['registeredCount'] as num?)?.toInt() ?? total,
      adminCount: (json['adminCount'] as num?)?.toInt() ?? 0,
      farmerCount: (json['farmerCount'] as num?)?.toInt() ?? 0,
      onlineCount:
          (json['onlineCount'] as num?)?.toInt() ??
          rawAccounts.where((a) => a.online).length,
      offlineCount:
          (json['offlineCount'] as num?)?.toInt() ??
          rawAccounts.where((a) => !a.online).length,
      activeCount:
          (json['activeCount'] as num?)?.toInt() ??
          rawAccounts.where((a) => a.accountStatus == 'active').length,
      inactiveCount:
          (json['inactiveCount'] as num?)?.toInt() ??
          rawAccounts.where((a) => a.accountStatus == 'inactive').length,
      bannedCount:
          (json['bannedCount'] as num?)?.toInt() ??
          rawAccounts.where((a) => a.accountStatus == 'banned').length,
    );
  }
}
