import 'dart:typed_data';

import 'package:flutter/material.dart';
import '../../widgets/voice_note.dart';
import 'package:firebase_storage/firebase_storage.dart';
import 'package:image_picker/image_picker.dart';
import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:firebase_auth/firebase_auth.dart';
import 'package:geolocator/geolocator.dart';
import 'package:flutter/services.dart';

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

  // Photos attached to the report (optional, up to 3)
  static const int _maxPhotos = 3;
  final ImagePicker _picker = ImagePicker();
  final List<({Uint8List bytes, String mime})> _photos = [];
  VoiceNote? _voice;
  String _severity = 'Mild';
  String _groupSpecies = 'Cattle';
  static const _speciesOptions = ['Cattle', 'Pig', 'Goat', 'Sheep', 'Poultry', 'Other'];

  // Selected animal
  String? _selectedAnimalId;
  String _selectedAnimalSpecies = '';
  String _selectedAnimalTag = '';

  // Age, weight, treatment and history
  final _weightController = TextEditingController();
  final _ageYearsController = TextEditingController();
  final _ageMonthsController = TextEditingController();
  final _drugController = TextEditingController();
  final _doseController = TextEditingController();
  final _historyController = TextEditingController();
  bool _treated = false;
  DateTime _treatmentDate = DateTime.now();

  // Farm location saved at registration (used as the default report location)
  double? _farmLat;
  double? _farmLng;
  bool _usingFarmLocation = false;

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
    _weightController.dispose();
    _ageYearsController.dispose();
    _ageMonthsController.dispose();
    _drugController.dispose();
    _doseController.dispose();
    _historyController.dispose();
    super.dispose();
  }

  Future<void> _loadUserAndAnimals() async {
    final uid = FirebaseAuth.instance.currentUser?.uid;
    if (uid == null) return;

    // Load user info
    final userDoc = await _db.collection('users').doc(uid).get();
    final ud = userDoc.data() ?? <String, dynamic>{};
    setState(() {
      _userName = ud['name'] ?? '';
      _userDistrict = ud['district'] ?? '';
      if (ud['farmLatitude'] is num && ud['farmLongitude'] is num) {
        _farmLat = (ud['farmLatitude'] as num).toDouble();
        _farmLng = (ud['farmLongitude'] as num).toDouble();
        // Use the saved farm location unless the farmer chooses otherwise
        _latitude = _farmLat;
        _longitude = _farmLng;
        _usingFarmLocation = true;
      }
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
        _usingFarmLocation = false;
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

  Future<void> _addPhotos(ImageSource source) async {
    try {
      final room = _maxPhotos - _photos.length;
      if (room <= 0) return;
      final List<XFile> picked;
      if (source == ImageSource.camera) {
        final one = await _picker.pickImage(
            source: source, imageQuality: 70, maxWidth: 1280);
        picked = one == null ? [] : [one];
      } else {
        picked = await _picker.pickMultiImage(imageQuality: 70, maxWidth: 1280);
      }
      for (final x in picked.take(room)) {
        final bytes = await x.readAsBytes();
        _photos.add((bytes: bytes, mime: x.mimeType ?? 'image/jpeg'));
      }
      if (mounted) setState(() {});
    } catch (e) {
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text('Could not add photo: $e'), backgroundColor: Colors.red),
      );
    }
  }

  void _choosePhotoSource() {
    showModalBottomSheet(
      context: context,
      builder: (ctx) => SafeArea(
        child: Wrap(children: [
          ListTile(
            leading: const Icon(Icons.photo_camera),
            title: const Text('Take a photo'),
            onTap: () {
              Navigator.pop(ctx);
              _addPhotos(ImageSource.camera);
            },
          ),
          ListTile(
            leading: const Icon(Icons.photo_library),
            title: const Text('Choose from gallery'),
            onTap: () {
              Navigator.pop(ctx);
              _addPhotos(ImageSource.gallery);
            },
          ),
        ]),
      ),
    );
  }

  /// Age in months and whether it is approximate, from the chosen animal's
  /// date of birth (one animal) or the age typed in (several animals).
  ({int months, bool approx}) _ageForReport() {
    if (_singleAnimal) {
      final a = _animals.firstWhere((x) => x['id'] == _selectedAnimalId,
          orElse: () => {});
      final bd = a['birthDate'];
      if (bd is Timestamp) {
        final m = (DateTime.now().difference(bd.toDate()).inDays / 30.44).floor();
        return (months: m < 0 ? 0 : m, approx: a['birthDateApproximate'] == true);
      }
    }
    final y = int.tryParse(_ageYearsController.text.trim()) ?? 0;
    final m = int.tryParse(_ageMonthsController.text.trim()) ?? 0;
    return (months: y * 12 + m, approx: true);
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

    if (_treated && _drugController.text.trim().isEmpty) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(
          content: Text('Enter the name of the drug you gave, or switch treatment off'),
          backgroundColor: Colors.orange,
        ),
      );
      return;
    }

    setState(() => _isLoading = true);

    try {
      final uid = FirebaseAuth.instance.currentUser!.uid;
      final age = _ageForReport();

      // Upload photos first so the report always carries working links
      final photoUrls = <String>[];
      final stamp = DateTime.now().millisecondsSinceEpoch;
      for (var i = 0; i < _photos.length; i++) {
        final ref = FirebaseStorage.instance
            .ref('report_photos/$uid/${stamp}_$i.jpg');
        await ref.putData(
          _photos[i].bytes,
          SettableMetadata(contentType: _photos[i].mime),
        );
        photoUrls.add(await ref.getDownloadURL());
      }

      String? audioUrl;
      if (_voice != null) {
        final aref = FirebaseStorage.instance
            .ref('report_audio/$uid/$stamp.${_voice!.ext}');
        await aref.putData(
          _voice!.bytes,
          SettableMetadata(contentType: _voice!.mime),
        );
        audioUrl = await aref.getDownloadURL();
      }

      await _db.collection('health_reports').add({
        'animalId': _singleAnimal ? _selectedAnimalId : 'group',
        'animalSpecies': _singleAnimal ? _selectedAnimalSpecies : _groupSpecies,
        'animalTagNumber': _singleAnimal ? _selectedAnimalTag : 'Group',
        'ownerId': uid,
        'ownerName': _userName,
        'district': _userDistrict,
        'symptoms': selectedSymptoms,
        'severity': _severity,
        'photoUrls': photoUrls,
        if (audioUrl != null) 'audioUrl': audioUrl,
        if (_voice != null) 'audioSeconds': _voice!.seconds,
        'description': _descriptionController.text.trim(),
        'animalAgeMonths': age.months,
        'ageApproximate': age.approx,
        'weightKg': double.tryParse(_weightController.text.trim().replaceAll(',', '.')),
        'treatmentGiven': _treated
            ? {
                'drug': _drugController.text.trim(),
                'dose': _doseController.text.trim(),
                'date': Timestamp.fromDate(_treatmentDate),
              }
            : null,
        'medicalHistory': _historyController.text.trim(),
        'locationSource': _usingFarmLocation ? 'farm' : 'current',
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

                    // Age and weight (needed to work out drug quantities)
                    const Text(
                      'Age and weight',
                      style: TextStyle(
                        fontWeight: FontWeight.bold,
                        fontSize: 15,
                        color: Color(0xFF1F4E79),
                      ),
                    ),
                    const SizedBox(height: 4),
                    const Text(
                      'The vet officer uses these to work out the right quantity of medicine.',
                      style: TextStyle(fontSize: 12, color: Colors.black54),
                    ),
                    const SizedBox(height: 8),
                    if (_singleAnimal)
                      const Padding(
                        padding: EdgeInsets.only(bottom: 10),
                        child: Text(
                          'Age is taken from the animal you selected.',
                          style: TextStyle(fontSize: 12, color: Colors.black54),
                        ),
                      )
                    else
                      Padding(
                        padding: const EdgeInsets.only(bottom: 12),
                        child: Row(children: [
                          Expanded(
                            child: TextFormField(
                              controller: _ageYearsController,
                              keyboardType: TextInputType.number,
                              inputFormatters: [FilteringTextInputFormatter.digitsOnly],
                              decoration: const InputDecoration(
                                  labelText: 'Approx. age: years',
                                  border: OutlineInputBorder()),
                            ),
                          ),
                          const SizedBox(width: 10),
                          Expanded(
                            child: TextFormField(
                              controller: _ageMonthsController,
                              keyboardType: TextInputType.number,
                              inputFormatters: [FilteringTextInputFormatter.digitsOnly],
                              decoration: const InputDecoration(
                                  labelText: 'months',
                                  border: OutlineInputBorder()),
                              validator: (_) {
                                if (_singleAnimal) return null;
                                final y = int.tryParse(_ageYearsController.text.trim()) ?? 0;
                                final m = int.tryParse(_ageMonthsController.text.trim()) ?? 0;
                                return (y == 0 && m == 0) ? 'Enter an age' : null;
                              },
                            ),
                          ),
                        ]),
                      ),
                    TextFormField(
                      controller: _weightController,
                      keyboardType: const TextInputType.numberWithOptions(decimal: true),
                      decoration: InputDecoration(
                        labelText: _singleAnimal
                            ? 'Weight of the animal (kg)'
                            : 'Average weight per animal (kg)',
                        helperText: 'A good estimate is fine',
                        prefixIcon: const Icon(Icons.monitor_weight_outlined),
                        border: const OutlineInputBorder(),
                      ),
                      validator: (v) {
                        final n = double.tryParse((v ?? '').trim().replaceAll(',', '.'));
                        if (n == null || n <= 0) return 'Enter the weight in kg';
                        if (n > 2000) return 'That looks too high';
                        return null;
                      },
                    ),
                    const SizedBox(height: 20),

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

                    // Severity
                    const Text(
                      'Severity Level',
                      style: TextStyle(
                        fontWeight: FontWeight.bold,
                        fontSize: 15,
                        color: Color(0xFF1F4E79),
                      ),
                    ),
                    const SizedBox(height: 8),
                    DropdownButtonFormField<String>(
                      value: _severity,
                      decoration: const InputDecoration(
                        prefixIcon: Icon(Icons.speed),
                        border: OutlineInputBorder(),
                      ),
                      items: const [
                        DropdownMenuItem(value: 'Mild', child: Text('Mild (still eating and walking)')),
                        DropdownMenuItem(value: 'Moderate', child: Text('Moderate (clearly sick)')),
                        DropdownMenuItem(value: 'Severe', child: Text('Severe (cannot stand, or deaths)')),
                      ],
                      onChanged: (v) => setState(() => _severity = v ?? 'Mild'),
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

                    // Treatment already given + medical history
                    const Text(
                      'Treatment and history',
                      style: TextStyle(
                        fontWeight: FontWeight.bold,
                        fontSize: 15,
                        color: Color(0xFF1F4E79),
                      ),
                    ),
                    SwitchListTile(
                      contentPadding: EdgeInsets.zero,
                      title: const Text('I have already given a drug or treatment'),
                      value: _treated,
                      onChanged: (v) => setState(() => _treated = v),
                    ),
                    if (_treated) ...[
                      TextFormField(
                        controller: _drugController,
                        decoration: const InputDecoration(
                          labelText: 'Drug or treatment given',
                          hintText: 'e.g. Oxytetracycline',
                          prefixIcon: Icon(Icons.medication_outlined),
                          border: OutlineInputBorder(),
                        ),
                      ),
                      const SizedBox(height: 10),
                      TextFormField(
                        controller: _doseController,
                        decoration: const InputDecoration(
                          labelText: 'Dose / amount (optional)',
                          hintText: 'e.g. 10 ml',
                          border: OutlineInputBorder(),
                        ),
                      ),
                      const SizedBox(height: 10),
                      OutlinedButton.icon(
                        icon: const Icon(Icons.event),
                        label: Text(
                            'Given on ${_treatmentDate.day}/${_treatmentDate.month}/${_treatmentDate.year}'),
                        onPressed: () async {
                          final d = await showDatePicker(
                            context: context,
                            initialDate: _treatmentDate,
                            firstDate: DateTime.now().subtract(const Duration(days: 60)),
                            lastDate: DateTime.now(),
                          );
                          if (d != null) setState(() => _treatmentDate = d);
                        },
                      ),
                      const SizedBox(height: 10),
                    ],
                    TextFormField(
                      controller: _historyController,
                      maxLines: 2,
                      decoration: const InputDecoration(
                        labelText: 'Previous illness or vaccination (optional)',
                        hintText: 'e.g. Treated for worms last month, vaccinated in August',
                        border: OutlineInputBorder(),
                      ),
                    ),
                    const SizedBox(height: 20),

                    // Photos (optional)
                    const Text(
                      'Photos (optional)',
                      style: TextStyle(
                        fontWeight: FontWeight.bold,
                        fontSize: 15,
                        color: Color(0xFF1F4E79),
                      ),
                    ),
                    const SizedBox(height: 4),
                    const Text(
                      'A clear photo of the sick animal helps the officer decide how urgent it is.',
                      style: TextStyle(fontSize: 12, color: Colors.black54),
                    ),
                    const SizedBox(height: 8),
                    Wrap(
                      spacing: 8,
                      runSpacing: 8,
                      children: [
                        for (var i = 0; i < _photos.length; i++)
                          Stack(
                            children: [
                              ClipRRect(
                                borderRadius: BorderRadius.circular(8),
                                child: Image.memory(
                                  _photos[i].bytes,
                                  width: 88,
                                  height: 88,
                                  fit: BoxFit.cover,
                                ),
                              ),
                              Positioned(
                                top: 2,
                                right: 2,
                                child: InkWell(
                                  onTap: () => setState(() => _photos.removeAt(i)),
                                  child: const CircleAvatar(
                                    radius: 11,
                                    backgroundColor: Colors.black87,
                                    child: Icon(Icons.close, size: 14, color: Colors.white),
                                  ),
                                ),
                              ),
                            ],
                          ),
                        if (_photos.length < _maxPhotos)
                          InkWell(
                            onTap: _choosePhotoSource,
                            child: Container(
                              width: 88,
                              height: 88,
                              decoration: BoxDecoration(
                                border: Border.all(color: Colors.grey),
                                borderRadius: BorderRadius.circular(8),
                              ),
                              child: const Column(
                                mainAxisAlignment: MainAxisAlignment.center,
                                children: [
                                  Icon(Icons.add_a_photo_outlined, color: Color(0xFF1F4E79)),
                                  SizedBox(height: 4),
                                  Text('Add', style: TextStyle(fontSize: 12)),
                                ],
                              ),
                            ),
                          ),
                      ],
                    ),
                    const SizedBox(height: 20),

                    // Voice note (optional)
                    const Text(
                      'Voice note (optional)',
                      style: TextStyle(
                        fontWeight: FontWeight.bold,
                        fontSize: 15,
                        color: Color(0xFF1F4E79),
                      ),
                    ),
                    const SizedBox(height: 4),
                    const Text(
                      'Prefer to speak? Record up to 60 seconds describing what you see.',
                      style: TextStyle(fontSize: 12, color: Colors.black54),
                    ),
                    const SizedBox(height: 8),
                    VoiceRecorder(onChanged: (n) => _voice = n),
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
                          if (_usingFarmLocation)
                            const Padding(
                              padding: EdgeInsets.only(bottom: 8),
                              child: Text('Using your saved farm location',
                                  style: TextStyle(fontSize: 12, color: Colors.black54)),
                            ),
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
                                    : (_farmLat != null && _usingFarmLocation
                                        ? 'Use my current location instead'
                                        : 'Capture GPS Location'),
                              ),
                              style: OutlinedButton.styleFrom(
                                foregroundColor: const Color(0xFF1F4E79),
                                side: const BorderSide(
                                    color: Color(0xFF1F4E79)),
                              ),
                            ),
                          ),
                          if (_farmLat != null && !_usingFarmLocation)
                            TextButton.icon(
                              icon: const Icon(Icons.agriculture_outlined),
                              label: const Text('Use my farm location'),
                              onPressed: () => setState(() {
                                _latitude = _farmLat;
                                _longitude = _farmLng;
                                _usingFarmLocation = true;
                              }),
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