import 'package:flutter/material.dart';
import 'package:cloud_firestore/cloud_firestore.dart';
import '../../models/batch_helpers.dart';
import 'animal_health_history_screen.dart';
import 'record_batch_vaccination_screen.dart';

class BatchDetailScreen extends StatelessWidget {
  final String batchId;

  const BatchDetailScreen({super.key, required this.batchId});

  static const Color primaryColor = Color(0xFF1F4E79);
  static const Color secondaryColor = Color(0xFF2E75B6);

  Widget _plain(Widget body) => Scaffold(
        appBar: AppBar(
          backgroundColor: primaryColor,
          foregroundColor: Colors.white,
          title: const Text('Batch Details'),
        ),
        body: body,
      );

  @override
  Widget build(BuildContext context) {
    return StreamBuilder<DocumentSnapshot>(
      stream: FirebaseFirestore.instance
          .collection('batches')
          .doc(batchId)
          .snapshots(),
      builder: (context, snap) {
        if (snap.hasError) {
          return _plain(Center(child: Text('Error: ${snap.error}')));
        }
        if (snap.connectionState == ConnectionState.waiting) {
          return _plain(const Center(child: CircularProgressIndicator()));
        }
        if (!snap.hasData || !snap.data!.exists) {
          return _plain(const Center(child: Text('This batch no longer exists.')));
        }

        final batch = snap.data!.data() as Map<String, dynamic>;

        return DefaultTabController(
          length: 2,
          child: Scaffold(
            appBar: AppBar(
              backgroundColor: primaryColor,
              foregroundColor: Colors.white,
              title: const Text('Batch Details'),
              bottom: const TabBar(
                indicatorColor: Colors.white,
                labelColor: Colors.white,
                unselectedLabelColor: Colors.white70,
                tabs: [
                  Tab(icon: Icon(Icons.vaccines), text: 'Vaccinations'),
                  Tab(icon: Icon(Icons.pets), text: 'Animals'),
                ],
              ),
            ),
            body: Column(
              children: [
                _header(batch),
                Expanded(
                  child: TabBarView(
                    children: [
                      _vaccinationList(batch),
                      _membersTab(context, batch),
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
                    builder: (_) => RecordBatchVaccinationScreen(
                      batchId: batchId,
                      batchData: batch,
                    ),
                  ),
                );
              },
            ),
          ),
        );
      },
    );
  }

  Widget _header(Map<String, dynamic> batch) {
    final count = (batch['animalCount'] as num?)?.toInt() ?? 0;
    final births = (batch['births'] as List?)?.length ?? 0;
    final isFlock = batch['batchType'] == 'flock';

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
              isFlock ? Icons.groups : Icons.child_care,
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
                  batchTitle(batch),
                  style: const TextStyle(fontSize: 16, fontWeight: FontWeight.bold),
                ),
                const SizedBox(height: 2),
                Text(
                  isFlock
                      ? '$count animals'
                      : '$count animals • $births birth(s) recorded',
                  style: const TextStyle(fontSize: 13, color: Colors.grey),
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }

  // ── Members (individual animals in this batch) ──────────────────────────
  int _tagNumber(String tag) {
    final m = RegExp(r'(\d+)$').firstMatch(tag);
    return m != null ? int.parse(m.group(1)!) : 0;
  }

  Widget _membersTab(BuildContext context, Map<String, dynamic> batch) {
    if (batch['batchType'] == 'flock') {
      return const Center(
        child: Padding(
          padding: EdgeInsets.all(24),
          child: Text(
            'This flock is tracked as a group, so it has no individual animal records.',
            textAlign: TextAlign.center,
            style: TextStyle(color: Colors.grey),
          ),
        ),
      );
    }

    return StreamBuilder<QuerySnapshot>(
      stream: FirebaseFirestore.instance
          .collection('animals')
          .where('ownerId', isEqualTo: batch['ownerId'])
          .where('batchId', isEqualTo: batchId)
          .snapshots(),
      builder: (context, snapshot) {
        if (snapshot.connectionState == ConnectionState.waiting) {
          return const Center(child: CircularProgressIndicator());
        }
        if (snapshot.hasError) {
          return Center(child: Text('Error: ${snapshot.error}'));
        }

        final docs = (snapshot.data?.docs ?? []).toList();

        if (docs.isEmpty) {
          return const Center(
            child: Padding(
              padding: EdgeInsets.all(24),
              child: Text(
                'No individual animal records in this batch. It was recorded '
                'before individual tracking was added, so it is tracked as a group.',
                textAlign: TextAlign.center,
                style: TextStyle(color: Colors.grey),
              ),
            ),
          );
        }

        docs.sort((a, b) {
          final ta = ((a.data() as Map<String, dynamic>)['tagNumber'] ?? '')
              .toString();
          final tb = ((b.data() as Map<String, dynamic>)['tagNumber'] ?? '')
              .toString();
          final byNumber = _tagNumber(ta).compareTo(_tagNumber(tb));
          return byNumber != 0 ? byNumber : ta.compareTo(tb);
        });

        return ListView.builder(
          padding: const EdgeInsets.all(12),
          itemCount: docs.length,
          itemBuilder: (context, index) {
            final doc = docs[index];
            final data = doc.data() as Map<String, dynamic>;
            final tag = data['tagNumber'] ?? 'N/A';
            final sex = data['sex'] ?? 'Unknown';
            final mother = data['motherTag'] ?? 'unknown';
            final father = data['fatherTag'] ?? 'unknown';

            return Card(
              margin: const EdgeInsets.only(bottom: 10),
              elevation: 1.5,
              child: ListTile(
                leading: const CircleAvatar(
                  backgroundColor: primaryColor,
                  child: Icon(Icons.pets, color: Colors.white, size: 18),
                ),
                title: Text(
                  'Tag $tag',
                  style: const TextStyle(fontWeight: FontWeight.bold),
                ),
                subtitle: Text('$sex  •  Mother: $mother  •  Father: $father'),
                trailing: const Icon(Icons.chevron_right, color: primaryColor),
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
          },
        );
      },
    );
  }

  // ── Vaccinations ────────────────────────────────────────────────────────
  Widget _vaccinationList(Map<String, dynamic> batch) {
    final batchSize = (batch['animalCount'] as num?)?.toInt() ?? 0;

    return StreamBuilder<QuerySnapshot>(
      stream: FirebaseFirestore.instance
          .collection('vaccinations')
          .where('batchId', isEqualTo: batchId)
          .snapshots(),
      builder: (context, snapshot) {
        if (snapshot.connectionState == ConnectionState.waiting) {
          return const Center(child: CircularProgressIndicator());
        }
        if (snapshot.hasError) {
          return Center(child: Text('Error: ${snapshot.error}'));
        }

        // Hide placeholders that a real dose has already replaced.
        final docs = (snapshot.data?.docs ?? []).where((d) {
          final m = d.data() as Map<String, dynamic>;
          return !(m['dateAdministered'] == null && m['superseded'] == true);
        }).toList();

        // Upcoming (not yet given) first, then newest administered first.
        docs.sort((a, b) {
          final ta = (a.data() as Map<String, dynamic>)['dateAdministered']
              as Timestamp?;
          final tb = (b.data() as Map<String, dynamic>)['dateAdministered']
              as Timestamp?;
          if (ta == null && tb != null) return -1;
          if (ta != null && tb == null) return 1;
          if (ta == null && tb == null) return 0;
          return tb!.compareTo(ta!);
        });

        if (docs.isEmpty) {
          return const Center(
            child: Padding(
              padding: EdgeInsets.all(24),
              child: Text(
                'No vaccinations recorded for this batch yet.',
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
            return _entry(data, batchSize);
          },
        );
      },
    );
  }

  Widget _entry(Map<String, dynamic> m, int batchSize) {
    final name = m['vaccineName'] ?? 'Vaccination';
    final dose = m['doseNumber'] ?? 1;
    final given = m['animalsVaccinated'] ?? batchSize;
    final sizeAtTime = m['batchSizeAtTime'] ?? batchSize;
    final lot = (m['batchNumber'] ?? '').toString();
    final adminDate = (m['dateAdministered'] as Timestamp?)?.toDate();
    final nextDue = (m['nextDueDate'] as Timestamp?)?.toDate();
    final superseded = m['superseded'] == true;
    final pending = adminDate == null;
    final now = DateTime.now();

    String statusLabel;
    Color statusColor;
    if (superseded) {
      statusLabel = 'Completed';
      statusColor = Colors.green;
    } else if (!pending && nextDue == null) {
      statusLabel = 'Course Complete';
      statusColor = Colors.green;
    } else if (nextDue == null) {
      statusLabel = 'Scheduled';
      statusColor = Colors.blue;
    } else if (nextDue.isBefore(now)) {
      statusLabel = 'Overdue';
      statusColor = Colors.red;
    } else if (nextDue.difference(now).inDays <= 7) {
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
                    pending ? '$name' : '$name (Dose $dose)',
                    style: const TextStyle(
                      fontWeight: FontWeight.bold,
                      fontSize: 14,
                      color: primaryColor,
                    ),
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
                      color: statusColor,
                      fontSize: 11,
                      fontWeight: FontWeight.bold,
                    ),
                  ),
                ),
              ],
            ),
            const SizedBox(height: 8),
            if (!pending)
              Text(
                'Vaccinated: $given of $sizeAtTime animals',
                style: const TextStyle(fontSize: 13, fontWeight: FontWeight.w600),
              ),
            if (lot.isNotEmpty)
              Padding(
                padding: const EdgeInsets.only(top: 2),
                child: Text('Vaccine lot number: $lot',
                    style: const TextStyle(fontSize: 13)),
              ),
            if (adminDate != null)
              Padding(
                padding: const EdgeInsets.only(top: 4),
                child: Text(
                  'Administered: ${fmtDate(adminDate)}',
                  style: const TextStyle(fontSize: 12, color: Colors.grey),
                ),
              ),
            if (nextDue != null && !superseded)
              Padding(
                padding: const EdgeInsets.only(top: 2),
                child: Text(
                  '${pending ? 'Due' : 'Next due'}: ${fmtDate(nextDue)}',
                  style: TextStyle(
                    fontSize: 12,
                    color: statusColor,
                    fontWeight: FontWeight.w600,
                  ),
                ),
              ),
          ],
        ),
      ),
    );
  }
}