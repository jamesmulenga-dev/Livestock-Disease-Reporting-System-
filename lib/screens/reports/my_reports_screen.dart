import 'package:flutter/material.dart';
import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:firebase_auth/firebase_auth.dart';
import '../../theme/app_theme.dart';
import '../../widgets/report_advice.dart';
import '../../widgets/report_photos.dart';

class MyReportsScreen extends StatelessWidget {
  const MyReportsScreen({super.key});

  Color _statusColor(String status) {
    switch (status) {
      case 'Pending':
        return Colors.orange;
      case 'Verified':
        return Colors.green;
      case 'Escalated':
        return Colors.red;
      case 'Resolved':
        return Colors.blue;
      default:
        return Colors.grey;
    }
  }

  @override
  Widget build(BuildContext context) {
    final uid = FirebaseAuth.instance.currentUser?.uid;

    // No Scaffold/AppBar here: this screen is a tab in FarmerDashboard.
    return StreamBuilder<QuerySnapshot>(
      stream: FirebaseFirestore.instance
          .collection('health_reports')
          .where('ownerId', isEqualTo: uid)
          .orderBy('createdAt', descending: true)
          .snapshots(),
      builder: (context, snapshot) {
        if (snapshot.connectionState == ConnectionState.waiting) {
          return const Center(child: CircularProgressIndicator());
        }
        if (snapshot.hasError) {
          return Center(
            child: Padding(
              padding: const EdgeInsets.all(24),
              child: Text('Error loading reports:\n${snapshot.error}',
                  textAlign: TextAlign.center),
            ),
          );
        }
        if (!snapshot.hasData || snapshot.data!.docs.isEmpty) {
          return Center(
            child: Column(
              mainAxisAlignment: MainAxisAlignment.center,
              children: [
                Icon(Icons.article_outlined, size: 80, color: Colors.grey[300]),
                const SizedBox(height: 16),
                Text('No reports submitted yet',
                    style: TextStyle(color: Colors.grey[500], fontSize: 16)),
                const SizedBox(height: 8),
                Text('Tap New Report to tell your vet officer about a sick animal',
                    textAlign: TextAlign.center,
                    style: TextStyle(color: Colors.grey[400], fontSize: 13)),
              ],
            ),
          );
        }

        final reports = snapshot.data!.docs;
        return ListView.builder(
          padding: const EdgeInsets.fromLTRB(16, 16, 16, 90),
          itemCount: reports.length,
          itemBuilder: (context, index) {
            final data = reports[index].data() as Map<String, dynamic>;
            final status = (data['status'] ?? 'Pending').toString();
            final species = data['animalSpecies'] ?? 'Unknown';
            final tag = data['animalTagNumber'] ?? 'N/A';
            final symptoms = List<String>.from(data['symptoms'] ?? []);
            final affected = data['affectedAnimals'] ?? 1;
            final severity = data['severity'];
            final color = _statusColor(status);

            return Padding(
              padding: const EdgeInsets.only(bottom: 12),
              child: AppCard(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Row(
                      mainAxisAlignment: MainAxisAlignment.spaceBetween,
                      children: [
                        Expanded(
                          child: Text(
                            tag == 'Group' ? '$species (group)' : '$species — Tag: $tag',
                            style: const TextStyle(
                                fontWeight: FontWeight.bold,
                                fontSize: 15,
                                color: AppTheme.primary),
                          ),
                        ),
                        Container(
                          padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
                          decoration: BoxDecoration(
                            color: color.withOpacity(0.1),
                            borderRadius: BorderRadius.circular(20),
                            border: Border.all(color: color),
                          ),
                          child: Text(status,
                              style: TextStyle(
                                  color: color, fontSize: 12, fontWeight: FontWeight.bold)),
                        ),
                      ],
                    ),
                    const SizedBox(height: 8),
                    Text(
                      '$affected animal(s) affected${severity != null ? ' · $severity' : ''}',
                      style: TextStyle(color: Colors.grey[600], fontSize: 13),
                    ),
                    if (data['photoUrls'] is List && (data['photoUrls'] as List).isNotEmpty) ...[
                      const SizedBox(height: 8),
                      ReportPhotos(urls: List<String>.from(data['photoUrls'])),
                    ],
                    const SizedBox(height: 6),
                    Wrap(
                      spacing: 6,
                      runSpacing: 4,
                      children: symptoms
                          .take(3)
                          .map((s) => Chip(
                                label: Text(s, style: const TextStyle(fontSize: 11)),
                                backgroundColor: AppTheme.primary.withOpacity(0.08),
                                side: BorderSide.none,
                                padding: EdgeInsets.zero,
                                materialTapTargetSize: MaterialTapTargetSize.shrinkWrap,
                              ))
                          .toList(),
                    ),
                    if (symptoms.length > 3)
                      Text('+${symptoms.length - 3} more symptoms',
                          style: TextStyle(color: Colors.grey[500], fontSize: 12)),
                    ReportTimeline(data: data),
                    AdviceBox(data: data),
                  ],
                ),
              ),
            );
          },
        );
      },
    );
  }
}