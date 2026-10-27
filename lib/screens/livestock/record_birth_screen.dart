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
  final _avgWeightController = TextEditingController();
  DateTime _deliveryDate = DateTime.now();
  bool _saving = false;

  @override
  void dispose() {
    _numberBornController.dispose();
    _avgWeightController.dispose();
    super.dispose();
  }

  String _fmt(DateTime d) => '${d.day}/${d.month}/${d.year}';

  // Monday of the week containing [d], with no time part.
  DateTime _weekStart(DateTime d) =>
      DateTime(d.year, d.month, d.day - (d.weekday - 1));

  String _weekKey(DateTime ws) =>
      '${ws.year}-${ws.month.toString().padLeft(2, '0')}-${ws.day.toString().padLeft(2, '0')}';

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
      final uid = FirebaseAuth.instance.currentUser?.uid;
      final ownerId = widget.animalData['ownerId'] as String? ?? uid;
      final species = widget.animalData['species'] as String? ?? '';
      final numberBorn = int.parse(_numberBornController.text.trim());
      final avgWeight = double.tryParse(_avgWeightController.text.trim());

      final ownerDoc = await db.collection('users').doc(ownerId).get();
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

      // One batch per farmer + species + week. The deterministic ID is what
      // lets births in the same week find and join the same batch.
      final weekStart = _weekStart(_deliveryDate);
      final weekKey = _weekKey(weekStart);
      final batchId = '${ownerId}_${species.toLowerCase()}_$weekKey';
      final batchRef = db.collection('batches').doc(batchId);
      final pregnancyRef = db.collection('pregnancies').doc(widget.pregnancyId);

      final birthEntry = <String, dynamic>{
        'motherAnimalId': widget.animalId,
        'pregnancyId': widget.pregnancyId,
        'numberBorn': numberBorn,
        'deliveryDate': Timestamp.fromDate(_deliveryDate),
        'avgWeightKg': avgWeight,
      };

      final total = await db.runTransaction<int>((tx) async {
        final batchSnap = await tx.get(batchRef);
        int newTotal;

        if (batchSnap.exists) {
          // Same week, same species: add to the existing batch. The
          // vaccination reminder already exists, so no new one is created.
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
            'ownerId': ownerId,
            'district': district,
            'species': species,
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
            'ownerId': ownerId,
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
          'avgWeightKg': avgWeight,
          'batchId': batchId,
        });

        return newTotal;
      });

      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text(
                'Birth recorded. This week\'s $species batch now has $total animals.'),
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
    final weekStart = _weekStart(_deliveryDate);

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
                  child: Text(_fmt(_deliveryDate)),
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
                validator: (val) {
                  if (val == null || val.isEmpty) return 'Please enter a number';
                  final n = int.tryParse(val);
                  if (n == null || n <= 0) return 'Enter a valid number greater than 0';
                  return null;
                },
              ),
              const SizedBox(height: 16),
              TextFormField(
                controller: _avgWeightController,
                keyboardType:
                    const TextInputType.numberWithOptions(decimal: true),
                decoration: const InputDecoration(
                  labelText: 'Average birth weight in kg (optional)',
                  border: OutlineInputBorder(),
                ),
                validator: (val) {
                  if (val == null || val.isEmpty) return null;
                  final w = double.tryParse(val);
                  if (w == null || w <= 0) return 'Enter a valid weight';
                  return null;
                },
              ),
              const SizedBox(height: 16),
              Container(
                padding: const EdgeInsets.all(12),
                decoration: BoxDecoration(
                  color: Colors.amber.withOpacity(0.1),
                  borderRadius: BorderRadius.circular(8),
                  border: Border.all(color: Colors.amber),
                ),
                child: Text(
                  'All $species born in the week starting ${_fmt(weekStart)} '
                  'are tracked together as one batch with one vaccination '
                  'schedule. Individual animal records are not created.',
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