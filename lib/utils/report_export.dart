import 'dart:typed_data';

import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:flutter/material.dart';
import 'package:pdf/pdf.dart';
import 'package:pdf/widgets.dart' as pw;
import 'package:printing/printing.dart';
import 'csv_export.dart';

const Color _blue = Color(0xFF1F4E79);

class _Period {
  final String label;
  final DateTime? start;
  final DateTime? end;
  const _Period(this.label, this.start, this.end);
}

/// Opens the export dialog (period + format) and then exports.
///
/// [scopeLabel]  e.g. "National", "Kabwe district", "Central province".
/// [districts]   null = no restriction (national). Otherwise only reports
///               whose district is in this list are exported.
Future<void> showExportDialog(
  BuildContext context, {
  required String scopeLabel,
  List<String>? districts,
}) async {
  String preset = 'Last 30 days';
  String format = 'CSV';
  DateTimeRange? custom;

  final choice = await showDialog<Map<String, dynamic>>(
    context: context,
    builder: (ctx) => StatefulBuilder(
      builder: (ctx, setS) => AlertDialog(
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(16)),
        title: const Text('Export surveillance report'),
        content: SingleChildScrollView(
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text('Scope: $scopeLabel',
                  style: const TextStyle(fontWeight: FontWeight.w600)),
              const SizedBox(height: 16),
              const Text('Period'),
              const SizedBox(height: 6),
              DropdownButtonFormField<String>(
                value: preset,
                isExpanded: true,
                decoration: const InputDecoration(border: OutlineInputBorder()),
                items: const [
                  'Last 7 days',
                  'Last 30 days',
                  'Last 90 days',
                  'This year',
                  'All time',
                  'Custom range',
                ].map((p) => DropdownMenuItem(value: p, child: Text(p))).toList(),
                onChanged: (v) async {
                  if (v == null) return;
                  if (v == 'Custom range') {
                    final now = DateTime.now();
                    final r = await showDateRangePicker(
                      context: ctx,
                      firstDate: DateTime(2024),
                      lastDate: now,
                      initialDateRange: custom ??
                          DateTimeRange(
                              start: now.subtract(const Duration(days: 30)),
                              end: now),
                    );
                    if (r == null) return;
                    custom = r;
                  }
                  setS(() => preset = v);
                },
              ),
              if (preset == 'Custom range' && custom != null)
                Padding(
                  padding: const EdgeInsets.only(top: 6),
                  child: Text(
                    '${_d(custom!.start)} to ${_d(custom!.end)}',
                    style: const TextStyle(fontSize: 12, color: Colors.black54),
                  ),
                ),
              const SizedBox(height: 16),
              const Text('Format'),
              const SizedBox(height: 6),
              SegmentedButton<String>(
                segments: const [
                  ButtonSegment(value: 'CSV', label: Text('CSV'), icon: Icon(Icons.table_chart)),
                  ButtonSegment(value: 'PDF', label: Text('PDF'), icon: Icon(Icons.picture_as_pdf)),
                ],
                selected: {format},
                onSelectionChanged: (s) => setS(() => format = s.first),
              ),
            ],
          ),
        ),
        actions: [
          TextButton(onPressed: () => Navigator.pop(ctx), child: const Text('Cancel')),
          ElevatedButton(
            onPressed: () => Navigator.pop(ctx, {'preset': preset, 'format': format, 'custom': custom}),
            style: ElevatedButton.styleFrom(backgroundColor: _blue, foregroundColor: Colors.white),
            child: const Text('Export'),
          ),
        ],
      ),
    ),
  );
  if (choice == null || !context.mounted) return;

  final period = _resolvePeriod(choice['preset'] as String, choice['custom'] as DateTimeRange?);
  await _runExport(
    context,
    scopeLabel: scopeLabel,
    districts: districts,
    period: period,
    asPdf: choice['format'] == 'PDF',
  );
}

_Period _resolvePeriod(String preset, DateTimeRange? custom) {
  final now = DateTime.now();
  final today = DateTime(now.year, now.month, now.day);
  switch (preset) {
    case 'Last 7 days':
      return _Period(preset, today.subtract(const Duration(days: 6)), now);
    case 'Last 30 days':
      return _Period(preset, today.subtract(const Duration(days: 29)), now);
    case 'Last 90 days':
      return _Period(preset, today.subtract(const Duration(days: 89)), now);
    case 'This year':
      return _Period(preset, DateTime(now.year, 1, 1), now);
    case 'Custom range':
      final r = custom!;
      return _Period('${_d(r.start)} to ${_d(r.end)}', r.start,
          DateTime(r.end.year, r.end.month, r.end.day, 23, 59, 59));
    default:
      return const _Period('All time', null, null);
  }
}

String _d(DateTime d) =>
    '${d.year}-${d.month.toString().padLeft(2, '0')}-${d.day.toString().padLeft(2, '0')}';

Future<void> _runExport(
  BuildContext context, {
  required String scopeLabel,
  required List<String>? districts,
  required _Period period,
  required bool asPdf,
}) async {
  final messenger = ScaffoldMessenger.of(context);
  messenger.showSnackBar(const SnackBar(content: Text('Preparing export...')));
  try {
    Query<Map<String, dynamic>> q =
        FirebaseFirestore.instance.collection('health_reports');
    if (period.start != null) {
      q = q.where('createdAt', isGreaterThanOrEqualTo: Timestamp.fromDate(period.start!));
    }
    if (period.end != null) {
      q = q.where('createdAt', isLessThanOrEqualTo: Timestamp.fromDate(period.end!));
    }
    q = q.orderBy('createdAt', descending: true);

    final snap = await q.get();
    final wanted = districts?.map((e) => e.toLowerCase()).toSet();
    final docs = snap.docs.where((d) {
      if (wanted == null) return true;
      final dist = ((d.data()['district'] ?? '') as String).toLowerCase();
      return wanted.contains(dist);
    }).toList();

    final stamp = _d(DateTime.now());
    String msg;
    if (asPdf) {
      final bytes = await _buildPdf(scopeLabel, period, docs);
      await Printing.sharePdf(bytes: bytes, filename: 'surveillance_report_$stamp.pdf');
      msg = 'PDF ready';
    } else {
      msg = await deliverCsv('health_reports_$stamp.csv', _buildCsv(docs));
    }
    messenger.hideCurrentSnackBar();
    messenger.showSnackBar(SnackBar(content: Text('$msg (${docs.length} reports)')));
  } catch (e) {
    messenger.hideCurrentSnackBar();
    messenger.showSnackBar(
      SnackBar(content: Text('Export failed: $e'), backgroundColor: Colors.red),
    );
  }
}

// ---------------------------------------------------------------- CSV

String _cell(dynamic v) {
  if (v == null) return '';
  String t;
  if (v is Timestamp) {
    t = v.toDate().toIso8601String();
  } else if (v is List) {
    t = v.join('; ');
  } else {
    t = v.toString();
  }
  if (t.contains(',') || t.contains('"') || t.contains('\n')) {
    t = '"${t.replaceAll('"', '""')}"';
  }
  return t;
}

String _buildCsv(List<QueryDocumentSnapshot<Map<String, dynamic>>> docs) {
  const columns = [
    'id', 'createdAt', 'district', 'ownerName', 'animalSpecies',
    'animalTagNumber', 'symptoms', 'description', 'affectedAnimals',
    'severity', 'status', 'source', 'latitude', 'longitude',
  ];
  final buf = StringBuffer()..writeln(columns.join(','));
  for (final doc in docs) {
    final data = doc.data();
    buf.writeln(columns.map((c) => _cell(c == 'id' ? doc.id : data[c])).join(','));
  }
  return buf.toString();
}

// ---------------------------------------------------------------- PDF

Map<String, int> _count(
  List<QueryDocumentSnapshot<Map<String, dynamic>>> docs,
  Iterable<String> Function(Map<String, dynamic>) keys,
) {
  final m = <String, int>{};
  for (final d in docs) {
    for (final k in keys(d.data())) {
      if (k.trim().isEmpty) continue;
      m[k] = (m[k] ?? 0) + 1;
    }
  }
  return m;
}

List<List<String>> _sorted(Map<String, int> m, {int? limit}) {
  final e = m.entries.toList()..sort((a, b) => b.value.compareTo(a.value));
  return e.take(limit ?? e.length).map((x) => [x.key, '${x.value}']).toList();
}

Future<Uint8List> _buildPdf(
  String scopeLabel,
  _Period period,
  List<QueryDocumentSnapshot<Map<String, dynamic>>> docs,
) async {
  final pdf = pw.Document();
  final blue = PdfColor.fromInt(0xFF1F4E79);

  final byStatus = _count(docs, (d) => [(d['status'] ?? 'Unknown').toString()]);
  final byDistrict = _count(docs, (d) => [(d['district'] ?? 'Unknown').toString()]);
  final bySpecies = _count(docs, (d) => [(d['animalSpecies'] ?? 'Unknown').toString()]);
  final bySymptom = _count(docs, (d) {
    final s = d['symptoms'];
    return s is List ? s.map((e) => e.toString()) : <String>[];
  });
  final affected = docs.fold<int>(
      0, (sum, d) => sum + ((d.data()['affectedAnimals'] as num?)?.toInt() ?? 0));

  pw.Widget h(String t) => pw.Padding(
        padding: const pw.EdgeInsets.only(top: 14, bottom: 6),
        child: pw.Text(t,
            style: pw.TextStyle(fontSize: 13, fontWeight: pw.FontWeight.bold, color: blue)),
      );

  pw.Widget table(List<String> headers, List<List<String>> rows) {
    if (rows.isEmpty) return pw.Text('No data for this period.');
    return pw.TableHelper.fromTextArray(
      headers: headers,
      data: rows,
      headerStyle: pw.TextStyle(
          fontWeight: pw.FontWeight.bold, color: PdfColors.white, fontSize: 9),
      headerDecoration: pw.BoxDecoration(color: blue),
      cellStyle: const pw.TextStyle(fontSize: 9),
      cellAlignment: pw.Alignment.centerLeft,
      border: pw.TableBorder.all(color: PdfColors.grey400, width: 0.5),
    );
  }

  String when(dynamic ts) =>
      ts is Timestamp ? _d(ts.toDate()) : '';

  pdf.addPage(
    pw.MultiPage(
      pageFormat: PdfPageFormat.a4,
      margin: const pw.EdgeInsets.all(32),
      footer: (ctx) => pw.Align(
        alignment: pw.Alignment.centerRight,
        child: pw.Text('Page ${ctx.pageNumber} of ${ctx.pagesCount}',
            style: const pw.TextStyle(fontSize: 8, color: PdfColors.grey700)),
      ),
      build: (ctx) => [
        pw.Text('Livestock Disease Surveillance Report',
            style: pw.TextStyle(fontSize: 20, fontWeight: pw.FontWeight.bold, color: blue)),
        pw.SizedBox(height: 4),
        pw.Text('Zambia Ministry of Fisheries and Livestock',
            style: const pw.TextStyle(fontSize: 10, color: PdfColors.grey700)),
        pw.SizedBox(height: 10),
        pw.Text('Scope: $scopeLabel'),
        pw.Text('Period: ${period.label}'),
        pw.Text('Generated: ${_d(DateTime.now())}'),
        h('Summary'),
        table(['Measure', 'Value'], [
          ['Total reports', '${docs.length}'],
          ['Animals affected (as reported)', '$affected'],
          ...byStatus.entries.map((e) => ['Status: ${e.key}', '${e.value}']),
        ]),
        h('Reports by district'),
        table(['District', 'Reports'], _sorted(byDistrict)),
        h('Reports by species'),
        table(['Species', 'Reports'], _sorted(bySpecies)),
        h('Most reported symptoms'),
        table(['Symptom', 'Mentions'], _sorted(bySymptom, limit: 15)),
        h('Latest reports (up to 40)'),
        table(
          ['Date', 'District', 'Species', 'Affected', 'Severity', 'Status'],
          docs.take(40).map((d) {
            final x = d.data();
            return [
              when(x['createdAt']),
              (x['district'] ?? '').toString(),
              (x['animalSpecies'] ?? '').toString(),
              (x['affectedAnimals'] ?? '').toString(),
              (x['severity'] ?? '').toString(),
              (x['status'] ?? '').toString(),
            ];
          }).toList(),
        ),
      ],
    ),
  );
  return pdf.save();
}