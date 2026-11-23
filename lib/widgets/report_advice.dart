import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:firebase_auth/firebase_auth.dart';
import 'package:flutter/material.dart';

import '../theme/app_theme.dart';

const _quickAdvice = [
  'Separate the sick animals from the rest of the herd.',
  'Do not move, sell or slaughter any animals until I visit.',
  'Keep the animals in shade with clean water and feed.',
  'I will visit your farm today. Please keep the animals together.',
];

/// Lets an officer write advice to the farmer on a report. The farmer receives
/// a notification (Cloud Function notify_farmer_report_update).
Future<void> showAdviceDialog(
  BuildContext context, {
  required String reportId,
  String? existing,
}) async {
  final controller = TextEditingController(text: existing ?? '');
  final text = await showDialog<String>(
    context: context,
    builder: (ctx) => AlertDialog(
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(16)),
      title: const Text('Advise the farmer'),
      content: SingleChildScrollView(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            TextField(
              controller: controller,
              maxLines: 4,
              maxLength: 400,
              decoration: const InputDecoration(
                hintText: 'Write short, clear advice the farmer can act on now',
              ),
            ),
            const SizedBox(height: 4),
            const Text('Quick replies', style: TextStyle(fontSize: 12, color: AppTheme.muted)),
            const SizedBox(height: 6),
            Wrap(
              spacing: 6,
              runSpacing: 6,
              children: [
                for (final a in _quickAdvice)
                  ActionChip(
                    label: Text(a, style: const TextStyle(fontSize: 11)),
                    onPressed: () => controller.text = a,
                  ),
              ],
            ),
          ],
        ),
      ),
      actions: [
        TextButton(onPressed: () => Navigator.pop(ctx), child: const Text('Cancel')),
        ElevatedButton(
          onPressed: () => Navigator.pop(ctx, controller.text.trim()),
          child: const Text('Send advice'),
        ),
      ],
    ),
  );
  controller.dispose();
  if (text == null || text.isEmpty) return;

  try {
    final uid = FirebaseAuth.instance.currentUser?.uid;
    String by = 'Veterinary officer';
    if (uid != null) {
      final u = await FirebaseFirestore.instance.collection('users').doc(uid).get();
      final n = u.data()?['name'];
      final r = u.data()?['role'];
      by = [if (n != null) n, if (r != null) '($r)'].join(' ');
    }
    await FirebaseFirestore.instance.collection('health_reports').doc(reportId).update({
      'officerAdvice': text,
      'adviceBy': by,
      'adviceAt': FieldValue.serverTimestamp(),
    });
    if (context.mounted) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('Advice sent to the farmer')),
      );
    }
  } catch (e) {
    if (context.mounted) {
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text('Could not send advice: $e'), backgroundColor: Colors.red),
      );
    }
  }
}

/// Officer-side: shows existing advice (if any) and a button to write or edit.
class AdviceRow extends StatelessWidget {
  final String reportId;
  final Map<String, dynamic> data;
  const AdviceRow({super.key, required this.reportId, required this.data});

  @override
  Widget build(BuildContext context) {
    final advice = data['officerAdvice'] as String?;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        if (advice != null && advice.isNotEmpty) AdviceBox(data: data),
        Align(
          alignment: Alignment.centerLeft,
          child: TextButton.icon(
            onPressed: () => showAdviceDialog(context, reportId: reportId, existing: advice),
            icon: const Icon(Icons.chat_bubble_outline, size: 18),
            label: Text(advice == null || advice.isEmpty ? 'Advise farmer' : 'Edit advice'),
          ),
        ),
      ],
    );
  }
}

/// Shows the officer's advice on a report.
class AdviceBox extends StatelessWidget {
  final Map<String, dynamic> data;
  const AdviceBox({super.key, required this.data});

  @override
  Widget build(BuildContext context) {
    final advice = data['officerAdvice'] as String?;
    if (advice == null || advice.isEmpty) return const SizedBox.shrink();
    return Container(
      width: double.infinity,
      margin: const EdgeInsets.only(top: 8, bottom: 4),
      padding: const EdgeInsets.all(12),
      decoration: BoxDecoration(
        color: const Color(0xFFE8F3FF),
        borderRadius: BorderRadius.circular(12),
        border: Border.all(color: const Color(0xFFBBD7F5)),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(children: [
            const Icon(Icons.medical_services_outlined, size: 16, color: AppTheme.primary),
            const SizedBox(width: 6),
            Expanded(
              child: Text(
                'Advice from ${data['adviceBy'] ?? 'your vet officer'}',
                style: const TextStyle(
                    fontSize: 12, fontWeight: FontWeight.w600, color: AppTheme.primary),
              ),
            ),
          ]),
          const SizedBox(height: 6),
          Text(advice, style: const TextStyle(fontSize: 14, height: 1.35)),
        ],
      ),
    );
  }
}

/// Submitted → Reviewed → Resolved, built from the report's own fields.
class ReportTimeline extends StatelessWidget {
  final Map<String, dynamic> data;
  const ReportTimeline({super.key, required this.data});

  String _d(dynamic ts) {
    if (ts is! Timestamp) return '';
    final d = ts.toDate();
    return '${d.day}/${d.month}/${d.year}';
  }

  @override
  Widget build(BuildContext context) {
    final status = (data['status'] ?? 'Pending').toString();
    final reviewed = status == 'Verified' || status == 'Escalated' || status == 'Resolved';
    final resolved = status == 'Resolved';
    final reviewLabel = status == 'Escalated'
        ? 'Escalated'
        : (status == 'Resolved' && data['reviewedAt'] == null ? 'Reviewed' : 'Verified');

    Widget step(String label, String sub, bool done, Color color) => Expanded(
          child: Column(children: [
            Icon(done ? Icons.check_circle : Icons.radio_button_unchecked,
                color: done ? color : Colors.grey.shade400, size: 22),
            const SizedBox(height: 4),
            Text(label,
                textAlign: TextAlign.center,
                style: TextStyle(
                    fontSize: 11,
                    fontWeight: done ? FontWeight.w600 : FontWeight.normal,
                    color: done ? AppTheme.ink : AppTheme.muted)),
            if (sub.isNotEmpty)
              Text(sub, style: const TextStyle(fontSize: 10, color: AppTheme.muted)),
          ]),
        );

    return Padding(
      padding: const EdgeInsets.only(top: 10),
      child: Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
        step('Submitted', _d(data['createdAt']), true, AppTheme.primary),
        step(reviewed ? reviewLabel : 'Officer review', reviewed ? _d(data['reviewedAt']) : '',
            reviewed, status == 'Escalated' ? Colors.red : Colors.green),
        step('Resolved', resolved ? _d(data['resolvedAt']) : '', resolved, Colors.blue),
      ]),
    );
  }
}