import 'package:flutter/material.dart';
import '../insights/officer_insights_screen.dart';
import '../../theme/app_theme.dart';
import '../profile/profile_screen.dart';
import '../../models/zambia_locations.dart';
import '../../utils/report_export.dart';
import '../../widgets/confirm_logout.dart';
import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:firebase_auth/firebase_auth.dart';
import '../auth/login_screen.dart';
import 'statistics_tab.dart';

class ProvincialOfficerDashboard extends StatefulWidget {
  final Map<String, dynamic> userData;

  const ProvincialOfficerDashboard({super.key, required this.userData});

  @override
  State<ProvincialOfficerDashboard> createState() =>
      _ProvincialOfficerDashboardState();
}

class _ProvincialOfficerDashboardState
    extends State<ProvincialOfficerDashboard>
    with SingleTickerProviderStateMixin {
  static const Color primaryColor = Color(0xFF1F4E79);
  static const Color secondaryColor = Color(0xFF2E75B6);

  late TabController _tabController;
  String? _province;
  List<String> _districts = [];
  bool _loading = true;
  String? _loadError;

  @override
  void initState() {
    super.initState();
    _tabController = TabController(length: 4, vsync: this);
    _province = widget.userData['province'] as String?;
    _loadDistrictsInProvince();
  }

  @override
  void dispose() {
    _tabController.dispose();
    super.dispose();
  }

   Future<void> _loadDistrictsInProvince() async {
    debugPrint('>>> _loadDistrictsInProvince STARTED, province=$_province');

    if (_province == null || _province!.isEmpty) {
      debugPrint('>>> No province, stopping early');
      setState(() => _loading = false);
      return;
    }

    try {
      debugPrint('>>> About to query users collection...');
      final snapshot = await FirebaseFirestore.instance
          .collection('users')
          .where('role', isEqualTo: 'District Veterinary Officer')
          .where('province', isEqualTo: _province)
          .get();
      debugPrint('>>> Query returned ${snapshot.docs.length} documents');

      final districts = snapshot.docs
          .map((d) => d.data()['district'] as String?)
          .where((d) => d != null && d.isNotEmpty)
          .map((d) => d!)
          .toSet()
          .toList();
      debugPrint('>>> Districts found: $districts');

      setState(() {
        _districts = districts;
        _loading = false;
      });
      debugPrint('>>> setState called, loading should be false now');
    } catch (e) {
      debugPrint('>>> ERROR CAUGHT: $e');
      setState(() {
        _loadError = e.toString();
        _loading = false;
      });
    }
  }

  Stream<List<QueryDocumentSnapshot>> _multiDistrictStream(String collection) {
    // Firestore whereIn supports at most 10 values — fine for now since
    // provinces will have far fewer than 10 test districts registered.
    final limited = _districts.length > 10 ? _districts.sublist(0, 10) : _districts;
    return FirebaseFirestore.instance
        .collection(collection)
        .where('district', whereIn: limited)
        .snapshots()
        .map((s) => s.docs);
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
    if (_loading) {
      return const Scaffold(body: Center(child: CircularProgressIndicator()));
    }

    if (_loadError != null) {
      return Scaffold(
        appBar: AppBar(
          backgroundColor: primaryColor,
          title: const Text('Provincial Officer',
              style: TextStyle(color: Colors.white)),
        ),
        body: Center(
          child: Padding(
            padding: const EdgeInsets.all(24),
            child: Text('Error loading data:\n\n$_loadError',
                textAlign: TextAlign.center),
          ),
        ),
      );
    }

    if (_province == null || _province!.isEmpty) {
      return Scaffold(
        appBar: AppBar(
          backgroundColor: primaryColor,
          title: const Text('Provincial Officer',
              style: TextStyle(color: Colors.white)),
        ),
        body: const Center(
          child: Padding(
            padding: EdgeInsets.all(24),
            child: Text(
              'No province assigned to this account. Contact an administrator.',
              textAlign: TextAlign.center,
            ),
          ),
        ),
      );
    }

    if (_districts.isEmpty) {
      return Scaffold(
        appBar: AppBar(
          backgroundColor: primaryColor,
          title: Text('Provincial Officer — $_province',
              style: const TextStyle(color: Colors.white)),
          actions: [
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
        body: const Center(
          child: Padding(
            padding: EdgeInsets.all(24),
            child: Text(
              'No District Officer accounts are registered under this province yet.',
              textAlign: TextAlign.center,
            ),
          ),
        ),
      );
    }

    return Scaffold(
      appBar: AppBar(
        backgroundColor: primaryColor,
        title: Text('Provincial Officer — $_province',
            style: const TextStyle(color: Colors.white)),
        iconTheme: const IconThemeData(color: Colors.white),
        bottom: TabBar(
          controller: _tabController,
          indicatorColor: Colors.white,
          labelColor: Colors.white,
          unselectedLabelColor: Colors.white70,
          tabs: const [
            Tab(icon: Icon(Icons.dashboard), text: 'Overview'),
            Tab(icon: Icon(Icons.description), text: 'Reports'),
            Tab(icon: Icon(Icons.notifications), text: 'Alerts'),
            Tab(icon: Icon(Icons.bar_chart), text: 'Statistics'),
          ],
        ),
        actions: [
          IconButton(
            icon: const Icon(Icons.insights, color: Colors.white),
            tooltip: 'Map and trends',
            onPressed: () => Navigator.push(
              context,
              MaterialPageRoute(
                builder: (_) => OfficerInsightsScreen(title: 'Map and trends', districts: zambiaDistrictsByProvince[_province] ?? <String>[]),
              ),
            ),
          ),
          IconButton(
            icon: const Icon(Icons.file_download, color: Colors.white),
            tooltip: 'Export report (CSV / PDF)',
            onPressed: () => showExportDialog(
              context,
              scopeLabel: '${_province ?? ''} province',
              districts: zambiaDistrictsByProvince[_province] ?? <String>[],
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
          _buildReportsTab(),
          _buildAlertsTab(),
          StatisticsTab(scope: StatsScope.province, province: _province!),
        ],
      ),
    );
  }

  Widget _buildOverviewTab() {
    return StreamBuilder<List<QueryDocumentSnapshot>>(
      stream: _multiDistrictStream('health_reports'),
      builder: (context, snapshot) {
        if (!snapshot.hasData) {
          return const Center(child: CircularProgressIndicator());
        }
        final docs = snapshot.data!;
        final total = docs.length;
        final pending = docs.where((d) => d['status'] == 'Pending').length;
        final escalated = docs.where((d) => d['status'] == 'Escalated').length;
        final resolved = docs.where((d) => d['status'] == 'Resolved').length;

        final Map<String, int> byDistrict = {};
        for (final d in docs) {
          final district = (d['district'] ?? 'Unknown') as String;
          byDistrict[district] = (byDistrict[district] ?? 0) + 1;
        }

        return ListView(
          padding: const EdgeInsets.all(16),
          children: [
            Text('$_province Overview',
                style: const TextStyle(
                    fontSize: 20, fontWeight: FontWeight.bold)),
            const SizedBox(height: 16),
            GridView.count(
              crossAxisCount: 2,
              shrinkWrap: true,
              physics: const NeverScrollableScrollPhysics(),
              mainAxisSpacing: 12,
              crossAxisSpacing: 12,
              children: [
                _statCard('Total Reports', total, Icons.description,
                    secondaryColor),
                _statCard('Pending', pending, Icons.hourglass_empty,
                    Colors.orange),
                _statCard(
                    'Escalated', escalated, Icons.priority_high, Colors.red),
                _statCard(
                    'Resolved', resolved, Icons.check_circle, Colors.green),
              ],
            ),
            const SizedBox(height: 24),
            const Text('Reports by District',
                style: TextStyle(fontSize: 16, fontWeight: FontWeight.bold)),
            const SizedBox(height: 8),
            Card(
      elevation: 0,
      color: Colors.white,
      surfaceTintColor: Colors.transparent,
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(16),
        side: const BorderSide(color: Color(0xFFE6ECF4)),
      ),

              child: Column(
                children: byDistrict.entries
                    .map((e) => ListTile(
                          leading: const Icon(Icons.location_on,
                              color: primaryColor),
                          title: Text(e.key),
                          trailing: Text('${e.value}',
                              style:
                                  const TextStyle(fontWeight: FontWeight.bold)),
                        ))
                    .toList(),
              ),
            ),
          ],
        );
      },
    );
  }

  Widget _buildReportsTab() {
    return StreamBuilder<List<QueryDocumentSnapshot>>(
      stream: _multiDistrictStream('health_reports'),
      builder: (context, snapshot) {
        if (!snapshot.hasData) {
          return const Center(child: CircularProgressIndicator());
        }
        final docs = snapshot.data!;
        if (docs.isEmpty) {
          return const Center(child: Text('No reports in this province.'));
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

              margin: const EdgeInsets.symmetric(vertical: 4, horizontal: 4),
              child: ListTile(
                title: Text(
                    '${data['animalSpecies'] ?? 'Unknown'} — ${data['district'] ?? ''}'),
                subtitle: Text('Status: ${data['status'] ?? 'Pending'}'),
              ),
            );
          },
        );
      },
    );
  }

  Widget _buildAlertsTab() {
    return StreamBuilder<List<QueryDocumentSnapshot>>(
      stream: _multiDistrictStream('alerts'),
      builder: (context, snapshot) {
        if (!snapshot.hasData) {
          return const Center(child: CircularProgressIndicator());
        }
        final docs = snapshot.data!;
        if (docs.isEmpty) {
          return const Center(child: Text('No alerts in this province.'));
        }
        return ListView.builder(
          padding: const EdgeInsets.all(8),
          itemCount: docs.length,
          itemBuilder: (context, index) {
            final data = docs[index].data() as Map<String, dynamic>;
            final active = data['status'] == 'Active';
            return Card(
      elevation: 0,
      color: Colors.white,
      surfaceTintColor: Colors.transparent,
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(16),
        side: const BorderSide(color: Color(0xFFE6ECF4)),
      ),

              margin: const EdgeInsets.symmetric(vertical: 4, horizontal: 4),
              child: ListTile(
                title: Text(
                    '${data['district'] ?? ''} — ${data['animalSpecies'] ?? ''}'),
                subtitle: Text(data['message'] ?? ''),
                trailing: Text(
                  active ? 'Active' : 'Resolved',
                  style: TextStyle(
                      color: active ? Colors.red : Colors.green,
                      fontWeight: FontWeight.bold),
                ),
              ),
            );
          },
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
}