import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import '../../models/zambia_locations.dart';
import '../../services/auth_service.dart';
import '../dashboards/role_router.dart';
import '../../theme/app_theme.dart';
import '../../utils/gps.dart';
import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:firebase_auth/firebase_auth.dart';

class RegisterScreen extends StatefulWidget {
  const RegisterScreen({super.key});

  @override
  State<RegisterScreen> createState() => _RegisterScreenState();
}

class _RegisterScreenState extends State<RegisterScreen> {
  final _formKey = GlobalKey<FormState>();
  final _nameController = TextEditingController();
  final _emailController = TextEditingController();
  final _passwordController = TextEditingController();
  final _phoneController = TextEditingController();
  final AuthService _authService = AuthService();
  bool _isLoading = false;
  bool _obscurePassword = true;
  String _password = '';
  String? _selectedProvince;
  String? _selectedDistrict;
  double? _farmLat;
  double? _farmLng;
  bool _gettingFarm = false;

  // Public sign-up creates Farmer accounts only. Officer and administrator
  // accounts are created by the National Administrator in the Firebase console.
  final String _selectedRole = 'Farmer';
  // National administrators work across the whole country, so they have no
  // province or district. Provincial officers have a province only.
  bool get _needsProvince => _selectedRole != 'National Administrator';
  bool get _needsDistrict =>
      _selectedRole == 'Farmer' ||
      _selectedRole == 'Camp Animal Health Officer' ||
      _selectedRole == 'District Veterinary Officer';

  @override
  void dispose() {
    _nameController.dispose();
    _emailController.dispose();
    _passwordController.dispose();
    _phoneController.dispose();
    super.dispose();
  }

  Future<void> _captureFarm() async {
    setState(() => _gettingFarm = true);
    try {
      final g = await captureGps();
      setState(() {
        _farmLat = g.lat;
        _farmLng = g.lng;
      });
    } catch (e) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text('$e'), backgroundColor: Colors.red),
        );
      }
    } finally {
      if (mounted) setState(() => _gettingFarm = false);
    }
  }

  Future<void> _register() async {
    if (!_formKey.currentState!.validate()) return;

    setState(() => _isLoading = true);

    String? error = await _authService.register(
      name: _nameController.text.trim(),
      email: _emailController.text.trim(),
      password: _passwordController.text.trim(),
      role: _selectedRole,
      phone: _phoneController.text.trim(),
      district: _needsDistrict ? (_selectedDistrict ?? '') : '',
      province: _needsProvince ? _selectedProvince : null,
    );

    setState(() => _isLoading = false);

    if (error != null) {
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text(error),
          backgroundColor: Colors.red,
        ),
      );
    } else {
      // Save the farm location (optional) on the new profile
      final uid = FirebaseAuth.instance.currentUser?.uid;
      if (uid != null && _farmLat != null && _farmLng != null) {
        try {
          await FirebaseFirestore.instance.collection('users').doc(uid).update({
            'farmLatitude': _farmLat,
            'farmLongitude': _farmLng,
            'farmLocationUpdatedAt': FieldValue.serverTimestamp(),
          });
        } catch (_) {/* can be set later in Profile */}
      }
      if (!mounted) return;
      Navigator.pushReplacement(
        context,
        MaterialPageRoute(builder: (_) => const RoleRouter()),
      );
    }
  }

  /// Accepts Zambian mobile numbers: 0971234567 (10 digits),
  /// +260971234567 and 260971234567 are accepted.
  String? _validatePhone(String? val) {
    final v = (val ?? '').trim();
    if (v.isEmpty) return 'Please enter your phone number';
    final local = RegExp(r'^0[79][0-9]{8}$');          // 10 digits
    final intl = RegExp(r'^(\+?260)[79][0-9]{8}$');   // +260 / 260 + 9 digits
    if (!local.hasMatch(v) && !intl.hasMatch(v)) {
      return 'Enter a valid Zambian number, e.g. 0971234567';
    }
    return null;
  }

  // ── Password strength ────────────────────────────────────────────────────
  static const _commonPasswords = {
    'password', 'password1', 'password123', 'qwerty123', 'qwertyuiop',
    '12345678', '123456789', '1234567890', 'abcd1234', 'abc12345',
    '11111111', 'iloveyou1', 'welcome1', 'welcome123', 'zambia123',
    'lusaka123', 'farmer123',
  };

  _Strength _strengthOf(String p) {
    final hasLower = RegExp(r'[a-z]').hasMatch(p);
    final hasUpper = RegExp(r'[A-Z]').hasMatch(p);
    final hasDigit = RegExp(r'[0-9]').hasMatch(p);
    final hasSymbol = RegExp(r'[^A-Za-z0-9]').hasMatch(p);

    var score = 0;
    if (p.length >= 8) score++;
    if (p.length >= 12) score++;
    if (hasLower && hasUpper) score++;
    if (hasDigit) score++;
    if (hasSymbol) score++;

    // Very common or repeated passwords are always weak
    final repeated = p.length > 1 && RegExp(r'^(.)\1+$').hasMatch(p);
    if (_commonPasswords.contains(p.toLowerCase()) || repeated) score = 0;

    String tip = '';
    if (p.length < 12) {
      tip = 'Tip: use 12 or more characters.';
    } else if (!(hasLower && hasUpper)) {
      tip = 'Tip: mix capital and small letters.';
    } else if (!hasSymbol) {
      tip = 'Tip: add a symbol such as ! or #.';
    }
    if (_commonPasswords.contains(p.toLowerCase()) || repeated) {
      tip = 'This password is too common. Choose something harder to guess.';
    }

    if (score <= 1) return _Strength(score, 1, 'Weak', const Color(0xFFD32F2F), tip);
    if (score == 2) return _Strength(score, 2, 'Fair', const Color(0xFFF57C00), tip);
    if (score == 3) return _Strength(score, 3, 'Good', const Color(0xFF1976D2), tip);
    return _Strength(score, 4, 'Strong', const Color(0xFF2E7D32), '');
  }

  Widget _strengthMeter() {
    if (_password.isEmpty) return const SizedBox.shrink();
    final s = _strengthOf(_password);
    return Padding(
      padding: const EdgeInsets.only(top: 8),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: List.generate(4, (i) {
              return Expanded(
                child: Container(
                  height: 6,
                  margin: EdgeInsets.only(right: i < 3 ? 4 : 0),
                  decoration: BoxDecoration(
                    color: i < s.bars ? s.color : Colors.black12,
                    borderRadius: BorderRadius.circular(3),
                  ),
                ),
              );
            }),
          ),
          const SizedBox(height: 6),
          Text(
            'Password strength: ${s.label}',
            style: TextStyle(
                fontSize: 12, fontWeight: FontWeight.w600, color: s.color),
          ),
          if (s.tip.isNotEmpty)
            Text(s.tip,
                style: const TextStyle(fontSize: 12, color: AppTheme.muted)),
        ],
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final districts =
        zambiaDistrictsByProvince[_selectedProvince] ?? const <String>[];

    return Scaffold(
      backgroundColor: AppTheme.primary,
      appBar: AppBar(title: const Text('Create Account')),
      body: SafeArea(
        child: SingleChildScrollView(
          padding: const EdgeInsets.all(24),
          child: AppCard(
            padding: EdgeInsets.zero,
            child: Padding(
              padding: const EdgeInsets.all(24),
              child: Form(
                key: _formKey,
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    const Text(
                      'Register',
                      style: TextStyle(
                        fontSize: 20,
                        fontWeight: FontWeight.bold,
                        color: AppTheme.ink,
                      ),
                    ),
                    const SizedBox(height: 20),

                    // Full Name
                    TextFormField(
                      controller: _nameController,
                      decoration: const InputDecoration(
                        labelText: 'Full Name',
                        prefixIcon: Icon(Icons.person_outlined),
                      ),
                      validator: (val) =>
                          val == null || val.isEmpty ? 'Please enter your name' : null,
                    ),
                    const SizedBox(height: 16),

                    // Email
                    TextFormField(
                      controller: _emailController,
                      keyboardType: TextInputType.emailAddress,
                      decoration: const InputDecoration(
                        labelText: 'Email Address',
                        prefixIcon: Icon(Icons.email_outlined),
                      ),
                      validator: (val) {
                        if (val == null || val.isEmpty) return 'Please enter your email';
                        if (!val.contains('@')) return 'Please enter a valid email';
                        return null;
                      },
                    ),
                    const SizedBox(height: 16),

                    // Phone
                    TextFormField(
                      controller: _phoneController,
                      keyboardType: TextInputType.phone,
                      inputFormatters: [
                        FilteringTextInputFormatter.allow(RegExp(r'[0-9+]')),
                        LengthLimitingTextInputFormatter(13),
                      ],
                      decoration: const InputDecoration(
                        labelText: 'Phone Number',
                        hintText: 'e.g. 0971234567',
                        prefixIcon: Icon(Icons.phone_outlined),
                      ),
                      validator: _validatePhone,
                    ),
                    const SizedBox(height: 16),

                    // Province
                    if (_needsProvince) ...[
                      DropdownButtonFormField<String>(
                        value: _selectedProvince,
                        isExpanded: true,
                        decoration: const InputDecoration(
                          labelText: 'Province',
                          prefixIcon: Icon(Icons.map_outlined),
                        ),
                        items: zambiaProvinces
                            .map((p) => DropdownMenuItem(value: p, child: Text(p)))
                            .toList(),
                        onChanged: (val) => setState(() {
                          _selectedProvince = val;
                          _selectedDistrict = null;
                        }),
                        validator: (val) =>
                            val == null ? 'Please select a province' : null,
                      ),
                      const SizedBox(height: 16),
                    ],

                    // District (depends on the province chosen above)
                    if (_needsDistrict) ...[
                      DropdownButtonFormField<String>(
                        key: ValueKey(_selectedProvince),
                        value: _selectedDistrict,
                        isExpanded: true,
                        decoration: InputDecoration(
                          labelText: 'District',
                          hintText: _selectedProvince == null
                              ? 'Select a province first'
                              : null,
                          prefixIcon: const Icon(Icons.location_on_outlined),
                        ),
                        items: districts
                            .map((d) => DropdownMenuItem(value: d, child: Text(d)))
                            .toList(),
                        onChanged: _selectedProvince == null
                            ? null
                            : (val) => setState(() => _selectedDistrict = val),
                        validator: (val) =>
                            val == null ? 'Please select a district' : null,
                      ),
                      const SizedBox(height: 16),
                    ],

                    // Farm location (optional)
                    if (_selectedRole == 'Farmer') ...[
                      Container(
                        padding: const EdgeInsets.all(12),
                        decoration: BoxDecoration(
                          border: Border.all(color: Colors.black26),
                          borderRadius: BorderRadius.circular(12),
                        ),
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            const Text('Farm location (optional)',
                                style: TextStyle(fontWeight: FontWeight.w600)),
                            const SizedBox(height: 4),
                            const Text(
                              'Stand at your farm and tap the button. Reports will then use this location automatically. You can change it later in Profile.',
                              style: TextStyle(fontSize: 12, color: AppTheme.muted),
                            ),
                            const SizedBox(height: 8),
                            if (_farmLat != null)
                              Padding(
                                padding: const EdgeInsets.only(bottom: 8),
                                child: Row(children: [
                                  const Icon(Icons.check_circle, color: Colors.green, size: 18),
                                  const SizedBox(width: 6),
                                  Text('Saved: ${_farmLat!.toStringAsFixed(4)}, ${_farmLng!.toStringAsFixed(4)}',
                                      style: const TextStyle(color: Colors.green)),
                                ]),
                              ),
                            OutlinedButton.icon(
                              onPressed: _gettingFarm ? null : _captureFarm,
                              icon: _gettingFarm
                                  ? const SizedBox(
                                      width: 16, height: 16,
                                      child: CircularProgressIndicator(strokeWidth: 2))
                                  : const Icon(Icons.my_location),
                              label: Text(_farmLat == null
                                  ? 'Capture farm location'
                                  : 'Capture again'),
                            ),
                          ],
                        ),
                      ),
                      const SizedBox(height: 16),
                    ],

                    // Password
                    TextFormField(
                      controller: _passwordController,
                      obscureText: _obscurePassword,
                      onChanged: (v) => setState(() => _password = v),
                      decoration: InputDecoration(
                        labelText: 'Password',
                        helperText: 'At least 8 characters, with letters and numbers',
                        prefixIcon: const Icon(Icons.lock_outlined),
                        suffixIcon: IconButton(
                          icon: Icon(
                            _obscurePassword
                                ? Icons.visibility_off
                                : Icons.visibility,
                          ),
                          onPressed: () =>
                              setState(() => _obscurePassword = !_obscurePassword),
                        ),
                      ),
                      validator: (val) {
                        if (val == null || val.isEmpty) return 'Please enter a password';
                        if (val.length < 8) return 'Password must be at least 8 characters';
                        if (!RegExp(r'[A-Za-z]').hasMatch(val)) {
                          return 'Password must include at least one letter';
                        }
                        if (!RegExp(r'[0-9]').hasMatch(val)) {
                          return 'Password must include at least one number';
                        }
                        if (_strengthOf(val).bars < 2) {
                          return 'Password is too weak. Make it longer or less common';
                        }
                        return null;
                      },
                    ),
                    _strengthMeter(),
                    const SizedBox(height: 24),

                    // Register button
                    SizedBox(
                      height: 50,
                      child: ElevatedButton(
                        onPressed: _isLoading ? null : _register,
                        child: _isLoading
                            ? const CircularProgressIndicator(color: Colors.white)
                            : const Text(
                                'Create account',
                              ),
                      ),
                    ),
                  ],
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }
}

class _Strength {
  final int score;
  final int bars;
  final String label;
  final Color color;
  final String tip;
  const _Strength(this.score, this.bars, this.label, this.color, this.tip);
}