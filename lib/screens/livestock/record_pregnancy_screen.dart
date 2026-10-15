import 'package:flutter/material.dart';
import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:firebase_auth/firebase_auth.dart';

class RecordPregnancyScreen extends StatefulWidget {
  final String animalId;
  final Map<String, dynamic> animalData;

  const RecordPregnancyScreen({
    super.key,
    required this.animalId,
    required this.animalData,
  });

  @override
  State<RecordPregnancyScreen> createState() => _RecordPregnancyScreenState();
}

class _RecordPregnancyScreenState extends State<RecordPregnancyScreen> {
  static const Color primaryColor = Color(0xFF1F4E79);

  DateTime _matingDate = DateTime.now();
  Map<String, dynamic>? _speciesRef;
  bool _loading = true;
  bool _saving = false;
  String? _loadError;

  @override
  void initState() {
    super.initState();
    _loadSpeciesReference();
  }

  Future<void> _loadSpeciesReference() async {
    try {
      final species = widget.animalData['species'] as String? ?? '';
      final snapshot = await FirebaseFirestore.instance
          .collection('species_reference')
          .where('species', isEqualTo: species)
          .limit(1)
          .get();

      setState(() {
        _speciesRef =
            snapshot.docs.isNotEmpty ? snapshot.docs.first.data() : null;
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
      initialDate: _matingDate,
      firstDate: DateTime.now().subtract(const Duration(days: 300)),
      lastDate: DateTime.now(),
    );
    if (picked != null) {
      setState(() => _matingDate = picked);
    }
  }

  DateTime? get _presumedDeliveryDate {
    if (_speciesRef == null) return null;
    final gestationDays = _speciesRef!['gestationDays'] as int;
    return _matingDate.add(Duration(days: gestationDays));
  }

  Future<void> _save() async {
    if (_speciesRef == null) return;
    setState(() => _saving = true);

    try {
      final uid = FirebaseAuth.instance.currentUser?.uid;
      final ownerId = widget.animalData['ownerId'] as String? ?? uid;
      final ownerDoc =
          await FirebaseFirestore.instance.collection('users').doc(ownerId).get();
      final district = ownerDoc.data()?['district'] as String? ?? '';

      await FirebaseFirestore.instance.collection('pregnancies').add({
        'animalId': widget.animalId,
        'ownerId': ownerId,
        'district': district,
        'species': widget.animalData['species'],
        'matingDate': Timestamp.fromDate(_matingDate),
        'presumedDeliveryDate': Timestamp.fromDate(_presumedDeliveryDate!),
        'status': 'Pregnant',
        'createdAt': FieldValue.serverTimestamp(),
      });

      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(
            content: Text('Pregnancy recorded successfully'),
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
    final species = widget.animalData['species'] ?? 'Unknown';
    final tagNo = widget.animalData['tagNumber'] ?? 'N/A';

    return Scaffold(
      appBar: AppBar(
        backgroundColor: primaryColor,
        foregroundColor: Colors.white,
        title: const Text('Record Pregnancy'),
      ),
      body: _loading
          ? const Center(child: CircularProgressIndicator())
          : _loadError != null
              ? Center(
                  child: Padding(
                    padding: const EdgeInsets.all(24),
                    child: Text('Error: $_loadError', textAlign: TextAlign.center),
                  ),
                )
              : _speciesRef == null
                  ? Center(
                      child: Padding(
                        padding: const EdgeInsets.all(24),
                        child: Text(
                          'No gestation data found for $species. Ask a National '
                          'Administrator to add it to species_reference.',
                          textAlign: TextAlign.center,
                        ),
                      ),
                    )
                  : SingleChildScrollView(
                      padding: const EdgeInsets.all(20),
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
                          InkWell(
                            onTap: _pickDate,
                            child: InputDecorator(
                              decoration: const InputDecoration(
                                labelText: 'Mating / Service Date',
                                border: OutlineInputBorder(),
                                suffixIcon: Icon(Icons.calendar_today),
                              ),
                              child: Text(
                                '${_matingDate.day}/${_matingDate.month}/${_matingDate.year}',
                              ),
                            ),
                          ),
                          const SizedBox(height: 20),
                          Container(
                            padding: const EdgeInsets.all(16),
                            decoration: BoxDecoration(
                              color: primaryColor.withOpacity(0.08),
                              borderRadius: BorderRadius.circular(12),
                            ),
                            child: Column(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                Text(
                                  'Gestation period for $species: ${_speciesRef!['gestationDays']} days',
                                  style: const TextStyle(
                                      fontSize: 13, color: Colors.grey),
                                ),
                                const SizedBox(height: 8),
                                Text(
                                  'Presumed Delivery Date: ${_presumedDeliveryDate!.day}/${_presumedDeliveryDate!.month}/${_presumedDeliveryDate!.year}',
                                  style: const TextStyle(
                                    fontSize: 15,
                                    fontWeight: FontWeight.bold,
                                    color: primaryColor,
                                  ),
                                ),
                              ],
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
                                  : const Text('Save Pregnancy Record'),
                            ),
                          ),
                        ],
                      ),
                    ),
    );
  }
}