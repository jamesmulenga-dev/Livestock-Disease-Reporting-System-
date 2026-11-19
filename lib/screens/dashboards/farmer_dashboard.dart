import 'package:flutter/material.dart';
import '../../widgets/confirm_logout.dart';
import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:firebase_auth/firebase_auth.dart';
import '../livestock/register_animal_screen.dart';
import '../livestock/animal_list_screen.dart';
import '../reports/my_reports_screen.dart';
import '../reports/submit_report_screen.dart';
import '../alerts/alerts_screen.dart';
import '../guide/disease_guide_screen.dart';
import '../auth/login_screen.dart';
import '../../services/auth_service.dart';

class FarmerDashboard extends StatefulWidget {
  final Map<String, dynamic> userData;
  const FarmerDashboard({super.key, required this.userData});

  @override
  State<FarmerDashboard> createState() => _FarmerDashboardState();
}

class _FarmerDashboardState extends State<FarmerDashboard> {
  final AuthService _authService = AuthService();
  int _currentIndex = 0;

  Future<void> _signOut() async {
    if (!await confirmLogout(context)) return;
    if (!mounted) return;
    Navigator.of(context).pushAndRemoveUntil(
      MaterialPageRoute(builder: (_) => const LoginScreen()),
      (route) => false,
    );
    await _authService.signOut();
  }

  // Only one FAB lives on the whole screen, and it changes meaning
  // depending on which tab is active. No FAB on Home or Alerts tabs.
  Widget? _buildFab() {
    switch (_currentIndex) {
      case 1: // Animals tab
        return FloatingActionButton.extended(
          heroTag: 'fab_animals',
          onPressed: () => Navigator.push(
            context,
            MaterialPageRoute(builder: (_) => const RegisterAnimalScreen()),
          ),
          backgroundColor: const Color(0xFF1F4E79),
          foregroundColor: Colors.white,
          icon: const Icon(Icons.add),
          label: const Text('Register Animal'),
        );
      case 2: // Reports tab
        return FloatingActionButton.extended(
          heroTag: 'fab_reports',
          onPressed: () => Navigator.push(
            context,
            MaterialPageRoute(builder: (_) => const SubmitReportScreen()),
          ),
          backgroundColor: const Color(0xFF1F4E79),
          foregroundColor: Colors.white,
          icon: const Icon(Icons.add),
          label: const Text('New Report'),
        );
      default:
        return null;
    }
  }

  @override
  Widget build(BuildContext context) {
    final name = widget.userData['name'] ?? 'Farmer';
    final district = widget.userData['district'] ?? '';
    final uid = FirebaseAuth.instance.currentUser?.uid;

    return Scaffold(
      appBar: AppBar(
        backgroundColor: const Color(0xFF1F4E79),
        foregroundColor: Colors.white,
        title: const Text('Farmer Dashboard'),
        elevation: 0,
        actions: [
          IconButton(
            icon: const Icon(Icons.logout),
            onPressed: _signOut,
          ),
        ],
      ),
      body: IndexedStack(
        index: _currentIndex,
        children: [
          // ── Home Tab ──────────────────────────────────────────────────────
          SingleChildScrollView(
            padding: const EdgeInsets.all(16),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Container(
                  width: double.infinity,
                  padding: const EdgeInsets.all(20),
                  decoration: BoxDecoration(
                    gradient: const LinearGradient(
                      colors: [Color(0xFF1F4E79), Color(0xFF2E75B6)],
                    ),
                    borderRadius: BorderRadius.circular(16),
                  ),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      const Icon(Icons.agriculture,
                          color: Colors.white70, size: 32),
                      const SizedBox(height: 8),
                      Text(
                        'Welcome, $name',
                        style: const TextStyle(
                          color: Colors.white,
                          fontSize: 22,
                          fontWeight: FontWeight.bold,
                        ),
                      ),
                      Text(
                        'District: $district',
                        style: const TextStyle(color: Colors.white70, fontSize: 14),
                      ),
                      const SizedBox(height: 4),
                      Container(
                        padding: const EdgeInsets.symmetric(
                            horizontal: 10, vertical: 4),
                        decoration: BoxDecoration(
                          color: Colors.white24,
                          borderRadius: BorderRadius.circular(20),
                        ),
                        child: const Text(
                          'Farmer',
                          style: TextStyle(color: Colors.white, fontSize: 12),
                        ),
                      ),
                    ],
                  ),
                ),
                const SizedBox(height: 24),
                const Text(
                  'Quick Overview',
                  style: TextStyle(
                    fontSize: 16,
                    fontWeight: FontWeight.bold,
                    color: Color(0xFF1F4E79),
                  ),
                ),
                const SizedBox(height: 12),
                Row(
                  children: [
                    Expanded(
                      child: StreamBuilder<QuerySnapshot>(
                        stream: FirebaseFirestore.instance
                            .collection('animals')
                            .where('ownerId', isEqualTo: uid)
                            .snapshots(),
                        builder: (context, snapshot) {
                          final count = snapshot.data?.docs.length ?? 0;
                          return _StatCard(
                            icon: Icons.pets,
                            label: 'My Animals',
                            value: '$count',
                            color: Colors.brown,
                          );
                        },
                      ),
                    ),
                    const SizedBox(width: 12),
                    Expanded(
                      child: StreamBuilder<QuerySnapshot>(
                        stream: FirebaseFirestore.instance
                            .collection('health_reports')
                            .where('ownerId', isEqualTo: uid)
                            .snapshots(),
                        builder: (context, snapshot) {
                          final count = snapshot.data?.docs.length ?? 0;
                          return _StatCard(
                            icon: Icons.article_outlined,
                            label: 'My Reports',
                            value: '$count',
                            color: Colors.orange,
                          );
                        },
                      ),
                    ),
                    const SizedBox(width: 12),
                    Expanded(
                      child: StreamBuilder<QuerySnapshot>(
                        stream: FirebaseFirestore.instance
                            .collection('alerts')
                            .where('district', isEqualTo: district)
                            .where('status', isEqualTo: 'Active')
                            .snapshots(),
                        builder: (context, snapshot) {
                          final count = snapshot.data?.docs.length ?? 0;
                          return _StatCard(
                            icon: Icons.warning_amber_rounded,
                            label: 'Alerts',
                            value: '$count',
                            color: count > 0 ? Colors.red : Colors.green,
                          );
                        },
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: 24),
                const Text(
                  'Quick Actions',
                  style: TextStyle(
                    fontSize: 16,
                    fontWeight: FontWeight.bold,
                    color: Color(0xFF1F4E79),
                  ),
                ),
                const SizedBox(height: 12),
                GridView.count(
                  crossAxisCount: 2,
                  shrinkWrap: true,
                  physics: const NeverScrollableScrollPhysics(),
                  crossAxisSpacing: 12,
                  mainAxisSpacing: 12,
                  childAspectRatio: 1.4,
                  children: [
                    _ActionCard(
                      icon: Icons.add_circle_outline,
                      label: 'Register Animal',
                      color: const Color(0xFF1F4E79),
                      onTap: () => Navigator.push(
                        context,
                        MaterialPageRoute(
                            builder: (_) => const RegisterAnimalScreen()),
                      ),
                    ),
                    _ActionCard(
                      icon: Icons.report_outlined,
                      label: 'Report Sick Animal',
                      color: Colors.orange,
                      onTap: () => setState(() => _currentIndex = 2),
                    ),
                    _ActionCard(
                      icon: Icons.list_alt,
                      label: 'My Animals',
                      color: Colors.brown,
                      onTap: () => setState(() => _currentIndex = 1),
                    ),
                    _ActionCard(
                      icon: Icons.medical_information_outlined,
                      label: 'Disease Guide',
                      color: Colors.teal,
                      onTap: () => Navigator.push(
                        context,
                        MaterialPageRoute(
                            builder: (_) => const DiseaseGuideScreen()),
                      ),
                    ),
                    _ActionCard(
                      icon: Icons.warning_amber_rounded,
                      label: 'View Alerts',
                      color: Colors.red,
                      onTap: () => setState(() => _currentIndex = 3),
                    ),
                  ],
                ),
              ],
            ),
          ),

          // ── Animals Tab ───────────────────────────────────────────────────
          const AnimalListScreen(),

          // ── Reports Tab ───────────────────────────────────────────────────
          const MyReportsScreen(),

          // ── Alerts Tab ────────────────────────────────────────────────────
          const AlertsScreen(),
        ],
      ),
      floatingActionButton: _buildFab(),
      bottomNavigationBar: BottomNavigationBar(
        currentIndex: _currentIndex,
        selectedItemColor: const Color(0xFF1F4E79),
        unselectedItemColor: Colors.grey,
        type: BottomNavigationBarType.fixed,
        onTap: (index) => setState(() => _currentIndex = index),
        items: const [
          BottomNavigationBarItem(
            icon: Icon(Icons.home_outlined),
            activeIcon: Icon(Icons.home),
            label: 'Home',
          ),
          BottomNavigationBarItem(
            icon: Icon(Icons.pets_outlined),
            activeIcon: Icon(Icons.pets),
            label: 'Animals',
          ),
          BottomNavigationBarItem(
            icon: Icon(Icons.article_outlined),
            activeIcon: Icon(Icons.article),
            label: 'Reports',
          ),
          BottomNavigationBarItem(
            icon: Icon(Icons.warning_amber_outlined),
            activeIcon: Icon(Icons.warning_amber_rounded),
            label: 'Alerts',
          ),
        ],
      ),
    );
  }
}

class _StatCard extends StatelessWidget {
  final IconData icon;
  final String label;
  final String value;
  final Color color;

  const _StatCard({
    required this.icon,
    required this.label,
    required this.value,
    required this.color,
  });

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.all(12),
      decoration: BoxDecoration(
        color: color.withOpacity(0.1),
        borderRadius: BorderRadius.circular(12),
        border: Border.all(color: color.withOpacity(0.3)),
      ),
      child: Column(
        children: [
          Icon(icon, color: color, size: 24),
          const SizedBox(height: 6),
          Text(
            value,
            style: TextStyle(color: color, fontSize: 22, fontWeight: FontWeight.bold),
          ),
          Text(
            label,
            style: TextStyle(color: color, fontSize: 11),
            textAlign: TextAlign.center,
          ),
        ],
      ),
    );
  }
}

class _ActionCard extends StatelessWidget {
  final IconData icon;
  final String label;
  final Color color;
  final VoidCallback onTap;

  const _ActionCard({
    required this.icon,
    required this.label,
    required this.color,
    required this.onTap,
  });

  @override
  Widget build(BuildContext context) {
    return GestureDetector(
      onTap: onTap,
      child: Container(
        padding: const EdgeInsets.all(16),
        decoration: BoxDecoration(
          color: color.withOpacity(0.1),
          borderRadius: BorderRadius.circular(12),
          border: Border.all(color: color.withOpacity(0.3)),
        ),
        child: Column(
          mainAxisAlignment: MainAxisAlignment.center,
          children: [
            Icon(icon, color: color, size: 28),
            const SizedBox(height: 8),
            Text(
              label,
              textAlign: TextAlign.center,
              style: TextStyle(color: color, fontSize: 13, fontWeight: FontWeight.w600),
            ),
          ],
        ),
      ),
    );
  }
}