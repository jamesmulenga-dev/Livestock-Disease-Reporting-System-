import 'package:flutter/material.dart';
import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:firebase_auth/firebase_auth.dart';
import '../../models/batch_helpers.dart';
import 'batch_detail_screen.dart';
import 'record_vaccination_screen.dart';
import 'record_pregnancy_screen.dart';
import 'record_birth_screen.dart';

// ── Shared helpers ────────────────────────────────────────────────────────

String _ageText(Map<String, dynamic> data) {
  final born = (data['birthDate'] as Timestamp?)?.toDate();
  if (born == null) {
    final months = data['age'];
    return months == null ? 'Age not recorded' : '$months months';
  }
  final days = DateTime.now().difference(born).inDays;
  if (days < 14) return '$days days old';
  if (days < 84) return '${days ~/ 7} weeks old';
  return '${days ~/ 30} months old';
}

int _tagNumberOf(String tag) {
  final m = RegExp(r'(\d+)$').firstMatch(tag);
  return m != null ? int.parse(m.group(1)!) : 0;
}

// One line describing an animal's vaccination status, from its own records.
String _vaccinationSummary(String animalId, List<Map<String, dynamic>> records) {
  Map<String, dynamic>? latest;
  DateTime? latestDate;
  DateTime? nextDue;

  for (final m in records) {
    if (m['animalId'] != animalId) continue;

    final given = (m['dateAdministered'] as Timestamp?)?.toDate();
    if (given != null && (latestDate == null || given.isAfter(latestDate))) {
      latest = m;
      latestDate = given;
    }

    final due = (m['nextDueDate'] as Timestamp?)?.toDate();
    if (due != null &&
        m['superseded'] != true &&
        (nextDue == null || due.isBefore(nextDue))) {
      nextDue = due;
    }
  }

  if (latest == null && nextDue == null) return 'No vaccinations yet';

  final parts = <String>[];
  if (latest != null && latestDate != null) {
    parts.add('${latest['vaccineName'] ?? 'Vaccine'} on ${fmtDate(latestDate)}');
  }
  if (nextDue != null) parts.add('next due ${fmtDate(nextDue)}');
  return parts.join('  •  ');
}

// ── Screen ────────────────────────────────────────────────────────────────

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
    // Only the owner can record things. Officers see the same history,
    // read-only.
    final isOwner =
        animalData['ownerId'] == FirebaseAuth.instance.currentUser?.uid;

    return DefaultTabController(
      length: 4,
      child: Scaffold(
        appBar: AppBar(
          backgroundColor: primaryColor,
          title: Text(
            isOwner ? 'Health History' : 'Health History (view only)',
            style: const TextStyle(color: Colors.white),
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
              Tab(icon: Icon(Icons.account_tree), text: 'Lineage'),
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
                  _PregnancyTab(
                    animalId: animalId,
                    animalData: animalData,
                    isOwner: isOwner,
                  ),
                  _LineageTab(
                    animalId: animalId,
                    animalData: animalData,
                    isOwner: isOwner,
                  ),
                ],
              ),
            ),
          ],
        ),
        floatingActionButton: isOwner
            ? FloatingActionButton.extended(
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
              )
            : null,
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
                  '${_ageText(animalData)}',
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
                              fmtDate(createdAt),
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
    final lot = (data['batchNumber'] ?? 'N/A').toString();
    final doseNumber = data['doseNumber'] ?? 1;
    final dateAdministered = (data['dateAdministered'] as Timestamp?)?.toDate();
    final nextDueDate = (data['nextDueDate'] as Timestamp?)?.toDate();
    final superseded = data['superseded'] == true;
    final viaBatch = data['viaBatchId'] != null;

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
            Text('Vaccine lot number: $lot', style: const TextStyle(fontSize: 13)),
            if (dateAdministered != null)
              Padding(
                padding: const EdgeInsets.only(top: 4),
                child: Text(
                  'Administered: ${fmtDate(dateAdministered)}'
                  '${viaBatch ? '  •  given in a batch session' : ''}',
                  style: const TextStyle(fontSize: 12, color: Colors.grey),
                ),
              ),
            if (nextDueDate != null && !superseded)
              Padding(
                padding: const EdgeInsets.only(top: 2),
                child: Text(
                  'Next due: ${fmtDate(nextDueDate)}',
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

// ── Pregnancy tab ─────────────────────────────────────────────────────────

class _PregnancyTab extends StatelessWidget {
  final String animalId;
  final Map<String, dynamic> animalData;
  final bool isOwner;

  const _PregnancyTab({
    required this.animalId,
    required this.animalData,
    required this.isOwner,
  });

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
            if (isOwner)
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
                      padding:
                          const EdgeInsets.fromLTRB(16, 8, 16, 8),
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

    final sireType = data['sireType'];
    final sireTag = data['sireTag'];
    final warning = data['inbreedingWarning'];

    String? sireLine;
    if (sireType == 'unknown') {
      sireLine = 'Sire: Unknown';
    } else if (sireTag != null) {
      sireLine =
          'Sire: Tag $sireTag${sireType == 'external' ? ' (outside animal)' : ''}';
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
                Text(
                  status,
                  style: TextStyle(
                    fontWeight: FontWeight.bold,
                    color: isPregnant ? Colors.orange : Colors.green,
                  ),
                ),
                if (matingDate != null)
                  Text(
                    'Mated: ${fmtDate(matingDate)}',
                    style: const TextStyle(fontSize: 11, color: Colors.grey),
                  ),
              ],
            ),
            const SizedBox(height: 6),
            if (sireLine != null)
              Text(sireLine, style: const TextStyle(fontSize: 13)),
            if (warning != null)
              Padding(
                padding: const EdgeInsets.only(top: 2),
                child: Text(
                  'Recorded despite an inbreeding warning: $warning',
                  style: const TextStyle(fontSize: 12, color: Colors.orange),
                ),
              ),
            if (isPregnant && presumedDelivery != null)
              Padding(
                padding: const EdgeInsets.only(top: 2),
                child: Text(
                  'Presumed delivery: ${fmtDate(presumedDelivery)}',
                  style: const TextStyle(fontSize: 13),
                ),
              ),
            if (!isPregnant && actualDelivery != null) ...[
              Padding(
                padding: const EdgeInsets.only(top: 2),
                child: Text(
                  'Delivered: ${fmtDate(actualDelivery)}',
                  style: const TextStyle(fontSize: 13),
                ),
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

// ── Lineage tab ───────────────────────────────────────────────────────────

class _LineageTab extends StatelessWidget {
  final String animalId;
  final Map<String, dynamic> animalData;
  final bool isOwner;

  const _LineageTab({
    required this.animalId,
    required this.animalData,
    required this.isOwner,
  });

  static const Color primaryColor = Color(0xFF1F4E79);

  // Owners look up their own animals. Officers can only read animals in their
  // district, so their queries are scoped by the animal's district instead.
  Query<Map<String, dynamic>> _scopedAnimals() {
    final animals = FirebaseFirestore.instance.collection('animals');
    return isOwner
        ? animals.where('ownerId', isEqualTo: animalData['ownerId'])
        : animals.where('district', isEqualTo: animalData['district']);
  }

  Future<void> _openAnimal(BuildContext context, String id) async {
    final messenger = ScaffoldMessenger.of(context);
    try {
      final doc =
          await FirebaseFirestore.instance.collection('animals').doc(id).get();
      if (!doc.exists) {
        messenger.showSnackBar(const SnackBar(
          content: Text('This animal\'s record is no longer available'),
        ));
        return;
      }
      if (!context.mounted) return;
      Navigator.push(
        context,
        MaterialPageRoute(
          builder: (_) =>
              AnimalHealthHistoryScreen(animalId: id, animalData: doc.data()!),
        ),
      );
    } catch (_) {
      messenger.showSnackBar(const SnackBar(
        content: Text('You cannot open this animal\'s record.'),
      ));
    }
  }

  Widget _sectionTitle(String text) {
    return Padding(
      padding: const EdgeInsets.fromLTRB(4, 8, 4, 6),
      child: Text(
        text,
        style: const TextStyle(
          fontSize: 15,
          fontWeight: FontWeight.bold,
          color: primaryColor,
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    return ListView(
      padding: const EdgeInsets.all(12),
      children: [
        _sectionTitle('Parents'),
        _parentsCard(context),
        _birthCard(context),
        const SizedBox(height: 8),
        _sectionTitle('Offspring'),
        _offspringSection(context),
      ],
    );
  }

  Widget _parentRow(
    BuildContext context, {
    required String role,
    required IconData icon,
    required String? id,
    required String? tag,
    required String missingText,
  }) {
    if (id == null && tag == null) {
      return ListTile(
        dense: true,
        leading: Icon(icon, color: Colors.grey),
        title: Text(
          '$role: $missingText',
          style: const TextStyle(color: Colors.grey),
        ),
      );
    }

    return ListTile(
      dense: true,
      leading: Icon(icon, color: primaryColor),
      title: Text('$role: Tag ${tag ?? 'N/A'}'),
      subtitle: id == null ? const Text('Outside animal, not registered here') : null,
      trailing:
          id == null ? null : const Icon(Icons.chevron_right, color: primaryColor),
      onTap: id == null ? null : () => _openAnimal(context, id),
    );
  }

  Widget _parentsCard(BuildContext context) {
    final motherId = animalData['motherAnimalId'] as String?;
    final motherTag = animalData['motherTag']?.toString();
    final fatherId = animalData['fatherAnimalId'] as String?;
    final fatherTag = animalData['fatherTag']?.toString();

    return Card(
      elevation: 1.5,
      child: Column(
        children: [
          _parentRow(
            context,
            role: 'Mother',
            icon: Icons.female,
            id: motherId,
            tag: motherTag,
            missingText: 'not recorded',
          ),
          const Divider(height: 1),
          _parentRow(
            context,
            role: 'Father',
            icon: Icons.male,
            id: fatherId,
            tag: fatherTag,
            missingText: 'not recorded',
          ),
        ],
      ),
    );
  }

  Widget _birthCard(BuildContext context) {
    final born = (animalData['birthDate'] as Timestamp?)?.toDate();
    // The batch screen is for owners; officers see batches through the
    // vaccination records instead.
    final batchId = isOwner ? animalData['batchId'] as String? : null;
    if (born == null && batchId == null) return const SizedBox.shrink();

    return Padding(
      padding: const EdgeInsets.only(top: 8),
      child: Card(
        elevation: 1.5,
        child: Column(
          children: [
            if (born != null)
              ListTile(
                dense: true,
                leading: const Icon(Icons.cake, color: primaryColor),
                title: Text('Born: ${fmtDate(born)}'),
                subtitle: Text(_ageText(animalData)),
              ),
            if (born != null && batchId != null) const Divider(height: 1),
            if (batchId != null)
              ListTile(
                dense: true,
                leading: const Icon(Icons.groups, color: primaryColor),
                title: const Text('Weekly batch'),
                subtitle: const Text('Tap to see the whole batch'),
                trailing: const Icon(Icons.chevron_right, color: primaryColor),
                onTap: () {
                  Navigator.push(
                    context,
                    MaterialPageRoute(
                      builder: (_) => BatchDetailScreen(batchId: batchId),
                    ),
                  );
                },
              ),
          ],
        ),
      ),
    );
  }

  // Offspring are found through either parent field, so a registered sire
  // sees his offspring as well as a dam seeing hers.
  Widget _offspringSection(BuildContext context) {
    return StreamBuilder<QuerySnapshot>(
      stream: _scopedAnimals()
          .where('motherAnimalId', isEqualTo: animalId)
          .snapshots(),
      builder: (context, motherSnap) {
        return StreamBuilder<QuerySnapshot>(
          stream: _scopedAnimals()
              .where('fatherAnimalId', isEqualTo: animalId)
              .snapshots(),
          builder: (context, fatherSnap) {
            return StreamBuilder<QuerySnapshot>(
              stream: FirebaseFirestore.instance
                  .collection('vaccinations')
                  .where('ownerId', isEqualTo: animalData['ownerId'])
                  .snapshots(),
              builder: (context, vaccSnap) {
                if (motherSnap.hasError ||
                    fatherSnap.hasError ||
                    vaccSnap.hasError) {
                  final err =
                      motherSnap.error ?? fatherSnap.error ?? vaccSnap.error;
                  return Padding(
                    padding: const EdgeInsets.all(16),
                    child: Text('Error: $err'),
                  );
                }
                if (!motherSnap.hasData ||
                    !fatherSnap.hasData ||
                    !vaccSnap.hasData) {
                  return const Padding(
                    padding: EdgeInsets.all(24),
                    child: Center(child: CircularProgressIndicator()),
                  );
                }

                final byId = <String, QueryDocumentSnapshot>{};
                for (final d in motherSnap.data!.docs) {
                  byId[d.id] = d;
                }
                for (final d in fatherSnap.data!.docs) {
                  byId[d.id] = d;
                }
                final kids = byId.values.toList()
                  ..sort((a, b) {
                    final ta = ((a.data() as Map<String, dynamic>)['tagNumber'] ?? '')
                        .toString();
                    final tb = ((b.data() as Map<String, dynamic>)['tagNumber'] ?? '')
                        .toString();
                    final byNumber = _tagNumberOf(ta).compareTo(_tagNumberOf(tb));
                    return byNumber != 0 ? byNumber : ta.compareTo(tb);
                  });

                if (kids.isEmpty) {
                  return const Padding(
                    padding: EdgeInsets.all(16),
                    child: Text(
                      'No offspring recorded for this animal.',
                      style: TextStyle(color: Colors.grey),
                    ),
                  );
                }

                final records = vaccSnap.data!.docs
                    .map((d) => d.data() as Map<String, dynamic>)
                    .toList();

                return Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Padding(
                      padding: const EdgeInsets.only(left: 4, bottom: 6),
                      child: Text(
                        '${kids.length} offspring',
                        style: const TextStyle(fontSize: 12, color: Colors.grey),
                      ),
                    ),
                    ...kids.map((doc) {
                      final data = doc.data() as Map<String, dynamic>;
                      final tag = data['tagNumber'] ?? 'N/A';
                      final sex = data['sex'] ?? 'Unknown';

                      return Card(
                        margin: const EdgeInsets.only(bottom: 8),
                        elevation: 1.5,
                        child: ListTile(
                          isThreeLine: true,
                          leading: const CircleAvatar(
                            backgroundColor: primaryColor,
                            child: Icon(Icons.pets, color: Colors.white, size: 18),
                          ),
                          title: Text(
                            'Tag $tag',
                            style: const TextStyle(fontWeight: FontWeight.bold),
                          ),
                          subtitle: Text(
                            '$sex  •  ${_ageText(data)}\n'
                            '${_vaccinationSummary(doc.id, records)}',
                          ),
                          trailing:
                              const Icon(Icons.chevron_right, color: primaryColor),
                          onTap: () {
                            Navigator.push(
                              context,
                              MaterialPageRoute(
                                builder: (_) => AnimalHealthHistoryScreen(
                                  animalId: doc.id,
                                  animalData: data,
                                ),
                              ),
                            );
                          },
                        ),
                      );
                    }),
                  ],
                );
              },
            );
          },
        );
      },
    );
  }
}