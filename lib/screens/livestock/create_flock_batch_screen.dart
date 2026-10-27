import 'package:flutter/material.dart';
import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:firebase_auth/firebase_auth.dart';
import '../../models/batch_helpers.dart';

class CreateFlockBatchScreen extends StatefulWidget {
  const CreateFlockBatchScreen({super.key});

  @override
  State<CreateFlockBatchScreen> createState() => _CreateFlockBatchScreenState();
}

class _CreateFlockBatchScreenState extends State<CreateFlockBatchScreen> {
  static const Color primaryColor = Color(0xFF1F4E79);
  static const List<String> _speciesOptions = [
    'Poultry',
    'Pig',
    'Cattle',
    'Goat',
    'Sheep',
  ];

  final _formKey = GlobalKey<FormState>();
  final _labelController = TextEditingController();
  final _countController = TextEditingController();
  String _species = 'Poultry';
  bool _saving = false;

  @override
  void dispose() {
    _labelController.dispose();
    _countController.dispose();
    super.dispose();
  }

  Future<void> _save() async {
    if (!_formKey.currentState!.validate()) return;
    setState(() => _saving = true);

    try {
      final uid = FirebaseAuth.instance.currentUser?.uid;
      final count = int.parse(_countController.text.trim());

      final userDoc =
          await FirebaseFirestore.instance.collection('users').doc(uid).get();
      final district = userDoc.data()?['district'] as String? ?? '';

      final weekStart = weekStartOf(DateTime.now());

      await FirebaseFirestore.instance.collection('batches').add({
        'ownerId': uid,
        'district': district,
        'species': _species,
        'batchType': 'flock',
        'label': _labelController.text.trim(),
        'weekStart': Timestamp.fromDate(weekStart),
        'weekKey': weekKeyOf(weekStart),
        'animalCount': count,
        'births': [],
        'createdAt': FieldValue.serverTimestamp(),
        'updatedAt': FieldValue.serverTimestamp(),
      });

      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(
            content: Text('Batch created'),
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
        title: const Text('Create Flock Batch'),
      ),
      body: SingleChildScrollView(
        padding: const EdgeInsets.all(20),
        child: Form(
          key: _formKey,
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              const Text(
                'Use this for a group you manage together, such as a flock of '
                'chickens, instead of registering every animal.',
                style: TextStyle(fontSize: 13, color: Colors.grey),
              ),
              const SizedBox(height: 20),
              DropdownButtonFormField<String>(
                value: _species,
                decoration: const InputDecoration(
                  labelText: 'Species',
                  border: OutlineInputBorder(),
                ),
                items: _speciesOptions
                    .map((s) => DropdownMenuItem(value: s, child: Text(s)))
                    .toList(),
                onChanged: (val) => setState(() => _species = val!),
              ),
              const SizedBox(height: 16),
              TextFormField(
                controller: _labelController,
                decoration: const InputDecoration(
                  labelText: 'Name (optional, e.g. Layers shed 1)',
                  border: OutlineInputBorder(),
                ),
              ),
              const SizedBox(height: 16),
              TextFormField(
                controller: _countController,
                keyboardType: TextInputType.number,
                decoration: const InputDecoration(
                  labelText: 'Number of animals',
                  border: OutlineInputBorder(),
                ),
                validator: (val) {
                  if (val == null || val.isEmpty) return 'Please enter a number';
                  final n = int.tryParse(val);
                  if (n == null || n <= 0) return 'Enter a valid number greater than 0';
                  return null;
                },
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
                      : const Text('Create Batch'),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}