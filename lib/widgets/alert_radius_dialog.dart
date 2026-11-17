import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:firebase_auth/firebase_auth.dart';
import 'package:flutter/material.dart';

String _docId(String district) => district
    .toLowerCase()
    .replaceAll(' ', '_')
    .replaceAll(RegExp(r'[^a-z0-9_]'), '');

/// Lets a District Veterinary Officer choose how far from an outbreak
/// farmers and officers are notified. 0 = whole district.
Future<void> showAlertRadiusDialog(BuildContext context, String district) async {
  final ref =
      FirebaseFirestore.instance.collection('alert_settings').doc(_docId(district));
  double current = 0;
  try {
    final snap = await ref.get();
    current = ((snap.data()?['radiusKm'] ?? 0) as num).toDouble();
  } catch (_) {}
  if (!context.mounted) return;

  const options = <double>[0, 5, 10, 25, 50, 100];
  double selected = options.contains(current) ? current : 0;

  final saved = await showDialog<double>(
    context: context,
    builder: (ctx) => StatefulBuilder(
      builder: (ctx, setS) => AlertDialog(
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(16)),
        title: const Text('Alert radius'),
        content: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(
              'When an outbreak is detected in $district, farmers and officers '
              'within this distance of the affected area are notified. Officers '
              'in $district are always notified.',
              style: const TextStyle(fontSize: 13),
            ),
            const SizedBox(height: 16),
            DropdownButtonFormField<double>(
              value: selected,
              isExpanded: true,
              decoration: const InputDecoration(
                labelText: 'Notify within',
                border: OutlineInputBorder(),
              ),
              items: options
                  .map((r) => DropdownMenuItem(
                        value: r,
                        child: Text(r == 0 ? 'Whole district (no radius)' : '${r.toStringAsFixed(0)} km'),
                      ))
                  .toList(),
              onChanged: (v) => setS(() => selected = v ?? 0),
            ),
          ],
        ),
        actions: [
          TextButton(onPressed: () => Navigator.pop(ctx), child: const Text('Cancel')),
          ElevatedButton(
            onPressed: () => Navigator.pop(ctx, selected),
            style: ElevatedButton.styleFrom(
              backgroundColor: const Color(0xFF1F4E79),
              foregroundColor: Colors.white,
            ),
            child: const Text('Save'),
          ),
        ],
      ),
    ),
  );
  if (saved == null || !context.mounted) return;

  final messenger = ScaffoldMessenger.of(context);
  try {
    await ref.set({
      'district': district,
      'radiusKm': saved,
      'updatedBy': FirebaseAuth.instance.currentUser?.uid,
      'updatedAt': FieldValue.serverTimestamp(),
    });
    messenger.showSnackBar(SnackBar(
      content: Text(saved == 0
          ? 'Alerts will go to the whole district.'
          : 'Alerts will go to people within ${saved.toStringAsFixed(0)} km.'),
      backgroundColor: Colors.green,
    ));
  } catch (e) {
    messenger.showSnackBar(SnackBar(
      content: Text('Could not save radius: $e'),
      backgroundColor: Colors.red,
    ));
  }
}