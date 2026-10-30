import 'package:flutter/material.dart';
import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:firebase_auth/firebase_auth.dart';

class RecordVaccinationScreen extends StatefulWidget {
  final String animalId;
  final Map<String, dynamic> animalData;

  const RecordVaccinationScreen({
    super.key,
    required this.animalId,
    required this.animalData,
  });

  @override
  State<RecordVaccinationScreen> createState() =>
      _RecordVaccinationScreenState();
}

class _RecordVaccinationScreenState extends State<RecordVaccinationScreen> {
  static const Color primaryColor = Color(0xFF1F4E79);

  final _formKey = GlobalKey<FormState>();
  final _batchController = TextEditingController();

  List<Map<String, dynamic>> _availableVaccines = [];
  Map<String, dynamic>? _selectedVaccine;
  DateTime _dateAdministered = DateTime.now();
  bool _loadingVaccines = true;
  bool _saving = false;
  String? _loadError;

  @override
  void initState() {
    super.initState();
    _loadApplicableVaccines();
  }

  @override
  void dispose() {
    _batchController.dispose();
    super.dispose();
  }

  Future<void> _loadApplicableVaccines() async {
    try {
      final species = widget.animalData['species'] as String? ?? '';
      final snapshot = await FirebaseFirestore.instance
          .collection('vaccine_reference')
          .where('applicableSpecies', arrayContains: species)
          .get();

      setState(() {
        _availableVaccines = snapshot.docs
            .map((d) => {'id': d.id, ...d.data()})
            .toList();
        _loadingVaccines = false;
      });
    } catch (e) {
      setState(() {
        _loadError = e.toString();
        _loadingVaccines = false;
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
    if (picked != null) {
      setState(() => _dateAdministered = picked);
    }
  }

  Future<void> _save() async {
    if (!_formKey.currentState!.validate() || _selectedVaccine == null) return;

    setState(() => _saving = true);

    try {
      final uid = FirebaseAuth.instance.currentUser?.uid;
      final vaccineId = _selectedVaccine!['id'] as String;
      final vaccineName = _selectedVaccine!['name'] as String;
      final vaccineType = _selectedVaccine!['type'] as String;

      // Load all of this animal's vaccination records once. The set is small,
      // and filtering here avoids needing extra Firestore indexes.
      final animalVaccinations = await FirebaseFirestore.instance
          .collection('vaccinations')
          .where('animalId', isEqualTo: widget.animalId)
          .get();

      // Dose number = how many doses of this exact vaccine already exist + 1
      final sameVaccineCount = animalVaccinations.docs
          .where((d) => d.data()['vaccineId'] == vaccineId)
          .length;
      final doseNumber = sameVaccineCount + 1;

      // Earlier records still waiting on a due date for this vaccine (or the
      // placeholder first-round records created at birth, which have no
      // vaccineId yet) are now closed out so they stop sending reminders.
      final toSupersede = animalVaccinations.docs.where((d) {
        final m = d.data();
        final pending = m['nextDueDate'] != null && m['superseded'] != true;
        final matches = m['vaccineId'] == vaccineId || m['vaccineId'] == null;
        return pending && matches;
      }).toList();

      // Work out the next due date based on vaccine type.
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
        // No next dose in the schedule = course complete, nextDueDate stays null.
      }

      final ownerId = widget.animalData['ownerId'] as String? ?? uid;
      final ownerDoc = await FirebaseFirestore.instance
          .collection('users')
          .doc(ownerId)
          .get();
      final district = ownerDoc.data()?['district'] as String? ?? '';

      final batch = FirebaseFirestore.instance.batch();
      final newRef = FirebaseFirestore.instance.collection('vaccinations').doc();

      batch.set(newRef, {
        'animalId': widget.animalId,
        'ownerId': ownerId,
        'district': district,
        'vaccineId': vaccineId,
        'vaccineName': vaccineName,
        'batchNumber': _batchController.text.trim(),
        'doseNumber': doseNumber,
        'dateAdministered': Timestamp.fromDate(_dateAdministered),
        'nextDueDate':
            nextDueDate != null ? Timestamp.fromDate(nextDueDate) : null,
        'administeredBy': uid,
        'remindersSent': [],
        'superseded': false,
        'createdAt': FieldValue.serverTimestamp(),
      });

      for (final d in toSupersede) {
        batch.update(d.reference, {'superseded': true});
      }

      await batch.commit();

      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(
            content: Text('Vaccination recorded successfully'),
            backgroundColor: Colors.green,
          ),
        );
        Navigator.pop(context);
      }
    } catch (e) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text('Error saving: $e'),
            backgroundColor: Colors.red,
          ),
        );
      }
    } finally {
      if (mounted) setState(() => _saving = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final species = widget.animalData['species'] ?? 'Unknown';
    final tagNo = widget.animalData['tagNumber'] ?? 'N/A';

    return Scaffold(
      appBar: AppBar(
        backgroundColor: primaryColor,
        foregroundColor: Colors.white,
        title: const Text('Record Vaccination'),
      ),
      body: _loadingVaccines
          ? const Center(child: CircularProgressIndicator())
          : _loadError != null
              ? Center(
                  child: Padding(
                    padding: const EdgeInsets.all(24),
                    child: Text('Error loading vaccines:\n$_loadError',
                        textAlign: TextAlign.center),
                  ),
                )
              : _availableVaccines.isEmpty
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
                              '$species — Tag: $tagNo',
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
                              items: _availableVaccines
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
                              controller: _batchController,
                              decoration: const InputDecoration(
                                labelText: 'Vaccine lot number',
                                border: OutlineInputBorder(),
                              ),
                              validator: (val) => val == null || val.isEmpty
                                  ? 'Please enter the lot number'
                                  : null,
                            ),
                            const SizedBox(height: 16),
                            InkWell(
                              onTap: _pickDate,
                              child: InputDecorator(
                                decoration: const InputDecoration(
                                  labelText: 'Date Administered',
                                  border: OutlineInputBorder(),
                                  suffixIcon: Icon(Icons.calendar_today),
                                ),
                                child: Text(
                                  '${_dateAdministered.day}/${_dateAdministered.month}/${_dateAdministered.year}',
                                ),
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