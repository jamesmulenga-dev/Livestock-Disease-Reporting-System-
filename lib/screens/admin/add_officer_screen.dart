import 'dart:math';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../../models/zambia_locations.dart';
import '../../services/officer_admin_service.dart';

class AddOfficerScreen extends StatefulWidget {
  const AddOfficerScreen({super.key});

  @override
  State<AddOfficerScreen> createState() => _AddOfficerScreenState();
}

class _AddOfficerScreenState extends State<AddOfficerScreen> {
  static const Color primary = Color(0xFF1F4E79);
  static const roles = [
    'Camp Animal Health Officer',
    'District Veterinary Officer',
    'Provincial Officer',
    'National Administrator',
  ];

  final _formKey = GlobalKey<FormState>();
  final _name = TextEditingController();
  final _email = TextEditingController();
  final _phone = TextEditingController();
  final _password = TextEditingController();
  final _service = OfficerAdminService();

  String _role = roles.first;
  String? _province;
  String? _district;
  bool _saving = false;
  bool _showPassword = true;

  bool get _needsProvince => _role != 'National Administrator';
  bool get _needsDistrict =>
      _role == 'Camp Animal Health Officer' ||
      _role == 'District Veterinary Officer';

  @override
  void initState() {
    super.initState();
    _password.text = _generatePassword();
  }

  @override
  void dispose() {
    _name.dispose();
    _email.dispose();
    _phone.dispose();
    _password.dispose();
    super.dispose();
  }

  // Easy to read out loud: no 0/O or 1/l/I
  String _generatePassword() {
    const chars = 'abcdefghjkmnpqrstuvwxyzABCDEFGHJKMNPQRSTUVWXYZ23456789';
    final r = Random.secure();
    return List.generate(10, (_) => chars[r.nextInt(chars.length)]).join();
  }

  String? _validatePhone(String? val) {
    final v = (val ?? '').trim();
    if (v.isEmpty) return 'Please enter a phone number';
    final local = RegExp(r'^0[79][0-9]{8}$');
    final intl = RegExp(r'^(\+?260)[79][0-9]{8}$');
    if (!local.hasMatch(v) && !intl.hasMatch(v)) {
      return 'Enter a valid Zambian number, e.g. 0971234567';
    }
    return null;
  }

  Future<void> _save() async {
    if (!_formKey.currentState!.validate()) return;
    setState(() => _saving = true);

    final email = _email.text.trim();
    final password = _password.text.trim();

    final error = await _service.createOfficer(
      name: _name.text.trim(),
      email: email,
      password: password,
      role: _role,
      phone: _phone.text.trim(),
      province: _needsProvince ? _province : null,
      district: _needsDistrict ? _district : null,
    );

    if (!mounted) return;
    setState(() => _saving = false);

    if (error != null) {
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text(error), backgroundColor: Colors.red),
      );
      return;
    }

    await showDialog(
      context: context,
      barrierDismissible: false,
      builder: (ctx) => AlertDialog(
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(16)),
        title: const Row(children: [
          Icon(Icons.check_circle, color: Colors.green),
          SizedBox(width: 8),
          Expanded(child: Text('Officer account created')),
        ]),
        content: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            const Text('Give these login details to the officer:'),
            const SizedBox(height: 12),
            SelectableText('Email: $email'),
            SelectableText('Temporary password: $password'),
            const SizedBox(height: 12),
            const Text(
              'The officer can change the password using "Forgot password?" on the login screen.',
              style: TextStyle(fontSize: 12, color: Colors.black54),
            ),
          ],
        ),
        actions: [
          TextButton(
            onPressed: () => Clipboard.setData(ClipboardData(
                text: 'Email: $email\nTemporary password: $password')),
            child: const Text('Copy'),
          ),
          ElevatedButton(
            onPressed: () => Navigator.pop(ctx),
            style: ElevatedButton.styleFrom(
                backgroundColor: primary, foregroundColor: Colors.white),
            child: const Text('Done'),
          ),
        ],
      ),
    );

    if (!mounted) return;
    _name.clear();
    _email.clear();
    _phone.clear();
    setState(() {
      _password.text = _generatePassword();
      _district = null;
    });
  }

  @override
  Widget build(BuildContext context) {
    final provinces = zambiaDistrictsByProvince.keys.toList();
    final districts = _province == null
        ? <String>[]
        : (zambiaDistrictsByProvince[_province] ?? <String>[]);

    return Scaffold(
      appBar: AppBar(
        backgroundColor: primary,
        iconTheme: const IconThemeData(color: Colors.white),
        title: const Text('Add Officer', style: TextStyle(color: Colors.white)),
      ),
      body: SingleChildScrollView(
        padding: const EdgeInsets.all(16),
        child: Form(
          key: _formKey,
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              TextFormField(
                controller: _name,
                textCapitalization: TextCapitalization.words,
                decoration: const InputDecoration(
                  labelText: 'Full name',
                  prefixIcon: Icon(Icons.person_outline),
                  border: OutlineInputBorder(),
                ),
                validator: (v) =>
                    v == null || v.trim().isEmpty ? 'Please enter a name' : null,
              ),
              const SizedBox(height: 16),
              TextFormField(
                controller: _email,
                keyboardType: TextInputType.emailAddress,
                decoration: const InputDecoration(
                  labelText: 'Email address',
                  prefixIcon: Icon(Icons.email_outlined),
                  border: OutlineInputBorder(),
                ),
                validator: (v) {
                  final t = (v ?? '').trim();
                  if (t.isEmpty) return 'Please enter an email';
                  if (!RegExp(r'^[^@\s]+@[^@\s]+\.[^@\s]+$').hasMatch(t)) {
                    return 'Please enter a valid email';
                  }
                  return null;
                },
              ),
              const SizedBox(height: 16),
              TextFormField(
                controller: _phone,
                keyboardType: TextInputType.phone,
                inputFormatters: [
                  FilteringTextInputFormatter.allow(RegExp(r'[0-9+]')),
                  LengthLimitingTextInputFormatter(13),
                ],
                decoration: const InputDecoration(
                  labelText: 'Phone number',
                  hintText: 'e.g. 0971234567',
                  prefixIcon: Icon(Icons.phone_outlined),
                  border: OutlineInputBorder(),
                ),
                validator: _validatePhone,
              ),
              const SizedBox(height: 16),
              DropdownButtonFormField<String>(
                value: _role,
                isExpanded: true,
                decoration: const InputDecoration(
                  labelText: 'Role',
                  prefixIcon: Icon(Icons.badge_outlined),
                  border: OutlineInputBorder(),
                ),
                items: roles
                    .map((r) => DropdownMenuItem(value: r, child: Text(r)))
                    .toList(),
                onChanged: (v) => setState(() {
                  _role = v ?? roles.first;
                  _district = null;
                }),
              ),
              const SizedBox(height: 16),
              if (_needsProvince) ...[
                DropdownButtonFormField<String>(
                  value: _province,
                  isExpanded: true,
                  decoration: const InputDecoration(
                    labelText: 'Province',
                    prefixIcon: Icon(Icons.map_outlined),
                    border: OutlineInputBorder(),
                  ),
                  items: provinces
                      .map((p) => DropdownMenuItem(value: p, child: Text(p)))
                      .toList(),
                  onChanged: (v) => setState(() {
                    _province = v;
                    _district = null;
                  }),
                  validator: (v) => v == null ? 'Please select a province' : null,
                ),
                const SizedBox(height: 16),
              ],
              if (_needsDistrict) ...[
                DropdownButtonFormField<String>(
                  value: _district,
                  isExpanded: true,
                  decoration: const InputDecoration(
                    labelText: 'District',
                    prefixIcon: Icon(Icons.location_on_outlined),
                    border: OutlineInputBorder(),
                  ),
                  items: districts
                      .map((d) => DropdownMenuItem(value: d, child: Text(d)))
                      .toList(),
                  onChanged: (v) => setState(() => _district = v),
                  validator: (v) => v == null ? 'Please select a district' : null,
                ),
                const SizedBox(height: 16),
              ],
              TextFormField(
                controller: _password,
                obscureText: !_showPassword,
                decoration: InputDecoration(
                  labelText: 'Temporary password',
                  prefixIcon: const Icon(Icons.lock_outline),
                  border: const OutlineInputBorder(),
                  suffixIcon: Row(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      IconButton(
                        tooltip: 'Show / hide',
                        icon: Icon(_showPassword
                            ? Icons.visibility_off
                            : Icons.visibility),
                        onPressed: () =>
                            setState(() => _showPassword = !_showPassword),
                      ),
                      IconButton(
                        tooltip: 'Generate a new password',
                        icon: const Icon(Icons.refresh),
                        onPressed: () =>
                            setState(() => _password.text = _generatePassword()),
                      ),
                    ],
                  ),
                ),
                validator: (v) => (v == null || v.trim().length < 6)
                    ? 'At least 6 characters'
                    : null,
              ),
              const SizedBox(height: 24),
              SizedBox(
                height: 50,
                child: ElevatedButton.icon(
                  onPressed: _saving ? null : _save,
                  icon: _saving
                      ? const SizedBox(
                          width: 18,
                          height: 18,
                          child: CircularProgressIndicator(
                              strokeWidth: 2, color: Colors.white))
                      : const Icon(Icons.person_add),
                  label: Text(_saving ? 'Creating...' : 'Create officer account'),
                  style: ElevatedButton.styleFrom(
                    backgroundColor: primary,
                    foregroundColor: Colors.white,
                    shape: RoundedRectangleBorder(
                        borderRadius: BorderRadius.circular(8)),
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