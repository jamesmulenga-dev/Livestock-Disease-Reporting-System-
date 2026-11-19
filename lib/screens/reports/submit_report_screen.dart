import 'package:flutter/material.dart';
import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:firebase_auth/firebase_auth.dart';
import 'package:geolocator/geolocator.dart';

class SubmitReportScreen extends StatefulWidget {
  const SubmitReportScreen({super.key});

  @override
  State<SubmitReportScreen> createState() => _SubmitReportScreenState();
}

class _SubmitReportScreenState extends State<SubmitReportScreen> {
  final _formKey = GlobalKey<FormState>();
  final _descriptionController = TextEditingController();
  final _affectedController = TextEditingController();
  final FirebaseFirestore _db = FirebaseFirestore.instance;

  bool _isLoading = false;
  bool _isGettingLocation = false;
  bool _isLoadingAnimals = true;
  double? _latitude;
  double? _longitude;

  // One animal, or a group of animals
  bool _singleAnimal = true;
  String _groupSpecies = 'Cattle';
  static const _speciesOptions = ['Cattle', 'Pig', 'Goat', 'Sheep', 'Poultry', 'Other'];

  // Selected animal
  String? _selectedAnimalId;
  String _selectedAnimalSpecies = '';
  String _selectedAnimalTag = '';

  // User info
  String _userName = '';
  String _userDistrict = '';

  // Animals list
  List<Map<String, dynamic>> _animals = [];

  // Symptoms checklist
  final Map<String, bool> _symptoms = {
    'Fever / High Temperature': false,
    'Loss of Appetite': false,
    'Diarrhoea': false,
    'Nasal Discharge': false,
    'Coughing / Difficulty Breathing': false,
    'Lameness / Unable to Walk': false,
    'Skin Lesions / Blisters': false,
    'Sudden Death': false,
    'Swollen Lymph Nodes': false,
    'Unusual Behaviour': false,
  };

  @override
  void initState() {
    super.initState();
    _loadUserAndAnimals();
  }

  @override
  void dispose() {
    _descriptionController.dispose();
    _affectedController.dispose();
    super.dispose();
  }

  Future<void> _loadUserAndAnimals() async {
    final uid = FirebaseAuth.instance.currentUser?.uid;
    if (uid == null) return;

    // Load user info
    final userDoc = await _db.collection('users').doc(uid).get();
    setState(() {
      _userName = userDoc['name'] ?? '';
      _userDistrict = userDoc['district'] ?? '';
    });

    // Load user's animals
    final animalsSnap = await _db
        .collection('animals')
        .where('ownerId', isEqualTo: uid)
        .get();

    setState(() {
      _animals = animalsSnap.docs
          .map((doc) => {'id': doc.id, ...doc.data()})
          .toList();
      _isLoadingAnimals = false;
    });
  }

  Future<void> _getLocation() async {
    setState(() => _isGettingLocation = true);

    try {
      LocationPermission permission = await Geolocator.checkPermission();
      if (permission == LocationPermission.denied) {
        permission = await Geolocator.requestPermission();
      }

      Position position = await Geolocator.getCurrentPosition(
        desiredAccuracy: LocationAccuracy.high,
      );

      setState(() {
        _latitude = position.latitude;
        _longitude = position.longitude;
        _isGettingLocation = false;
      });

      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(
          content: Text('Location captured successfully'),
          backgroundColor: Colors.green,
        ),
      );
    } catch (e) {
      setState(() => _isGettingLocation = false);
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text('Failed to get location: $e'),
          backgroundColor: Colors.red,
        ),
      );
    }
  }

  Future<void> _submitReport() async {
    if (!_formKey.currentState!.validate()) return;

    if (_singleAnimal && _selectedAnimalId == null) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(
          content: Text('Please select an animal'),
          backgroundColor: Colors.orange,
        ),
      );
      return;
    }

    final selectedSymptoms = _symptoms.entries
        .where((e) => e.value)
        .map((e) => e.key)
        .toList();

    if (selectedSymptoms.isEmpty) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(
          content: Text('Please select at least one symptom'),
          backgroundColor: Colors.orange,
        ),
      );
      return;
    }

    if (_latitude == null || _longitude == null) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(
          content: Text('Please capture GPS location first'),
          backgroundColor: Colors.orange,
        ),
      );
      return;
    }

    setState(() => _isLoading = true);

    try {
      final uid = FirebaseAuth.instance.currentUser!.uid;

      await _db.collection('health_reports').add({
        'animalId': _singleAnimal ? _selectedAnimalId : 'group',
        'animalSpecies': _singleAnimal ? _selectedAnimalSpecies : _groupSpecies,
        'animalTagNumber': _singleAnimal ? _selectedAnimalTag : 'Group',
        'ownerId': uid,
        'ownerName': _userName,
        'district': _userDistrict,
        'symptoms': selectedSymptoms,
        'description': _descriptionController.text.trim(),
        'affectedAnimals':
            _singleAnimal ? 1 : (int.tryParse(_affectedController.text) ?? 2),
        'latitude': _latitude,
        'longitude': _longitude,
        'status': 'Pending',
        'createdAt': FieldValue.serverTimestamp(),
      });

      setState(() => _isLoading = false);

      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(
          content: Text('Report submitted successfully! Routed to Camp Officer.'),
          backgroundColor: Colors.green,
          duration: Duration(seconds: 3),
        ),
      );

      Navigator.pop(context);
    } catch (e) {
      setState(() => _isLoading = false);
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text('Error: $e'),
          backgroundColor: Colors.red,
        ),
      );
    }
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(
        backgroundColor: const Color(0xFF1F4E79),
        foregroundColor: Colors.white,
        title: const Text('Report Health Event'),
        elevation: 0,
      ),
      body: _isLoadingAnimals
          ? const Center(child: CircularProgressIndicator())
          : SingleChildScrollView(
              padding: const EdgeInsets.all(20),
              child: Form(
                key: _formKey,
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [

                    // What is being reported: one animal or a group
                    const Text(
                      'What are you reporting?',
                      style: TextStyle(
                        fontWeight: FontWeight.bold,
                        fontSize: 15,
                        color: Color(0xFF1F4E79),
                      ),
                    ),
                    const SizedBox(height: 8),
                    SegmentedButton<bool>(
                      segments: const [
                        ButtonSegment(
                          value: true,
                          label: Text('One animal'),
                          icon: Icon(Icons.pets),
                        ),
                        ButtonSegment(
                          value: false,
                          label: Text('Several animals'),
                          icon: Icon(Icons.groups),
                        ),
                      ],
                      selected: {_singleAnimal},
                      onSelectionChanged: (s) =>
                          setState(() => _singleAnimal = s.first),
                    ),
                    const SizedBox(height: 20),

                    if (_singleAnimal) ...[
                    // Select Animal
                    const Text(
                      'Select the sick animal',
                      style: TextStyle(
                        fontWeight: FontWeight.bold,
                        fontSize: 15,
                        color: Color(0xFF1F4E79),
                      ),
                    ),
                    const SizedBox(height: 8),
                    _animals.isEmpty
                        ? Container(
                            padding: const EdgeInsets.all(16),
                            decoration: BoxDecoration(
                              border: Border.all(color: Colors.orange),
                              borderRadius: BorderRadius.circular(8),
                              color: Colors.orange[50],
                            ),
                            child: const Text(
                              'No animals registered. Register an animal, or choose "Several animals" above to report a group.',
                              style: TextStyle(color: Colors.orange),
                            ),
                          )
                        : DropdownButtonFormField<String>(
                            value: _selectedAnimalId,
                            decoration: const InputDecoration(
                              prefixIcon: Icon(Icons.pets),
                              border: OutlineInputBorder(),
                              hintText: 'Select an animal',
                            ),
                            items: _animals.map((animal) {
                              return DropdownMenuItem<String>(
                                value: animal['id'],
                                child: Text(
                                  '${animal['species']} — Tag: ${animal['tagNumber']}',
                                ),
                              );
                            }).toList(),
                            onChanged: (val) {
                              setState(() {
                                _selectedAnimalId = val;
                                final selected = _animals
                                    .firstWhere((a) => a['id'] == val);
                                _selectedAnimalSpecies =
                                    selected['species'] ?? '';
                                _selectedAnimalTag =
                                    selected['tagNumber'] ?? '';
                              });
                            },
                          ),
                    const SizedBox(height: 20),
                    ],

                    if (!_singleAnimal) ...[
                      const Text(
                        'Species affected',
                        style: TextStyle(
                          fontWeight: FontWeight.bold,
                          fontSize: 15,
                          color: Color(0xFF1F4E79),
                        ),
                      ),
                      const SizedBox(height: 8),
                      DropdownButtonFormField<String>(
                        value: _groupSpecies,
                        decoration: const InputDecoration(
                          prefixIcon: Icon(Icons.pets),
                          border: OutlineInputBorder(),
                        ),
                        items: _speciesOptions
                            .map((sp) => DropdownMenuItem(value: sp, child: Text(sp)))
                            .toList(),
                        onChanged: (v) =>
                            setState(() => _groupSpecies = v ?? 'Cattle'),
                      ),
                      const SizedBox(height: 16),
                      const Text(
                        'How many are sick?',
                        style: TextStyle(
                          fontWeight: FontWeight.bold,
                          fontSize: 15,
                          color: Color(0xFF1F4E79),
                        ),
                      ),
                      const SizedBox(height: 8),
                      TextFormField(
                        controller: _affectedController,
                        keyboardType: TextInputType.number,
                        decoration: const InputDecoration(
                          prefixIcon: Icon(Icons.numbers),
                          border: OutlineInputBorder(),
                          hintText: 'e.g. 5',
                        ),
                        validator: (val) {
                          final n = int.tryParse((val ?? '').trim());
                          if (n == null || n < 2) {
                            return 'Enter 2 or more (use "One animal" for a single sick animal)';
                          }
                          return null;
                        },
                      ),
                      const SizedBox(height: 20),
                    ],

                    // Symptoms checklist
                    const Text(
                      'Observed Symptoms',
                      style: TextStyle(
                        fontWeight: FontWeight.bold,
                        fontSize: 15,
                        color: Color(0xFF1F4E79),
                      ),
                    ),
                    const SizedBox(height: 8),
                    Container(
                      decoration: BoxDecoration(
                        border: Border.all(color: Colors.grey),
                        borderRadius: BorderRadius.circular(8),
                      ),
                      child: Column(
                        children: _symptoms.keys.map((symptom) {
                          return CheckboxListTile(
                            title: Text(
                              symptom,
                              style: const TextStyle(fontSize: 14),
                            ),
                            value: _symptoms[symptom],
                            activeColor: const Color(0xFF1F4E79),
                            controlAffinity: ListTileControlAffinity.leading,
                            dense: true,
                            onChanged: (val) {
                              setState(() => _symptoms[symptom] = val!);
                            },
                          );
                        }).toList(),
                      ),
                    ),
                    const SizedBox(height: 20),

                    // Additional description
                    const Text(
                      'Additional Description',
                      style: TextStyle(
                        fontWeight: FontWeight.bold,
                        fontSize: 15,
                        color: Color(0xFF1F4E79),
                      ),
                    ),
                    const SizedBox(height: 8),
                    TextFormField(
                      controller: _descriptionController,
                      maxLines: 4,
                      decoration: const InputDecoration(
                        border: OutlineInputBorder(),
                        hintText:
                            'Describe the condition of the animal in more detail...',
                      ),
                      validator: (val) => val == null || val.isEmpty
                          ? 'Please provide a description'
                          : null,
                    ),
                    const SizedBox(height: 20),

                    // GPS Location
                    const Text(
                      'Incident Location',
                      style: TextStyle(
                        fontWeight: FontWeight.bold,
                        fontSize: 15,
                        color: Color(0xFF1F4E79),
                      ),
                    ),
                    const SizedBox(height: 8),
                    Container(
                      padding: const EdgeInsets.all(16),
                      decoration: BoxDecoration(
                        border: Border.all(color: Colors.grey),
                        borderRadius: BorderRadius.circular(8),
                      ),
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          _latitude != null
                              ? Row(
                                  children: [
                                    const Icon(Icons.location_on,
                                        color: Colors.green),
                                    const SizedBox(width: 8),
                                    Text(
                                      'Lat: ${_latitude!.toStringAsFixed(4)}, Lng: ${_longitude!.toStringAsFixed(4)}',
                                      style: const TextStyle(
                                        color: Colors.green,
                                        fontWeight: FontWeight.bold,
                                      ),
                                    ),
                                  ],
                                )
                              : const Text(
                                  'No location captured yet',
                                  style: TextStyle(color: Colors.grey),
                                ),
                          const SizedBox(height: 12),
                          SizedBox(
                            width: double.infinity,
                            child: OutlinedButton.icon(
                              onPressed:
                                  _isGettingLocation ? null : _getLocation,
                              icon: _isGettingLocation
                                  ? const SizedBox(
                                      width: 16,
                                      height: 16,
                                      child: CircularProgressIndicator(
                                          strokeWidth: 2),
                                    )
                                  : const Icon(Icons.my_location),
                              label: Text(
                                _isGettingLocation
                                    ? 'Getting location...'
                                    : 'Capture GPS Location',
                              ),
                              style: OutlinedButton.styleFrom(
                                foregroundColor: const Color(0xFF1F4E79),
                                side: const BorderSide(
                                    color: Color(0xFF1F4E79)),
                              ),
                            ),
                          ),
                        ],
                      ),
                    ),
                    const SizedBox(height: 28),

                    // Submit button
                    SizedBox(
                      height: 52,
                      child: ElevatedButton(
                        onPressed: _isLoading ? null : _submitReport,
                        style: ElevatedButton.styleFrom(
                          backgroundColor: const Color(0xFF1F4E79),
                          foregroundColor: Colors.white,
                          shape: RoundedRectangleBorder(
                            borderRadius: BorderRadius.circular(8),
                          ),
                        ),
                        child: _isLoading
                            ? const CircularProgressIndicator(
                                color: Colors.white)
                            : const Text(
                                'Submit Report',
                                style: TextStyle(fontSize: 16),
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