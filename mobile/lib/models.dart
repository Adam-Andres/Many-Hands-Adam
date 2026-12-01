import 'package:cloud_firestore/cloud_firestore.dart';

// Same data shapes as Jacob's web app (see firestore.rules). Older docs written by the first
// version of our app have extra fields (ownerName, updatedAt...) and tasks use ownerId instead
// of createdBy; the readers below accept both so old data still shows up.

typedef Json = Map<String, dynamic>;

DateTime? _time(dynamic v) => v is Timestamp ? v.toDate() : null;

DateTime? parseDay(dynamic v) {
  if (v is! String || v.length != 10) return null;
  return DateTime.tryParse(v);
}

String dayString(DateTime d) =>
    '${d.year.toString().padLeft(4, '0')}-${d.month.toString().padLeft(2, '0')}-${d.day.toString().padLeft(2, '0')}';

class Member {
  final String id, name, email, phone;
  final DateTime? createdAt;
  final Json raw;
  Member(this.id, Json d)
      : raw = d,
        name = (d['name'] as String?)?.trim().isNotEmpty == true ? d['name'] : 'Unnamed member',
        email = d['email'] ?? '',
        phone = d['phone'] ?? '',
        createdAt = _time(d['createdAt']);
}

const issueStatuses = ['open', 'in_progress', 'resolved'];
const issueStatusLabels = {'open': 'Open', 'in_progress': 'In progress', 'resolved': 'Resolved'};
const taskStatuses = ['todo', 'doing', 'done'];
const taskStatusLabels = {'todo': 'To do', 'doing': 'Doing', 'done': 'Done'};

class Issue {
  final String id, title, description, status, ownerId;
  final DateTime? createdAt, dueDate;
  Issue(this.id, Json d)
      : title = d['title'] ?? '',
        description = d['description'] ?? '',
        status = issueStatuses.contains(d['status']) ? d['status'] : 'open',
        ownerId = d['ownerId'] ?? '',
        createdAt = _time(d['createdAt']),
        dueDate = parseDay(d['dueDate']);
}

class Task {
  final String id, issueId, title, description, status, createdBy;
  final String? assigneeId;
  final DateTime? createdAt, dueDate;
  Task(this.id, Json d)
      : issueId = d['issueId'] ?? '',
        title = d['title'] ?? '',
        description = d['description'] ?? '',
        status = taskStatuses.contains(d['status']) ? d['status'] : 'todo',
        assigneeId = d['assigneeId'],
        createdBy = d['createdBy'] ?? d['ownerId'] ?? '',
        createdAt = _time(d['createdAt']),
        dueDate = parseDay(d['dueDate']);

  bool get unclaimed => assigneeId == null;
  bool get finished => status == 'done';
}

class Comment {
  final String id, taskId, authorId, text;
  final DateTime? createdAt;
  Comment(this.id, Json d)
      : taskId = d['taskId'] ?? '',
        authorId = d['authorId'] ?? '',
        text = d['text'] ?? '',
        createdAt = _time(d['createdAt']);
}

/// Soonest due first; no due date goes last.
int bySoonestDue(Task a, Task b) {
  final x = a.dueDate, y = b.dueDate;
  if (x == null && y == null) return a.title.compareTo(b.title);
  if (x == null) return 1;
  if (y == null) return -1;
  return x.compareTo(y);
}
