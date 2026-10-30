import 'package:flutter/material.dart';
import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:firebase_auth/firebase_auth.dart';
import '../../models/batch_helpers.dart';

int _tagNumberOf(String tag) {
  final m = RegExp(r'(\d+)$').firstMatch(tag);
  return m != null ? int.parse(m.group(1)!) : 0;
}

class RecordBatchVaccinationScreen extends StatefulWidget {
  final String batchId;
  final Map<String, dynamic> batchData;

  const RecordBatchVaccinationScreen({
    super.key,
    required this.batchId,
    required this.batchData,
  });

  @override
  State<RecordBatchVaccinationScreen> createState() =>
      _RecordBatchVaccinationScreenState();
}

class _RecordBatchVaccinationScreenState
    extends State<RecordBatchVaccinationScreen> {
  static const Color primaryColor = Color(0xFF1F4E79);

  final _formKey = GlobalKey<FormState>();
  final _lotController = TextEditingController();
  late final TextEditingController _countController;

  List<Map<String, dynamic>> _vaccines = [];
  Map<String, dynamic>? _selectedVaccine;
  DateTime _dateAdministered = DateTime.now();

  // Individual animals in this batch. Empty for flocks and for batches
  // recorded before individual tracking, which are handled by count.
  List<Map<String, dynamic>> _members = [];
  final Set<String> _selectedIds = {};
  List<QueryDocumentSnapshot<Map<String, dynamic>>> _individualRecords = [];

  bool _loading = true;
  bool _saving = false;
  String? _loadError;

  int get _batchSize => (widget.batchData['animalCount'] as num?)?.toInt() ?? 0;
  bool get _individualMode => _members.isNotEmpty;

  @override
  void initState() {
    super.initState();
    _countController = TextEditingController(text: '$_batchSize');
    _loadData();
  }

  @override
  void dispose() {
    _lotController.dispose();
    _countController.dispose();
    super.dispose();
  }

  Future<void> _loadData() async {
    try {
      final db = FirebaseFirestore.instance;
      final species = widget.batchData['species'] as String? ?? '';

      final vaccineSnap = await db
          .collection('vaccine_reference')
          .where('applicableSpecies', arrayContains: species)
          .get();
      final vaccines = vaccineSnap.docs
          .map((d) => <String, dynamic>{'id': d.id, ...d.data()})
          .toList();

      var members = <Map<String, dynamic>>[];
      var records = <QueryDocumentSnapshot<Map<String, dynamic>>>[];

      if (widget.batchData['batchType'] != 'flock') {
        final memberSnap = await db
            .collection('animals')
            .where('ownerId', isEqualTo: widget.batchData['ownerId'])
            .where('batchId', isEqualTo: widget.batchId)
            .get();
        members = memberSnap.docs
            .map((d) => <String, dynamic>{'id': d.id, ...d.data()})
            .toList();
        members.sort((a, b) => _tagNumberOf((a['tagNumber'] ?? '').toString())
            .compareTo(_tagNumberOf((b['tagNumber'] ?? '').toString())));

        // Doses already given to individual animals through this batch.
        final recordSnap = await db
            .collection('vaccinations')
            .where('viaBatchId', isEqualTo: widget.batchId)
            .get();
        records = recordSnap.docs;
      }

      if (!mounted) return;
      setState(() {
        _vaccines = vaccines;
        _members = members;
        _individualRecords = records;
        _selectedIds
          ..clear()
          ..addAll(members.map((m) => m['id'] as String));
        _loading = false;
      });
    } catch (e) {
      if (!mounted) return;
      setState(() {
        _loadError = e.toString();
        _loading = false;
      });
    }
  }

  Future<void> _pickDate() async {
    final picked = await showDatePicker(
      context: context,
      initialDate: _dateAdministered,
      firstDate: DateTime.now().subtract(const Duration(days: 365)),
      lastDate: DateTime.now(),
    );
    if (picked != null) setState(() => _dateAdministered = picked);
  }

  // Doses of this vaccine this animal has already been given.
  int _givenCount(String animalId, String vaccineId) {
    return _individualRecords.where((d) {
      final m = d.data();
      return m['animalId'] == animalId &&
          m['vaccineId'] == vaccineId &&
          m['dateAdministered'] != null;
    }).length;
  }

  // Next due date after giving dose [doseNumber], or null when the course
  // is finished.
  DateTime? _nextDueFor(int doseNumber) {
    final type = _selectedVaccine!['type'] as String;
    if (type == 'recurring') {
      final intervalDays = _selectedVaccine!['intervalDays'] as int;
      return _dateAdministered.add(Duration(days: intervalDays));
    }
    final schedule =
        List<Map<String, dynamic>>.from(_selectedVaccine!['doseSchedule']);
    final next = schedule.where((d) => d['doseNumber'] == doseNumber + 1).toList();
    if (next.isEmpty) return null;
    final daysAfter = next.first['daysAfterPrevious'] as int;
    return _dateAdministered.add(Duration(days: daysAfter));
  }

  Future<void> _save() async {
    if (!_formKey.currentState!.validate() || _selectedVaccine == null) return;
    if (_individualMode && _selectedIds.isEmpty) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(
          content: Text('Select at least one animal'),
          backgroundColor: Colors.red,
        ),
      );
      return;
    }

    setState(() => _saving = true);

    try {
      final db = FirebaseFirestore.instance;
      final uid = FirebaseAuth.instance.currentUser?.uid;
      final vaccineId = _selectedVaccine!['id'] as String;
      final vaccineName = _selectedVaccine!['name'] as String;
      final lot = _lotController.text.trim();
      final ownerId = widget.batchData['ownerId'] as String? ?? uid;
      final district = widget.batchData['district'] as String? ?? '';

      // Batch-level records so far, to number this session's dose.
      final batchLevel = await db
          .collection('vaccinations')
          .where('batchId', isEqualTo: widget.batchId)
          .get();

      final sameVaccineGiven = batchLevel.docs.where((d) {
        final m = d.data();
        return m['vaccineId'] == vaccineId && m['dateAdministered'] != null;
      }).length;
      final batchDose = sameVaccineGiven + 1;

      final selectedCount = _individualMode
          ? _selectedIds.length
          : int.parse(_countController.text.trim());
      final batchSize = _individualMode ? _members.length : _batchSize;

      // Does this session leave every animal covered for this vaccine?
      // Only then is the first-round placeholder reminder closed out.
      var fullCoverage = true;
      if (_individualMode) {
        final covered = <String>{..._selectedIds};
        for (final d in _individualRecords) {
          final m = d.data();
          final aid = m['animalId'];
          if (m['vaccineId'] == vaccineId &&
              m['dateAdministered'] != null &&
              aid is String) {
            covered.add(aid);
          }
        }
        fullCoverage = _members.every((m) => covered.contains(m['id']));
      }

      // Earlier batch-level records still waiting on a due date.
      final batchToSupersede = batchLevel.docs.where((d) {
        final m = d.data();
        final pending = m['nextDueDate'] != null && m['superseded'] != true;
        final sameVaccine = m['vaccineId'] == vaccineId;
        final placeholder = m['vaccineId'] == null;
        return pending && (sameVaccine || (placeholder && fullCoverage));
      }).toList();

      final ops = <void Function(WriteBatch)>[];

      // 1. The batch-level record (used by officer views and reminders).
      final batchRecordRef = db.collection('vaccinations').doc();
      final batchNext = _nextDueFor(batchDose);
      ops.add((b) => b.set(batchRecordRef, {
            'animalId': null,
            'batchId': widget.batchId,
            'scope': 'batch',
            'ownerId': ownerId,
            'district': district,
            'species': widget.batchData['species'],
            'vaccineId': vaccineId,
            'vaccineName': vaccineName,
            'batchNumber': lot,
            'doseNumber': batchDose,
            'animalsVaccinated': selectedCount,
            'batchSizeAtTime': batchSize,
            'dateAdministered': Timestamp.fromDate(_dateAdministered),
            'nextDueDate':
                batchNext != null ? Timestamp.fromDate(batchNext) : null,
            'administeredBy': uid,
            'remindersSent': [],
            'superseded': false,
            'createdAt': FieldValue.serverTimestamp(),
          }));
      for (final d in batchToSupersede) {
        ops.add((b) => b.update(d.reference, {'superseded': true}));
      }

      // 2. One record per animal vaccinated (each animal's own history).
      if (_individualMode) {
        for (final member in _members) {
          final animalId = member['id'] as String;
          if (!_selectedIds.contains(animalId)) continue;

          final dose = _givenCount(animalId, vaccineId) + 1;
          final next = _nextDueFor(dose);
          final ref = db.collection('vaccinations').doc();

          ops.add((b) => b.set(ref, {
                'animalId': animalId,
                'batchId': null,
                'viaBatchId': widget.batchId,
                'batchRecordId': batchRecordRef.id,
                'scope': 'animal',
                'ownerId': ownerId,
                'district': district,
                'species': widget.batchData['species'],
                'vaccineId': vaccineId,
                'vaccineName': vaccineName,
                'batchNumber': lot,
                'doseNumber': dose,
                'dateAdministered': Timestamp.fromDate(_dateAdministered),
                'nextDueDate':
                    next != null ? Timestamp.fromDate(next) : null,
                'administeredBy': uid,
                'remindersSent': [],
                'superseded': false,
                'createdAt': FieldValue.serverTimestamp(),
              }));

          // Close this animal's earlier pending record for the same vaccine.
          for (final d in _individualRecords) {
            final m = d.data();
            final pending = m['nextDueDate'] != null && m['superseded'] != true;
            if (m['animalId'] == animalId &&
                pending &&
                (m['vaccineId'] == vaccineId || m['vaccineId'] == null)) {
              ops.add((b) => b.update(d.reference, {'superseded': true}));
            }
          }
        }
      }

      // Firestore allows 500 writes per batch, so large groups are split.
      const chunkSize = 400;
      for (var i = 0; i < ops.length; i += chunkSize) {
        final wb = db.batch();
        for (final op in ops.skip(i).take(chunkSize)) {
          op(wb);
        }
        await wb.commit();
      }

      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text(
                'Vaccination recorded for $selectedCount of $batchSize animals'),
            backgroundColor: Colors.green,
          ),
        );
        Navigator.pop(context);
      }
    } catch (e) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text('Error saving: $e'), backgroundColor: Colors.red),
        );
      }
    } finally {
      if (mounted) setState(() => _saving = false);
    }
  }

  Widget _animalChecklist() {
    final vaccineId = _selectedVaccine?['id'] as String?;
    final vaccineName = _selectedVaccine?['name'] as String?;

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Row(
          children: [
            const Expanded(
              child: Text(
                'Animals vaccinated',
                style: TextStyle(fontWeight: FontWeight.bold, fontSize: 14),
              ),
            ),
            TextButton(
              onPressed: () => setState(() {
                _selectedIds
                  ..clear()
                  ..addAll(_members.map((m) => m['id'] as String));
              }),
              child: const Text('Select all'),
            ),
            TextButton(
              onPressed: () => setState(_selectedIds.clear),
              child: const Text('Clear'),
            ),
          ],
        ),
        Text(
          '${_selectedIds.length} of ${_members.length} selected',
          style: const TextStyle(fontSize: 12, color: Colors.grey),
        ),
        const SizedBox(height: 4),
        ..._members.map((m) {
          final id = m['id'] as String;
          final sex = (m['sex'] ?? 'Unknown').toString();
          final given = vaccineId == null ? 0 : _givenCount(id, vaccineId);

          return CheckboxListTile(
            dense: true,
            contentPadding: EdgeInsets.zero,
            controlAffinity: ListTileControlAffinity.leading,
            value: _selectedIds.contains(id),
            onChanged: (v) => setState(() {
              if (v == true) {
                _selectedIds.add(id);
              } else {
                _selectedIds.remove(id);
              }
            }),
            title: Text('Tag ${m['tagNumber'] ?? 'N/A'}'),
            subtitle: Text(
              vaccineName == null
                  ? sex
                  : '$sex  •  Dose ${given + 1} of $vaccineName',
            ),
          );
        }),
        if (_selectedIds.length < _members.length) ...[
          const SizedBox(height: 8),
          Container(
            padding: const EdgeInsets.all(10),
            decoration: BoxDecoration(
              color: Colors.amber.withOpacity(0.1),
              borderRadius: BorderRadius.circular(8),
              border: Border.all(color: Colors.amber),
            ),
            child: const Text(
              'Animals left unticked stay on the batch\'s first-round reminder '
              'until they have been vaccinated too.',
              style: TextStyle(fontSize: 12),
            ),
          ),
        ],
      ],
    );
  }

  @override
  Widget build(BuildContext context) {
    final species = widget.batchData['species'] ?? 'Unknown';

    return Scaffold(
      appBar: AppBar(
        backgroundColor: primaryColor,
        foregroundColor: Colors.white,
        title: const Text('Record Batch Vaccination'),
      ),
      body: _loading
          ? const Center(child: CircularProgressIndicator())
          : _loadError != null
              ? Center(
                  child: Padding(
                    padding: const EdgeInsets.all(24),
                    child: Text('Error loading data:\n$_loadError',
                        textAlign: TextAlign.center),
                  ),
                )
              : _vaccines.isEmpty
                  ? Center(
                      child: Padding(
                        padding: const EdgeInsets.all(24),
                        child: Text(
                          'No vaccines are registered for $species yet. '
                          'Ask a National Administrator to add one.',
                          textAlign: TextAlign.center,
                        ),
                      ),
                    )
                  : SingleChildScrollView(
                      padding: const EdgeInsets.all(20),
                      child: Form(
                        key: _formKey,
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.stretch,
                          children: [
                            Text(
                              batchTitle(widget.batchData),
                              style: const TextStyle(
                                fontSize: 16,
                                fontWeight: FontWeight.bold,
                                color: primaryColor,
                              ),
                            ),
                            const SizedBox(height: 20),
                            DropdownButtonFormField<Map<String, dynamic>>(
                              value: _selectedVaccine,
                              decoration: const InputDecoration(
                                labelText: 'Vaccine / Treatment',
                                border: OutlineInputBorder(),
                              ),
                              items: _vaccines
                                  .map((v) => DropdownMenuItem(
                                        value: v,
                                        child: Text(v['name']),
                                      ))
                                  .toList(),
                              onChanged: (val) =>
                                  setState(() => _selectedVaccine = val),
                              validator: (val) =>
                                  val == null ? 'Please select a vaccine' : null,
                            ),
                            const SizedBox(height: 16),
                            TextFormField(
                              controller: _lotController,
                              decoration: const InputDecoration(
                                labelText: 'Vaccine lot number',
                                border: OutlineInputBorder(),
                              ),
                              validator: (val) => val == null || val.isEmpty
                                  ? 'Please enter the lot number'
                                  : null,
                            ),
                            const SizedBox(height: 16),
                            if (_individualMode)
                              _animalChecklist()
                            else
                              TextFormField(
                                controller: _countController,
                                keyboardType: TextInputType.number,
                                decoration: InputDecoration(
                                  labelText: 'Animals vaccinated',
                                  helperText: 'Out of $_batchSize in this batch',
                                  border: const OutlineInputBorder(),
                                ),
                                validator: (val) {
                                  if (val == null || val.isEmpty) {
                                    return 'Please enter a number';
                                  }
                                  final n = int.tryParse(val);
                                  if (n == null || n <= 0) {
                                    return 'Enter a number greater than 0';
                                  }
                                  if (n > _batchSize) {
                                    return 'Cannot be more than $_batchSize';
                                  }
                                  return null;
                                },
                              ),
                            const SizedBox(height: 16),
                            InkWell(
                              onTap: _pickDate,
                              child: InputDecorator(
                                decoration: const InputDecoration(
                                  labelText: 'Date administered',
                                  border: OutlineInputBorder(),
                                  suffixIcon: Icon(Icons.calendar_today),
                                ),
                                child: Text(fmtDate(_dateAdministered)),
                              ),
                            ),
                            const SizedBox(height: 24),
                            SizedBox(
                              height: 50,
                              child: ElevatedButton(
                                onPressed: _saving ? null : _save,
                                style: ElevatedButton.styleFrom(
                                  backgroundColor: primaryColor,
                                  foregroundColor: Colors.white,
                                ),
                                child: _saving
                                    ? const CircularProgressIndicator(
                                        color: Colors.white)
                                    : const Text('Save Vaccination Record'),
                              ),
                            ),
                          ],
                        ),
                      ),
                    ),
    );
  }
}