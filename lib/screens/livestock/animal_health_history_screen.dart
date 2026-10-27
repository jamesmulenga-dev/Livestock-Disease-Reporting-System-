import 'package:flutter/material.dart';
import 'package:cloud_firestore/cloud_firestore.dart';
import 'record_vaccination_screen.dart';
import 'record_pregnancy_screen.dart';
import 'record_birth_screen.dart';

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
    return DefaultTabController(
      length: 3,
      child: Scaffold(
        appBar: AppBar(
          backgroundColor: primaryColor,
          title: const Text(
            'Health History',
            style: TextStyle(color: Colors.white),
          ),
          iconTheme: const IconThemeData(color: Colors.white),
          bottom: const TabBar(
            indicatorColor: Colors.white,
            labelColor: Colors.white,
            unselectedLabelColor: Colors.white70,
            isScrollable: true,
            tabs: [
              Tab(icon: Icon(Icons.medical_information), text: 'Health Reports'),
              Tab(icon: Icon(Icons.vaccines), text: 'Vaccinations'),
              Tab(icon: Icon(Icons.pregnant_woman), text: 'Pregnancy'),
            ],
          ),
        ),
        body: Column(
          children: [
            _buildAnimalHeader(),
            Expanded(
              child: TabBarView(
                children: [
                  _buildHealthReportsTab(),
                  _buildVaccinationsTab(),
                  _PregnancyTab(animalId: animalId, animalData: animalData),
                ],
              ),
            ),
          ],
        ),
        floatingActionButton: FloatingActionButton.extended(
          backgroundColor: primaryColor,
          foregroundColor: Colors.white,
          icon: const Icon(Icons.vaccines),
          label: const Text('Record Vaccination'),
          onPressed: () {
            Navigator.push(
              context,
              MaterialPageRoute(
                builder: (context) => RecordVaccinationScreen(
                  animalId: animalId,
                  animalData: animalData,
                ),
              ),
            );
          },
        ),
      ),
    );
  }

  Widget _buildHealthReportsTab() {
    return StreamBuilder<QuerySnapshot>(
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
    );
  }

  Widget _buildVaccinationsTab() {
    return StreamBuilder<QuerySnapshot>(
      stream: FirebaseFirestore.instance
          .collection('vaccinations')
          .where('animalId', isEqualTo: animalId)
          .orderBy('dateAdministered', descending: true)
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
                'No vaccinations have been recorded for this animal yet.',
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
            return _vaccinationEntry(data);
          },
        );
      },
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
                  style: const TextStyle(fontSize: 16, fontWeight: FontWeight.bold),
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
      case 'Poultry':
        return Icons.egg;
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
                    BoxShadow(color: statusColor.withOpacity(0.4), blurRadius: 4),
                  ],
                ),
              ),
              if (!isLast)
                Expanded(child: Container(width: 2, color: Colors.grey.shade300)),
            ],
          ),
          const SizedBox(width: 12),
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
                            padding:
                                const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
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
                              style: const TextStyle(fontSize: 11, color: Colors.grey),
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
                                      label:
                                          Text(s, style: const TextStyle(fontSize: 11)),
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
                        style: const TextStyle(fontSize: 11, color: Colors.grey),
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

  Widget _vaccinationEntry(Map<String, dynamic> data) {
    final vaccineName = data['vaccineName'] ?? 'Unknown';
    final batchNumber = data['batchNumber'] ?? 'N/A';
    final doseNumber = data['doseNumber'] ?? 1;
    final dateAdministered = (data['dateAdministered'] as Timestamp?)?.toDate();
    final nextDueDate = (data['nextDueDate'] as Timestamp?)?.toDate();
    final superseded = data['superseded'] == true;

    String statusLabel;
    Color statusColor;
    final now = DateTime.now();

    if (superseded) {
      statusLabel = 'Completed';
      statusColor = Colors.green;
    } else if (nextDueDate == null) {
      statusLabel = 'Course Complete';
      statusColor = Colors.green;
    } else if (nextDueDate.isBefore(now)) {
      statusLabel = 'Overdue';
      statusColor = Colors.red;
    } else if (nextDueDate.difference(now).inDays <= 7) {
      statusLabel = 'Due Soon';
      statusColor = Colors.orange;
    } else {
      statusLabel = 'Scheduled';
      statusColor = Colors.blue;
    }

    return Card(
      margin: const EdgeInsets.only(bottom: 12),
      elevation: 1.5,
      child: Padding(
        padding: const EdgeInsets.all(12),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              mainAxisAlignment: MainAxisAlignment.spaceBetween,
              children: [
                Expanded(
                  child: Text(
                    '$vaccineName (Dose $doseNumber)',
                    style: const TextStyle(
                        fontWeight: FontWeight.bold, fontSize: 14, color: primaryColor),
                  ),
                ),
                Container(
                  padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
                  decoration: BoxDecoration(
                    color: statusColor.withOpacity(0.15),
                    borderRadius: BorderRadius.circular(12),
                  ),
                  child: Text(
                    statusLabel,
                    style: TextStyle(
                        color: statusColor, fontSize: 11, fontWeight: FontWeight.bold),
                  ),
                ),
              ],
            ),
            const SizedBox(height: 8),
            Text('Vaccine lot number: $batchNumber', style: const TextStyle(fontSize: 13)),
            if (dateAdministered != null)
              Padding(
                padding: const EdgeInsets.only(top: 4),
                child: Text(
                  'Administered: ${dateAdministered.day}/${dateAdministered.month}/${dateAdministered.year}',
                  style: const TextStyle(fontSize: 12, color: Colors.grey),
                ),
              ),
            if (nextDueDate != null && !superseded)
              Padding(
                padding: const EdgeInsets.only(top: 2),
                child: Text(
                  'Next due: ${nextDueDate.day}/${nextDueDate.month}/${nextDueDate.year}',
                  style: TextStyle(
                      fontSize: 12, color: statusColor, fontWeight: FontWeight.w600),
                ),
              ),
          ],
        ),
      ),
    );
  }
}

class _PregnancyTab extends StatelessWidget {
  final String animalId;
  final Map<String, dynamic> animalData;

  const _PregnancyTab({required this.animalId, required this.animalData});

  static const Color primaryColor = Color(0xFF1F4E79);
  static const List<String> mammalSpecies = ['Cattle', 'Goat', 'Sheep', 'Pig'];

  @override
  Widget build(BuildContext context) {
    final species = animalData['species'] as String? ?? '';

    if (!mammalSpecies.contains(species)) {
      return Center(
        child: Padding(
          padding: const EdgeInsets.all(24),
          child: Text(
            'Pregnancy tracking applies to mammals only and is not used for $species.',
            textAlign: TextAlign.center,
            style: const TextStyle(color: Colors.grey),
          ),
        ),
      );
    }

    return StreamBuilder<QuerySnapshot>(
      stream: FirebaseFirestore.instance
          .collection('pregnancies')
          .where('animalId', isEqualTo: animalId)
          .orderBy('matingDate', descending: true)
          .snapshots(),
      builder: (context, snapshot) {
        if (snapshot.connectionState == ConnectionState.waiting) {
          return const Center(child: CircularProgressIndicator());
        }
        if (snapshot.hasError) {
          return Center(child: Text('Error: ${snapshot.error}'));
        }

        final docs = snapshot.data?.docs ?? [];
        final hasActivePregnancy =
            docs.isNotEmpty && (docs.first.data() as Map)['status'] == 'Pregnant';

        return Column(
          children: [
            Padding(
              padding: const EdgeInsets.all(16),
              child: SizedBox(
                width: double.infinity,
                height: 48,
                child: ElevatedButton.icon(
                  style: ElevatedButton.styleFrom(
                    backgroundColor: primaryColor,
                    foregroundColor: Colors.white,
                  ),
                  icon: Icon(hasActivePregnancy ? Icons.child_care : Icons.add),
                  label: Text(hasActivePregnancy
                      ? 'Record Birth'
                      : 'Record New Pregnancy'),
                  onPressed: () {
                    if (hasActivePregnancy) {
                      Navigator.push(
                        context,
                        MaterialPageRoute(
                          builder: (context) => RecordBirthScreen(
                            pregnancyId: docs.first.id,
                            animalId: animalId,
                            animalData: animalData,
                          ),
                        ),
                      );
                    } else {
                      Navigator.push(
                        context,
                        MaterialPageRoute(
                          builder: (context) => RecordPregnancyScreen(
                            animalId: animalId,
                            animalData: animalData,
                          ),
                        ),
                      );
                    }
                  },
                ),
              ),
            ),
            Expanded(
              child: docs.isEmpty
                  ? const Center(
                      child: Padding(
                        padding: EdgeInsets.all(24),
                        child: Text(
                          'No pregnancy records for this animal yet.',
                          textAlign: TextAlign.center,
                          style: TextStyle(color: Colors.grey),
                        ),
                      ),
                    )
                  : ListView.builder(
                      padding: const EdgeInsets.symmetric(horizontal: 16),
                      itemCount: docs.length,
                      itemBuilder: (context, index) {
                        final data = docs[index].data() as Map<String, dynamic>;
                        return _pregnancyEntry(data);
                      },
                    ),
            ),
          ],
        );
      },
    );
  }

  Widget _pregnancyEntry(Map<String, dynamic> data) {
    final status = data['status'] ?? 'Pregnant';
    final matingDate = (data['matingDate'] as Timestamp?)?.toDate();
    final presumedDelivery = (data['presumedDeliveryDate'] as Timestamp?)?.toDate();
    final actualDelivery = (data['actualDeliveryDate'] as Timestamp?)?.toDate();
    final numberBorn = data['numberBorn'];
    final isPregnant = status == 'Pregnant';

    return Card(
      margin: const EdgeInsets.only(bottom: 12),
      elevation: 1.5,
      child: Padding(
        padding: const EdgeInsets.all(12),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              mainAxisAlignment: MainAxisAlignment.spaceBetween,
              children: [
                Text(
                  status,
                  style: TextStyle(
                    fontWeight: FontWeight.bold,
                    color: isPregnant ? Colors.orange : Colors.green,
                  ),
                ),
                if (matingDate != null)
                  Text(
                    'Mated: ${matingDate.day}/${matingDate.month}/${matingDate.year}',
                    style: const TextStyle(fontSize: 11, color: Colors.grey),
                  ),
              ],
            ),
            const SizedBox(height: 6),
            if (isPregnant && presumedDelivery != null)
              Text(
                'Presumed delivery: ${presumedDelivery.day}/${presumedDelivery.month}/${presumedDelivery.year}',
                style: const TextStyle(fontSize: 13),
              ),
            if (!isPregnant && actualDelivery != null) ...[
              Text(
                'Delivered: ${actualDelivery.day}/${actualDelivery.month}/${actualDelivery.year}',
                style: const TextStyle(fontSize: 13),
              ),
              if (numberBorn != null)
                Text('Number born: $numberBorn', style: const TextStyle(fontSize: 13)),
            ],
          ],
        ),
      ),
    );
  }
}