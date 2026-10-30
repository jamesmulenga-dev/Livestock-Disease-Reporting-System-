import 'package:flutter/material.dart';
import 'package:cloud_firestore/cloud_firestore.dart';
import '../../models/batch_helpers.dart';
import '../livestock/vaccination_detail_screen.dart';

enum _StatusFilter { all, vaccinated, upcoming, overdue }

class CampVaccinationsTab extends StatefulWidget {
  final String district;

  const CampVaccinationsTab({super.key, required this.district});

  @override
  State<CampVaccinationsTab> createState() => _CampVaccinationsTabState();
}

class _CampVaccinationsTabState extends State<CampVaccinationsTab> {
  static const Color primaryColor = Color(0xFF1F4E79);

  final TextEditingController _searchController = TextEditingController();
  String _query = '';
  _StatusFilter _filter = _StatusFilter.all;
  late final Stream<QuerySnapshot> _stream;

  @override
  void initState() {
    super.initState();
    // Created once, so typing in the search box doesn't re-subscribe.
    // Filtering and sorting happen in the app, so no Firestore index is needed.
    _stream = FirebaseFirestore.instance
        .collection('vaccinations')
        .where('district', isEqualTo: widget.district)
        .snapshots();
  }

  @override
  void dispose() {
    _searchController.dispose();
    super.dispose();
  }

  // Records that should never be shown to an officer.
  bool _isHidden(Map<String, dynamic> m) {
    // Per-animal copies of a group dose; the batch-level record represents them.
    if (m['viaBatchId'] != null) return true;

    final given = m['dateAdministered'] != null;
    if (given) return false;
    // A scheduled placeholder that a real dose has replaced.
    if (m['superseded'] == true) return true;
    // Old per-animal placeholders from before batches existed.
    if (m['batchId'] == null && m['vaccineId'] == null) return true;
    return false;
  }

  bool _passesFilter(Map<String, dynamic> m) {
    final now = DateTime.now();
    final superseded = m['superseded'] == true;
    final given = m['dateAdministered'] != null;
    final due = (m['nextDueDate'] as Timestamp?)?.toDate();

    switch (_filter) {
      case _StatusFilter.all:
        return true;
      case _StatusFilter.vaccinated:
        return given;
      case _StatusFilter.upcoming:
        return !superseded && due != null && !due.isBefore(now);
      case _StatusFilter.overdue:
        return !superseded && due != null && due.isBefore(now);
    }
  }

  bool _matchesQuery(Map<String, dynamic> m) {
    if (_query.isEmpty) return true;
    final text = [
      m['vaccineName'],
      m['batchNumber'],
      m['ownerName'],
      m['animalTag'],
      m['batchLabel'],
      m['species'],
    ].where((v) => v != null).join(' ').toLowerCase();
    return text.contains(_query);
  }

  Widget _filterChip(String label, _StatusFilter value) {
    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: 4),
      child: ChoiceChip(
        label: Text(label),
        selected: _filter == value,
        onSelected: (_) => setState(() => _filter = value),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    return Column(
      children: [
        Padding(
          padding: const EdgeInsets.fromLTRB(16, 12, 16, 4),
          child: TextField(
            controller: _searchController,
            decoration: InputDecoration(
              hintText: 'Search vaccine, lot number, owner, tag...',
              prefixIcon: const Icon(Icons.search),
              suffixIcon: _query.isEmpty
                  ? null
                  : IconButton(
                      icon: const Icon(Icons.clear),
                      onPressed: () {
                        _searchController.clear();
                        setState(() => _query = '');
                      },
                    ),
              border: const OutlineInputBorder(),
              isDense: true,
            ),
            onChanged: (v) => setState(() => _query = v.trim().toLowerCase()),
          ),
        ),
        SingleChildScrollView(
          scrollDirection: Axis.horizontal,
          padding: const EdgeInsets.symmetric(horizontal: 12),
          child: Row(
            children: [
              _filterChip('All', _StatusFilter.all),
              _filterChip('Vaccinated', _StatusFilter.vaccinated),
              _filterChip('Upcoming', _StatusFilter.upcoming),
              _filterChip('Overdue', _StatusFilter.overdue),
            ],
          ),
        ),
        Expanded(
          child: StreamBuilder<QuerySnapshot>(
            stream: _stream,
            builder: (context, snapshot) {
              if (snapshot.connectionState == ConnectionState.waiting) {
                return const Center(child: CircularProgressIndicator());
              }
              if (snapshot.hasError) {
                return Center(
                  child: Padding(
                    padding: const EdgeInsets.all(24),
                    child: Text(
                      'Error loading vaccination records:\n${snapshot.error}',
                      textAlign: TextAlign.center,
                    ),
                  ),
                );
              }

              final visible = (snapshot.data?.docs ?? [])
                  .map((d) => <String, dynamic>{
                        '_id': d.id,
                        ...(d.data() as Map<String, dynamic>),
                      })
                  .where((m) => !_isHidden(m))
                  .toList();

              if (visible.isEmpty) {
                return const Center(
                  child: Padding(
                    padding: EdgeInsets.all(24),
                    child: Text(
                      'No vaccination records in your district yet.',
                      textAlign: TextAlign.center,
                      style: TextStyle(color: Colors.grey),
                    ),
                  ),
                );
              }

              final records = visible
                  .where((m) => _passesFilter(m) && _matchesQuery(m))
                  .toList();

              // Vaccinated records newest first, then scheduled ones by due date.
              records.sort((a, b) {
                final ta = (a['dateAdministered'] as Timestamp?)?.toDate();
                final tb = (b['dateAdministered'] as Timestamp?)?.toDate();
                if (ta != null && tb != null) return tb.compareTo(ta);
                if (ta != null) return -1;
                if (tb != null) return 1;
                final dueA =
                    (a['nextDueDate'] as Timestamp?)?.toDate() ?? DateTime(2100);
                final dueB =
                    (b['nextDueDate'] as Timestamp?)?.toDate() ?? DateTime(2100);
                return dueA.compareTo(dueB);
              });

              if (records.isEmpty) {
                return const Center(
                  child: Padding(
                    padding: EdgeInsets.all(24),
                    child: Text(
                      'No records match your search or filter.',
                      textAlign: TextAlign.center,
                      style: TextStyle(color: Colors.grey),
                    ),
                  ),
                );
              }

              final animalsCovered = records
                  .where((m) => m['dateAdministered'] != null)
                  .fold<int>(
                    0,
                    (sum, m) =>
                        sum + ((m['animalsVaccinated'] as num?)?.toInt() ?? 1),
                  );

              return Column(
                children: [
                  Padding(
                    padding: const EdgeInsets.fromLTRB(16, 10, 16, 0),
                    child: Align(
                      alignment: Alignment.centerLeft,
                      child: Text(
                        '${records.length} record(s)  •  $animalsCovered animal(s) vaccinated',
                        style: const TextStyle(fontSize: 12, color: Colors.grey),
                      ),
                    ),
                  ),
                  Expanded(
                    child: ListView.builder(
                      padding: const EdgeInsets.all(12),
                      itemCount: records.length,
                      itemBuilder: (context, index) => _card(records[index]),
                    ),
                  ),
                ],
              );
            },
          ),
        ),
      ],
    );
  }

  Widget _card(Map<String, dynamic> m) {
    final now = DateTime.now();
    final name = (m['vaccineName'] ?? 'Vaccination').toString();
    final dose = m['doseNumber'] ?? 1;
    final lot = (m['batchNumber'] ?? '').toString();
    final owner = (m['ownerName'] ?? '').toString();
    final adminDate = (m['dateAdministered'] as Timestamp?)?.toDate();
    final due = (m['nextDueDate'] as Timestamp?)?.toDate();
    final superseded = m['superseded'] == true;
    final given = adminDate != null;
    final isBatch = m['batchId'] != null;

    // What was treated, and how many animals
    String target;
    String countText = '';
    if (isBatch) {
      target = (m['batchLabel'] ?? 'Animal batch').toString();
      if (given) {
        final n = (m['animalsVaccinated'] as num?)?.toInt() ?? 0;
        final size = (m['batchSizeAtTime'] as num?)?.toInt();
        countText = size != null
            ? '$n of $size animals vaccinated'
            : '$n animals vaccinated';
      }
    } else {
      final species = (m['species'] ?? 'Animal').toString();
      final tag = (m['animalTag'] ?? '').toString();
      target = tag.isNotEmpty ? '$species, Tag $tag' : species;
      if (given) countText = '1 animal vaccinated';
    }

    // Status of this record
    String statusLabel;
    Color statusColor;
    if (given) {
      statusLabel = 'Vaccinated';
      statusColor = Colors.green;
    } else if (due != null && due.isBefore(now)) {
      statusLabel = 'Overdue';
      statusColor = Colors.red;
    } else if (due != null && due.difference(now).inDays <= 7) {
      statusLabel = 'Due soon';
      statusColor = Colors.orange;
    } else {
      statusLabel = 'Scheduled';
      statusColor = Colors.blue;
    }

    // Next dose line (only while it is still outstanding)
    Color dueColor = Colors.blue;
    if (due != null) {
      if (due.isBefore(now)) {
        dueColor = Colors.red;
      } else if (due.difference(now).inDays <= 7) {
        dueColor = Colors.orange;
      }
    }

    return Card(
      margin: const EdgeInsets.only(bottom: 12),
      elevation: 1.5,
      clipBehavior: Clip.antiAlias,
      child: InkWell(
        onTap: () {
          Navigator.push(
            context,
            MaterialPageRoute(
              builder: (_) => VaccinationDetailScreen(
                recordId: m['_id'] as String,
                record: m,
              ),
            ),
          );
        },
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
                      given ? '$name (Dose $dose)' : name,
                      style: const TextStyle(
                        fontWeight: FontWeight.bold,
                        fontSize: 14,
                        color: primaryColor,
                      ),
                    ),
                  ),
                  Container(
                    padding:
                        const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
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
                  const SizedBox(width: 4),
                  const Icon(Icons.chevron_right, size: 18, color: Colors.grey),
                ],
              ),
              const SizedBox(height: 8),
              Text(target,
                  style: const TextStyle(fontSize: 13, fontWeight: FontWeight.w600)),
              if (countText.isNotEmpty)
                Padding(
                  padding: const EdgeInsets.only(top: 2),
                  child: Text(countText, style: const TextStyle(fontSize: 13)),
                ),
              Padding(
                padding: const EdgeInsets.only(top: 2),
                child: Text(
                  'Owner: ${owner.isNotEmpty ? owner : 'not available'}',
                  style: const TextStyle(fontSize: 13),
                ),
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
              if (due != null && !superseded)
                Padding(
                  padding: const EdgeInsets.only(top: 2),
                  child: Text(
                    '${given ? 'Next dose due' : 'Due'}: ${fmtDate(due)}',
                    style: TextStyle(
                      fontSize: 12,
                      color: dueColor,
                      fontWeight: FontWeight.w600,
                    ),
                  ),
                ),
            ],
          ),
        ),
      ),
    );
  }
}