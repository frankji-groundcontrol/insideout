/// A node the caller may know of but not open: whom to ask, and its date.
class RestrictedTask {
  const RestrictedTask({required this.id, this.ownerName = '', this.deadline});

  final String id;
  final String ownerName;
  final String? deadline;

  factory RestrictedTask.fromJson(Map<String, dynamic> j) => RestrictedTask(
    id: j['id'] as String,
    ownerName: (j['ownerName'] as String?) ?? '',
    deadline: j['deadline'] as String?,
  );
}
