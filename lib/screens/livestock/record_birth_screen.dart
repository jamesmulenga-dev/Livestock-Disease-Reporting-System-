import 'package:flutter/material.dart';
import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:firebase_auth/firebase_auth.dart';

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

  final _formKey = GlobalKey<FormState>();
  final _numberBornController = TextEditingController();
  DateTime _deliveryDate = DateTime.now();
  bool _recordIndividualWeights = false;
  List<TextEditingController> _weightControllers = [];
  bool _saving = false;

  @override
  void dispose() {
    _numberBornController.dispose();
    for (final c in _weightControllers) {
      c.dispose();
    }
    super.dispose();
  }

  void _updateWeightFields(String value) {
    final n = int.tryParse(value) ?? 0;
    setState(() {
      _weightControllers = List.generate(
        n,
        (i) => i < _weightControllers.length
            ? _weightControllers[i]
            : TextEditingController(),
      );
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
      final uid = FirebaseAuth.instance.currentUser?.uid;
      final ownerId = widget.animalData['ownerId'] as String? ?? uid;
      final species = widget.animalData['species'] as String? ?? '';
      final numberBorn = int.parse(_numberBornController.text.trim());

      final ownerDoc =
          await FirebaseFirestore.instance.collection('users').doc(ownerId).get();
      final district = ownerDoc.data()?['district'] as String? ?? '';

      // Look up this species' first-vaccination window
      final speciesSnap = await FirebaseFirestore.instance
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

      final offspring = <Map<String, dynamic>>[];
      final batch = FirebaseFirestore.instance.batch();
      final litterCode = 'LITTER-${DateTime.now().millisecondsSinceEpoch}';

      for (int i = 0; i < numberBorn; i++) {
        final tempId = '$litterCode-${i + 1}';
        final weight = _recordIndividualWeights && i < _weightControllers.length
            ? double.tryParse(_weightControllers[i].text.trim())
            : null;

        offspring.add({'tempId': tempId, 'weight': weight});

        // Register each offspring as its own animal record, linked back to
        // the mother, so it gets its own full traceability going forward.
        final animalRef = FirebaseFirestore.instance.collection('animals').doc();
        batch.set(animalRef, {
          'species': species,
          'breed': widget.animalData['breed'] ?? 'Unknown',
          'sex': 'Unknown',
          'tagNumber': tempId,
          'ownerId': ownerId,
          'motherAnimalId': widget.animalId,
          'registeredViaFarrowing': true,
          'createdAt': FieldValue.serverTimestamp(),
        });

        // Schedule a first-round vaccination reminder for this offspring.
        // The specific vaccine is chosen later by whoever administers it,
        // via the normal Record Vaccination screen — this just makes sure
        // the due date shows up in the reminder pipeline automatically.
        final vaccinationRef =
            FirebaseFirestore.instance.collection('vaccinations').doc();
        batch.set(vaccinationRef, {
          'animalId': animalRef.id,
          'ownerId': ownerId,
          'district': district,
          'vaccineId': null,
          'vaccineName': 'First-round vaccination (species TBD)',
          'batchNumber': null,
          'doseNumber': 1,
          'dateAdministered': null,
          'nextDueDate': Timestamp.fromDate(firstVaccinationDue),
          'administeredBy': null,
          'reminderSent': false,
          'createdAt': FieldValue.serverTimestamp(),
        });
      }

      batch.update(
        FirebaseFirestore.instance.collection('pregnancies').doc(widget.pregnancyId),
        {
          'status': 'Delivered',
          'actualDeliveryDate': Timestamp.fromDate(_deliveryDate),
          'numberBorn': numberBorn,
          'offspring': offspring,
        },
      );

      await batch.commit();

      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(
            content: Text('Birth recorded and offspring registered'),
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
              InkWell(
                onTap: _pickDate,
                child: InputDecorator(
                  decoration: const InputDecoration(
                    labelText: 'Delivery Date',
                    border: OutlineInputBorder(),
                    suffixIcon: Icon(Icons.calendar_today),
                  ),
                  child: Text(
                    '${_deliveryDate.day}/${_deliveryDate.month}/${_deliveryDate.year}',
                  ),
                ),
              ),
              const SizedBox(height: 16),
              TextFormField(
                controller: _numberBornController,
                keyboardType: TextInputType.number,
                decoration: const InputDecoration(
                  labelText: 'Number Born',
                  border: OutlineInputBorder(),
                ),
                onChanged: _updateWeightFields,
                validator: (val) {
                  if (val == null || val.isEmpty) return 'Please enter a number';
                  final n = int.tryParse(val);
                  if (n == null || n <= 0) return 'Enter a valid number greater than 0';
                  return null;
                },
              ),
              const SizedBox(height: 12),
              SwitchListTile(
                contentPadding: EdgeInsets.zero,
                title: const Text('Record individual weights'),
                value: _recordIndividualWeights,
                onChanged: (val) => setState(() => _recordIndividualWeights = val),
              ),
              if (_recordIndividualWeights && _weightControllers.isNotEmpty) ...[
                const SizedBox(height: 8),
                ..._weightControllers.asMap().entries.map((entry) {
                  final i = entry.key;
                  final controller = entry.value;
                  return Padding(
                    padding: const EdgeInsets.only(bottom: 10),
                    child: TextFormField(
                      controller: controller,
                      keyboardType:
                          const TextInputType.numberWithOptions(decimal: true),
                      decoration: InputDecoration(
                        labelText: 'Offspring ${i + 1} weight (kg)',
                        border: const OutlineInputBorder(),
                      ),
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
                child: const Text(
                  'Each offspring will be registered as its own animal record '
                  'and scheduled for a first-round vaccination reminder '
                  'automatically.',
                  style: TextStyle(fontSize: 12),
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