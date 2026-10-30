import 'package:flutter/material.dart';
import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:firebase_auth/firebase_auth.dart';
import '../../models/batch_helpers.dart';

class RecordBirthScreen extends StatefulWidget {
  final String pregnancyId;
  final String animalId;
  final Map<String, dynamic> animalData;

  const RecordBirthScreen({
    super.key,
    required this.pregnancyId,
    required this.animalId,
    required this.animalData,
  });

  @override
  State<RecordBirthScreen> createState() => _RecordBirthScreenState();
}

class _RecordBirthScreenState extends State<RecordBirthScreen> {
  static const Color primaryColor = Color(0xFF1F4E79);
  static const int _maxOffspring = 40;
  static const List<String> _sexOptions = ['Unknown', 'Female', 'Male'];

  final _formKey = GlobalKey<FormState>();
  final _numberBornController = TextEditingController();
  final List<TextEditingController> _weightControllers = [];
  final List<String> _sexes = [];

  DateTime _deliveryDate = DateTime.now();
  bool _recordDetails = false;
  int _tagStart = 0;
  bool _saving = false;

  String get _motherTag => (widget.animalData['tagNumber'] ?? 'N/A').toString();

  String get _ownerId =>
      (widget.animalData['ownerId'] as String?) ??
      (FirebaseAuth.instance.currentUser?.uid ?? '');

  int get _numberBorn => int.tryParse(_numberBornController.text.trim()) ?? 0;

  @override
  void initState() {
    super.initState();
    _loadTagStart();
  }

  @override
  void dispose() {
    _numberBornController.dispose();
    for (final c in _weightControllers) {
      c.dispose();
    }
    super.dispose();
  }

  // Offspring already registered for this mother, so new tags carry on
  // from where the last litter stopped.
  Future<int> _countExistingOffspring() async {
    final snap = await FirebaseFirestore.instance
        .collection('animals')
        .where('ownerId', isEqualTo: _ownerId)
        .where('motherAnimalId', isEqualTo: widget.animalId)
        .get();
    return snap.docs.length;
  }

  Future<void> _loadTagStart() async {
    try {
      final n = await _countExistingOffspring();
      if (mounted) setState(() => _tagStart = n);
    } catch (_) {
      // The tags are recalculated when saving, so a failed preview is harmless.
    }
  }

  void _syncRows(String value) {
    final n = (int.tryParse(value) ?? 0).clamp(0, _maxOffspring).toInt();
    setState(() {
      while (_weightControllers.length < n) {
        _weightControllers.add(TextEditingController());
        _sexes.add('Unknown');
      }
      while (_weightControllers.length > n) {
        _weightControllers.removeLast().dispose();
        _sexes.removeLast();
      }
    });
  }

  Future<void> _pickDate() async {
    final picked = await showDatePicker(
      context: context,
      initialDate: _deliveryDate,
      firstDate: DateTime.now().subtract(const Duration(days: 60)),
      lastDate: DateTime.now(),
    );
    if (picked != null) setState(() => _deliveryDate = picked);
  }

  Future<void> _save() async {
    if (!_formKey.currentState!.validate()) return;
    setState(() => _saving = true);

    try {
      final db = FirebaseFirestore.instance;
      final species = widget.animalData['species'] as String? ?? '';
      final numberBorn = _numberBorn;

      final ownerDoc = await db.collection('users').doc(_ownerId).get();
      final district = ownerDoc.data()?['district'] as String? ?? '';

      // First-vaccination window for this species (midpoint is used).
      final speciesSnap = await db
          .collection('species_reference')
          .where('species', isEqualTo: species)
          .limit(1)
          .get();
      int minWeeks = 2;
      int maxWeeks = 6;
      if (speciesSnap.docs.isNotEmpty) {
        final ref = speciesSnap.docs.first.data();
        minWeeks = ref['firstVaccinationMinWeeks'] ?? minWeeks;
        maxWeeks = ref['firstVaccinationMaxWeeks'] ?? maxWeeks;
      }
      final midWeeks = (minWeeks + maxWeeks) / 2;
      final firstVaccinationDue =
          _deliveryDate.add(Duration(days: (midWeeks * 7).round()));

      final tagStart = await _countExistingOffspring();

      // One batch per farmer + species + week. The deterministic ID lets
      // births in the same week find and join the same batch.
      final weekStart = weekStartOf(_deliveryDate);
      final weekKey = weekKeyOf(weekStart);
      final batchId = '${_ownerId}_${species.toLowerCase()}_$weekKey';
      final batchRef = db.collection('batches').doc(batchId);
      final pregnancyRef = db.collection('pregnancies').doc(widget.pregnancyId);

      // Optional per-offspring weight.
      final weights = <double?>[];
      for (var i = 0; i < numberBorn; i++) {
        weights.add(_recordDetails && i < _weightControllers.length
            ? double.tryParse(_weightControllers[i].text.trim())
            : null);
      }
      final knownWeights = weights.whereType<double>().toList();
      final avgWeight = knownWeights.isEmpty
          ? null
          : knownWeights.reduce((a, b) => a + b) / knownWeights.length;

      final total = await db.runTransaction<int>((tx) async {
        final batchSnap = await tx.get(batchRef);
        final pregSnap = await tx.get(pregnancyRef);

        final preg = pregSnap.data();
        if (preg == null || preg['status'] != 'Pregnant') {
          throw Exception('This pregnancy has already been recorded as delivered.');
        }
        final sireAnimalId = preg['sireAnimalId'] as String?;
        final sireTag = preg['sireTag'] as String?;

        final birthEntry = <String, dynamic>{
          'motherAnimalId': widget.animalId,
          'pregnancyId': widget.pregnancyId,
          'numberBorn': numberBorn,
          'fatherAnimalId': sireAnimalId,
          'fatherTag': sireTag,
          'deliveryDate': Timestamp.fromDate(_deliveryDate),
          'avgWeightKg': avgWeight,
        };

        // Each offspring is its own animal record, linked to both parents
        // and to this week's batch.
        for (var i = 0; i < numberBorn; i++) {
          final animalRef = db.collection('animals').doc();
          tx.set(animalRef, {
            'species': species,
            'breed': widget.animalData['breed'] ?? 'Unknown',
            'sex': _recordDetails && i < _sexes.length ? _sexes[i] : 'Unknown',
            'tagNumber': '$_motherTag-${tagStart + i + 1}',
            'ownerId': _ownerId,
            'district': district,
            'motherAnimalId': widget.animalId,
            'motherTag': _motherTag,
            'fatherAnimalId': sireAnimalId,
            'fatherTag': sireTag,
            'batchId': batchId,
            'birthDate': Timestamp.fromDate(_deliveryDate),
            'birthWeightKg': weights[i],
            'registeredViaFarrowing': true,
            'healthStatus': 'Healthy',
            'createdAt': FieldValue.serverTimestamp(),
          });
        }

        int newTotal;
        if (batchSnap.exists) {
          // Same week, same species: join the existing batch. Its vaccination
          // reminder already exists, so no new one is created.
          final current =
              (batchSnap.data()?['animalCount'] as num?)?.toInt() ?? 0;
          newTotal = current + numberBorn;
          tx.update(batchRef, {
            'animalCount': newTotal,
            'births': FieldValue.arrayUnion([birthEntry]),
            'updatedAt': FieldValue.serverTimestamp(),
          });
        } else {
          newTotal = numberBorn;
          tx.set(batchRef, {
            'ownerId': _ownerId,
            'district': district,
            'species': species,
            'batchType': 'births',
            'weekStart': Timestamp.fromDate(weekStart),
            'weekKey': weekKey,
            'animalCount': newTotal,
            'births': [birthEntry],
            'createdAt': FieldValue.serverTimestamp(),
            'updatedAt': FieldValue.serverTimestamp(),
          });

          // One first-round vaccination reminder for the whole batch.
          final vaccinationRef = db.collection('vaccinations').doc();
          tx.set(vaccinationRef, {
            'animalId': null,
            'batchId': batchId,
            'scope': 'batch',
            'ownerId': _ownerId,
            'district': district,
            'species': species,
            'vaccineId': null,
            'vaccineName': 'First-round vaccination',
            'batchNumber': null,
            'doseNumber': 1,
            'animalsVaccinated': null,
            'dateAdministered': null,
            'nextDueDate': Timestamp.fromDate(firstVaccinationDue),
            'administeredBy': null,
            'remindersSent': [],
            'superseded': false,
            'createdAt': FieldValue.serverTimestamp(),
          });
        }

        tx.update(pregnancyRef, {
          'status': 'Delivered',
          'actualDeliveryDate': Timestamp.fromDate(_deliveryDate),
          'numberBorn': numberBorn,
          'offspringCount': numberBorn,
          'avgWeightKg': avgWeight,
          'batchId': batchId,
        });

        return newTotal;
      });

      if (mounted) {
        final firstTag = '$_motherTag-${tagStart + 1}';
        final lastTag = '$_motherTag-${tagStart + numberBorn}';
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text(
              numberBorn == 1
                  ? 'Birth recorded. Registered $firstTag. This week\'s batch has $total animals.'
                  : 'Birth recorded. Registered $firstTag to $lastTag. This week\'s batch has $total animals.',
            ),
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
    final species = widget.animalData['species'] ?? 'animals';
    final weekStart = weekStartOf(_deliveryDate);
    final n = _numberBorn;

    return Scaffold(
      appBar: AppBar(
        backgroundColor: primaryColor,
        foregroundColor: Colors.white,
        title: const Text('Record Birth'),
      ),
      body: SingleChildScrollView(
        padding: const EdgeInsets.all(20),
        child: Form(
          key: _formKey,
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Text(
                'Mother: $species, Tag $_motherTag',
                style: const TextStyle(
                  fontSize: 16,
                  fontWeight: FontWeight.bold,
                  color: primaryColor,
                ),
              ),
              const SizedBox(height: 16),
              InkWell(
                onTap: _pickDate,
                child: InputDecorator(
                  decoration: const InputDecoration(
                    labelText: 'Delivery Date',
                    border: OutlineInputBorder(),
                    suffixIcon: Icon(Icons.calendar_today),
                  ),
                  child: Text(fmtDate(_deliveryDate)),
                ),
              ),
              const SizedBox(height: 16),
              TextFormField(
                controller: _numberBornController,
                keyboardType: TextInputType.number,
                decoration: InputDecoration(
                  labelText: 'Number Born',
                  helperText: 'Up to $_maxOffspring in one birth',
                  border: const OutlineInputBorder(),
                ),
                onChanged: _syncRows,
                validator: (val) {
                  if (val == null || val.isEmpty) return 'Please enter a number';
                  final count = int.tryParse(val);
                  if (count == null || count <= 0) {
                    return 'Enter a valid number greater than 0';
                  }
                  if (count > _maxOffspring) {
                    return 'Enter $_maxOffspring or fewer';
                  }
                  return null;
                },
              ),
              if (n > 0 && n <= _maxOffspring) ...[
                const SizedBox(height: 8),
                Text(
                  n == 1
                      ? 'Offspring tag: $_motherTag-${_tagStart + 1}'
                      : 'Offspring tags: $_motherTag-${_tagStart + 1} to $_motherTag-${_tagStart + n}',
                  style: const TextStyle(fontSize: 13, color: Colors.grey),
                ),
              ],
              const SizedBox(height: 12),
              SwitchListTile(
                contentPadding: EdgeInsets.zero,
                title: const Text('Record sex and weight for each offspring'),
                subtitle: const Text('Optional. Sex is needed later to choose sires.'),
                value: _recordDetails,
                onChanged: (val) => setState(() => _recordDetails = val),
              ),
              if (_recordDetails && _weightControllers.isNotEmpty) ...[
                const SizedBox(height: 8),
                ...List.generate(_weightControllers.length, (i) {
                  return Padding(
                    padding: const EdgeInsets.only(bottom: 10),
                    child: Row(
                      children: [
                        SizedBox(
                          width: 64,
                          child: Text(
                            '$_motherTag-${_tagStart + i + 1}',
                            style: const TextStyle(
                                fontSize: 13, fontWeight: FontWeight.w600),
                          ),
                        ),
                        const SizedBox(width: 8),
                        Expanded(
                          child: DropdownButtonFormField<String>(
                            value: _sexes[i],
                            isExpanded: true,
                            decoration: const InputDecoration(
                              labelText: 'Sex',
                              border: OutlineInputBorder(),
                              isDense: true,
                            ),
                            items: _sexOptions
                                .map((s) =>
                                    DropdownMenuItem(value: s, child: Text(s)))
                                .toList(),
                            onChanged: (val) =>
                                setState(() => _sexes[i] = val ?? 'Unknown'),
                          ),
                        ),
                        const SizedBox(width: 8),
                        Expanded(
                          child: TextFormField(
                            controller: _weightControllers[i],
                            keyboardType: const TextInputType.numberWithOptions(
                                decimal: true),
                            decoration: const InputDecoration(
                              labelText: 'kg',
                              border: OutlineInputBorder(),
                              isDense: true,
                            ),
                          ),
                        ),
                      ],
                    ),
                  );
                }),
              ],
              const SizedBox(height: 12),
              Container(
                padding: const EdgeInsets.all(12),
                decoration: BoxDecoration(
                  color: Colors.amber.withOpacity(0.1),
                  borderRadius: BorderRadius.circular(8),
                  border: Border.all(color: Colors.amber),
                ),
                child: Text(
                  'Each offspring gets its own record with its tag, mother and '
                  'sire. They also join the batch for the week starting '
                  '${fmtDate(weekStart)}, so one vaccination session can cover '
                  'the group.',
                  style: const TextStyle(fontSize: 12),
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
                      ? const CircularProgressIndicator(color: Colors.white)
                      : const Text('Save Birth Record'),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}