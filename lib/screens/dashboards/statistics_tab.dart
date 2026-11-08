import 'package:flutter/material.dart';
import 'package:cloud_firestore/cloud_firestore.dart';

/// Who is looking at the report, which decides how much of it they see.
enum StatsScope { national, province, district }

/// Statistical report by province and district.
///
/// Reads the summary documents in `district_stats`, which a Cloud Function
/// keeps up to date. Officers never read raw farmer or animal data; they only
/// see these counts. Embedded as a tab, so there is no Scaffold here.
class StatisticsTab extends StatefulWidget {
  final StatsScope scope;
  final String province;
  final String district;

  const StatisticsTab({
    super.key,
    required this.scope,
    this.province = '',
    this.district = '',
  });

  @override
  State<StatisticsTab> createState() => _StatisticsTabState();
}

class _StatisticsTabState extends State<StatisticsTab> {
  static const Color _primary = Color(0xFF1F4E79);

  String _filter = 'All';

  Query<Map<String, dynamic>> _query() {
    Query<Map<String, dynamic>> q =
        FirebaseFirestore.instance.collection('district_stats');
    if (widget.scope == StatsScope.province) {
      q = q.where('province', isEqualTo: widget.province);
    } else if (widget.scope == StatsScope.district) {
      q = q.where('district', isEqualTo: widget.district);
    }
    return q;
  }

  String get _title {
    switch (widget.scope) {
      case StatsScope.national:
        return 'National statistics';
      case StatsScope.province:
        return '${widget.province} Province';
      case StatsScope.district:
        return '${widget.district} District';
    }
  }

  Color _statusColor(String status) {
    switch (status) {
      case 'Affected':
        return Colors.red;
      case 'Watch':
        return Colors.orange;
      default:
        return Colors.green;
    }
  }

  int _num(Map<String, dynamic> m, String key) => (m[key] ?? 0) as int;

  int _sum(List<Map<String, dynamic>> rows, String key) =>
      rows.fold<int>(0, (total, r) => total + _num(r, key));

  String _formatTime(DateTime t) {
    final hh = t.hour.toString().padLeft(2, '0');
    final mm = t.minute.toString().padLeft(2, '0');
    return '${t.day}/${t.month}/${t.year} $hh:$mm';
  }

  @override
  Widget build(BuildContext context) {
    return StreamBuilder<QuerySnapshot<Map<String, dynamic>>>(
      stream: _query().snapshots(),
      builder: (context, snapshot) {
        if (snapshot.connectionState == ConnectionState.waiting) {
          return const Center(child: CircularProgressIndicator());
        }
        if (snapshot.hasError) {
          return Center(
            child: Padding(
              padding: const EdgeInsets.all(24),
              child: Text(
                'Could not load statistics: ${snapshot.error}',
                textAlign: TextAlign.center,
              ),
            ),
          );
        }

        final docs = snapshot.data?.docs ?? [];
        if (docs.isEmpty) {
          return const Center(
            child: Padding(
              padding: EdgeInsets.all(24),
              child: Text(
                'No statistics yet.\nFigures are refreshed every 15 minutes '
                'and whenever a health report changes.',
                textAlign: TextAlign.center,
                style: TextStyle(color: Colors.grey),
              ),
            ),
          );
        }

        final rows = docs.map((d) => d.data()).toList()
          ..sort((a, b) => ((a['district'] ?? '') as String)
              .compareTo((b['district'] ?? '') as String));

        // Latest refresh time across all documents
        DateTime? updated;
        for (final r in rows) {
          final t = (r['updatedAt'] as Timestamp?)?.toDate();
          if (t != null && (updated == null || t.isAfter(updated))) {
            updated = t;
          }
        }

        final registered = _sum(rows, 'animalsRegistered');
        final vaccinated = _sum(rows, 'animalsVaccinated');
        final coverage =
            registered == 0 ? 0 : (100 * vaccinated / registered).round();
        final safe = rows.where((r) => r['status'] == 'Safe').length;
        final watch = rows.where((r) => r['status'] == 'Watch').length;
        final affected = rows.where((r) => r['status'] == 'Affected').length;

        // Disease totals across everything in view
        final diseaseTotals = <String, int>{};
        for (final r in rows) {
          final m = (r['diseases'] as Map?) ?? {};
          m.forEach((k, v) {
            diseaseTotals[k as String] =
                (diseaseTotals[k] ?? 0) + (v as num).toInt();
          });
        }
        final diseaseList = diseaseTotals.entries.toList()
          ..sort((a, b) => b.value.compareTo(a.value));

        final shown = _filter == 'All'
            ? rows
            : rows.where((r) => r['status'] == _filter).toList();

        return ListView(
          padding: const EdgeInsets.all(16),
          children: [
            Text(
              _title,
              style: const TextStyle(
                fontSize: 20,
                fontWeight: FontWeight.bold,
                color: _primary,
              ),
            ),
            if (updated != null)
              Padding(
                padding: const EdgeInsets.only(top: 2),
                child: Text(
                  'Last updated ${_formatTime(updated)}',
                  style: TextStyle(color: Colors.grey[500], fontSize: 12),
                ),
              ),
            const SizedBox(height: 16),

            // Headline figures
            Row(
              children: [
                Expanded(
                  child: _FigureCard(
                    icon: Icons.pets,
                    label: 'Animals registered',
                    value: '$registered',
                    color: Colors.brown,
                  ),
                ),
                const SizedBox(width: 12),
                Expanded(
                  child: _FigureCard(
                    icon: Icons.vaccines,
                    label: 'Animals vaccinated',
                    value: '$vaccinated',
                    sub: '$coverage% coverage',
                    color: Colors.green,
                  ),
                ),
              ],
            ),
            const SizedBox(height: 12),
            Row(
              children: [
                Expanded(
                  child: _FigureCard(
                    icon: Icons.article_outlined,
                    label: 'Reports (30 days)',
                    value: '${_sum(rows, 'reports30d')}',
                    color: Colors.orange,
                  ),
                ),
                const SizedBox(width: 12),
                Expanded(
                  child: _FigureCard(
                    icon: Icons.warning_amber_rounded,
                    label: 'Active alerts',
                    value: '${_sum(rows, 'activeAlerts')}',
                    color: Colors.red,
                  ),
                ),
              ],
            ),
            const SizedBox(height: 20),

            // Safe / Watch / Affected
            const Text(
              'Area status',
              style: TextStyle(
                  fontSize: 16, fontWeight: FontWeight.bold, color: _primary),
            ),
            const SizedBox(height: 4),
            Text(
              'Affected: an active alert or an escalated report in the last '
              '30 days. Watch: reports received, none escalated. Safe: no '
              'reports in 30 days.',
              style: TextStyle(color: Colors.grey[600], fontSize: 12),
            ),
            const SizedBox(height: 10),
            Row(
              children: [
                _StatusCount(label: 'Safe', count: safe, color: Colors.green),
                const SizedBox(width: 8),
                _StatusCount(label: 'Watch', count: watch, color: Colors.orange),
                const SizedBox(width: 8),
                _StatusCount(
                    label: 'Affected', count: affected, color: Colors.red),
              ],
            ),
            const SizedBox(height: 20),

            // Diseases
            const Text(
              'Suspected diseases (last 30 days)',
              style: TextStyle(
                  fontSize: 16, fontWeight: FontWeight.bold, color: _primary),
            ),
            const SizedBox(height: 10),
            if (diseaseList.isEmpty)
              Text(
                'No disease has been named yet. Diseases appear here when '
                'officers verify or escalate reports.',
                style: TextStyle(color: Colors.grey[600], fontSize: 13),
              )
            else
              ...diseaseList.map((e) {
                final max = diseaseList.first.value;
                return Padding(
                  padding: const EdgeInsets.only(bottom: 8),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Row(
                        mainAxisAlignment: MainAxisAlignment.spaceBetween,
                        children: [
                          Expanded(
                            child: Text(e.key,
                                style: const TextStyle(fontSize: 13)),
                          ),
                          Text('${e.value}',
                              style: const TextStyle(
                                  fontWeight: FontWeight.bold, fontSize: 13)),
                        ],
                      ),
                      const SizedBox(height: 3),
                      ClipRRect(
                        borderRadius: BorderRadius.circular(4),
                        child: LinearProgressIndicator(
                          value: max == 0 ? 0 : e.value / max,
                          minHeight: 8,
                          backgroundColor: Colors.grey[200],
                          color: Colors.deepOrange,
                        ),
                      ),
                    ],
                  ),
                );
              }),
            const SizedBox(height: 20),

            // Areas
            if (widget.scope != StatsScope.district) ...[
              Text(
                widget.scope == StatsScope.national
                    ? 'By province and district'
                    : 'By district',
                style: const TextStyle(
                    fontSize: 16, fontWeight: FontWeight.bold, color: _primary),
              ),
              const SizedBox(height: 8),
              Wrap(
                spacing: 8,
                children: ['All', 'Affected', 'Watch', 'Safe']
                    .map((f) => ChoiceChip(
                          label: Text(f),
                          selected: _filter == f,
                          onSelected: (_) => setState(() => _filter = f),
                        ))
                    .toList(),
              ),
              const SizedBox(height: 12),
            ],

            if (shown.isEmpty)
              Padding(
                padding: const EdgeInsets.all(16),
                child: Text(
                  'No districts match this filter.',
                  textAlign: TextAlign.center,
                  style: TextStyle(color: Colors.grey[500]),
                ),
              )
            else if (widget.scope == StatsScope.national)
              ..._provinceGroups(shown)
            else
              ...shown.map((r) => _districtCard(r)),
          ],
        );
      },
    );
  }

  // National view: districts grouped under their province.
  List<Widget> _provinceGroups(List<Map<String, dynamic>> rows) {
    final byProvince = <String, List<Map<String, dynamic>>>{};
    for (final r in rows) {
      final p = ((r['province'] ?? '') as String).isEmpty
          ? 'Province not set'
          : r['province'] as String;
      byProvince.putIfAbsent(p, () => []).add(r);
    }
    final names = byProvince.keys.toList()..sort();

    return names.map((p) {
      final list = byProvince[p]!;
      final reg = _sum(list, 'animalsRegistered');
      final vac = _sum(list, 'animalsVaccinated');
      final cov = reg == 0 ? 0 : (100 * vac / reg).round();
      final aff = list.where((r) => r['status'] == 'Affected').length;

      return Card(
        margin: const EdgeInsets.only(bottom: 10),
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
        child: ExpansionTile(
          shape: const Border(),
          title: Text(p,
              style: const TextStyle(
                  fontWeight: FontWeight.bold, color: _primary)),
          subtitle: Text(
            '${list.length} district(s) • $reg animals • $cov% vaccinated'
            '${aff > 0 ? ' • $aff affected' : ''}',
            style: const TextStyle(fontSize: 12),
          ),
          childrenPadding: const EdgeInsets.fromLTRB(10, 0, 10, 10),
          children: list.map((r) => _districtCard(r)).toList(),
        ),
      );
    }).toList();
  }

  Widget _districtCard(Map<String, dynamic> r) {
    final status = (r['status'] ?? 'Safe') as String;
    final color = _statusColor(status);
    final registered = _num(r, 'animalsRegistered');
    final vaccinated = _num(r, 'animalsVaccinated');
    final coverage = _num(r, 'coveragePercent');
    final diseases = (r['diseases'] as Map?) ?? {};

    return Card(
      margin: const EdgeInsets.only(bottom: 10),
      elevation: 1,
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(12),
        side: BorderSide(color: color.withOpacity(0.5)),
      ),
      child: Padding(
        padding: const EdgeInsets.all(14),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              children: [
                Expanded(
                  child: Text(
                    (r['district'] ?? '') as String,
                    style: const TextStyle(
                        fontWeight: FontWeight.bold,
                        fontSize: 15,
                        color: _primary),
                  ),
                ),
                Container(
                  padding:
                      const EdgeInsets.symmetric(horizontal: 10, vertical: 3),
                  decoration: BoxDecoration(
                    color: color.withOpacity(0.1),
                    borderRadius: BorderRadius.circular(20),
                    border: Border.all(color: color),
                  ),
                  child: Text(
                    status,
                    style: TextStyle(
                        color: color,
                        fontSize: 12,
                        fontWeight: FontWeight.bold),
                  ),
                ),
              ],
            ),
            const SizedBox(height: 10),
            Text(
              '$registered animals registered • ${_num(r, 'farmers')} farmer(s)',
              style: TextStyle(color: Colors.grey[700], fontSize: 13),
            ),
            const SizedBox(height: 8),
            Row(
              mainAxisAlignment: MainAxisAlignment.spaceBetween,
              children: [
                Text('Vaccinated: $vaccinated',
                    style: const TextStyle(fontSize: 13)),
                Text('$coverage%',
                    style: const TextStyle(
                        fontSize: 13, fontWeight: FontWeight.bold)),
              ],
            ),
            const SizedBox(height: 4),
            ClipRRect(
              borderRadius: BorderRadius.circular(4),
              child: LinearProgressIndicator(
                value: coverage / 100,
                minHeight: 8,
                backgroundColor: Colors.grey[200],
                color: Colors.green,
              ),
            ),
            const SizedBox(height: 10),
            Text(
              'Reports (30 days): ${_num(r, 'reports30d')}  '
              '(${_num(r, 'pending')} pending, ${_num(r, 'verified')} verified, '
              '${_num(r, 'escalated')} escalated)',
              style: TextStyle(color: Colors.grey[700], fontSize: 12),
            ),
            if (_num(r, 'activeAlerts') > 0)
              Padding(
                padding: const EdgeInsets.only(top: 4),
                child: Text(
                  'Active outbreak alerts: ${_num(r, 'activeAlerts')}',
                  style: const TextStyle(
                      color: Colors.red,
                      fontSize: 12,
                      fontWeight: FontWeight.w600),
                ),
              ),
            if (diseases.isNotEmpty) ...[
              const SizedBox(height: 8),
              Wrap(
                spacing: 6,
                runSpacing: 4,
                children: diseases.entries
                    .map((e) => Chip(
                          label: Text('${e.key}: ${e.value}',
                              style: const TextStyle(fontSize: 11)),
                          visualDensity: VisualDensity.compact,
                          backgroundColor: Colors.deepOrange.withOpacity(0.08),
                          side: BorderSide(
                              color: Colors.deepOrange.withOpacity(0.4)),
                        ))
                    .toList(),
              ),
            ],
          ],
        ),
      ),
    );
  }
}

// ── Small widgets ────────────────────────────────────────────────────────────
class _FigureCard extends StatelessWidget {
  final IconData icon;
  final String label;
  final String value;
  final String? sub;
  final Color color;

  const _FigureCard({
    required this.icon,
    required this.label,
    required this.value,
    this.sub,
    required this.color,
  });

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.all(14),
      decoration: BoxDecoration(
        color: color.withOpacity(0.1),
        borderRadius: BorderRadius.circular(12),
        border: Border.all(color: color.withOpacity(0.3)),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Icon(icon, color: color, size: 22),
          const SizedBox(height: 6),
          Text(value,
              style: TextStyle(
                  color: color, fontSize: 24, fontWeight: FontWeight.bold)),
          Text(label, style: TextStyle(color: color, fontSize: 12)),
          if (sub != null)
            Text(sub!, style: TextStyle(color: color, fontSize: 11)),
        ],
      ),
    );
  }
}

class _StatusCount extends StatelessWidget {
  final String label;
  final int count;
  final Color color;

  const _StatusCount({
    required this.label,
    required this.count,
    required this.color,
  });

  @override
  Widget build(BuildContext context) {
    return Expanded(
      child: Container(
        padding: const EdgeInsets.symmetric(vertical: 10),
        decoration: BoxDecoration(
          color: color.withOpacity(0.1),
          borderRadius: BorderRadius.circular(10),
          border: Border.all(color: color.withOpacity(0.4)),
        ),
        child: Column(
          children: [
            Text('$count',
                style: TextStyle(
                    color: color, fontSize: 20, fontWeight: FontWeight.bold)),
            Text(label, style: TextStyle(color: color, fontSize: 12)),
          ],
        ),
      ),
    );
  }
}
