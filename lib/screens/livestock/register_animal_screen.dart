import 'package:flutter/material.dart';
import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:firebase_auth/firebase_auth.dart';
import 'package:geolocator/geolocator.dart';

class RegisterAnimalScreen extends StatefulWidget {
  const RegisterAnimalScreen({super.key});

  @override
  State<RegisterAnimalScreen> createState() => _RegisterAnimalScreenState();
}

class _RegisterAnimalScreenState extends State<RegisterAnimalScreen> {
  final _formKey = GlobalKey<FormState>();
  final _tagNumberController = TextEditingController();
  final _breedController = TextEditingController();
  final _yearsController = TextEditingController();
  final _monthsController = TextEditingController();
  final FirebaseFirestore _db = FirebaseFirestore.instance;

  bool _isLoading = false;
  bool _isGettingLocation = false;
  String _selectedSpecies = 'Cattle';
  String _selectedSex = 'Male';

  // Age: either an exact date of birth (best for newborns) or an approximate
  // age in years and months (for animals whose birth date is unknown).
  bool _knowsBirthDate = true;
  DateTime? _birthDate;
  double? _latitude;
  double? _longitude;

  final List<String> _species = [
    'Cattle',
    'Pig',
    'Goat',
    'Sheep',
    'Poultry',
    'Other',
  ];

  final List<String> _sexOptions = ['Male', 'Female'];

  @override
  void dispose() {
    _tagNumberController.dispose();
    _breedController.dispose();
    _yearsController.dispose();
    _monthsController.dispose();
    super.dispose();
  }

  Future<void> _getLocation() async {
    setState(() => _isGettingLocation = true);

    try {
      // Check permission
      LocationPermission permission = await Geolocator.checkPermission();
      if (permission == LocationPermission.denied) {
        permission = await Geolocator.requestPermission();
      }

      if (permission == LocationPermission.deniedForever) {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(
            content: Text('Location permission permanently denied. Please enable in settings.'),
            backgroundColor: Colors.red,
          ),
        );
        setState(() => _isGettingLocation = false);
        return;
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

  Future<void> _pickBirthDate() async {
    final now = DateTime.now();
    final picked = await showDatePicker(
      context: context,
      initialDate: _birthDate ?? now,
      firstDate: DateTime(now.year - 30),
      lastDate: now,
      helpText: 'Date of birth (choose today if born today)',
    );
    if (picked != null) setState(() => _birthDate = picked);
  }

  Future<void> _registerAnimal() async {
    if (!_formKey.currentState!.validate()) return;

    // Work out the date of birth
    DateTime? birth;
    var approximate = false;
    if (_knowsBirthDate) {
      birth = _birthDate;
    } else {
      final years = int.tryParse(_yearsController.text.trim()) ?? 0;
      final months = int.tryParse(_monthsController.text.trim()) ?? 0;
      if (years > 0 || months > 0) {
        birth = DateTime.now()
            .subtract(Duration(days: ((years * 12 + months) * 30.44).round()));
        approximate = true;
      }
    }
    if (birth == null) {
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text(_knowsBirthDate
              ? 'Please select the date of birth'
              : 'Please enter the approximate age'),
          backgroundColor: Colors.orange,
        ),
      );
      return;
    }
    final ageInMonths =
        (DateTime.now().difference(birth).inDays / 30.44).floor();

    if (_latitude == null || _longitude == null) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(
          content: Text('Please capture your GPS location first'),
          backgroundColor: Colors.orange,
        ),
      );
      return;
    }

    setState(() => _isLoading = true);

    try {
      final uid = FirebaseAuth.instance.currentUser!.uid;

      // The owner's district is stored on the animal so that officers in
      // that district can be given access to it.
      final userDoc = await _db.collection('users').doc(uid).get();
      final district = userDoc.data()?['district'] as String? ?? '';

      await _db.collection('animals').add({
        'ownerId': uid,
        'district': district,
        'species': _selectedSpecies,
        'breed': _breedController.text.trim(),
        'tagNumber': _tagNumberController.text.trim(),
        'sex': _selectedSex,
        'age': ageInMonths.toString(),
        'birthDate': Timestamp.fromDate(birth),
        'birthDateApproximate': approximate,
        'latitude': _latitude,
        'longitude': _longitude,
        'createdAt': FieldValue.serverTimestamp(),
        'healthStatus': 'Healthy',
      });

      setState(() => _isLoading = false);

      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(
          content: Text('Animal registered successfully!'),
          backgroundColor: Colors.green,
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
        title: const Text('Register Animal'),
        elevation: 0,
      ),
      body: SingleChildScrollView(
        padding: const EdgeInsets.all(20),
        child: Form(
          key: _formKey,
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [

              // Species
              DropdownButtonFormField<String>(
                value: _selectedSpecies,
                decoration: const InputDecoration(
                  labelText: 'Species',
                  prefixIcon: Icon(Icons.pets),
                  border: OutlineInputBorder(),
                ),
                items: _species
                    .map((s) => DropdownMenuItem(value: s, child: Text(s)))
                    .toList(),
                onChanged: (val) => setState(() => _selectedSpecies = val!),
              ),
              const SizedBox(height: 16),

              // Breed
              TextFormField(
                controller: _breedController,
                decoration: const InputDecoration(
                  labelText: 'Breed',
                  prefixIcon: Icon(Icons.category_outlined),
                  border: OutlineInputBorder(),
                ),
                validator: (val) =>
                    val == null || val.isEmpty ? 'Please enter breed' : null,
              ),
              const SizedBox(height: 16),

              // Tag Number
              TextFormField(
                controller: _tagNumberController,
                decoration: const InputDecoration(
                  labelText: 'Tag Number',
                  prefixIcon: Icon(Icons.tag),
                  border: OutlineInputBorder(),
                ),
                validator: (val) =>
                    val == null || val.isEmpty ? 'Please enter tag number' : null,
              ),
              const SizedBox(height: 16),

              // Sex
              DropdownButtonFormField<String>(
                value: _selectedSex,
                decoration: const InputDecoration(
                  labelText: 'Sex',
                  prefixIcon: Icon(Icons.male),
                  border: OutlineInputBorder(),
                ),
                items: _sexOptions
                    .map((s) => DropdownMenuItem(value: s, child: Text(s)))
                    .toList(),
                onChanged: (val) => setState(() => _selectedSex = val!),
              ),
              const SizedBox(height: 16),

              // Age: date of birth, or approximate age
              const Text(
                'Age',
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
                    label: Text('Date of birth'),
                    icon: Icon(Icons.cake_outlined),
                  ),
                  ButtonSegment(
                    value: false,
                    label: Text('Approximate age'),
                    icon: Icon(Icons.hourglass_bottom),
                  ),
                ],
                selected: {_knowsBirthDate},
                onSelectionChanged: (s) =>
                    setState(() => _knowsBirthDate = s.first),
              ),
              const SizedBox(height: 12),
              if (_knowsBirthDate)
                InkWell(
                  onTap: _pickBirthDate,
                  child: InputDecorator(
                    decoration: const InputDecoration(
                      labelText: 'Date of birth',
                      helperText: 'Newborn? Choose today\'s date.',
                      prefixIcon: Icon(Icons.calendar_today_outlined),
                      border: OutlineInputBorder(),
                    ),
                    child: Text(
                      _birthDate == null
                          ? 'Tap to select'
                          : '${_birthDate!.day}/${_birthDate!.month}/${_birthDate!.year}',
                    ),
                  ),
                )
              else
                Row(
                  children: [
                    Expanded(
                      child: TextFormField(
                        controller: _yearsController,
                        keyboardType: TextInputType.number,
                        decoration: const InputDecoration(
                          labelText: 'Years',
                          border: OutlineInputBorder(),
                        ),
                      ),
                    ),
                    const SizedBox(width: 12),
                    Expanded(
                      child: TextFormField(
                        controller: _monthsController,
                        keyboardType: TextInputType.number,
                        decoration: const InputDecoration(
                          labelText: 'Months',
                          border: OutlineInputBorder(),
                        ),
                      ),
                    ),
                  ],
                ),
              const SizedBox(height: 16),

              // GPS Location
              Container(
                padding: const EdgeInsets.all(16),
                decoration: BoxDecoration(
                  border: Border.all(color: Colors.grey),
                  borderRadius: BorderRadius.circular(4),
                ),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    const Text(
                      'Farm GPS Location',
                      style: TextStyle(
                        fontSize: 13,
                        color: Colors.grey,
                      ),
                    ),
                    const SizedBox(height: 8),
                    _latitude != null
                        ? Text(
                            'Lat: ${_latitude!.toStringAsFixed(6)}\nLng: ${_longitude!.toStringAsFixed(6)}',
                            style: const TextStyle(
                              color: Colors.green,
                              fontWeight: FontWeight.bold,
                            ),
                          )
                        : const Text(
                            'No location captured yet',
                            style: TextStyle(color: Colors.grey),
                          ),
                    const SizedBox(height: 12),
                    SizedBox(
                      width: double.infinity,
                      child: OutlinedButton.icon(
                        onPressed: _isGettingLocation ? null : _getLocation,
                        icon: _isGettingLocation
                            ? const SizedBox(
                                width: 16,
                                height: 16,
                                child: CircularProgressIndicator(strokeWidth: 2),
                              )
                            : const Icon(Icons.my_location),
                        label: Text(
                          _isGettingLocation
                              ? 'Getting location...'
                              : 'Capture GPS Location',
                        ),
                        style: OutlinedButton.styleFrom(
                          foregroundColor: const Color(0xFF1F4E79),
                          side: const BorderSide(color: Color(0xFF1F4E79)),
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
                  onPressed: _isLoading ? null : _registerAnimal,
                  style: ElevatedButton.styleFrom(
                    backgroundColor: const Color(0xFF1F4E79),
                    foregroundColor: Colors.white,
                    shape: RoundedRectangleBorder(
                      borderRadius: BorderRadius.circular(8),
                    ),
                  ),
                  child: _isLoading
                      ? const CircularProgressIndicator(color: Colors.white)
                      : const Text(
                          'Register Animal',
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