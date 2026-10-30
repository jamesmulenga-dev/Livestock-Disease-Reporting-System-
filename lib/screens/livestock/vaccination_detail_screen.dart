import 'package:flutter/material.dart';
import 'package:cloud_firestore/cloud_firestore.dart';
import '../../models/batch_helpers.dart';
import 'animal_health_history_screen.dart';

const Color _primaryColor = Color(0xFF1F4E79);

int _tagNumberOf(String tag) {
  final m = RegExp(r'(\d+)$').firstMatch(tag);
  return m != null ? int.parse(m.group(1)!) : 0;
}

class _Status {
  final String label;
  final Color color;
  const _Status(this.label, this.color);
}

_Status _statusOf(Map<String, dynamic> m) {
  final now = DateTime.now();
  final given = m['dateAdministered'] != null;
  final due = (m['nextDueDate'] as Timestamp?)?.toDate();

  if (given) return const _Status('Vaccinated', Colors.green);
  if (due != null && due.isBefore(now)) return const _Status('Overdue', Colors.red);
  if (due != null && due.difference(now).inDays <= 7) {
    return const _Status('Due soon', Colors.orange);
  }
  return const _Status('Scheduled', Colors.blue);
}

String _stageLabel(dynamic s) {
  final n = (s as num).toInt();
  if (n == 0) return 'on the due date';
  return n == 1 ? '1 day before' : '$n days before';
}

// What the record is about: "Pig batch, week of 26 Oct 2026" or "Pig, Tag 2".
String _targetLabel(Map<String, dynamic> m) {
  if (m['batchId'] != null) {
    return (m['batchLabel'] ?? 'Animal batch').toString();
  }
  final species = (m['species'] ?? 'Animal').toString();
  final tag = (m['animalTag'] ?? '').toString();
  return tag.isNotEmpty ? '$species, Tag $tag' : species;
}

// Opens an animal's history. Officers can read animals in their own district;
// anything else fails with a clear message instead of an error screen.
Future<void> _openAnimal(BuildContext context, String? animalId) async {
  if (animalId == null) return;
  final messenger = ScaffoldMessenger.of(context);

  try {
    final doc = await FirebaseFirestore.instance
        .collection('animals')
        .doc(animalId)
        .get();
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
        builder: (_) => AnimalHealthHistoryScreen(
          animalId: animalId,
          animalData: doc.data()!,
        ),
      ),
    );
  } catch (_) {
    messenger.showSnackBar(const SnackBar(
      content: Text(
        'You cannot open this animal\'s record. It may belong to another '
        'district, or its district has not been set yet.',
      ),
    ));
  }
}

Widget _infoRow(String label, String value) {
  return Padding(
    padding: const EdgeInsets.symmetric(vertical: 3),
    child: Row(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        SizedBox(
          width: 130,
          child: Text(label,
              style: const TextStyle(fontSize: 13, color: Colors.grey)),
        ),
        Expanded(
          child: Text(
            value,
            style: const TextStyle(fontSize: 13, fontWeight: FontWeight.w600),
          ),
        ),
      ],
    ),
  );
}

Widget _sectionCard(String title, List<Widget> children) {
  return Card(
    elevation: 1.5,
    child: Padding(
      padding: const EdgeInsets.all(14),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            title,
            style: const TextStyle(
              fontSize: 14,
              fontWeight: FontWeight.bold,
              color: _primaryColor,
            ),
          ),
          const SizedBox(height: 8),
          ...children,
        ],
      ),
    ),
  );
}

class VaccinationDetailScreen extends StatelessWidget {
  final String recordId;
  final Map<String, dynamic> record;

  const VaccinationDetailScreen({
    super.key,
    required this.recordId,
    required this.record,
  });

  @override
  Widget build(BuildContext context) {
    return StreamBuilder<DocumentSnapshot>(
      stream: FirebaseFirestore.instance
          .collection('vaccinations')
          .doc(recordId)
          .snapshots(),
      builder: (context, snap) {
        // Fall back to the data passed in while loading.
        var data = record;
        if (snap.hasData && snap.data!.exists) {
          data = snap.data!.data() as Map<String, dynamic>;
        }

        final given = data['dateAdministered'] != null;
        final lot = (data['batchNumber'] ?? '').toString();
        final district = (data['district'] ?? '').toString();
        final isBatch = data['batchId'] != null;

        return Scaffold(
          appBar: AppBar(
            backgroundColor: _primaryColor,
            foregroundColor: Colors.white,
            title: const Text('Vaccination Record'),
          ),
          body: ListView(
            padding: const EdgeInsets.all(12),
            children: [
              _summaryCard(data),
              _sectionCard('Treatment', _treatmentRows(data)),
              _sectionCard('Animals treated', _targetRows(data)),
              if (!isBatch && data['animalId'] != null)
                Padding(
                  padding: const EdgeInsets.symmetric(vertical: 4),
                  child: OutlinedButton.icon(
                    onPressed: () =>
                        _openAnimal(context, data['animalId'] as String?),
                    icon: const Icon(Icons.account_tree),
                    label: const Text('View animal history and lineage'),
                  ),
                ),
              if (isBatch && given) _AnimalsInDose(recordId: recordId),
              if (given && lot.isNotEmpty && district.isNotEmpty)
                _SameLotSection(
                  currentId: recordId,
                  district: district,
                  lot: lot,
                ),
              const SizedBox(height: 16),
            ],
          ),
        );
      },
    );
  }

  Widget _summaryCard(Map<String, dynamic> m) {
    final status = _statusOf(m);
    final name = (m['vaccineName'] ?? 'Vaccination').toString();
    final dose = m['doseNumber'] ?? 1;
    final given = m['dateAdministered'] != null;

    return Card(
      elevation: 1.5,
      color: status.color.withOpacity(0.08),
      child: Padding(
        padding: const EdgeInsets.all(16),
        child: Row(
          children: [
            CircleAvatar(
              radius: 24,
              backgroundColor: status.color,
              child: const Icon(Icons.vaccines, color: Colors.white),
            ),
            const SizedBox(width: 12),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    given ? '$name (Dose $dose)' : name,
                    style: const TextStyle(
                      fontSize: 16,
                      fontWeight: FontWeight.bold,
                      color: _primaryColor,
                    ),
                  ),
                  const SizedBox(height: 4),
                  Text(
                    status.label,
                    style: TextStyle(
                      color: status.color,
                      fontWeight: FontWeight.bold,
                    ),
                  ),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }

  List<Widget> _treatmentRows(Map<String, dynamic> m) {
    final name = (m['vaccineName'] ?? 'Vaccination').toString();
    final dose = m['doseNumber'] ?? 1;
    final lot = (m['batchNumber'] ?? '').toString();
    final adminDate = (m['dateAdministered'] as Timestamp?)?.toDate();
    final due = (m['nextDueDate'] as Timestamp?)?.toDate();
    final superseded = m['superseded'] == true;
    final given = adminDate != null;

    final rows = <Widget>[
      _infoRow('Vaccine', name),
      if (given) _infoRow('Dose', '$dose'),
      _infoRow('Vaccine lot number', lot.isEmpty ? 'Not recorded' : lot),
      if (adminDate != null) _infoRow('Date given', friendlyDate(adminDate)),
    ];

    if (due != null && !superseded) {
      rows.add(_infoRow(given ? 'Next dose due' : 'Due', friendlyDate(due)));

      final sent = (m['remindersSent'] as List?) ?? [];
      rows.add(_infoRow(
        'Reminders',
        sent.isEmpty
            ? 'None sent yet'
            : 'Sent ${sent.map(_stageLabel).join(', ')}',
      ));
      if (m['lastReminderStatus'] == 'no_token') {
        rows.add(_infoRow(
          'Delivery',
          'Not delivered: the owner\'s phone has not registered for notifications',
        ));
      }
    }
    return rows;
  }

  List<Widget> _targetRows(Map<String, dynamic> m) {
    final given = m['dateAdministered'] != null;
    final isBatch = m['batchId'] != null;
    final species = (m['species'] ?? 'Not available').toString();
    final owner = (m['ownerName'] ?? '').toString();
    final district = (m['district'] ?? '').toString();

    final rows = <Widget>[_infoRow('Species', species)];

    if (isBatch) {
      rows.add(_infoRow('Batch', (m['batchLabel'] ?? 'Animal batch').toString()));
      if (given) {
        final n = (m['animalsVaccinated'] as num?)?.toInt();
        final size = (m['batchSizeAtTime'] as num?)?.toInt();
        if (n != null) {
          rows.add(_infoRow(
              'Animals vaccinated', size != null ? '$n of $size' : '$n'));
        }
      }
    } else {
      final tag = (m['animalTag'] ?? '').toString();
      rows.add(_infoRow('Animal', tag.isNotEmpty ? 'Tag $tag' : 'Not available'));
    }

    rows.add(_infoRow('Owner', owner.isNotEmpty ? owner : 'Not available'));
    rows.add(_infoRow('District', district.isNotEmpty ? district : 'Not available'));
    return rows;
  }
}

// ── Animals that received a batch dose ─────────────────────────────────────

class _AnimalsInDose extends StatelessWidget {
  final String recordId;

  const _AnimalsInDose({required this.recordId});

  @override
  Widget build(BuildContext context) {
    return StreamBuilder<QuerySnapshot>(
      stream: FirebaseFirestore.instance
          .collection('vaccinations')
          .where('batchRecordId', isEqualTo: recordId)
          .snapshots(),
      builder: (context, snapshot) {
        if (snapshot.hasError) {
          return _sectionCard(
              'Animals in this dose', [Text('Error: ${snapshot.error}')]);
        }
        if (!snapshot.hasData) {
          return const Padding(
            padding: EdgeInsets.all(16),
            child: Center(child: CircularProgressIndicator()),
          );
        }

        final docs = snapshot.data!.docs.toList()
          ..sort((a, b) {
            final ta =
                ((a.data() as Map<String, dynamic>)['animalTag'] ?? '').toString();
            final tb =
                ((b.data() as Map<String, dynamic>)['animalTag'] ?? '').toString();
            final byNumber = _tagNumberOf(ta).compareTo(_tagNumberOf(tb));
            return byNumber != 0 ? byNumber : ta.compareTo(tb);
          });

        if (docs.isEmpty) {
          return _sectionCard('Animals in this dose', const [
            Text(
              'This dose was recorded as a count, so the individual animals '
              'were not listed.',
              style: TextStyle(fontSize: 13, color: Colors.grey),
            ),
          ]);
        }

        return _sectionCard(
          'Animals in this dose (${docs.length})',
          docs.map((d) {
            final m = d.data() as Map<String, dynamic>;
            final tag = (m['animalTag'] ?? 'N/A').toString();
            final dose = m['doseNumber'] ?? 1;
            final due = (m['nextDueDate'] as Timestamp?)?.toDate();
            final showDue = due != null && m['superseded'] != true;

            return InkWell(
              onTap: () => _openAnimal(context, m['animalId'] as String?),
              child: Padding(
                padding: const EdgeInsets.symmetric(vertical: 6),
                child: Row(
                  children: [
                    const Icon(Icons.pets, size: 16, color: _primaryColor),
                    const SizedBox(width: 8),
                    Expanded(
                      child: Text('Tag $tag',
                          style: const TextStyle(
                              fontSize: 13, fontWeight: FontWeight.w600)),
                    ),
                    Text(
                      'Dose $dose${showDue ? '  •  next due ${fmtDate(due)}' : ''}',
                      style: const TextStyle(fontSize: 12, color: Colors.grey),
                    ),
                    const SizedBox(width: 4),
                    const Icon(Icons.chevron_right, size: 18, color: Colors.grey),
                  ],
                ),
              ),
            );
          }).toList(),
        );
      },
    );
  }
}

// ── Other records that used the same vaccine lot ───────────────────────────

class _SameLotSection extends StatelessWidget {
  final String currentId;
  final String district;
  final String lot;

  const _SameLotSection({
    required this.currentId,
    required this.district,
    required this.lot,
  });

  static const int _maxShown = 25;

  @override
  Widget build(BuildContext context) {
    return StreamBuilder<QuerySnapshot>(
      stream: FirebaseFirestore.instance
          .collection('vaccinations')
          .where('district', isEqualTo: district)
          .where('batchNumber', isEqualTo: lot)
          .snapshots(),
      builder: (context, snapshot) {
        const title = 'Same lot number in this district';

        if (snapshot.hasError) {
          return _sectionCard(title, [Text('Error: ${snapshot.error}')]);
        }
        if (!snapshot.hasData) {
          return const Padding(
            padding: EdgeInsets.all(16),
            child: Center(child: CircularProgressIndicator()),
          );
        }

        // Doses actually given. Per-animal copies of a batch dose are left
        // out, since the batch-level record already represents them.
        final records = snapshot.data!.docs
            .map((d) => <String, dynamic>{
                  '_id': d.id,
                  ...(d.data() as Map<String, dynamic>),
                })
            .where((m) => m['dateAdministered'] != null && m['viaBatchId'] == null)
            .toList()
          ..sort((a, b) => (b['dateAdministered'] as Timestamp)
              .compareTo(a['dateAdministered'] as Timestamp));

        final animals = records.fold<int>(
          0,
          (sum, m) => sum + ((m['animalsVaccinated'] as num?)?.toInt() ?? 1),
        );
        final owners =
            records.map((m) => m['ownerId']).whereType<String>().toSet().length;

        final shown = records.take(_maxShown).toList();

        return _sectionCard(title, [
          Text(
            'Lot $lot: ${records.length} record(s)  •  $animals animal(s)  •  '
            '$owners owner(s)',
            style: const TextStyle(fontSize: 13, fontWeight: FontWeight.w600),
          ),
          const SizedBox(height: 6),
          if (records.length <= 1)
            const Text(
              'No other records in this district use this lot number.',
              style: TextStyle(fontSize: 13, color: Colors.grey),
            ),
          ...shown.map((m) {
            final id = m['_id'] as String;
            final isCurrent = id == currentId;
            final date = (m['dateAdministered'] as Timestamp).toDate();
            final owner = (m['ownerName'] ?? 'Owner not available').toString();
            final count = (m['animalsVaccinated'] as num?)?.toInt() ?? 1;

            return ListTile(
              dense: true,
              contentPadding: EdgeInsets.zero,
              title: Text(
                _targetLabel(m),
                style: const TextStyle(fontWeight: FontWeight.w600, fontSize: 13),
              ),
              subtitle: Text('$owner  •  ${fmtDate(date)}  •  $count animal(s)'),
              trailing: isCurrent
                  ? const Text('This record',
                      style: TextStyle(fontSize: 12, color: Colors.grey))
                  : const Icon(Icons.chevron_right, color: _primaryColor),
              onTap: isCurrent
                  ? null
                  : () {
                      Navigator.push(
                        context,
                        MaterialPageRoute(
                          builder: (_) => VaccinationDetailScreen(
                            recordId: id,
                            record: m,
                          ),
                        ),
                      );
                    },
            );
          }),
          if (records.length > _maxShown)
            Padding(
              padding: const EdgeInsets.only(top: 6),
              child: Text(
                '+ ${records.length - _maxShown} more',
                style: const TextStyle(fontSize: 12, color: Colors.grey),
              ),
            ),
        ]);
      },
    );
  }
}