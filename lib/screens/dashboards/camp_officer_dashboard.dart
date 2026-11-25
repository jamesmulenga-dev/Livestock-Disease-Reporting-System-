import 'package:flutter/material.dart';
import '../insights/officer_insights_screen.dart';
import '../../theme/app_theme.dart';
import '../profile/profile_screen.dart';
import '../../widgets/report_photos.dart';
import '../../widgets/voice_note.dart';
import '../../widgets/report_advice.dart';
import '../../widgets/confirm_logout.dart';
import '../../widgets/report_extra.dart';
import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:firebase_auth/firebase_auth.dart';
import '../auth/login_screen.dart';
import '../alerts/alerts_screen.dart';
import '../../services/auth_service.dart';
import 'camp_vaccinations_tab.dart';

// Diseases an officer can name when verifying or escalating a report. The
// statistics report groups outbreaks by this value.
const List<String> _suspectedDiseases = [
  'Not yet determined',
  'African Swine Fever',
  'Foot-and-Mouth Disease',
  'Newcastle Disease',
  'Anthrax',
  'Contagious Bovine Pleuropneumonia',
  'East Coast Fever',
  'Lumpy Skin Disease',
  'Rabies',
  'Brucellosis',
  'Other',
];

class CampOfficerDashboard extends StatefulWidget {
  final Map<String, dynamic> userData;
  const CampOfficerDashboard({super.key, required this.userData});

  @override
  State<CampOfficerDashboard> createState() => _CampOfficerDashboardState();
}

class _CampOfficerDashboardState extends State<CampOfficerDashboard> {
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

  // Verify or escalate a report. The officer is asked which disease they
  // suspect, and that is stored with the decision.
  Future<void> _reviewReport(String reportId, String status) async {
    String? disease;

    final confirmed = await showDialog<bool>(
      context: context,
      builder: (ctx) {
        var selected = _suspectedDiseases.first;

        return StatefulBuilder(
          builder: (ctx, setLocal) => AlertDialog(
            title: Text(status == 'Verified' ? 'Verify report' : 'Escalate report'),
            content: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                const Text('Which disease do you suspect?'),
                const SizedBox(height: 12),
                DropdownButtonFormField<String>(
                  value: selected,
                  isExpanded: true,
                  decoration: const InputDecoration(
                    labelText: 'Suspected disease',
                    border: OutlineInputBorder(),
                  ),
                  items: _suspectedDiseases
                      .map((d) => DropdownMenuItem(value: d, child: Text(d)))
                      .toList(),
                  onChanged: (v) => setLocal(() => selected = v ?? selected),
                ),
              ],
            ),
            actions: [
              TextButton(
                onPressed: () => Navigator.pop(ctx, false),
                child: const Text('Cancel'),
              ),
              ElevatedButton(
                onPressed: () {
                  disease = selected;
                  Navigator.pop(ctx, true);
                },
                child: Text(status == 'Verified' ? 'Verify' : 'Escalate'),
              ),
            ],
          ),
        );
      },
    );

    if (confirmed != true || !mounted) return;

    try {
      await FirebaseFirestore.instance
          .collection('health_reports')
          .doc(reportId)
          .update({
        'status': status,
        'suspectedDisease': disease,
        'reviewedBy': FirebaseAuth.instance.currentUser?.uid,
        'reviewedByName': widget.userData['name'] ?? 'Camp officer',
        'reviewedAt': FieldValue.serverTimestamp(),
      });

      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text('Report $status successfully'),
            backgroundColor: Colors.green,
          ),
        );
      }
    } catch (e) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text('Could not update the report: $e'),
            backgroundColor: Colors.red,
          ),
        );
      }
    }
  }

  Color _getStatusColor(String status) {
    switch (status) {
      case 'Pending': return Colors.orange;
      case 'Verified': return Colors.green;
      case 'Escalated': return Colors.red;
      case 'Resolved': return Colors.blue;
      default: return Colors.grey;
    }
  }

  @override
  Widget build(BuildContext context) {
    final name = widget.userData['name'] ?? 'Officer';
    final district = widget.userData['district'] ?? '';

    return Scaffold(
      appBar: AppBar(
        backgroundColor: const Color(0xFF1F4E79),
        foregroundColor: Colors.white,
        title: Text(district.toString().isEmpty
            ? 'Camp Officer Dashboard'
            : 'Camp Officer — $district'),
        elevation: 0,
        actions: [
          IconButton(
            icon: const Icon(Icons.insights, color: Colors.white),
            tooltip: 'Map and trends',
            onPressed: () => Navigator.push(
              context,
              MaterialPageRoute(
                builder: (_) => OfficerInsightsScreen(title: 'Map and trends', districts: [district]),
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
      body: IndexedStack(
        index: _currentIndex,
        children: [

          // ── Home Tab ────────────────────────────────────────────────────
          SingleChildScrollView(
            padding: const EdgeInsets.all(16),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                // Welcome card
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
                      const Icon(Icons.medical_services,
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
                        style: const TextStyle(
                            color: Colors.white70, fontSize: 14),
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
                          'Camp Animal Health Officer',
                          style: TextStyle(
                              color: Colors.white, fontSize: 12),
                        ),
                      ),
                    ],
                  ),
                ),
                const SizedBox(height: 24),

                // Stats
                Row(
                  children: [
                    Expanded(
                      child: StreamBuilder<QuerySnapshot>(
                        stream: FirebaseFirestore.instance
                            .collection('health_reports')
                            .where('district', isEqualTo: district)
                            .where('status', isEqualTo: 'Pending')
                            .snapshots(),
                        builder: (context, snapshot) {
                          final count =
                              snapshot.data?.docs.length ?? 0;
                          return _StatCard(
                            icon: Icons.hourglass_empty,
                            label: 'Pending',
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
                            .collection('health_reports')
                            .where('district', isEqualTo: district)
                            .where('status', isEqualTo: 'Verified')
                            .snapshots(),
                        builder: (context, snapshot) {
                          final count =
                              snapshot.data?.docs.length ?? 0;
                          return _StatCard(
                            icon: Icons.check_circle,
                            label: 'Verified',
                            value: '$count',
                            color: Colors.green,
                          );
                        },
                      ),
                    ),
                    const SizedBox(width: 12),
                    Expanded(
                      child: StreamBuilder<QuerySnapshot>(
                        stream: FirebaseFirestore.instance
                            .collection('health_reports')
                            .where('district', isEqualTo: district)
                            .where('status', isEqualTo: 'Escalated')
                            .snapshots(),
                        builder: (context, snapshot) {
                          final count =
                              snapshot.data?.docs.length ?? 0;
                          return _StatCard(
                            icon: Icons.warning,
                            label: 'Escalated',
                            value: '$count',
                            color: Colors.red,
                          );
                        },
                      ),
                    ),
                  ],
                ),
              ],
            ),
          ),

          // ── All Reports Tab ──────────────────────────────────────────────
          StreamBuilder<QuerySnapshot>(
            stream: FirebaseFirestore.instance
                .collection('health_reports')
                .where('district', isEqualTo: district)
                .orderBy('createdAt', descending: true)
                .snapshots(),
            builder: (context, snapshot) {
              if (snapshot.connectionState == ConnectionState.waiting) {
                return const Center(child: CircularProgressIndicator());
              }

              if (!snapshot.hasData || snapshot.data!.docs.isEmpty) {
                return const Center(
                  child: Text('No reports in your district yet'),
                );
              }

              final reports = snapshot.data!.docs;

              return ListView.builder(
                padding: const EdgeInsets.all(16),
                itemCount: reports.length + 1,
                itemBuilder: (context, index) {
                  if (index == 0) {
                    return Padding(
                      padding: const EdgeInsets.only(bottom: 12),
                      child: Row(children: [
                        const Icon(Icons.location_on, size: 18, color: Color(0xFF1F4E79)),
                        const SizedBox(width: 6),
                        Expanded(
                          child: Text(
                            'Showing reports for $district district only',
                            style: const TextStyle(
                                fontSize: 13, color: Color(0xFF1F4E79), fontWeight: FontWeight.w600),
                          ),
                        ),
                      ]),
                    );
                  }
                  index = index - 1;
                  final data =
                      reports[index].data() as Map<String, dynamic>;
                  final reportId = reports[index].id;
                  final status = data['status'] ?? 'Pending';
                  final species = data['animalSpecies'] ?? 'Unknown';
                  final symptoms =
                      List<String>.from(data['symptoms'] ?? []);
                  final ownerName = data['ownerName'] ?? 'Unknown';
                  final affected = data['affectedAnimals'] ?? 1;
                  final createdAt = data['createdAt']?.toDate();
                  final suspectedDisease = data['suspectedDisease'];

                  return Card(
                    margin: const EdgeInsets.only(bottom: 12),
                    elevation: 0,
                    color: Colors.white,
                    surfaceTintColor: Colors.transparent,
                    shape: RoundedRectangleBorder(
                      borderRadius: BorderRadius.circular(16),
                      side: const BorderSide(color: Color(0xFFE6ECF4)),
                    ),
                    child: Padding(
                      padding: const EdgeInsets.all(16),
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          // Header
                          Row(
                            mainAxisAlignment:
                                MainAxisAlignment.spaceBetween,
                            children: [
                              Expanded(
                                child: Text(
                                  '$species — $ownerName',
                                  style: const TextStyle(
                                    fontWeight: FontWeight.bold,
                                    fontSize: 15,
                                    color: Color(0xFF1F4E79),
                                  ),
                                ),
                              ),
                              Container(
                                padding: const EdgeInsets.symmetric(
                                    horizontal: 8, vertical: 4),
                                decoration: BoxDecoration(
                                  color: _getStatusColor(status)
                                      .withOpacity(0.1),
                                  borderRadius: BorderRadius.circular(20),
                                  border: Border.all(
                                      color: _getStatusColor(status)),
                                ),
                                child: Text(
                                  status,
                                  style: TextStyle(
                                    color: _getStatusColor(status),
                                    fontSize: 12,
                                    fontWeight: FontWeight.bold,
                                  ),
                                ),
                              ),
                            ],
                          ),
                          const SizedBox(height: 8),
                          Text(
                            '$affected animal(s) affected',
                            style: TextStyle(
                                color: Colors.grey[600], fontSize: 13),
                          ),
                          if (data['severity'] != null)
                            Text(
                              'Severity: ${data['severity']}',
                              style: TextStyle(
                                color: data['severity'] == 'Severe'
                                    ? Colors.red
                                    : Colors.grey[600],
                                fontSize: 13,
                                fontWeight: data['severity'] == 'Severe'
                                    ? FontWeight.bold
                                    : FontWeight.normal,
                              ),
                            ),
                          if (data['photoUrls'] is List &&
                              (data['photoUrls'] as List).isNotEmpty) ...[
                            const SizedBox(height: 8),
                            ReportPhotos(
                                urls: List<String>.from(data['photoUrls'])),
                          ],
                          if (data['audioUrl'] is String) ...[
                            const SizedBox(height: 8),
                            const Text('Voice note from farmer',
                                style: TextStyle(fontSize: 12, color: Colors.black54)),
                            VoicePlayer(url: data['audioUrl'] as String),
                          ],
                          if (suspectedDisease != null)
                            Padding(
                              padding: const EdgeInsets.only(top: 4),
                              child: Text(
                                'Suspected disease: $suspectedDisease',
                                style: const TextStyle(
                                  color: Colors.deepOrange,
                                  fontSize: 13,
                                  fontWeight: FontWeight.w600,
                                ),
                              ),
                            ),
                          ReportExtraDetails(data: data),
                          if (isOverdue(data)) const OverdueBadge(),
                          const SizedBox(height: 6),
                          Wrap(
                            spacing: 6,
                            children: symptoms
                                .take(2)
                                .map((s) => Chip(
                                      label: Text(s,
                                          style: const TextStyle(
                                              fontSize: 11)),
                                      padding: EdgeInsets.zero,
                                      materialTapTargetSize:
                                          MaterialTapTargetSize.shrinkWrap,
                                    ))
                                .toList(),
                          ),
                          if (createdAt != null) ...[
                            const SizedBox(height: 6),
                            Text(
                              '${createdAt.day}/${createdAt.month}/${createdAt.year}',
                              style: TextStyle(
                                  color: Colors.grey[400], fontSize: 11),
                            ),
                          ],

                          AdviceRow(reportId: reportId, data: data),

                          // Action buttons — only show if Pending
                          if (status == 'Pending') ...[
                            const SizedBox(height: 12),
                            Row(
                              children: [
                                Expanded(
                                  child: OutlinedButton.icon(
                                    onPressed: () =>
                                        _reviewReport(reportId, 'Verified'),
                                    icon: const Icon(Icons.check,
                                        size: 16),
                                    label: const Text('Verify'),
                                    style: OutlinedButton.styleFrom(
                                      foregroundColor: Colors.green,
                                      side: const BorderSide(
                                          color: Colors.green),
                                    ),
                                  ),
                                ),
                                const SizedBox(width: 8),
                                Expanded(
                                  child: OutlinedButton.icon(
                                    onPressed: () =>
                                        _reviewReport(reportId, 'Escalated'),
                                    icon: const Icon(Icons.arrow_upward,
                                        size: 16),
                                    label: const Text('Escalate'),
                                    style: OutlinedButton.styleFrom(
                                      foregroundColor: Colors.red,
                                      side: const BorderSide(
                                          color: Colors.red),
                                    ),
                                  ),
                                ),
                              ],
                            ),
                          ],
                        ],
                      ),
                    ),
                  );
                },
              );
            },
          ),

          // ── Vaccinations Tab (view only) ─────────────────────────────────
          CampVaccinationsTab(district: district),

          // ── Alerts Tab ───────────────────────────────────────────────────
          const AlertsScreen(),
        ],
      ),
      bottomNavigationBar: NavigationBar(
        selectedIndex: _currentIndex,
        onDestinationSelected: (i) => setState(() => _currentIndex = i),
        destinations: const [
          NavigationDestination(
              icon: Icon(Icons.home_outlined), selectedIcon: Icon(Icons.home), label: 'Home'),
          NavigationDestination(
              icon: Icon(Icons.article_outlined),
              selectedIcon: Icon(Icons.article),
              label: 'Reports'),
          NavigationDestination(
              icon: Icon(Icons.vaccines_outlined),
              selectedIcon: Icon(Icons.vaccines),
              label: 'Vaccines'),
          NavigationDestination(
              icon: Icon(Icons.warning_amber_outlined),
              selectedIcon: Icon(Icons.warning_amber_rounded),
              label: 'Alerts'),
        ],
      ),
    );
  }
}

// ── Stat Card ─────────────────────────────────────────────────────────────────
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
    return AppCard(
      padding: const EdgeInsets.symmetric(vertical: 14, horizontal: 12),
      child: Column(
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
          Text(value,
              style: const TextStyle(
                  fontSize: 22, fontWeight: FontWeight.bold, color: AppTheme.ink)),
          Text(label,
              style: const TextStyle(fontSize: 12, color: AppTheme.muted),
              textAlign: TextAlign.center),
        ],
      ),
    );
  }
}
