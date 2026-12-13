class AdminBackup {
  final String name;
  final String key;
  final int size;
  final String modified;

  const AdminBackup({
    required this.name,
    this.key = '',
    this.size = 0,
    this.modified = '',
  });

  factory AdminBackup.fromJson(Map<String, dynamic> json) => AdminBackup(
    name: (json['name'] ?? json['key'] ?? '').toString(),
    key: (json['key'] ?? json['name'] ?? '').toString(),
    size: (json['size'] as num?)?.toInt() ?? 0,
    modified: (json['modified'] ?? '').toString(),
  );
}
