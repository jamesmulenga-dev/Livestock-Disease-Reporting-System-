import 'package:flutter/material.dart';
import '../insights/officer_insights_screen.dart';
import '../../theme/app_theme.dart';
import '../profile/profile_screen.dart';
import '../../utils/report_export.dart';
import '../admin/add_officer_screen.dart';
import '../guide/disease_guide_screen.dart';
import '../../widgets/confirm_logout.dart';
import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:firebase_auth/firebase_auth.dart';
import '../auth/login_screen.dart';
import 'statistics_tab.dart';

class NationalAdminDashboard extends StatefulWidget {
  final Map<String, dynamic> userData;

  const NationalAdminDashboard({super.key, required this.userData});

  @override
  State<NationalAdminDashboard> createState() =>
      _NationalAdminDashboardState();
}

class _NationalAdminDashboardState extends State<NationalAdminDashboard>
    with SingleTickerProviderStateMixin {
  static const Color primaryColor = Color(0xFF1F4E79);
  static const Color secondaryColor = Color(0xFF2E75B6);

  late TabController _tabController;
  String _userRoleFilter = 'All';

  @override
  void initState() {
    super.initState();
    _tabController = TabController(length: 4, vsync: this);
  }

  @override
  void dispose() {
    _tabController.dispose();
    super.dispose();
  }

    Future<void> _signOut() async {
    if (!await confirmLogout(context)) return;
    if (!mounted) return;
    Navigator.of(context).pushAndRemoveUntil(
      MaterialPageRoute(builder: (_) => const LoginScreen()),
      (route) => false,
    );
    await FirebaseAuth.instance.signOut();
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(
        backgroundColor: primaryColor,
        title: const Text(
          'National Administrator',
          style: TextStyle(color: Colors.white),
        ),
        iconTheme: const IconThemeData(color: Colors.white),
        bottom: TabBar(
          controller: _tabController,
          indicatorColor: Colors.white,
          labelColor: Colors.white,
          unselectedLabelColor: Colors.white70,
          tabs: const [
            Tab(icon: Icon(Icons.dashboard), text: 'Overview'),
            Tab(icon: Icon(Icons.notifications_active), text: 'Alerts'),
            Tab(icon: Icon(Icons.people), text: 'Users'),
            Tab(icon: Icon(Icons.bar_chart), text: 'Statistics'),
          ],
        ),
        actions: [
          IconButton(
            icon: const Icon(Icons.menu_book, color: Colors.white),
            tooltip: 'Disease Guide (add photos)',
            onPressed: () => Navigator.push(
              context,
              MaterialPageRoute(builder: (_) => const DiseaseGuideScreen()),
            ),
          ),
          IconButton(
            icon: const Icon(Icons.person_add, color: Colors.white),
            tooltip: 'Add officer',
            onPressed: () => Navigator.push(
              context,
              MaterialPageRoute(builder: (_) => const AddOfficerScreen()),
            ),
          ),
          IconButton(
            icon: const Icon(Icons.file_download, color: Colors.white),
            tooltip: 'Export report (CSV / PDF)',
            onPressed: () => showExportDialog(context, scopeLabel: 'National'),
          ),
          IconButton(
            icon: const Icon(Icons.insights, color: Colors.white),
            tooltip: 'Map and trends',
            onPressed: () => Navigator.push(
              context,
              MaterialPageRoute(
                builder: (_) => OfficerInsightsScreen(title: 'Map and trends', districts: null),
              ),
            ),
          ),
          IconButton(
            icon: const Icon(Icons.account_circle_outlined, color: Colors.white),
            tooltip: 'Profile',
            onPressed: () => Navigator.push(
              context,
              MaterialPageRoute(builder: (_) => const ProfileScreen()),
            ),
          ),
        ],
      ),
      body: TabBarView(
        controller: _tabController,
        children: [
          _buildOverviewTab(),
          _buildAlertsTab(),
          _buildUsersTab(),
          const StatisticsTab(scope: StatsScope.national),
        ],
      ),
    );
  }

  // ---------- OVERVIEW TAB ----------
  Widget _buildOverviewTab() {
    return StreamBuilder<QuerySnapshot>(
      stream: FirebaseFirestore.instance.collection('health_reports').snapshots(),
      builder: (context, reportSnap) {
        if (reportSnap.connectionState == ConnectionState.waiting) {
          return const Center(child: CircularProgressIndicator());
        }
        if (reportSnap.hasError) {
          return Center(child: Text('Error: ${reportSnap.error}'));
        }

        final reports = reportSnap.data?.docs ?? [];
        final total = reports.length;
        final pending = reports.where((d) => d['status'] == 'Pending').length;
        final escalated =
            reports.where((d) => d['status'] == 'Escalated').length;
        final resolved =
            reports.where((d) => d['status'] == 'Resolved').length;

        // District breakdown
        final Map<String, int> byDistrict = {};
        for (final d in reports) {
          final district = (d['district'] ?? 'Unknown') as String;
          byDistrict[district] = (byDistrict[district] ?? 0) + 1;
        }
        final sortedDistricts = byDistrict.entries.toList()
          ..sort((a, b) => b.value.compareTo(a.value));

        return ListView(
          padding: const EdgeInsets.all(16),
          children: [
            const Text(
              'National Overview',
              style: TextStyle(fontSize: 20, fontWeight: FontWeight.bold),
            ),
            const SizedBox(height: 16),
            GridView.count(
              crossAxisCount: 2,
              shrinkWrap: true,
              physics: const NeverScrollableScrollPhysics(),
              mainAxisSpacing: 12,
              crossAxisSpacing: 12,
              children: [
                _statCard(
                    'Total Reports', total, Icons.description, secondaryColor),
                _statCard(
                    'Pending', pending, Icons.hourglass_empty, Colors.orange),
                _statCard(
                    'Escalated', escalated, Icons.priority_high, Colors.red),
                _statCard(
                    'Resolved', resolved, Icons.check_circle, Colors.green),
              ],
            ),
            const SizedBox(height: 24),
            StreamBuilder<QuerySnapshot>(
              stream: FirebaseFirestore.instance
                  .collection('alerts')
                  .where('status', isEqualTo: 'Active')
                  .snapshots(),
              builder: (context, alertSnap) {
                final activeAlerts = alertSnap.data?.docs.length ?? 0;
                return Card(
                  color: activeAlerts > 0
                      ? Colors.red.shade50
                      : Colors.green.shade50,
                  child: ListTile(
                    leading: Icon(
                      activeAlerts > 0
                          ? Icons.warning_amber
                          : Icons.check_circle_outline,
                      color: activeAlerts > 0 ? Colors.red : Colors.green,
                    ),
                    title: Text(
                      activeAlerts > 0
                          ? '$activeAlerts active outbreak alert(s) nationwide'
                          : 'No active outbreak alerts nationwide',
                    ),
                  ),
                );
              },
            ),
            const SizedBox(height: 24),
            const Text(
              'Reports by District',
              style: TextStyle(fontSize: 16, fontWeight: FontWeight.bold),
            ),
            const SizedBox(height: 8),
            if (sortedDistricts.isEmpty)
              const Padding(
                padding: EdgeInsets.symmetric(vertical: 12),
                child: Text('No reports recorded yet.'),
              )
            else
              Card(
      elevation: 0,
      color: Colors.white,
      surfaceTintColor: Colors.transparent,
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(16),
        side: const BorderSide(color: Color(0xFFE6ECF4)),
      ),

                child: Column(
                  children: sortedDistricts
                      .map((e) => ListTile(
                            leading: const Icon(Icons.location_on,
                                color: primaryColor),
                            title: Text(e.key),
                            trailing: Text(
                              '${e.value}',
                              style: const TextStyle(
                                  fontWeight: FontWeight.bold),
                            ),
                          ))
                      .toList(),
                ),
              ),
          ],
        );
      },
    );
  }

  Widget _statCard(String label, int value, IconData icon, Color color) {
    return AppCard(
      padding: const EdgeInsets.all(12),
      child: Column(
        mainAxisAlignment: MainAxisAlignment.center,
        children: [
          Container(
            width: 38,
            height: 38,
            decoration: BoxDecoration(
              color: color.withOpacity(0.12),
              borderRadius: BorderRadius.circular(12),
            ),
            child: Icon(icon, color: color, size: 20),
          ),
          const SizedBox(height: 8),
          Text('$value',
              style: const TextStyle(
                  fontSize: 22, fontWeight: FontWeight.bold, color: AppTheme.ink)),
          const SizedBox(height: 2),
          Text(label,
              textAlign: TextAlign.center,
              style: const TextStyle(fontSize: 12, color: AppTheme.muted)),
        ],
      ),
    );
  }

  // ---------- ALERTS TAB (all districts) ----------
  Widget _buildAlertsTab() {
    return StreamBuilder<QuerySnapshot>(
      stream: FirebaseFirestore.instance
          .collection('alerts')
          .orderBy('createdAt', descending: true)
          .snapshots(),
      builder: (context, snapshot) {
        if (snapshot.connectionState == ConnectionState.waiting) {
          return const Center(child: CircularProgressIndicator());
        }
        if (snapshot.hasError) {
          return Center(child: Text('Error: ${snapshot.error}'));
        }

        final docs = snapshot.data?.docs ?? [];
        if (docs.isEmpty) {
          return const Center(child: Text('No alerts recorded.'));
        }

        return ListView.builder(
          padding: const EdgeInsets.all(8),
          itemCount: docs.length,
          itemBuilder: (context, index) {
            final data = docs[index].data() as Map<String, dynamic>;
            final active = data['status'] == 'Active';
            final reportsIn = data['reportsInDistrict'] ?? 0;

            Color borderColor = Colors.orange;
            if (reportsIn >= 5) {
              borderColor = Colors.red;
            } else if (reportsIn <= 2) {
              borderColor = Colors.yellow.shade800;
            }

            return Card(
              margin: const EdgeInsets.symmetric(vertical: 6, horizontal: 4),
              shape: RoundedRectangleBorder(
                borderRadius: BorderRadius.circular(8),
                side: BorderSide(color: borderColor, width: 1.5),
              ),
              child: Padding(
                padding: const EdgeInsets.all(12),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Row(
                      mainAxisAlignment: MainAxisAlignment.spaceBetween,
                      children: [
                        Text(
                          '${data['district'] ?? 'Unknown'} — ${data['animalSpecies'] ?? ''}',
                          style:
                              const TextStyle(fontWeight: FontWeight.bold),
                        ),
                        Text(
                          active ? 'Active' : 'Resolved',
                          style: TextStyle(
                            color: active ? Colors.red : Colors.green,
                            fontWeight: FontWeight.bold,
                          ),
                        ),
                      ],
                    ),
                    const SizedBox(height: 4),
                    Text(data['message'] ?? ''),
                    const SizedBox(height: 4),
                    Text(
                      'Method: ${data['detectionMethod'] ?? 'Unknown'} • Reports: $reportsIn',
                      style: const TextStyle(fontSize: 11, color: Colors.grey),
                    ),
                  ],
                ),
              ),
            );
          },
        );
      },
    );
  }

  // ---------- USERS TAB ----------
  Widget _buildUsersTab() {
    return Column(
      children: [
        Padding(
          padding: const EdgeInsets.all(12),
          child: DropdownButtonFormField<String>(
            initialValue: _userRoleFilter,
            decoration: const InputDecoration(
              labelText: 'Filter by role',
              border: OutlineInputBorder(),
            ),
            items: const [
              DropdownMenuItem(value: 'All', child: Text('All')),
              DropdownMenuItem(value: 'Farmer', child: Text('Farmer')),
              DropdownMenuItem(
                  value: 'Camp Animal Health Officer',
                  child: Text('Camp Officer')),
              DropdownMenuItem(
                  value: 'District Veterinary Officer',
                  child: Text('District Officer')),
              DropdownMenuItem(
                  value: 'Provincial Officer', child: Text('Provincial')),
              DropdownMenuItem(
                  value: 'National Administrator',
                  child: Text('National Admin')),
            ],
            onChanged: (val) => setState(() => _userRoleFilter = val!),
          ),
        ),
        Expanded(
          child: StreamBuilder<QuerySnapshot>(
            stream:
                FirebaseFirestore.instance.collection('users').snapshots(),
            builder: (context, snapshot) {
              if (snapshot.connectionState == ConnectionState.waiting) {
                return const Center(child: CircularProgressIndicator());
              }
              if (snapshot.hasError) {
                return Center(child: Text('Error: ${snapshot.error}'));
              }

              var docs = snapshot.data?.docs ?? [];
              if (_userRoleFilter != 'All') {
                docs = docs
                    .where((d) => d['role'] == _userRoleFilter)
                    .toList();
              }

              if (docs.isEmpty) {
                return const Center(child: Text('No users found.'));
              }

              return ListView.builder(
                padding: const EdgeInsets.all(8),
                itemCount: docs.length,
                itemBuilder: (context, index) {
                  final data = docs[index].data() as Map<String, dynamic>;
                  return Card(
      elevation: 0,
      color: Colors.white,
      surfaceTintColor: Colors.transparent,
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(16),
        side: const BorderSide(color: Color(0xFFE6ECF4)),
      ),

                    margin: const EdgeInsets.symmetric(
                        vertical: 4, horizontal: 4),
                    child: ListTile(
                      leading: CircleAvatar(
                        backgroundColor: primaryColor,
                        child: Text(
                          (data['name'] ?? '?')
                              .toString()
                              .substring(0, 1)
                              .toUpperCase(),
                          style: const TextStyle(color: Colors.white),
                        ),
                      ),
                      title: Text(data['name'] ?? 'Unknown'),
                      subtitle: Text(
                        '${data['role'] ?? 'Unknown role'} • ${data['district'] ?? 'No district'}',
                      ),
                      trailing: Text(
                        data['email'] ?? '',
                        style: const TextStyle(fontSize: 11),
                        overflow: TextOverflow.ellipsis,
                      ),
                    ),
                  );
                },
              );
            },
          ),
        ),
      ],
    );
  }
}