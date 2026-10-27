import 'package:cloud_firestore/cloud_firestore.dart';

const List<String> _months = [
  'Jan', 'Feb', 'Mar', 'Apr', 'May', 'Jun',
  'Jul', 'Aug', 'Sep', 'Oct', 'Nov', 'Dec',
];

/// 26 Oct 2026
String friendlyDate(DateTime d) => '${d.day} ${_months[d.month - 1]} ${d.year}';

/// 26/10/2026
String fmtDate(DateTime d) => '${d.day}/${d.month}/${d.year}';

/// Monday of the week containing [d], with no time part.
DateTime weekStartOf(DateTime d) =>
    DateTime(d.year, d.month, d.day - (d.weekday - 1));

String weekKeyOf(DateTime weekStart) =>
    '${weekStart.year}-${weekStart.month.toString().padLeft(2, '0')}-${weekStart.day.toString().padLeft(2, '0')}';

/// Display name for a batch document, e.g. "Pig batch, week of 26 Oct 2026"
/// or "Layers (Poultry flock)".
String batchTitle(Map<String, dynamic> data) {
  final species = data['species'] ?? 'Animals';
  final type = data['batchType'] ?? 'births';

  if (type == 'flock') {
    final label = (data['label'] as String?)?.trim() ?? '';
    return label.isNotEmpty ? '$label ($species flock)' : '$species flock';
  }

  final ws = data['weekStart'];
  final week = ws is Timestamp
      ? friendlyDate(ws.toDate())
      : (data['weekKey'] ?? '').toString();
  return '$species batch, week of $week';
}