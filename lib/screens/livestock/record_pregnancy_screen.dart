import 'package:flutter/material.dart';
import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:firebase_auth/firebase_auth.dart';
import '../../models/batch_helpers.dart';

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
  static const String _unknownSire = '__unknown__';
  static const String _externalSire = '__external__';

  final _externalTagController = TextEditingController();

  DateTime _matingDate = DateTime.now();
  Map<String, dynamic>? _speciesRef;
  List<Map<String, dynamic>> _sires = [];
  String _sireChoice = _unknownSire;
  bool _loading = true;
  bool _saving = false;
  String? _loadError;

  String get _ownerId =>
      (widget.animalData['ownerId'] as String?) ??
      (FirebaseAuth.instance.currentUser?.uid ?? '');

  @override
  void initState() {
    super.initState();
    _loadData();
  }

  @override
  void dispose() {
    _externalTagController.dispose();
    super.dispose();
  }

  Future<void> _loadData() async {
    try {
      final db = FirebaseFirestore.instance;
      final species = widget.animalData['species'] as String? ?? '';

      final refSnap = await db
          .collection('species_reference')
          .where('species', isEqualTo: species)
          .limit(1)
          .get();

      // This farmer's animals of the same species. The sex filter is applied
      // here so it works whichever way "male" was typed at registration.
      final animalSnap = await db
          .collection('animals')
          .where('ownerId', isEqualTo: _ownerId)
          .where('species', isEqualTo: species)
          .get();

      final sires = animalSnap.docs
          .where((d) {
            if (d.id == widget.animalId) return false;
            final sex = (d.data()['sex'] ?? '').toString().toLowerCase();
            return sex.startsWith('m');
          })
          .map((d) => <String, dynamic>{'id': d.id, ...d.data()})
          .toList();

      if (!mounted) return;
      setState(() {
        _speciesRef =
            refSnap.docs.isNotEmpty ? refSnap.docs.first.data() : null;
        _sires = sires;
        _loading = false;
      });
    } catch (e) {
      if (!mounted) return;
      setState(() {
        _loadError = e.toString();
        _loading = false;
      });
    }
  }

  Map<String, dynamic>? get _selectedSire {
    if (_sireChoice == _unknownSire || _sireChoice == _externalSire) {
      return null;
    }
    for (final s in _sires) {
      if (s['id'] == _sireChoice) return s;
    }
    return null;
  }

  // Checks one generation up and down, plus siblings. Returns a short reason
  // if the two animals are closely related, otherwise null.
  String? _inbreedingReason(Map<String, dynamic> sire) {
    final sireId = sire['id'];
    final damId = widget.animalId;
    final dam = widget.animalData;

    final damMother = dam['motherAnimalId'];
    final damFather = dam['fatherAnimalId'];
    final sireMother = sire['motherAnimalId'];
    final sireFather = sire['fatherAnimalId'];

    if (damFather != null && damFather == sireId) {
      return 'the sire is the father of this animal';
    }
    if (sireMother != null && sireMother == damId) {
      return 'the sire is a son of this animal';
    }
    if (damMother != null && damMother == sireMother) {
      return 'they share the same mother';
    }
    if (damFather != null && damFather == sireFather) {
      return 'they share the same father';
    }
    return null;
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

    if (_sireChoice == _externalSire &&
        _externalTagController.text.trim().isEmpty) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(
          content: Text('Enter the outside sire\'s tag, or choose Unknown'),
          backgroundColor: Colors.red,
        ),
      );
      return;
    }

    final sire = _selectedSire;
    final reason = sire != null ? _inbreedingReason(sire) : null;

    if (reason != null) {
      final damTag = widget.animalData['tagNumber'] ?? 'N/A';
      final sireTagText = sire!['tagNumber'] ?? 'N/A';
      final proceed = await showDialog<bool>(
        context: context,
        builder: (ctx) => AlertDialog(
          title: const Text('Possible inbreeding'),
          content: Text(
            'Tag $damTag and Tag $sireTagText are closely related: $reason. '
            'Mating related animals risks inbreeding. Record this pregnancy anyway?',
          ),
          actions: [
            TextButton(
              onPressed: () => Navigator.pop(ctx, false),
              child: const Text('Cancel'),
            ),
            TextButton(
              onPressed: () => Navigator.pop(ctx, true),
              child: const Text('Record anyway'),
            ),
          ],
        ),
      );
      if (proceed != true || !mounted) return;
    }

    setState(() => _saving = true);

    try {
      final db = FirebaseFirestore.instance;
      final ownerDoc = await db.collection('users').doc(_ownerId).get();
      final district = ownerDoc.data()?['district'] as String? ?? '';

      String sireType;
      String? sireAnimalId;
      String? sireTag;
      if (sire != null) {
        sireType = 'registered';
        sireAnimalId = sire['id'] as String;
        sireTag = (sire['tagNumber'] ?? 'N/A').toString();
      } else if (_sireChoice == _externalSire) {
        sireType = 'external';
        sireTag = _externalTagController.text.trim();
      } else {
        sireType = 'unknown';
      }

      await db.collection('pregnancies').add({
        'animalId': widget.animalId,
        'damTag': widget.animalData['tagNumber'],
        'ownerId': _ownerId,
        'district': district,
        'species': widget.animalData['species'],
        'matingDate': Timestamp.fromDate(_matingDate),
        'presumedDeliveryDate': Timestamp.fromDate(_presumedDeliveryDate!),
        'sireType': sireType,
        'sireAnimalId': sireAnimalId,
        'sireTag': sireTag,
        'inbreedingWarning': reason,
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
    final sire = _selectedSire;
    final reason = sire != null ? _inbreedingReason(sire) : null;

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
                              child: Text(fmtDate(_matingDate)),
                            ),
                          ),
                          const SizedBox(height: 16),
                          DropdownButtonFormField<String>(
                            value: _sireChoice,
                            isExpanded: true,
                            decoration: const InputDecoration(
                              labelText: 'Sire (father)',
                              border: OutlineInputBorder(),
                            ),
                            items: [
                              const DropdownMenuItem(
                                value: _unknownSire,
                                child: Text('Unknown'),
                              ),
                              ..._sires.map(
                                (s) => DropdownMenuItem(
                                  value: s['id'] as String,
                                  child: Text(
                                    'Tag ${s['tagNumber'] ?? 'N/A'}  •  ${s['breed'] ?? 'Unknown breed'}',
                                    overflow: TextOverflow.ellipsis,
                                  ),
                                ),
                              ),
                              const DropdownMenuItem(
                                value: _externalSire,
                                child: Text('Outside sire (enter tag)'),
                              ),
                            ],
                            onChanged: (val) =>
                                setState(() => _sireChoice = val ?? _unknownSire),
                          ),
                          if (_sireChoice == _externalSire) ...[
                            const SizedBox(height: 12),
                            TextField(
                              controller: _externalTagController,
                              decoration: const InputDecoration(
                                labelText: 'Outside sire tag or name',
                                border: OutlineInputBorder(),
                              ),
                            ),
                          ],
                          const SizedBox(height: 6),
                          const Text(
                            'Registered sires are checked against this animal\'s '
                            'parents and offspring. Outside sires cannot be checked.',
                            style: TextStyle(fontSize: 12, color: Colors.grey),
                          ),
                          if (reason != null) ...[
                            const SizedBox(height: 12),
                            Container(
                              padding: const EdgeInsets.all(12),
                              decoration: BoxDecoration(
                                color: Colors.orange.withOpacity(0.12),
                                borderRadius: BorderRadius.circular(8),
                                border: Border.all(color: Colors.orange),
                              ),
                              child: Row(
                                crossAxisAlignment: CrossAxisAlignment.start,
                                children: [
                                  const Icon(Icons.warning_amber_rounded,
                                      color: Colors.orange),
                                  const SizedBox(width: 8),
                                  Expanded(
                                    child: Text(
                                      'Possible inbreeding: $reason.',
                                      style: const TextStyle(fontSize: 13),
                                    ),
                                  ),
                                ],
                              ),
                            ),
                          ],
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
                                  'Presumed Delivery Date: ${fmtDate(_presumedDeliveryDate!)}',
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