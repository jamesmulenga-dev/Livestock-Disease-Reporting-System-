import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:firebase_auth/firebase_auth.dart';
import 'package:flutter/material.dart';

import '../../services/auth_service.dart';
import '../../theme/app_theme.dart';
import '../../widgets/confirm_logout.dart';
import '../auth/login_screen.dart';
import '../../utils/gps.dart';

/// Profile for every role: see and edit your details, change your password
/// and sign out. Use [embedded] = true when it is a tab (no back arrow).
class ProfileScreen extends StatelessWidget {
  final bool embedded;
  const ProfileScreen({super.key, this.embedded = false});

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(
        title: const Text('Profile'),
        automaticallyImplyLeading: !embedded,
      ),
      body: const _ProfileBody(),
    );
  }
}

class _ProfileBody extends StatefulWidget {
  const _ProfileBody();

  @override
  State<_ProfileBody> createState() => _ProfileBodyState();
}

class _ProfileBodyState extends State<_ProfileBody> {
  final _user = FirebaseAuth.instance.currentUser;

  DocumentReference<Map<String, dynamic>> get _doc =>
      FirebaseFirestore.instance.collection('users').doc(_user!.uid);

  Future<void> _signOut() async {
    if (!await confirmLogout(context)) return;
    if (!mounted) return;
    final nav = Navigator.of(context, rootNavigator: true);
    nav.pushAndRemoveUntil(
      MaterialPageRoute(builder: (_) => const LoginScreen()),
      (route) => false,
    );
    await AuthService().signOut();
  }

  String? _validatePhone(String? val) {
    final v = (val ?? '').trim();
    if (v.isEmpty) return 'Please enter your phone number';
    final local = RegExp(r'^0[79][0-9]{8}$');
    final intl = RegExp(r'^(\+?260)[79][0-9]{8}$');
    if (!local.hasMatch(v) && !intl.hasMatch(v)) {
      return 'Enter a valid Zambian number, e.g. 0971234567';
    }
    return null;
  }

  Future<void> _edit(Map<String, dynamic> data) async {
    final name = TextEditingController(text: data['name']?.toString() ?? '');
    final phone = TextEditingController(text: data['phone']?.toString() ?? '');
    final key = GlobalKey<FormState>();

    final saved = await showModalBottomSheet<bool>(
      context: context,
      isScrollControlled: true,
      shape: const RoundedRectangleBorder(
          borderRadius: BorderRadius.vertical(top: Radius.circular(20))),
      builder: (ctx) => Padding(
        padding: EdgeInsets.fromLTRB(
            20, 20, 20, MediaQuery.of(ctx).viewInsets.bottom + 20),
        child: Form(
          key: key,
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              const Text('Edit profile',
                  style: TextStyle(fontSize: 18, fontWeight: FontWeight.bold)),
              const SizedBox(height: 16),
              TextFormField(
                controller: name,
                textCapitalization: TextCapitalization.words,
                decoration: const InputDecoration(
                    labelText: 'Full name', prefixIcon: Icon(Icons.person_outline)),
                validator: (v) =>
                    (v == null || v.trim().length < 2) ? 'Please enter your name' : null,
              ),
              const SizedBox(height: 14),
              TextFormField(
                controller: phone,
                keyboardType: TextInputType.phone,
                decoration: const InputDecoration(
                    labelText: 'Phone number', prefixIcon: Icon(Icons.phone_outlined)),
                validator: _validatePhone,
              ),
              const SizedBox(height: 8),
              const Text(
                'Your district and role are set by the system and cannot be changed here.',
                style: TextStyle(fontSize: 12, color: AppTheme.muted),
              ),
              const SizedBox(height: 16),
              SizedBox(
                width: double.infinity,
                child: ElevatedButton(
                  onPressed: () {
                    if (key.currentState!.validate()) Navigator.pop(ctx, true);
                  },
                  child: const Text('Save changes'),
                ),
              ),
            ],
          ),
        ),
      ),
    );

    if (saved == true) {
      try {
        await _doc.update({'name': name.text.trim(), 'phone': phone.text.trim()});
        _toast('Profile updated');
      } catch (e) {
        _toast('Could not update profile: $e', error: true);
      }
    }
  }

  Future<void> _changePassword() async {
    final current = TextEditingController();
    final next = TextEditingController();
    final key = GlobalKey<FormState>();
    var hide = true;

    final ok = await showDialog<bool>(
      context: context,
      builder: (ctx) => StatefulBuilder(
        builder: (ctx, setS) => AlertDialog(
          shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(16)),
          title: const Text('Change password'),
          content: Form(
            key: key,
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                TextFormField(
                  controller: current,
                  obscureText: hide,
                  decoration: const InputDecoration(labelText: 'Current password'),
                  validator: (v) => (v == null || v.isEmpty) ? 'Required' : null,
                ),
                const SizedBox(height: 12),
                TextFormField(
                  controller: next,
                  obscureText: hide,
                  decoration: InputDecoration(
                    labelText: 'New password (min 6 characters)',
                    suffixIcon: IconButton(
                      icon: Icon(hide ? Icons.visibility_off : Icons.visibility),
                      onPressed: () => setS(() => hide = !hide),
                    ),
                  ),
                  validator: (v) =>
                      (v == null || v.length < 6) ? 'At least 6 characters' : null,
                ),
              ],
            ),
          ),
          actions: [
            TextButton(onPressed: () => Navigator.pop(ctx, false), child: const Text('Cancel')),
            ElevatedButton(
              onPressed: () {
                if (key.currentState!.validate()) Navigator.pop(ctx, true);
              },
              child: const Text('Update'),
            ),
          ],
        ),
      ),
    );

    if (ok != true) return;
    try {
      final cred = EmailAuthProvider.credential(
          email: _user!.email!, password: current.text);
      await _user.reauthenticateWithCredential(cred);
      await _user.updatePassword(next.text);
      _toast('Password changed');
    } on FirebaseAuthException catch (e) {
      final wrong = e.code == 'wrong-password' || e.code == 'invalid-credential';
      _toast(wrong ? 'Current password is incorrect' : 'Could not change password: ${e.message}',
          error: true);
    } catch (e) {
      _toast('Could not change password: $e', error: true);
    }
  }

  Future<void> _setFarmLocation() async {
    try {
      final g = await captureGps();
      await _doc.update({
        'farmLatitude': g.lat,
        'farmLongitude': g.lng,
        'farmLocationUpdatedAt': FieldValue.serverTimestamp(),
      });
      _toast('Farm location saved');
    } catch (e) {
      _toast('$e', error: true);
    }
  }

  void _toast(String m, {bool error = false}) {
    if (!mounted) return;
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(content: Text(m), backgroundColor: error ? Colors.red : null),
    );
  }

  @override
  Widget build(BuildContext context) {
    if (_user == null) return const SizedBox.shrink();
    return StreamBuilder<DocumentSnapshot<Map<String, dynamic>>>(
      stream: _doc.snapshots(),
      builder: (context, snap) {
        final data = snap.data?.data() ?? const <String, dynamic>{};
        final name = (data['name'] ?? 'User').toString();
        final role = (data['role'] ?? '').toString();
        final initial = name.isNotEmpty ? name[0].toUpperCase() : '?';

        return ListView(
          padding: const EdgeInsets.all(16),
          children: [
            AppCard(
              padding: const EdgeInsets.symmetric(vertical: 24, horizontal: 16),
              child: Column(children: [
                CircleAvatar(
                  radius: 38,
                  backgroundColor: AppTheme.primary,
                  child: Text(initial,
                      style: const TextStyle(
                          fontSize: 32, color: Colors.white, fontWeight: FontWeight.bold)),
                ),
                const SizedBox(height: 12),
                Text(name,
                    textAlign: TextAlign.center,
                    style: const TextStyle(fontSize: 20, fontWeight: FontWeight.bold)),
                const SizedBox(height: 6),
                if (role.isNotEmpty)
                  Container(
                    padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 4),
                    decoration: BoxDecoration(
                      color: const Color(0xFFDCE8F5),
                      borderRadius: BorderRadius.circular(20),
                    ),
                    child: Text(role,
                        style: const TextStyle(
                            color: AppTheme.primary, fontWeight: FontWeight.w600, fontSize: 12)),
                  ),
              ]),
            ),
            const SizedBox(height: 14),
            AppCard(
              padding: const EdgeInsets.symmetric(vertical: 6, horizontal: 8),
              child: Column(children: [
                _InfoRow(Icons.phone_outlined, 'Phone', data['phone']),
                _InfoRow(Icons.mail_outline, 'Email', _user.email ?? data['email']),
                _InfoRow(Icons.location_on_outlined, 'District', data['district']),
                if ((data['province'] ?? '').toString().isNotEmpty)
                  _InfoRow(Icons.map_outlined, 'Province', data['province']),
                if (role == 'Farmer')
                  _InfoRow(
                      Icons.agriculture_outlined,
                      'Farm location',
                      data['farmLatitude'] is num
                          ? '${(data['farmLatitude'] as num).toStringAsFixed(4)}, ${(data['farmLongitude'] as num).toStringAsFixed(4)}'
                          : 'Not set'),
              ]),
            ),
            const SizedBox(height: 14),
            AppCard(
              padding: const EdgeInsets.symmetric(vertical: 4),
              child: Column(children: [
                _ActionRow(Icons.edit_outlined, 'Edit profile', () => _edit(data)),
                const Divider(height: 1),
                if (role == 'Farmer') ...[
                  _ActionRow(
                      Icons.my_location,
                      data['farmLatitude'] is num ? 'Update farm location' : 'Set farm location',
                      _setFarmLocation),
                  const Divider(height: 1),
                ],
                _ActionRow(Icons.lock_outline, 'Change password', _changePassword),
                const Divider(height: 1),
                _ActionRow(Icons.logout, 'Sign out', _signOut, color: Colors.red),
              ]),
            ),
          ],
        );
      },
    );
  }
}

class _InfoRow extends StatelessWidget {
  final IconData icon;
  final String label;
  final dynamic value;
  const _InfoRow(this.icon, this.label, this.value);

  @override
  Widget build(BuildContext context) {
    final v = (value ?? '').toString();
    return ListTile(
      dense: true,
      leading: Icon(icon, color: AppTheme.primary),
      title: Text(label, style: const TextStyle(fontSize: 12, color: AppTheme.muted)),
      subtitle: Text(v.isEmpty ? '—' : v,
          style: const TextStyle(fontSize: 15, color: AppTheme.ink)),
    );
  }
}

class _ActionRow extends StatelessWidget {
  final IconData icon;
  final String label;
  final VoidCallback onTap;
  final Color? color;
  const _ActionRow(this.icon, this.label, this.onTap, {this.color});

  @override
  Widget build(BuildContext context) {
    return ListTile(
      leading: Icon(icon, color: color ?? AppTheme.primary),
      title: Text(label, style: TextStyle(color: color, fontWeight: FontWeight.w500)),
      trailing: Icon(Icons.chevron_right, color: color ?? AppTheme.muted),
      onTap: onTap,
    );
  }
}
