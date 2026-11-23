import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:flutter/material.dart';
import 'package:flutter_map/flutter_map.dart';
import 'package:latlong2/latlong.dart';

import '../../theme/app_theme.dart';

/// Outbreak map and trend charts for officers.
/// [districts] limits the data to those districts; null means the whole
/// country (National Administrator).
class OfficerInsightsScreen extends StatelessWidget {
  final String title;
  final List<String>? districts;
  const OfficerInsightsScreen({super.key, required this.title, this.districts});

  Stream<List<Map<String, dynamic>>> _stream() {
    final col = FirebaseFirestore.instance.collection('health_reports');
    Query<Map<String, dynamic>> q = col;
    if (districts == null) {
      q = q.orderBy('createdAt', descending: true).limit(800);
    } else if (districts!.length == 1) {
      q = q.where('district', isEqualTo: districts!.first).limit(800);
    } else {
      q = q.where('district', whereIn: districts!.take(30).toList()).limit(800);
    }
    return q.snapshots().map((s) => s.docs.map((d) => d.data()).toList());
  }

  @override
  Widget build(BuildContext context) {
    return DefaultTabController(
      length: 2,
      child: Scaffold(
        appBar: AppBar(
          title: Text(title),
          bottom: const TabBar(
            indicatorColor: Colors.white,
            labelColor: Colors.white,
            unselectedLabelColor: Colors.white70,
            tabs: [
              Tab(icon: Icon(Icons.map_outlined), text: 'Map'),
              Tab(icon: Icon(Icons.insights), text: 'Trends'),
            ],
          ),
        ),
        body: StreamBuilder<List<Map<String, dynamic>>>(
          stream: _stream(),
          builder: (context, snap) {
            if (snap.hasError) {
              return Center(
                child: Padding(
                  padding: const EdgeInsets.all(24),
                  child: Text('Could not load reports:\n${snap.error}',
                      textAlign: TextAlign.center),
                ),
              );
            }
            if (!snap.hasData) return const Center(child: CircularProgressIndicator());
            final reports = snap.data!;
            return TabBarView(
              physics: const NeverScrollableScrollPhysics(), // keeps map gestures
              children: [_MapTab(reports: reports), _TrendsTab(reports: reports)],
            );
          },
        ),
      ),
    );
  }
}

DateTime? _date(dynamic ts) => ts is Timestamp ? ts.toDate() : null;

Color _severityColor(dynamic s) {
  switch (s) {
    case 'Severe':
      return Colors.red;
    case 'Moderate':
      return Colors.orange;
    case 'Mild':
      return Colors.green;
    default:
      return Colors.blueGrey;
  }
}

// ───────────────────────────── Map ─────────────────────────────
class _MapTab extends StatefulWidget {
  final List<Map<String, dynamic>> reports;
  const _MapTab({required this.reports});

  @override
  State<_MapTab> createState() => _MapTabState();
}

class _MapTabState extends State<_MapTab> {
  int _days = 30;

  void _details(Map<String, dynamic> r) {
    final symptoms = List<String>.from(r['symptoms'] ?? const []);
    final d = _date(r['createdAt']);
    showModalBottomSheet(
      context: context,
      shape: const RoundedRectangleBorder(
          borderRadius: BorderRadius.vertical(top: Radius.circular(20))),
      builder: (_) => Padding(
        padding: const EdgeInsets.all(20),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(children: [
              Icon(Icons.location_on, color: _severityColor(r['severity'])),
              const SizedBox(width: 8),
              Expanded(
                child: Text('${r['animalSpecies'] ?? 'Animal'} · ${r['district'] ?? ''}',
                    style: const TextStyle(fontSize: 17, fontWeight: FontWeight.bold)),
              ),
            ]),
            const SizedBox(height: 10),
            Text('Severity: ${r['severity'] ?? 'Not given'}'),
            Text('Status: ${r['status'] ?? 'Pending'}'),
            Text('Affected animals: ${r['affectedAnimals'] ?? 1}'),
            if (r['suspectedDisease'] != null) Text('Suspected: ${r['suspectedDisease']}'),
            if (symptoms.isNotEmpty) Text('Symptoms: ${symptoms.join(', ')}'),
            if (d != null) Text('Reported: ${d.day}/${d.month}/${d.year}'),
            const SizedBox(height: 8),
          ],
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final cutoff = DateTime.now().subtract(Duration(days: _days));
    final shown = widget.reports.where((r) {
      final lat = r['latitude'], lng = r['longitude'];
      final d = _date(r['createdAt']);
      return lat is num && lng is num && (d == null || d.isAfter(cutoff));
    }).toList();

    final points = [for (final r in shown) LatLng((r['latitude'] as num).toDouble(), (r['longitude'] as num).toDouble())];

    MapOptions options;
    if (points.length >= 2) {
      options = MapOptions(
        initialCameraFit: CameraFit.bounds(
          bounds: LatLngBounds.fromPoints(points),
          padding: const EdgeInsets.all(56),
          maxZoom: 13,
        ),
      );
    } else if (points.length == 1) {
      options = MapOptions(initialCenter: points.first, initialZoom: 12);
    } else {
      options = const MapOptions(initialCenter: LatLng(-13.13, 27.85), initialZoom: 5.5);
    }

    return Column(
      children: [
        Padding(
          padding: const EdgeInsets.fromLTRB(12, 10, 12, 6),
          child: Row(
            children: [
              for (final d in [7, 30, 90])
                Padding(
                  padding: const EdgeInsets.only(right: 8),
                  child: ChoiceChip(
                    label: Text('$d days'),
                    selected: _days == d,
                    onSelected: (_) => setState(() => _days = d),
                  ),
                ),
              const Spacer(),
              Text('${shown.length} report(s)',
                  style: const TextStyle(color: AppTheme.muted, fontSize: 12)),
            ],
          ),
        ),
        Expanded(
          child: Stack(
            children: [
              FlutterMap(
                key: ValueKey('${points.length}-$_days'),
                options: options,
                children: [
                  TileLayer(
                    urlTemplate: 'https://tile.openstreetmap.org/{z}/{x}/{y}.png',
                    userAgentPackageName: 'zm.livestock.disease_reporting',
                  ),
                  MarkerLayer(
                    markers: [
                      for (var i = 0; i < shown.length; i++)
                        Marker(
                          point: points[i],
                          width: 40,
                          height: 40,
                          alignment: Alignment.topCenter,
                          child: GestureDetector(
                            onTap: () => _details(shown[i]),
                            child: Icon(Icons.location_on,
                                size: 40, color: _severityColor(shown[i]['severity'])),
                          ),
                        ),
                    ],
                  ),
                  const RichAttributionWidget(
                    attributions: [TextSourceAttribution('© OpenStreetMap contributors')],
                  ),
                ],
              ),
              if (shown.isEmpty)
                const Center(
                  child: Card(
                    child: Padding(
                      padding: EdgeInsets.all(16),
                      child: Text('No reports with a location in this period'),
                    ),
                  ),
                ),
              Positioned(
                left: 12,
                bottom: 28,
                child: Card(
                  child: Padding(
                    padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 8),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        for (final e in {
                          'Severe': Colors.red,
                          'Moderate': Colors.orange,
                          'Mild': Colors.green,
                          'Not given': Colors.blueGrey,
                        }.entries)
                          Row(mainAxisSize: MainAxisSize.min, children: [
                            Icon(Icons.location_on, size: 16, color: e.value),
                            const SizedBox(width: 4),
                            Text(e.key, style: const TextStyle(fontSize: 11)),
                          ]),
                      ],
                    ),
                  ),
                ),
              ),
            ],
          ),
        ),
      ],
    );
  }
}

// ───────────────────────────── Trends ─────────────────────────────
class _TrendsTab extends StatelessWidget {
  final List<Map<String, dynamic>> reports;
  const _TrendsTab({required this.reports});

  @override
  Widget build(BuildContext context) {
    final now = DateTime.now();
    final today = DateTime(now.year, now.month, now.day);
    const weeks = 8;

    // Reports per week, oldest first
    final counts = List<int>.filled(weeks, 0);
    for (final r in reports) {
      final d = _date(r['createdAt']);
      if (d == null) continue;
      final daysAgo = today.difference(DateTime(d.year, d.month, d.day)).inDays;
      if (daysAgo < 0 || daysAgo >= weeks * 7) continue;
      counts[weeks - 1 - (daysAgo ~/ 7)]++;
    }
    final maxCount = counts.reduce((a, b) => a > b ? a : b);
    final thisWeek = counts.last, lastWeek = counts[weeks - 2];

    // Top suspected diseases and symptoms, severity split
    final diseases = <String, int>{};
    final symptoms = <String, int>{};
    final severity = <String, int>{'Severe': 0, 'Moderate': 0, 'Mild': 0};
    for (final r in reports) {
      final sd = r['suspectedDisease'];
      if (sd is String && sd.isNotEmpty && sd != 'Not yet determined') {
        diseases[sd] = (diseases[sd] ?? 0) + 1;
      }
      for (final s in List<String>.from(r['symptoms'] ?? const [])) {
        symptoms[s] = (symptoms[s] ?? 0) + 1;
      }
      final sv = r['severity'];
      if (severity.containsKey(sv)) severity[sv] = severity[sv]! + 1;
    }
    List<MapEntry<String, int>> top(Map<String, int> m) =>
        (m.entries.toList()..sort((a, b) => b.value.compareTo(a.value))).take(5).toList();

    String change;
    Color changeColor;
    if (lastWeek == 0 && thisWeek == 0) {
      change = 'No reports in the last two weeks';
      changeColor = AppTheme.muted;
    } else if (lastWeek == 0) {
      change = 'New activity this week';
      changeColor = Colors.red;
    } else {
      final pct = ((thisWeek - lastWeek) * 100 / lastWeek).round();
      change = pct == 0
          ? 'Same as last week'
          : '${pct > 0 ? '▲' : '▼'} ${pct.abs()}% vs last week';
      changeColor = pct > 0 ? Colors.red : Colors.green;
    }

    Widget bars(List<MapEntry<String, int>> items, Color color) {
      if (items.isEmpty) {
        return const Text('Nothing to show yet', style: TextStyle(color: AppTheme.muted));
      }
      final m = items.first.value;
      return Column(
        children: [
          for (final e in items)
            Padding(
              padding: const EdgeInsets.symmetric(vertical: 5),
              child: Row(children: [
                SizedBox(
                    width: 120,
                    child: Text(e.key, style: const TextStyle(fontSize: 12), maxLines: 2)),
                Expanded(
                  child: ClipRRect(
                    borderRadius: BorderRadius.circular(6),
                    child: LinearProgressIndicator(
                      value: e.value / m,
                      minHeight: 14,
                      color: color,
                      backgroundColor: color.withOpacity(0.12),
                    ),
                  ),
                ),
                const SizedBox(width: 8),
                Text('${e.value}', style: const TextStyle(fontWeight: FontWeight.bold)),
              ]),
            ),
        ],
      );
    }

    return ListView(
      padding: const EdgeInsets.all(16),
      children: [
        AppCard(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              const Text('Reports per week',
                  style: TextStyle(fontWeight: FontWeight.bold, fontSize: 15)),
              const SizedBox(height: 4),
              Text(change, style: TextStyle(color: changeColor, fontWeight: FontWeight.w600)),
              const SizedBox(height: 14),
              SizedBox(
                height: 150,
                child: Row(
                  crossAxisAlignment: CrossAxisAlignment.end,
                  children: [
                    for (var i = 0; i < weeks; i++)
                      Expanded(
                        child: Padding(
                          padding: const EdgeInsets.symmetric(horizontal: 4),
                          child: Column(
                            mainAxisAlignment: MainAxisAlignment.end,
                            children: [
                              Text('${counts[i]}', style: const TextStyle(fontSize: 11)),
                              const SizedBox(height: 2),
                              Container(
                                height: maxCount == 0 ? 2 : 4 + 100 * counts[i] / maxCount,
                                decoration: BoxDecoration(
                                  color: i == weeks - 1 ? AppTheme.primary : AppTheme.accent.withOpacity(0.55),
                                  borderRadius: BorderRadius.circular(6),
                                ),
                              ),
                              const SizedBox(height: 4),
                              Text(i == weeks - 1 ? 'Now' : '-${weeks - 1 - i}w',
                                  style: const TextStyle(fontSize: 10, color: AppTheme.muted)),
                            ],
                          ),
                        ),
                      ),
                  ],
                ),
              ),
            ],
          ),
        ),
        const SizedBox(height: 12),
        AppCard(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              const Text('Severity of reports',
                  style: TextStyle(fontWeight: FontWeight.bold, fontSize: 15)),
              const SizedBox(height: 10),
              Row(children: [
                for (final e in severity.entries)
                  Expanded(
                    child: Column(children: [
                      Text('${e.value}',
                          style: TextStyle(
                              fontSize: 24,
                              fontWeight: FontWeight.bold,
                              color: _severityColor(e.key))),
                      Text(e.key, style: const TextStyle(fontSize: 12, color: AppTheme.muted)),
                    ]),
                  ),
              ]),
            ],
          ),
        ),
        const SizedBox(height: 12),
        AppCard(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              const Text('Top suspected diseases',
                  style: TextStyle(fontWeight: FontWeight.bold, fontSize: 15)),
              const SizedBox(height: 6),
              bars(top(diseases), Colors.deepOrange),
            ],
          ),
        ),
        const SizedBox(height: 12),
        AppCard(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              const Text('Most reported symptoms',
                  style: TextStyle(fontWeight: FontWeight.bold, fontSize: 15)),
              const SizedBox(height: 6),
              bars(top(symptoms), AppTheme.accent),
            ],
          ),
        ),
        const SizedBox(height: 8),
        Text('Based on ${reports.length} report(s).',
            textAlign: TextAlign.center,
            style: const TextStyle(fontSize: 12, color: AppTheme.muted)),
      ],
    );
  }
}