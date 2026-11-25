import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:flutter/material.dart';

/// A report is overdue when it has been Pending for more than this long.
const Duration kOverdueAfter = Duration(hours: 48);

bool isOverdue(Map<String, dynamic> data) {
  if ((data['status'] ?? 'Pending') != 'Pending') return false;
  final created = (data['createdAt'] as Timestamp?)?.toDate();
  if (created == null) return false;
  return DateTime.now().difference(created) > kOverdueAfter;
}

String _age(int months) {
  if (months < 1) return 'under 1 month';
  if (months < 24) return '$months month${months == 1 ? '' : 's'}';
  final y = months ~/ 12, m = months % 12;
  return m == 0 ? '$y years' : '$y years $m months';
}

String _fmtDate(DateTime d) => '${d.day}/${d.month}/${d.year}';

/// Age, weight, treatment already given and medical history for an officer.
class ReportExtraDetails extends StatelessWidget {
  final Map<String, dynamic> data;
  const ReportExtraDetails({super.key, required this.data});

  @override
  Widget build(BuildContext context) {
    final rows = <Widget>[];
    Widget line(IconData i, String t, {Color? c}) => Padding(
          padding: const EdgeInsets.only(top: 3),
          child: Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
            Icon(i, size: 14, color: c ?? Colors.black45),
            const SizedBox(width: 6),
            Expanded(child: Text(t, style: TextStyle(fontSize: 13, color: c ?? Colors.black87))),
          ]),
        );

    final age = data['animalAgeMonths'];
    final weight = data['weightKg'];
    if (age is num || weight is num) {
      final parts = <String>[];
      if (age is num) {
        parts.add('Age: ${_age(age.toInt())}${data['ageApproximate'] == true ? ' (approx.)' : ''}');
      }
      if (weight is num) {
        parts.add('Weight: ${weight.toStringAsFixed(weight % 1 == 0 ? 0 : 1)} kg'
            '${data['affectedAnimals'] is num && data['affectedAnimals'] > 1 ? ' (average)' : ''}');
      }
      rows.add(line(Icons.monitor_weight_outlined, parts.join('  •  ')));
    }

    final t = data['treatmentGiven'];
    if (t is Map && (t['drug'] ?? '').toString().isNotEmpty) {
      final d = (t['date'] as Timestamp?)?.toDate();
      final bits = <String>[
        t['drug'].toString(),
        if ((t['dose'] ?? '').toString().isNotEmpty) 'dose ${t['dose']}',
        if (d != null) 'given ${_fmtDate(d)}',
      ];
      rows.add(line(Icons.medication_outlined, 'Already treated: ${bits.join(', ')}',
          c: Colors.deepPurple));
    } else if (data.containsKey('treatmentGiven') && t == null) {
      rows.add(line(Icons.medication_outlined, 'No treatment given yet'));
    }

    final h = (data['medicalHistory'] ?? '').toString().trim();
    if (h.isNotEmpty) rows.add(line(Icons.history, 'History: $h'));

    if (rows.isEmpty) return const SizedBox.shrink();
    return Padding(
      padding: const EdgeInsets.only(top: 6),
      child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: rows),
    );
  }
}

/// Red "Overdue" badge, shown on reports still pending after 48 hours.
class OverdueBadge extends StatelessWidget {
  const OverdueBadge({super.key});
  @override
  Widget build(BuildContext context) => Container(
        margin: const EdgeInsets.only(top: 6),
        padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
        decoration: BoxDecoration(
          color: Colors.red.withOpacity(0.1),
          borderRadius: BorderRadius.circular(12),
          border: Border.all(color: Colors.red),
        ),
        child: const Row(mainAxisSize: MainAxisSize.min, children: [
          Icon(Icons.schedule, size: 14, color: Colors.red),
          SizedBox(width: 4),
          Text('Overdue: no officer action for over 48 hours',
              style: TextStyle(color: Colors.red, fontSize: 12, fontWeight: FontWeight.bold)),
        ]),
      );
}
