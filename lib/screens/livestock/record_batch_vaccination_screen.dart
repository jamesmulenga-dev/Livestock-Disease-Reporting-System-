import 'package:flutter/material.dart';
import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:firebase_auth/firebase_auth.dart';
import '../../models/batch_helpers.dart';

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
  bool _loading = true;
  bool _saving = false;
  String? _loadError;

  int get _batchSize => (widget.batchData['animalCount'] as num?)?.toInt() ?? 0;

  @override
  void initState() {
    super.initState();
    _countController = TextEditingController(text: '$_batchSize');
    _loadVaccines();
  }

  @override
  void dispose() {
    _lotController.dispose();
    _countController.dispose();
    super.dispose();
  }

  Future<void> _loadVaccines() async {
    try {
      final species = widget.batchData['species'] as String? ?? '';
      final snapshot = await FirebaseFirestore.instance
          .collection('vaccine_reference')
          .where('applicableSpecies', arrayContains: species)
          .get();

      setState(() {
        _vaccines =
            snapshot.docs.map((d) => {'id': d.id, ...d.data()}).toList();
        _loading = false;
      });
    } catch (e) {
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

  Future<void> _save() async {
    if (!_formKey.currentState!.validate() || _selectedVaccine == null) return;
    setState(() => _saving = true);

    try {
      final db = FirebaseFirestore.instance;
      final uid = FirebaseAuth.instance.currentUser?.uid;
      final vaccineId = _selectedVaccine!['id'] as String;
      final vaccineName = _selectedVaccine!['name'] as String;
      final vaccineType = _selectedVaccine!['type'] as String;
      final animalsVaccinated = int.parse(_countController.text.trim());

      // All of this batch's vaccination records. The set is small, so it is
      // filtered here instead of needing an extra Firestore index.
      final existing = await db
          .collection('vaccinations')
          .where('batchId', isEqualTo: widget.batchId)
          .get();

      // Dose number = doses of this vaccine already given to the batch + 1.
      final sameVaccineGiven = existing.docs.where((d) {
        final m = d.data();
        return m['vaccineId'] == vaccineId && m['dateAdministered'] != null;
      }).length;
      final doseNumber = sameVaccineGiven + 1;

      // Earlier records still waiting on a due date for this vaccine (or the
      // first-round placeholder, which has no vaccine yet) are closed out so
      // they stop sending reminders.
      final toSupersede = existing.docs.where((d) {
        final m = d.data();
        final pending = m['nextDueDate'] != null && m['superseded'] != true;
        final matches = m['vaccineId'] == vaccineId || m['vaccineId'] == null;
        return pending && matches;
      }).toList();

      DateTime? nextDueDate;
      if (vaccineType == 'recurring') {
        final intervalDays = _selectedVaccine!['intervalDays'] as int;
        nextDueDate = _dateAdministered.add(Duration(days: intervalDays));
      } else if (vaccineType == 'course') {
        final doseSchedule =
            List<Map<String, dynamic>>.from(_selectedVaccine!['doseSchedule']);
        final nextDoseEntry = doseSchedule
            .where((d) => d['doseNumber'] == doseNumber + 1)
            .toList();
        if (nextDoseEntry.isNotEmpty) {
          final daysAfter = nextDoseEntry.first['daysAfterPrevious'] as int;
          nextDueDate = _dateAdministered.add(Duration(days: daysAfter));
        }
        // No next dose in the schedule = course complete.
      }

      final ownerId = widget.batchData['ownerId'] as String? ?? uid;
      final district = widget.batchData['district'] as String? ?? '';

      final wb = db.batch();
      final newRef = db.collection('vaccinations').doc();

      wb.set(newRef, {
        'animalId': null,
        'batchId': widget.batchId,
        'scope': 'batch',
        'ownerId': ownerId,
        'district': district,
        'species': widget.batchData['species'],
        'vaccineId': vaccineId,
        'vaccineName': vaccineName,
        'Vaccine lot number': _lotController.text.trim(),
        'doseNumber': doseNumber,
        'animalsVaccinated': animalsVaccinated,
        'batchSizeAtTime': _batchSize,
        'dateAdministered': Timestamp.fromDate(_dateAdministered),
        'nextDueDate':
            nextDueDate != null ? Timestamp.fromDate(nextDueDate) : null,
        'administeredBy': uid,
        'remindersSent': [],
        'superseded': false,
        'createdAt': FieldValue.serverTimestamp(),
      });

      for (final d in toSupersede) {
        wb.update(d.reference, {'superseded': true});
      }

      await wb.commit();

      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(
            content: Text('Vaccination recorded for the batch'),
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
                    child: Text('Error loading vaccines:\n$_loadError',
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