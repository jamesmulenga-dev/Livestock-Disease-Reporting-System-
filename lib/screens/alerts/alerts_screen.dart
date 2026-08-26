import 'package:flutter/material.dart';
import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:firebase_auth/firebase_auth.dart';

class AlertsScreen extends StatefulWidget {
  const AlertsScreen({super.key});

  @override
  State<AlertsScreen> createState() => _AlertsScreenState();
}

class _AlertsScreenState extends State<AlertsScreen> {
  final FirebaseFirestore _db = FirebaseFirestore.instance;
  String _userDistrict = '';
  bool _isLoading = true;

  @override
  void initState() {
    super.initState();
    _loadUserDistrict();
  }

  Future<void> _loadUserDistrict() async {
    final uid = FirebaseAuth.instance.currentUser?.uid;
    if (uid != null) {
      final doc = await _db.collection('users').doc(uid).get();
      setState(() {
        _userDistrict = doc['district'] ?? '';
        _isLoading = false;
      });
    }
  }

  Color _getSeverityColor(int reportsCount) {
    if (reportsCount >= 10) return Colors.red;
    if (reportsCount >= 5) return Colors.orange;
    return Colors.amber;
  }

  IconData _getSeverityIcon(int reportsCount) {
    if (reportsCount >= 10) return Icons.warning_rounded;
    if (reportsCount >= 5) return Icons.warning_amber_rounded;
    return Icons.info_outline;
  }

  String _getSeverityLabel(int reportsCount) {
    if (reportsCount >= 10) return 'HIGH';
    if (reportsCount >= 5) return 'MEDIUM';
    return 'LOW';
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(
        backgroundColor: const Color(0xFF1F4E79),
        foregroundColor: Colors.white,
        title: const Text('Outbreak Alerts'),
        elevation: 0,
      ),
      body: _isLoading
          ? const Center(child: CircularProgressIndicator())
          : Column(
              children: [
                // District info banner
                Container(
                  width: double.infinity,
                  padding: const EdgeInsets.fromLTRB(16, 12, 16, 16),
                  decoration: const BoxDecoration(
                    color: Color(0xFF1F4E79),
                    borderRadius: BorderRadius.only(
                      bottomLeft: Radius.circular(20),
                      bottomRight: Radius.circular(20),
                    ),
                  ),
                  child: Row(
                    children: [
                      const Icon(Icons.location_on,
                          color: Colors.white70, size: 16),
                      const SizedBox(width: 6),
                      Text(
                        'Showing alerts for: $_userDistrict',
                        style: const TextStyle(
                          color: Colors.white70,
                          fontSize: 13,
                        ),
                      ),
                    ],
                  ),
                ),

                // Alerts list
                Expanded(
                  child: StreamBuilder<QuerySnapshot>(
                    stream: _db
                        .collection('alerts')
                        .where('district', isEqualTo: _userDistrict)
                        .where('status', isEqualTo: 'Active')
                        .orderBy('createdAt', descending: true)
                        .snapshots(),
                    builder: (context, snapshot) {
                      if (snapshot.connectionState ==
                          ConnectionState.waiting) {
                        return const Center(
                            child: CircularProgressIndicator());
                      }

                      if (!snapshot.hasData ||
                          snapshot.data!.docs.isEmpty) {
                        return Center(
                          child: Column(
                            mainAxisAlignment: MainAxisAlignment.center,
                            children: [
                              Icon(
                                Icons.check_circle_outline,
                                size: 80,
                                color: Colors.green[300],
                              ),
                              const SizedBox(height: 16),
                              Text(
                                'No active alerts',
                                style: TextStyle(
                                  color: Colors.grey[600],
                                  fontSize: 18,
                                  fontWeight: FontWeight.bold,
                                ),
                              ),
                              const SizedBox(height: 8),
                              Text(
                                'Your district is currently clear',
                                style: TextStyle(
                                  color: Colors.grey[400],
                                  fontSize: 13,
                                ),
                              ),
                            ],
                          ),
                        );
                      }

                      final alerts = snapshot.data!.docs;

                      return ListView.builder(
                        padding: const EdgeInsets.all(16),
                        itemCount: alerts.length,
                        itemBuilder: (context, index) {
                          final data = alerts[index].data()
                              as Map<String, dynamic>;
                          final reportsCount =
                              data['reportsInDistrict'] ?? 1;
                          final species =
                              data['animalSpecies'] ?? 'Unknown';
                          final symptoms = List<String>.from(
                              data['symptoms'] ?? []);
                          final message = data['message'] ?? '';
                          final method =
                              data['detectionMethod'] ?? 'Unknown';
                          final createdAt =
                              data['createdAt']?.toDate();
                          final anomalyScore =
                              data['anomalyScore'];

                          return Card(
                            margin: const EdgeInsets.only(bottom: 14),
                            shape: RoundedRectangleBorder(
                              borderRadius: BorderRadius.circular(12),
                              side: BorderSide(
                                color: _getSeverityColor(reportsCount),
                                width: 1.5,
                              ),
                            ),
                            elevation: 3,
                            child: Padding(
                              padding: const EdgeInsets.all(16),
                              child: Column(
                                crossAxisAlignment:
                                    CrossAxisAlignment.start,
                                children: [
                                  // Header
                                  Row(
                                    children: [
                                      Icon(
                                        _getSeverityIcon(reportsCount),
                                        color: _getSeverityColor(
                                            reportsCount),
                                        size: 28,
                                      ),
                                      const SizedBox(width: 10),
                                      Expanded(
                                        child: Column(
                                          crossAxisAlignment:
                                              CrossAxisAlignment.start,
                                          children: [
                                            Text(
                                              'OUTBREAK ALERT',
                                              style: TextStyle(
                                                color: _getSeverityColor(
                                                    reportsCount),
                                                fontWeight:
                                                    FontWeight.bold,
                                                fontSize: 14,
                                                letterSpacing: 1,
                                              ),
                                            ),
                                            Text(
                                              species,
                                              style: const TextStyle(
                                                fontSize: 16,
                                                fontWeight:
                                                    FontWeight.bold,
                                                color: Color(0xFF1F4E79),
                                              ),
                                            ),
                                          ],
                                        ),
                                      ),
                                      Container(
                                        padding: const EdgeInsets.symmetric(
                                          horizontal: 10,
                                          vertical: 4,
                                        ),
                                        decoration: BoxDecoration(
                                          color: _getSeverityColor(
                                                  reportsCount)
                                              .withOpacity(0.1),
                                          borderRadius:
                                              BorderRadius.circular(20),
                                          border: Border.all(
                                            color: _getSeverityColor(
                                                reportsCount),
                                          ),
                                        ),
                                        child: Text(
                                          _getSeverityLabel(
                                              reportsCount),
                                          style: TextStyle(
                                            color: _getSeverityColor(
                                                reportsCount),
                                            fontWeight: FontWeight.bold,
                                            fontSize: 12,
                                          ),
                                        ),
                                      ),
                                    ],
                                  ),
                                  const Divider(height: 20),

                                  // Message
                                  Text(
                                    message,
                                    style: TextStyle(
                                      color: Colors.grey[700],
                                      fontSize: 13,
                                      height: 1.5,
                                    ),
                                  ),
                                  const SizedBox(height: 12),

                                  // Symptoms
                                  if (symptoms.isNotEmpty) ...[
                                    const Text(
                                      'Reported Symptoms:',
                                      style: TextStyle(
                                        fontWeight: FontWeight.bold,
                                        fontSize: 13,
                                      ),
                                    ),
                                    const SizedBox(height: 6),
                                    Wrap(
                                      spacing: 6,
                                      runSpacing: 4,
                                      children: symptoms
                                          .map((s) => Chip(
                                                label: Text(
                                                  s,
                                                  style: const TextStyle(
                                                      fontSize: 11),
                                                ),
                                                backgroundColor:
                                                    Colors.red[50],
                                                side: BorderSide(
                                                    color: Colors
                                                        .red[200]!),
                                                padding: EdgeInsets.zero,
                                                materialTapTargetSize:
                                                    MaterialTapTargetSize
                                                        .shrinkWrap,
                                              ))
                                          .toList(),
                                    ),
                                    const SizedBox(height: 12),
                                  ],

                                  // Detection info
                                  Container(
                                    padding: const EdgeInsets.all(10),
                                    decoration: BoxDecoration(
                                      color: Colors.grey[50],
                                      borderRadius:
                                          BorderRadius.circular(8),
                                      border: Border.all(
                                          color: Colors.grey[200]!),
                                    ),
                                    child: Column(
                                      children: [
                                        Row(
                                          children: [
                                            const Icon(Icons.psychology,
                                                size: 14,
                                                color: Color(0xFF1F4E79)),
                                            const SizedBox(width: 6),
                                            Text(
                                              'Detection: $method',
                                              style: const TextStyle(
                                                  fontSize: 12),
                                            ),
                                          ],
                                        ),
                                        if (anomalyScore != null) ...[
                                          const SizedBox(height: 4),
                                          Row(
                                            children: [
                                              const Icon(Icons.analytics,
                                                  size: 14,
                                                  color:
                                                      Color(0xFF1F4E79)),
                                              const SizedBox(width: 6),
                                              Text(
                                                'Anomaly Score: ${anomalyScore.toStringAsFixed(4)}',
                                                style: const TextStyle(
                                                    fontSize: 12),
                                              ),
                                            ],
                                          ),
                                        ],
                                        const SizedBox(height: 4),
                                        Row(
                                          children: [
                                            const Icon(Icons.bar_chart,
                                                size: 14,
                                                color: Color(0xFF1F4E79)),
                                            const SizedBox(width: 6),
                                            Text(
                                              'Reports in district: $reportsCount',
                                              style: const TextStyle(
                                                  fontSize: 12),
                                            ),
                                          ],
                                        ),
                                      ],
                                    ),
                                  ),

                                  // Date
                                  if (createdAt != null) ...[
                                    const SizedBox(height: 8),
                                    Text(
                                      'Detected: ${createdAt.day}/${createdAt.month}/${createdAt.year} at ${createdAt.hour}:${createdAt.minute.toString().padLeft(2, '0')}',
                                      style: TextStyle(
                                        color: Colors.grey[400],
                                        fontSize: 11,
                                      ),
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
                ),
              ],
            ),
    );
  }
}