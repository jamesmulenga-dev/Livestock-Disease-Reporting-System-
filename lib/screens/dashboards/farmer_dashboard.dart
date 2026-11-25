import 'package:flutter/material.dart';
import '../../theme/app_theme.dart';
import '../../widgets/my_officers_card.dart';
import '../profile/profile_screen.dart';
import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:firebase_auth/firebase_auth.dart';
import '../livestock/register_animal_screen.dart';
import '../livestock/animal_list_screen.dart';
import '../reports/my_reports_screen.dart';
import '../reports/submit_report_screen.dart';
import '../alerts/alerts_screen.dart';
import '../guide/disease_guide_screen.dart';

class FarmerDashboard extends StatefulWidget {
  final Map<String, dynamic> userData;
  const FarmerDashboard({super.key, required this.userData});

  @override
  State<FarmerDashboard> createState() => _FarmerDashboardState();
}

class _FarmerDashboardState extends State<FarmerDashboard> {
  int _currentIndex = 0;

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
          icon: const Icon(Icons.add),
          label: const Text('New Report'),
        );
      default:
        return null;
    }
  }

  static const _titles = ['Home', 'My Animals', 'My Reports', 'Alerts'];

  void _openProfile() => Navigator.push(
        context,
        MaterialPageRoute(builder: (_) => const ProfileScreen()),
      );

  @override
  Widget build(BuildContext context) {
    final fullName = (widget.userData['name'] ?? 'Farmer').toString();
    final firstName = fullName.split(' ').first;
    final district = (widget.userData['district'] ?? '').toString();
    final uid = FirebaseAuth.instance.currentUser?.uid;

    return Scaffold(
      appBar: AppBar(
        title: Text(_titles[_currentIndex]),
        actions: [
          IconButton(
            icon: const Icon(Icons.account_circle_outlined),
            tooltip: 'Profile',
            onPressed: _openProfile,
          ),
        ],
      ),
      body: IndexedStack(
        index: _currentIndex,
        children: [
          // ── Home ──────────────────────────────────────────────────────────
          ListView(
            padding: const EdgeInsets.all(16),
            children: [
              // Greeting
              Container(
                padding: const EdgeInsets.all(20),
                decoration: BoxDecoration(
                  gradient: const LinearGradient(
                    colors: [AppTheme.primary, AppTheme.accent],
                    begin: Alignment.topLeft,
                    end: Alignment.bottomRight,
                  ),
                  borderRadius: BorderRadius.circular(20),
                ),
                child: Row(
                  children: [
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text('Hello, $firstName',
                              style: const TextStyle(
                                  color: Colors.white,
                                  fontSize: 24,
                                  fontWeight: FontWeight.bold)),
                          const SizedBox(height: 6),
                          Row(children: [
                            const Icon(Icons.location_on_outlined,
                                color: Colors.white70, size: 16),
                            const SizedBox(width: 4),
                            Text(district.isEmpty ? 'No district set' : district,
                                style: const TextStyle(color: Colors.white70)),
                          ]),
                        ],
                      ),
                    ),
                    InkWell(
                      onTap: _openProfile,
                      child: CircleAvatar(
                        radius: 24,
                        backgroundColor: Colors.white24,
                        child: Text(
                          fullName.isNotEmpty ? fullName[0].toUpperCase() : '?',
                          style: const TextStyle(
                              color: Colors.white,
                              fontSize: 20,
                              fontWeight: FontWeight.bold),
                        ),
                      ),
                    ),
                  ],
                ),
              ),
              const SizedBox(height: 16),

              // Main action
              AppCard(
                onTap: () => Navigator.push(context,
                    MaterialPageRoute(builder: (_) => const SubmitReportScreen())),
                padding: const EdgeInsets.all(16),
                child: Row(children: [
                  const _IconChip(Icons.report_outlined, Colors.deepOrange, size: 52),
                  const SizedBox(width: 14),
                  const Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text('Report a sick animal',
                            style: TextStyle(fontSize: 16, fontWeight: FontWeight.bold)),
                        SizedBox(height: 2),
                        Text('Tell your vet officer quickly',
                            style: TextStyle(fontSize: 12, color: AppTheme.muted)),
                      ],
                    ),
                  ),
                  const Icon(Icons.chevron_right, color: AppTheme.muted),
                ]),
              ),
              const SizedBox(height: 20),

              const _SectionTitle('Overview'),
              Row(children: [
                Expanded(
                  child: StreamBuilder<QuerySnapshot>(
                    stream: FirebaseFirestore.instance
                        .collection('animals')
                        .where('ownerId', isEqualTo: uid)
                        .snapshots(),
                    builder: (context, snap) => _StatTile(
                      icon: Icons.pets,
                      label: 'Animals',
                      value: '${snap.data?.docs.length ?? 0}',
                      color: Colors.brown,
                    ),
                  ),
                ),
                const SizedBox(width: 12),
                Expanded(
                  child: StreamBuilder<QuerySnapshot>(
                    stream: FirebaseFirestore.instance
                        .collection('health_reports')
                        .where('ownerId', isEqualTo: uid)
                        .snapshots(),
                    builder: (context, snap) => _StatTile(
                      icon: Icons.article_outlined,
                      label: 'Reports',
                      value: '${snap.data?.docs.length ?? 0}',
                      color: Colors.orange,
                    ),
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
                    builder: (context, snap) {
                      final n = snap.data?.docs.length ?? 0;
                      return _StatTile(
                        icon: Icons.warning_amber_rounded,
                        label: 'Alerts',
                        value: '$n',
                        color: n > 0 ? Colors.red : Colors.green,
                      );
                    },
                  ),
                ),
              ]),
              const SizedBox(height: 20),

              const _SectionTitle('Quick actions'),
              GridView.count(
                crossAxisCount: 2,
                shrinkWrap: true,
                physics: const NeverScrollableScrollPhysics(),
                crossAxisSpacing: 12,
                mainAxisSpacing: 12,
                childAspectRatio: 1.5,
                children: [
                  _ActionTile(
                    icon: Icons.add_circle_outline,
                    label: 'Register animal',
                    color: AppTheme.primary,
                    onTap: () => Navigator.push(context,
                        MaterialPageRoute(builder: (_) => const RegisterAnimalScreen())),
                  ),
                  _ActionTile(
                    icon: Icons.list_alt,
                    label: 'My animals',
                    color: Colors.brown,
                    onTap: () => setState(() => _currentIndex = 1),
                  ),
                  _ActionTile(
                    icon: Icons.medical_information_outlined,
                    label: 'Disease guide',
                    color: Colors.teal,
                    onTap: () => Navigator.push(context,
                        MaterialPageRoute(builder: (_) => const DiseaseGuideScreen())),
                  ),
                  _ActionTile(
                    icon: Icons.warning_amber_rounded,
                    label: 'View alerts',
                    color: Colors.red,
                    onTap: () => setState(() => _currentIndex = 3),
                  ),
                ],
              ),
              const SizedBox(height: 20),
              MyOfficersCard(district: district),
            ],
          ),

          const AnimalListScreen(),
          const MyReportsScreen(),
          const AlertsScreen(),
        ],
      ),
      floatingActionButton: _buildFab(),
      bottomNavigationBar: NavigationBar(
        selectedIndex: _currentIndex,
        onDestinationSelected: (i) => setState(() => _currentIndex = i),
        destinations: const [
          NavigationDestination(
              icon: Icon(Icons.home_outlined), selectedIcon: Icon(Icons.home), label: 'Home'),
          NavigationDestination(
              icon: Icon(Icons.pets_outlined), selectedIcon: Icon(Icons.pets), label: 'Animals'),
          NavigationDestination(
              icon: Icon(Icons.article_outlined),
              selectedIcon: Icon(Icons.article),
              label: 'Reports'),
          NavigationDestination(
              icon: Icon(Icons.warning_amber_outlined),
              selectedIcon: Icon(Icons.warning_amber_rounded),
              label: 'Alerts'),
        ],
      ),
    );
  }
}

class _SectionTitle extends StatelessWidget {
  final String text;
  const _SectionTitle(this.text);

  @override
  Widget build(BuildContext context) => Padding(
        padding: const EdgeInsets.only(bottom: 10),
        child: Text(text,
            style: const TextStyle(
                fontSize: 16, fontWeight: FontWeight.bold, color: AppTheme.ink)),
      );
}

class _IconChip extends StatelessWidget {
  final IconData icon;
  final Color color;
  final double size;
  const _IconChip(this.icon, this.color, {this.size = 44});

  @override
  Widget build(BuildContext context) => Container(
        width: size,
        height: size,
        decoration: BoxDecoration(
          color: color.withOpacity(0.12),
          borderRadius: BorderRadius.circular(14),
        ),
        child: Icon(icon, color: color, size: size * 0.5),
      );
}

class _StatTile extends StatelessWidget {
  final IconData icon;
  final String label;
  final String value;
  final Color color;
  const _StatTile(
      {required this.icon, required this.label, required this.value, required this.color});

  @override
  Widget build(BuildContext context) {
    return AppCard(
      padding: const EdgeInsets.symmetric(vertical: 14, horizontal: 12),
      child: Column(children: [
        _IconChip(icon, color, size: 38),
        const SizedBox(height: 8),
        Text(value,
            style: const TextStyle(
                fontSize: 22, fontWeight: FontWeight.bold, color: AppTheme.ink)),
        Text(label, style: const TextStyle(fontSize: 12, color: AppTheme.muted)),
      ]),
    );
  }
}

class _ActionTile extends StatelessWidget {
  final IconData icon;
  final String label;
  final Color color;
  final VoidCallback onTap;
  const _ActionTile(
      {required this.icon, required this.label, required this.color, required this.onTap});

  @override
  Widget build(BuildContext context) {
    return AppCard(
      onTap: onTap,
      child: Column(
        mainAxisAlignment: MainAxisAlignment.center,
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          _IconChip(icon, color),
          const SizedBox(height: 10),
          Text(label,
              style: const TextStyle(
                  fontSize: 14, fontWeight: FontWeight.w600, color: AppTheme.ink)),
        ],
      ),
    );
  }
}
