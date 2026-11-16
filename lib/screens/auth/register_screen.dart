import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import '../../models/zambia_locations.dart';
import '../../services/auth_service.dart';
import '../dashboards/role_router.dart';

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
  String? _selectedProvince;
  String? _selectedDistrict;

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

  @override
  Widget build(BuildContext context) {
    final districts =
        zambiaDistrictsByProvince[_selectedProvince] ?? const <String>[];

    return Scaffold(
      backgroundColor: const Color(0xFF1F4E79),
      appBar: AppBar(
        backgroundColor: const Color(0xFF1F4E79),
        foregroundColor: Colors.white,
        title: const Text('Create Account'),
        elevation: 0,
      ),
      body: SafeArea(
        child: SingleChildScrollView(
          padding: const EdgeInsets.all(24),
          child: Card(
            shape: RoundedRectangleBorder(
              borderRadius: BorderRadius.circular(16),
            ),
            elevation: 4,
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
                        color: Color(0xFF1F4E79),
                      ),
                    ),
                    const SizedBox(height: 20),

                    // Full Name
                    TextFormField(
                      controller: _nameController,
                      decoration: const InputDecoration(
                        labelText: 'Full Name',
                        prefixIcon: Icon(Icons.person_outlined),
                        border: OutlineInputBorder(),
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
                        border: OutlineInputBorder(),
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
                        border: OutlineInputBorder(),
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
                          border: OutlineInputBorder(),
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
                          border: const OutlineInputBorder(),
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

                    // Password
                    TextFormField(
                      controller: _passwordController,
                      obscureText: _obscurePassword,
                      decoration: InputDecoration(
                        labelText: 'Password',
                        prefixIcon: const Icon(Icons.lock_outlined),
                        border: const OutlineInputBorder(),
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
                        if (val.length < 6) return 'Password must be at least 6 characters';
                        return null;
                      },
                    ),
                    const SizedBox(height: 24),

                    // Register button
                    SizedBox(
                      height: 50,
                      child: ElevatedButton(
                        onPressed: _isLoading ? null : _register,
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
                                'Create Account',
                                style: TextStyle(fontSize: 16),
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