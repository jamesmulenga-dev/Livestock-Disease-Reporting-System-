import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:flutter/material.dart';
import 'package:url_launcher/url_launcher.dart';

import '../theme/app_theme.dart';

const _officerRoles = ['Camp Animal Health Officer', 'District Veterinary Officer'];

/// Shows the camp and district officers for the farmer's district with a
/// Call button, so a farmer can reach a vet quickly.
class MyOfficersCard extends StatelessWidget {
  final String district;
  const MyOfficersCard({super.key, required this.district});

  Future<void> _call(BuildContext context, String phone) async {
    final number = phone.replaceAll(RegExp(r'[^0-9+]'), '');
    final ok = await launchUrl(Uri(scheme: 'tel', path: number));
    if (!ok && context.mounted) {
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text('Could not start a call. The number is $phone')),
      );
    }
  }

  @override
  Widget build(BuildContext context) {
    if (district.isEmpty) return const SizedBox.shrink();
    return StreamBuilder<QuerySnapshot<Map<String, dynamic>>>(
      stream: FirebaseFirestore.instance
          .collection('users')
          .where('district', isEqualTo: district)
          .where('role', whereIn: _officerRoles)
          .snapshots(),
      builder: (context, snap) {
        final docs = snap.data?.docs.map((d) => d.data()).toList() ?? [];
        // District Veterinary Officer first
        docs.sort((a, b) => (b['role'] == 'District Veterinary Officer' ? 1 : 0)
            .compareTo(a['role'] == 'District Veterinary Officer' ? 1 : 0));
        if (docs.isEmpty) return const SizedBox.shrink();

        return Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            const Padding(
              padding: EdgeInsets.only(bottom: 10),
              child: Text('Your vet officers',
                  style: TextStyle(
                      fontSize: 16, fontWeight: FontWeight.bold, color: AppTheme.ink)),
            ),
            AppCard(
              padding: const EdgeInsets.symmetric(vertical: 4),
              child: Column(
                children: [
                  for (var i = 0; i < docs.length && i < 4; i++) ...[
                    if (i > 0) const Divider(height: 1),
                    ListTile(
                      leading: const CircleAvatar(
                        backgroundColor: Color(0xFFDCE8F5),
                        child: Icon(Icons.medical_services_outlined, color: AppTheme.primary),
                      ),
                      title: Text((docs[i]['name'] ?? 'Officer').toString(),
                          style: const TextStyle(fontWeight: FontWeight.w600)),
                      subtitle: Text(
                        '${docs[i]['role'] == 'District Veterinary Officer' ? 'District Veterinary Officer' : 'Camp Animal Health Officer'}\n${docs[i]['phone'] ?? ''}',
                      ),
                      isThreeLine: true,
                      trailing: (docs[i]['phone'] ?? '').toString().isEmpty
                          ? null
                          : IconButton.filled(
                              icon: const Icon(Icons.call),
                              tooltip: 'Call',
                              onPressed: () => _call(context, docs[i]['phone'].toString()),
                            ),
                    ),
                  ],
                ],
              ),
            ),
            const SizedBox(height: 20),
          ],
        );
      },
    );
  }
}