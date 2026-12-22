/// A program location. A `centre` (Vasai, Borivali, Mira Road, Malad) runs
/// weekly programmes; a `group` (e.g. a counsellor's group) only holds
/// devotees and never has sessions.
class Location {
  final String id;
  final String name;
  final String kind;
  final DateTime createdAt;

  const Location({
    required this.id,
    required this.name,
    this.kind = 'centre',
    required this.createdAt,
  });

  bool get isGroup => kind == 'group';

  factory Location.fromJson(Map<String, dynamic> json) {
    return Location(
      id: json['id'] as String,
      name: json['name'] as String,
      kind: json['kind'] as String? ?? 'centre',
      createdAt: DateTime.parse(json['created_at'] as String),
    );
  }
}
