class AuditDiff {
  final String field;
  final Object? before;
  final Object? after;

  const AuditDiff({required this.field, this.before, this.after});

  factory AuditDiff.fromJson(Map<String, dynamic> json) => AuditDiff(
    field: (json['field'] ?? '').toString(),
    before: json['before'],
    after: json['after'],
  );
}

class AuditLog {
  final String id;
  final String created;
  final String actorId;
  final String actorEmail;
  final String actorRole;
  final String actorType;
  final String action;
  final String resource;
  final String resourceId;
  final String farmId;
  final List<String> changedFields;
  final List<AuditDiff> diffs;
  final String outcome;
  final String failureReason;
  final String requestId;

  const AuditLog({
    required this.id,
    this.created = '',
    this.actorId = '',
    this.actorEmail = '',
    this.actorRole = '',
    this.actorType = '',
    this.action = '',
    this.resource = '',
    this.resourceId = '',
    this.farmId = '',
    this.changedFields = const [],
    this.diffs = const [],
    this.outcome = 'success',
    this.failureReason = '',
    this.requestId = '',
  });

  factory AuditLog.fromJson(Map<String, dynamic> json) => AuditLog(
    id: (json['id'] ?? '').toString(),
    created: (json['created'] ?? '').toString(),
    actorId: (json['actorId'] ?? '').toString(),
    actorEmail: (json['actorEmail'] ?? '').toString(),
    actorRole: (json['actorRole'] ?? '').toString(),
    actorType: (json['actorType'] ?? '').toString(),
    action: (json['action'] ?? '').toString(),
    resource: (json['resource'] ?? '').toString(),
    resourceId: (json['resourceId'] ?? '').toString(),
    farmId: (json['farmId'] ?? '').toString(),
    changedFields: (json['changedFields'] as List? ?? const [])
        .map((v) => v.toString())
        .toList(),
    diffs: (json['diffs'] as List? ?? const [])
        .whereType<Map>()
        .map((d) => AuditDiff.fromJson(d.cast<String, dynamic>()))
        .toList(),
    outcome: (json['outcome'] ?? 'success').toString(),
    failureReason: (json['failureReason'] ?? '').toString(),
    requestId: (json['requestId'] ?? '').toString(),
  );
}

class AuditLogsResult {
  final List<AuditLog> logs;
  final int total;
  final int page;
  final int perPage;
  final int totalPages;

  const AuditLogsResult({
    this.logs = const [],
    this.total = 0,
    this.page = 1,
    this.perPage = 50,
    this.totalPages = 1,
  });

  factory AuditLogsResult.fromJson(Map<String, dynamic> json) =>
      AuditLogsResult(
        logs: (json['logs'] as List? ?? const [])
            .whereType<Map>()
            .map((l) => AuditLog.fromJson(l.cast<String, dynamic>()))
            .toList(),
        total: (json['total'] as num?)?.toInt() ?? 0,
        page: (json['page'] as num?)?.toInt() ?? 1,
        perPage: (json['perPage'] as num?)?.toInt() ?? 50,
        totalPages: (json['totalPages'] as num?)?.toInt() ?? 1,
      );
}
