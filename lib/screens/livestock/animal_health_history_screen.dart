import 'package:flutter/material.dart';
import 'package:cloud_firestore/cloud_firestore.dart';

class AnimalHealthHistoryScreen extends StatelessWidget {
  final String animalId;
  final Map<String, dynamic> animalData;

  const AnimalHealthHistoryScreen({
    super.key,
    required this.animalId,
    required this.animalData,
  });

  static const Color primaryColor = Color(0xFF1F4E79);
  static const Color secondaryColor = Color(0xFF2E75B6);

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(
        backgroundColor: primaryColor,
        title: const Text(
          'Health History',
          style: TextStyle(color: Colors.white),
        ),
        iconTheme: const IconThemeData(color: Colors.white),
      ),
      body: Column(
        children: [
          _buildAnimalHeader(),
          Expanded(
            child: StreamBuilder<QuerySnapshot>(
              stream: FirebaseFirestore.instance
                  .collection('health_reports')
                  .where('animalId', isEqualTo: animalId)
                  .orderBy('createdAt', descending: true)
                  .snapshots(),
              builder: (context, snapshot) {
                if (snapshot.connectionState == ConnectionState.waiting) {
                  return const Center(child: CircularProgressIndicator());
                }
                if (snapshot.hasError) {
                  return Center(child: Text('Error: ${snapshot.error}'));
                }

                final docs = snapshot.data?.docs ?? [];
                if (docs.isEmpty) {
                  return const Center(
                    child: Padding(
                      padding: EdgeInsets.all(24),
                      child: Text(
                        'No health reports have been submitted for this animal yet.',
                        textAlign: TextAlign.center,
                        style: TextStyle(color: Colors.grey),
                      ),
                    ),
                  );
                }

                return ListView.builder(
                  padding: const EdgeInsets.all(12),
                  itemCount: docs.length,
                  itemBuilder: (context, index) {
                    final data = docs[index].data() as Map<String, dynamic>;
                    final isLast = index == docs.length - 1;
                    return _timelineEntry(data, isLast);
                  },
                );
              },
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildAnimalHeader() {
    return Container(
      width: double.infinity,
      padding: const EdgeInsets.all(16),
      color: secondaryColor.withOpacity(0.08),
      child: Row(
        children: [
          CircleAvatar(
            radius: 28,
            backgroundColor: primaryColor,
            child: Icon(
              _speciesIcon(animalData['species']),
              color: Colors.white,
              size: 28,
            ),
          ),
          const SizedBox(width: 12),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  '${animalData['species'] ?? 'Unknown'} — Tag #${animalData['tagNumber'] ?? 'N/A'}',
                  style: const TextStyle(
                      fontSize: 16, fontWeight: FontWeight.bold),
                ),
                const SizedBox(height: 2),
                Text(
                  '${animalData['breed'] ?? 'Unknown breed'} • '
                  '${animalData['sex'] ?? '-'} • '
                  '${animalData['age'] ?? '-'} months',
                  style: const TextStyle(fontSize: 13, color: Colors.grey),
                ),
                const SizedBox(height: 2),
                Text(
                  'Current status: ${animalData['healthStatus'] ?? 'Healthy'}',
                  style: TextStyle(
                    fontSize: 13,
                    fontWeight: FontWeight.w600,
                    color: animalData['healthStatus'] == 'Healthy'
                        ? Colors.green
                        : Colors.orange,
                  ),
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }

  IconData _speciesIcon(String? species) {
    switch (species) {
      case 'Cattle':
        return Icons.pets;
      case 'Poultry':
        return Icons.egg;
      case 'Pig':
        return Icons.pets;
      case 'Goat':
      case 'Sheep':
        return Icons.pets;
      default:
        return Icons.pets;
    }
  }

  Widget _timelineEntry(Map<String, dynamic> data, bool isLast) {
    final status = data['status'] ?? 'Pending';
    final symptoms = (data['symptoms'] as List?)?.cast<String>() ?? [];
    final createdAt = (data['createdAt'] as Timestamp?)?.toDate();

    Color statusColor;
    switch (status) {
      case 'Escalated':
        statusColor = Colors.red;
        break;
      case 'Verified':
        statusColor = Colors.blue;
        break;
      case 'Resolved':
        statusColor = Colors.green;
        break;
      default:
        statusColor = Colors.orange;
    }

    return IntrinsicHeight(
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          // Timeline rail
          Column(
            children: [
              Container(
                width: 14,
                height: 14,
                margin: const EdgeInsets.only(top: 4),
                decoration: BoxDecoration(
                  color: statusColor,
                  shape: BoxShape.circle,
                  border: Border.all(color: Colors.white, width: 2),
                  boxShadow: [
                    BoxShadow(
                      color: statusColor.withOpacity(0.4),
                      blurRadius: 4,
                    ),
                  ],
                ),
              ),
              if (!isLast)
                Expanded(
                  child: Container(
                    width: 2,
                    color: Colors.grey.shade300,
                  ),
                ),
            ],
          ),
          const SizedBox(width: 12),
          // Report card
          Expanded(
            child: Padding(
              padding: const EdgeInsets.only(bottom: 16),
              child: Card(
                elevation: 1.5,
                child: Padding(
                  padding: const EdgeInsets.all(12),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Row(
                        mainAxisAlignment: MainAxisAlignment.spaceBetween,
                        children: [
                          Container(
                            padding: const EdgeInsets.symmetric(
                                horizontal: 8, vertical: 3),
                            decoration: BoxDecoration(
                              color: statusColor.withOpacity(0.15),
                              borderRadius: BorderRadius.circular(12),
                            ),
                            child: Text(
                              status,
                              style: TextStyle(
                                color: statusColor,
                                fontSize: 12,
                                fontWeight: FontWeight.bold,
                              ),
                            ),
                          ),
                          if (createdAt != null)
                            Text(
                              '${createdAt.day}/${createdAt.month}/${createdAt.year}',
                              style: const TextStyle(
                                  fontSize: 11, color: Colors.grey),
                            ),
                        ],
                      ),
                      const SizedBox(height: 8),
                      if (data['description'] != null &&
                          (data['description'] as String).isNotEmpty)
                        Text(data['description']),
                      if (symptoms.isNotEmpty)
                        Padding(
                          padding: const EdgeInsets.only(top: 8),
                          child: Wrap(
                            spacing: 6,
                            runSpacing: 4,
                            children: symptoms
                                .map((s) => Chip(
                                      label: Text(s,
                                          style:
                                              const TextStyle(fontSize: 11)),
                                      visualDensity: VisualDensity.compact,
                                      backgroundColor: Colors.grey.shade100,
                                    ))
                                .toList(),
                          ),
                        ),
                      const SizedBox(height: 6),
                      Text(
                        'Affected animals: ${data['affectedAnimals'] ?? 1}'
                        '${data['source'] == 'USSD' ? ' • via USSD' : ''}',
                        style:
                            const TextStyle(fontSize: 11, color: Colors.grey),
                      ),
                    ],
                  ),
                ),
              ),
            ),
          ),
        ],
      ),
    );
  }
}