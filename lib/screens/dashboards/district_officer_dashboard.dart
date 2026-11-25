import 'package:flutter/material.dart';
import '../insights/officer_insights_screen.dart';
import '../../theme/app_theme.dart';
import '../profile/profile_screen.dart';
import '../../widgets/report_photos.dart';
import '../../widgets/voice_note.dart';
import '../../widgets/report_advice.dart';
import '../../utils/report_export.dart';
import '../../widgets/alert_radius_dialog.dart';
import '../../widgets/confirm_logout.dart';
import '../../widgets/report_extra.dart';
import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:firebase_auth/firebase_auth.dart';
import '../auth/login_screen.dart';
import 'statistics_tab.dart';

class DistrictOfficerDashboard extends StatefulWidget {
  final Map<String, dynamic> userData;

  const DistrictOfficerDashboard({super.key, required this.userData});

  @override
  State<DistrictOfficerDashboard> createState() =>
      _DistrictOfficerDashboardState();
}

class _DistrictOfficerDashboardState extends State<DistrictOfficerDashboard>
    with SingleTickerProviderStateMixin {
  static const Color primaryColor = Color(0xFF1F4E79);
  static const Color secondaryColor = Color(0xFF2E75B6);

  late TabController _tabController;
  String? _district;
  bool _loadingDistrict = true;
  String _reportsFilter = 'All';

    @override
  void initState() {
    super.initState();
    _tabController = TabController(length: 5, vsync: this);
    _district = widget.userData['district'] as String?;
    _loadingDistrict = false;
  }
  @override
  void dispose() {
    _tabController.dispose();
    super.dispose();
  }

  Future<void> _resolveReport(String reportId) async {
    await FirebaseFirestore.instance
        .collection('health_reports')
        .doc(reportId)
        .update({
      'status': 'Resolved',
      'resolvedAt': FieldValue.serverTimestamp(),
      'resolvedBy': FirebaseAuth.instance.currentUser?.uid,
      'resolvedByName': widget.userData['name'] ?? 'District officer',
    });
    if (mounted) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('Report marked as Resolved')),
      );
    }
  }

  // The camp officer has not acted within 48 hours, so the district officer
  // takes the case over and verifies it.
  Future<void> _takeOver(String reportId) async {
    await FirebaseFirestore.instance
        .collection('health_reports')
        .doc(reportId)
        .update({
      'status': 'Verified',
      'reviewedBy': FirebaseAuth.instance.currentUser?.uid,
      'reviewedByName': widget.userData['name'] ?? 'District officer',
      'reviewedAt': FieldValue.serverTimestamp(),
      'takenOverByDistrict': true,
    });
    if (mounted) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('You took over and verified this report')),
      );
    }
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
    if (_loadingDistrict) {
      return const Scaffold(
        body: Center(child: CircularProgressIndicator()),
      );
    }

    if (_district == null || _district!.isEmpty) {
      return Scaffold(
        appBar: AppBar(
          backgroundColor: primaryColor,
          title: const Text(
            'District Officer',
            style: TextStyle(color: Colors.white),
          ),
        ),
        body: const Center(
          child: Padding(
            padding: EdgeInsets.all(24),
            child: Text(
              'No district assigned to this account. Contact an administrator.',
              textAlign: TextAlign.center,
            ),
          ),
        ),
      );
    }

    return Scaffold(
      appBar: AppBar(
        backgroundColor: primaryColor,
        title: Text(
          'District Officer — $_district',
          style: const TextStyle(color: Colors.white),
        ),
        iconTheme: const IconThemeData(color: Colors.white),
        bottom: TabBar(
          controller: _tabController,
          indicatorColor: Colors.white,
          labelColor: Colors.white,
          unselectedLabelColor: Colors.white70,
          tabs: const [
            Tab(icon: Icon(Icons.home), text: 'Home'),
            Tab(icon: Icon(Icons.description), text: 'Reports'),
            Tab(icon: Icon(Icons.priority_high), text: 'Escalated'),
            Tab(icon: Icon(Icons.notifications), text: 'Alerts'),
            Tab(icon: Icon(Icons.bar_chart), text: 'Stats'),
          ],
        ),
        actions: [
          IconButton(
            icon: const Icon(Icons.radar, color: Colors.white),
            tooltip: 'Alert radius',
            onPressed: () => showAlertRadiusDialog(context, _district ?? ''),
          ),
          IconButton(
            icon: const Icon(Icons.file_download, color: Colors.white),
            tooltip: 'Export report (CSV / PDF)',
            onPressed: () => showExportDialog(
              context,
              scopeLabel: '${_district ?? ''} district',
              districts: [_district ?? ''],
            ),
          ),
          IconButton(
            icon: const Icon(Icons.insights, color: Colors.white),
            tooltip: 'Map and trends',
            onPressed: () => Navigator.push(
              context,
              MaterialPageRoute(
                builder: (_) => OfficerInsightsScreen(title: 'Map and trends', districts: [_district ?? '']),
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
          _buildHomeTab(),
          _buildReportsTab(),
          _buildEscalatedTab(),
          _buildAlertsTab(),
          StatisticsTab(scope: StatsScope.district, district: _district!),
        ],
      ),
    );
  }

  // ---------- HOME TAB ----------
  Widget _buildHomeTab() {
    return StreamBuilder<QuerySnapshot>(
      stream: FirebaseFirestore.instance
          .collection('health_reports')
          .where('district', isEqualTo: _district)
          .snapshots(),
      builder: (context, snapshot) {
        if (snapshot.connectionState == ConnectionState.waiting) {
          return const Center(child: CircularProgressIndicator());
        }
        if (snapshot.hasError) {
          return Center(child: Text('Error: ${snapshot.error}'));
        }

        final docs = snapshot.data?.docs ?? [];
        final total = docs.length;
        final escalated =
            docs.where((d) => d['status'] == 'Escalated').length;
        final resolved = docs.where((d) => d['status'] == 'Resolved').length;
        final pending = docs.where((d) => d['status'] == 'Pending').length;

        return RefreshIndicator(
          onRefresh: () async {},
          child: ListView(
            padding: const EdgeInsets.all(16),
            children: [
              const Text(
                'District Overview',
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
                  _statCard('Total Reports', total, Icons.description,
                      secondaryColor),
                  _statCard('Pending', pending, Icons.hourglass_empty,
                      Colors.orange),
                  _statCard('Escalated', escalated, Icons.priority_high,
                      Colors.red),
                  _statCard(
                      'Resolved', resolved, Icons.check_circle, Colors.green),
                ],
              ),
              const SizedBox(height: 24),
              StreamBuilder<QuerySnapshot>(
                stream: FirebaseFirestore.instance
                    .collection('alerts')
                    .where('district', isEqualTo: _district)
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
                            ? '$activeAlerts active outbreak alert(s)'
                            : 'No active outbreak alerts',
                      ),
                      subtitle: const Text('District-wide alert status'),
                    ),
                  );
                },
              ),
            ],
          ),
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

  // ---------- REPORTS TAB ----------
  Widget _buildReportsTab() {
    return Column(
      children: [
        Padding(
          padding: const EdgeInsets.all(12),
          child: DropdownButtonFormField<String>(
            initialValue: _reportsFilter,
            decoration: const InputDecoration(
              labelText: 'Filter by status',
              border: OutlineInputBorder(),
            ),
            items: const [
              DropdownMenuItem(value: 'All', child: Text('All')),
              DropdownMenuItem(value: 'Pending', child: Text('Pending')),
              DropdownMenuItem(value: 'Verified', child: Text('Verified')),
              DropdownMenuItem(value: 'Escalated', child: Text('Escalated')),
              DropdownMenuItem(value: 'Resolved', child: Text('Resolved')),
              DropdownMenuItem(value: 'Overdue', child: Text('Overdue (no action for 48h)')),
            ],
            onChanged: (val) => setState(() => _reportsFilter = val!),
          ),
        ),
        Expanded(
          child: StreamBuilder<QuerySnapshot>(
            stream: FirebaseFirestore.instance
                .collection('health_reports')
                .where('district', isEqualTo: _district)
                .orderBy('createdAt', descending: true)
                .snapshots(),
            builder: (context, snapshot) {
              if (snapshot.connectionState == ConnectionState.waiting) {
                return const Center(child: CircularProgressIndicator());
              }
              if (snapshot.hasError) {
                return Center(child: Text('Error: ${snapshot.error}'));
              }

              var docs = snapshot.data?.docs ?? [];
              if (_reportsFilter == 'Overdue') {
                docs = docs
                    .where((d) => isOverdue(d.data() as Map<String, dynamic>))
                    .toList();
              } else if (_reportsFilter != 'All') {
                docs = docs
                    .where((d) => d['status'] == _reportsFilter)
                    .toList();
              }

              if (docs.isEmpty) {
                return const Center(child: Text('No reports found.'));
              }

              return ListView.builder(
                padding: const EdgeInsets.all(8),
                itemCount: docs.length,
                itemBuilder: (context, index) {
                  final data = docs[index].data() as Map<String, dynamic>;
                  return _reportCard(docs[index].id, data, showResolve: false);
                },
              );
            },
          ),
        ),
      ],
    );
  }

  // ---------- ESCALATED TAB ----------
  Widget _buildEscalatedTab() {
    return StreamBuilder<QuerySnapshot>(
      stream: FirebaseFirestore.instance
          .collection('health_reports')
          .where('district', isEqualTo: _district)
          .where('status', isEqualTo: 'Escalated')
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
          return const Center(child: Text('No escalated cases.'));
        }

        return ListView.builder(
          padding: const EdgeInsets.all(8),
          itemCount: docs.length,
          itemBuilder: (context, index) {
            final data = docs[index].data() as Map<String, dynamic>;
            return _reportCard(docs[index].id, data, showResolve: true);
          },
        );
      },
    );
  }

  /// Who handled the case: the camp officer who verified/escalated it, or the
  /// district officer who resolved it, with the date.
  Widget _handledBy(Map<String, dynamic> data) {
    final status = data['status'] ?? 'Pending';
    if (status == 'Pending') {
      return const Padding(
        padding: EdgeInsets.only(top: 4),
        child: Text('Not yet handled',
            style: TextStyle(fontSize: 12, color: Colors.black54)),
      );
    }
    String fmt(dynamic t) {
      final d = (t as Timestamp?)?.toDate();
      return d == null ? '' : ' on ${d.day}/${d.month}/${d.year}';
    }
    final lines = <String>[];
    if (data['reviewedAt'] != null || data['reviewedBy'] != null) {
      final who = (data['reviewedByName'] ?? 'Camp officer').toString();
      final verb = status == 'Escalated' ? 'Escalated' : 'Verified';
      lines.add('$verb by $who${fmt(data['reviewedAt'])}');
    }
    if (status == 'Resolved') {
      final who = (data['resolvedByName'] ?? 'District officer').toString();
      lines.add('Resolved by $who${fmt(data['resolvedAt'])}');
    }
    if (lines.isEmpty) return const SizedBox.shrink();
    return Padding(
      padding: const EdgeInsets.only(top: 4),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: lines
            .map((l) => Row(children: [
                  const Icon(Icons.person_outline, size: 14, color: Colors.black45),
                  const SizedBox(width: 4),
                  Expanded(child: Text(l, style: const TextStyle(fontSize: 12, color: Colors.black54))),
                ]))
            .toList(),
      ),
    );
  }

  Widget _reportCard(String id, Map<String, dynamic> data,
      {required bool showResolve}) {
    final status = data['status'] ?? 'Pending';
    final symptoms = (data['symptoms'] as List?)?.cast<String>() ?? [];
    final createdAt = (data['createdAt'] as Timestamp?)?.toDate();

    Color statusColor;
    switch (status) {
      case 'Escalated':
        statusColor = Colors.red;
        break;
      case 'Verified':
        statusColor = Colors.blue;
        break;
      case 'Resolved':
        statusColor = Colors.green;
        break;
      default:
        statusColor = Colors.orange;
    }

    return Card(
      elevation: 0,
      color: Colors.white,
      surfaceTintColor: Colors.transparent,
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(16),
        side: const BorderSide(color: Color(0xFFE6ECF4)),
      ),

      margin: const EdgeInsets.symmetric(vertical: 6, horizontal: 4),
      child: Padding(
        padding: const EdgeInsets.all(12),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              mainAxisAlignment: MainAxisAlignment.spaceBetween,
              children: [
                Text(
                  '${data['animalSpecies'] ?? 'Unknown'} — ${data['animalTagNumber'] ?? ''}',
                  style: const TextStyle(fontWeight: FontWeight.bold),
                ),
                Container(
                  padding:
                      const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
                  decoration: BoxDecoration(
                    color: statusColor.withOpacity(0.15),
                    borderRadius: BorderRadius.circular(12),
                  ),
                  child: Text(
                    status,
                    style: TextStyle(
                        color: statusColor,
                        fontSize: 12,
                        fontWeight: FontWeight.bold),
                  ),
                ),
              ],
            ),
            const SizedBox(height: 6),
            Text('Owner: ${data['ownerName'] ?? 'Unknown'}'),
            Text('Affected animals: ${data['affectedAnimals'] ?? 0}'),
            if (data['severity'] != null)
              Text('Severity: ${data['severity']}'),
            if (data['photoUrls'] is List &&
                (data['photoUrls'] as List).isNotEmpty) ...[
              const SizedBox(height: 8),
              ReportPhotos(urls: List<String>.from(data['photoUrls'])),
            ],
            if (data['audioUrl'] is String) ...[
              const SizedBox(height: 8),
              const Text('Voice note from farmer',
                  style: TextStyle(fontSize: 12, color: Colors.black54)),
              VoicePlayer(url: data['audioUrl'] as String),
            ],
            ReportExtraDetails(data: data),
            if (isOverdue(data)) const OverdueBadge(),
            _handledBy(data),
            if (data['suspectedDisease'] != null)
              Text(
                'Suspected disease: ${data['suspectedDisease']}',
                style: const TextStyle(
                    color: Colors.deepOrange, fontWeight: FontWeight.w600),
              ),
            if (symptoms.isNotEmpty)
              Padding(
                padding: const EdgeInsets.only(top: 6),
                child: Wrap(
                  spacing: 6,
                  runSpacing: 4,
                  children: symptoms
                      .map((s) => Chip(
                            label: Text(s, style: const TextStyle(fontSize: 11)),
                            visualDensity: VisualDensity.compact,
                          ))
                      .toList(),
                ),
              ),
            if (createdAt != null)
              Padding(
                padding: const EdgeInsets.only(top: 6),
                child: Text(
                  '${createdAt.day}/${createdAt.month}/${createdAt.year}',
                  style: const TextStyle(fontSize: 11, color: Colors.grey),
                ),
              ),
            AdviceRow(reportId: id, data: data),
            if (isOverdue(data))
              Padding(
                padding: const EdgeInsets.only(top: 8),
                child: Align(
                  alignment: Alignment.centerRight,
                  child: ElevatedButton.icon(
                    style: ElevatedButton.styleFrom(
                      backgroundColor: Colors.red,
                      foregroundColor: Colors.white,
                    ),
                    icon: const Icon(Icons.assignment_ind, size: 18),
                    label: const Text('Take over & verify'),
                    onPressed: () => _takeOver(id),
                  ),
                ),
              ),
            if (showResolve && status == 'Escalated')
              Padding(
                padding: const EdgeInsets.only(top: 8),
                child: Align(
                  alignment: Alignment.centerRight,
                  child: ElevatedButton.icon(
                    style: ElevatedButton.styleFrom(
                      backgroundColor: Colors.green,
                      foregroundColor: Colors.white,
                    ),
                    icon: const Icon(Icons.check, size: 18),
                    label: const Text('Resolve'),
                    onPressed: () => _resolveReport(id),
                  ),
                ),
              ),
          ],
        ),
      ),
    );
  }

  // ---------- ALERTS TAB ----------
  Widget _buildAlertsTab() {
    return StreamBuilder<QuerySnapshot>(
      stream: FirebaseFirestore.instance
          .collection('alerts')
          .where('district', isEqualTo: _district)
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
          return const Center(child: Text('No alerts for this district.'));
        }

        return ListView.builder(
          padding: const EdgeInsets.all(8),
          itemCount: docs.length,
          itemBuilder: (context, index) {
            final data = docs[index].data() as Map<String, dynamic>;
            final reportsIn = data['reportsInDistrict'] ?? 0;
            final active = data['status'] == 'Active';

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
                          data['animalSpecies'] ?? 'Unknown species',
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
}