import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:firebase_auth/firebase_auth.dart';
import 'package:firebase_storage/firebase_storage.dart';
import 'package:flutter/material.dart';
import 'package:image_picker/image_picker.dart';

import '../../models/disease_data.dart';
import '../reports/submit_report_screen.dart';

const Color _blue = Color(0xFF1F4E79);

String _slug(String name) =>
    name.toLowerCase().replaceAll(RegExp(r'[^a-z0-9]+'), '_').replaceAll(RegExp(r'^_|_$'), '');

Widget _netImage(String url, {double? size, BoxFit fit = BoxFit.cover}) {
  return Image.network(
    url,
    width: size,
    height: size,
    fit: fit,
    webHtmlElementStrategy: WebHtmlElementStrategy.prefer,
    loadingBuilder: (c, child, p) => p == null
        ? child
        : SizedBox(
            width: size,
            height: size,
            child: const Center(
              child: SizedBox(
                  width: 18, height: 18, child: CircularProgressIndicator(strokeWidth: 2)),
            ),
          ),
    errorBuilder: (c, e, st) => Container(
      width: size,
      height: size,
      color: Colors.grey[200],
      child: const Icon(Icons.broken_image_outlined, color: Colors.grey),
    ),
  );
}

Color _severityColor(String s) {
  switch (s) {
    case 'High':
      return Colors.red;
    case 'Medium':
      return Colors.orange;
    default:
      return Colors.green;
  }
}

/// Disease Guide: a symptom checker and a searchable disease library.
class DiseaseGuideScreen extends StatelessWidget {
  const DiseaseGuideScreen({super.key});

  @override
  Widget build(BuildContext context) {
    return DefaultTabController(
      length: 2,
      child: Scaffold(
        appBar: AppBar(
          backgroundColor: _blue,
          foregroundColor: Colors.white,
          title: const Text('Disease Guide'),
          bottom: const TabBar(
            indicatorColor: Colors.white,
            labelColor: Colors.white,
            unselectedLabelColor: Colors.white70,
            tabs: [
              Tab(icon: Icon(Icons.fact_check_outlined), text: 'Symptom Checker'),
              Tab(icon: Icon(Icons.menu_book_outlined), text: 'Disease Library'),
            ],
          ),
        ),
        body: const TabBarView(
          children: [_SymptomChecker(), _DiseaseLibrary()],
        ),
      ),
    );
  }
}

// ── Shared pieces ───────────────────────────────────────────────────────────

class _Pill extends StatelessWidget {
  final String text;
  final Color color;
  const _Pill(this.text, this.color);

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
      decoration: BoxDecoration(
        color: color.withOpacity(0.15),
        borderRadius: BorderRadius.circular(20),
      ),
      child: Text(
        text,
        style: TextStyle(color: color, fontWeight: FontWeight.bold, fontSize: 12),
      ),
    );
  }
}

void _showDetails(BuildContext context, Disease d, {List<String> selected = const []}) {
  showModalBottomSheet(
    context: context,
    isScrollControlled: true,
    shape: const RoundedRectangleBorder(
      borderRadius: BorderRadius.vertical(top: Radius.circular(20)),
    ),
    builder: (ctx) => DraggableScrollableSheet(
      expand: false,
      initialChildSize: 0.75,
      maxChildSize: 0.95,
      builder: (ctx, scroll) => ListView(
        controller: scroll,
        padding: const EdgeInsets.all(20),
        children: [
          Text(d.name,
              style: const TextStyle(
                  fontSize: 20, fontWeight: FontWeight.bold, color: _blue)),
          const SizedBox(height: 8),
          Wrap(spacing: 8, runSpacing: 6, children: [
            _Pill('${d.severity} severity', _severityColor(d.severity)),
            _Pill(d.species.join(', '), Colors.blueGrey),
            if (d.reportImmediately) _Pill('Report immediately', Colors.red),
          ]),
          const SizedBox(height: 12),
          _DiseasePhotos(disease: d),
          const SizedBox(height: 4),
          Text(d.summary, style: const TextStyle(fontSize: 14, height: 1.4)),
          const SizedBox(height: 16),
          const Text('Common signs',
              style: TextStyle(fontWeight: FontWeight.bold, color: _blue)),
          const SizedBox(height: 6),
          ...d.symptoms.map((s) => Padding(
                padding: const EdgeInsets.symmetric(vertical: 2),
                child: Row(children: [
                  Icon(
                    selected.contains(s)
                        ? Icons.check_circle
                        : Icons.circle_outlined,
                    size: 16,
                    color: selected.contains(s) ? Colors.green : Colors.grey,
                  ),
                  const SizedBox(width: 8),
                  Expanded(child: Text(s)),
                ]),
              )),
          const SizedBox(height: 16),
          const Text('What to do',
              style: TextStyle(fontWeight: FontWeight.bold, color: _blue)),
          const SizedBox(height: 6),
          Text(d.advice, style: const TextStyle(height: 1.4)),
          const SizedBox(height: 20),
          SizedBox(
            height: 48,
            child: ElevatedButton.icon(
              onPressed: () {
                Navigator.pop(ctx);
                Navigator.push(context,
                    MaterialPageRoute(builder: (_) => const SubmitReportScreen()));
              },
              icon: const Icon(Icons.report_outlined),
              label: const Text('Report a sick animal'),
              style: ElevatedButton.styleFrom(
                backgroundColor: _blue,
                foregroundColor: Colors.white,
              ),
            ),
          ),
          const SizedBox(height: 12),
          const _Disclaimer(),
        ],
      ),
    ),
  );
}

/// Photos for one disease. Everyone can view; the National Administrator can
/// add and remove photos.
class _DiseasePhotos extends StatefulWidget {
  final Disease disease;
  const _DiseasePhotos({required this.disease});

  @override
  State<_DiseasePhotos> createState() => _DiseasePhotosState();
}

class _DiseasePhotosState extends State<_DiseasePhotos> {
  bool _isAdmin = false;
  bool _busy = false;

  DocumentReference<Map<String, dynamic>> get _doc => FirebaseFirestore.instance
      .collection('disease_photos')
      .doc(_slug(widget.disease.name));

  @override
  void initState() {
    super.initState();
    _checkAdmin();
  }

  Future<void> _checkAdmin() async {
    try {
      final uid = FirebaseAuth.instance.currentUser?.uid;
      if (uid == null) return;
      final u = await FirebaseFirestore.instance.collection('users').doc(uid).get();
      if (mounted) setState(() => _isAdmin = u.data()?['role'] == 'National Administrator');
    } catch (_) {}
  }

  Future<void> _add() async {
    try {
      final x = await ImagePicker()
          .pickImage(source: ImageSource.gallery, imageQuality: 75, maxWidth: 1280);
      if (x == null) return;
      setState(() => _busy = true);
      final bytes = await x.readAsBytes();
      final ref = FirebaseStorage.instance.ref(
          'disease_images/${_slug(widget.disease.name)}/${DateTime.now().millisecondsSinceEpoch}.jpg');
      await ref.putData(bytes, SettableMetadata(contentType: x.mimeType ?? 'image/jpeg'));
      final url = await ref.getDownloadURL();
      await _doc.set({
        'name': widget.disease.name,
        'urls': FieldValue.arrayUnion([url]),
        'updatedAt': FieldValue.serverTimestamp(),
      }, SetOptions(merge: true));
    } catch (e) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text('Could not add photo: $e'), backgroundColor: Colors.red),
        );
      }
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  Future<void> _remove(String url) async {
    try {
      await _doc.update({'urls': FieldValue.arrayRemove([url])});
      try {
        await FirebaseStorage.instance.refFromURL(url).delete();
      } catch (_) {}
    } catch (e) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text('Could not remove photo: $e'), backgroundColor: Colors.red),
        );
      }
    }
  }

  void _view(String url) {
    showDialog(
      context: context,
      builder: (ctx) => Dialog(
        backgroundColor: Colors.black,
        insetPadding: const EdgeInsets.all(12),
        child: Stack(children: [
          InteractiveViewer(child: Center(child: _netImage(url, fit: BoxFit.contain))),
          Positioned(
            top: 4,
            right: 4,
            child: IconButton(
              icon: const Icon(Icons.close, color: Colors.white),
              onPressed: () => Navigator.pop(ctx),
            ),
          ),
        ]),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    return StreamBuilder<DocumentSnapshot<Map<String, dynamic>>>(
      stream: _doc.snapshots(),
      builder: (context, snap) {
        final urls = List<String>.from(snap.data?.data()?['urls'] ?? const []);
        if (urls.isEmpty && !_isAdmin) return const SizedBox.shrink();
        return Padding(
          padding: const EdgeInsets.only(bottom: 12),
          child: SizedBox(
            height: 110,
            child: ListView(
              scrollDirection: Axis.horizontal,
              children: [
                for (final url in urls)
                  Padding(
                    padding: const EdgeInsets.only(right: 8),
                    child: Stack(children: [
                      InkWell(
                        onTap: () => _view(url),
                        child: ClipRRect(
                          borderRadius: BorderRadius.circular(10),
                          child: _netImage(url, size: 110),
                        ),
                      ),
                      if (_isAdmin)
                        Positioned(
                          top: 3,
                          right: 3,
                          child: InkWell(
                            onTap: () => _remove(url),
                            child: const CircleAvatar(
                              radius: 11,
                              backgroundColor: Colors.black87,
                              child: Icon(Icons.close, size: 14, color: Colors.white),
                            ),
                          ),
                        ),
                    ]),
                  ),
                if (_isAdmin)
                  InkWell(
                    onTap: _busy ? null : _add,
                    child: Container(
                      width: 110,
                      height: 110,
                      decoration: BoxDecoration(
                        border: Border.all(color: Colors.grey),
                        borderRadius: BorderRadius.circular(10),
                      ),
                      child: _busy
                          ? const Center(child: CircularProgressIndicator(strokeWidth: 2))
                          : const Column(
                              mainAxisAlignment: MainAxisAlignment.center,
                              children: [
                                Icon(Icons.add_a_photo_outlined, color: _blue),
                                SizedBox(height: 4),
                                Text('Add photo', style: TextStyle(fontSize: 12)),
                              ],
                            ),
                    ),
                  ),
              ],
            ),
          ),
        );
      },
    );
  }
}

class _Disclaimer extends StatelessWidget {
  const _Disclaimer();

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.all(12),
      decoration: BoxDecoration(
        color: Colors.amber[50],
        border: Border.all(color: Colors.amber),
        borderRadius: BorderRadius.circular(8),
      ),
      child: const Text(
        'This guide helps you recognise possible diseases and decide when to '
        'report. It is not a diagnosis. Always contact your camp or '
        'veterinary officer.',
        style: TextStyle(fontSize: 12),
      ),
    );
  }
}

// ── Symptom checker ─────────────────────────────────────────────────────────

class _SymptomChecker extends StatefulWidget {
  const _SymptomChecker();

  @override
  State<_SymptomChecker> createState() => _SymptomCheckerState();
}

class _Match {
  final Disease disease;
  final int percent;
  _Match(this.disease, this.percent);
}

class _SymptomCheckerState extends State<_SymptomChecker> {
  String _species = 'Cattle';
  final Set<String> _selected = {};
  List<_Match>? _results;

  List<String> get _availableSymptoms {
    final s = <String>{};
    for (final d in kDiseases) {
      if (d.species.contains(_species)) s.addAll(d.symptoms);
    }
    final list = s.toList()..sort();
    return list;
  }

  void _analyse() {
    if (_selected.length < 2) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(
          content: Text('Please select at least 2 symptoms'),
          backgroundColor: Colors.orange,
        ),
      );
      return;
    }
    final matches = <_Match>[];
    for (final d in kDiseases) {
      if (!d.species.contains(_species)) continue;
      final hit = d.symptoms.where(_selected.contains).length;
      if (hit == 0) continue;
      // How many of the farmer's symptoms fit (60%) and how much of the
      // disease's typical picture is present (40%).
      final score = 0.6 * (hit / _selected.length) + 0.4 * (hit / d.symptoms.length);
      matches.add(_Match(d, (score * 100).round().clamp(1, 99)));
    }
    matches.sort((a, b) => b.percent.compareTo(a.percent));
    setState(() => _results = matches.take(5).toList());
  }

  @override
  Widget build(BuildContext context) {
    final symptoms = _availableSymptoms;
    return ListView(
      padding: const EdgeInsets.all(16),
      children: [
        const Text('Animal',
            style: TextStyle(fontWeight: FontWeight.bold, color: _blue)),
        const SizedBox(height: 8),
        DropdownButtonFormField<String>(
          value: _species,
          decoration: const InputDecoration(
            prefixIcon: Icon(Icons.pets),
            border: OutlineInputBorder(),
          ),
          items: kDiseaseSpecies
              .map((s) => DropdownMenuItem(value: s, child: Text(s)))
              .toList(),
          onChanged: (v) => setState(() {
            _species = v ?? 'Cattle';
            _selected.clear();
            _results = null;
          }),
        ),
        const SizedBox(height: 16),
        Row(
          mainAxisAlignment: MainAxisAlignment.spaceBetween,
          children: [
            const Text('Symptoms you can see',
                style: TextStyle(fontWeight: FontWeight.bold, color: _blue)),
            Text('${_selected.length} selected',
                style: const TextStyle(
                    color: Colors.green, fontWeight: FontWeight.bold)),
          ],
        ),
        const Text('Select at least 2.',
            style: TextStyle(fontSize: 12, color: Colors.black54)),
        const SizedBox(height: 8),
        Wrap(
          spacing: 8,
          runSpacing: 4,
          children: symptoms
              .map((s) => FilterChip(
                    label: Text(s, style: const TextStyle(fontSize: 12)),
                    selected: _selected.contains(s),
                    selectedColor: _blue.withOpacity(0.2),
                    checkmarkColor: _blue,
                    onSelected: (on) => setState(() {
                      on ? _selected.add(s) : _selected.remove(s);
                      _results = null;
                    }),
                  ))
              .toList(),
        ),
        const SizedBox(height: 16),
        SizedBox(
          height: 50,
          child: ElevatedButton.icon(
            onPressed: _analyse,
            icon: const Icon(Icons.search),
            label: const Text('Analyse symptoms'),
            style: ElevatedButton.styleFrom(
              backgroundColor: _blue,
              foregroundColor: Colors.white,
              shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(8)),
            ),
          ),
        ),
        if (_results != null) ...[
          const SizedBox(height: 20),
          Text(
            _results!.isEmpty
                ? 'No matching disease found. Please report to your camp officer.'
                : 'Possible diseases (${_results!.length})',
            style: const TextStyle(
                fontSize: 16, fontWeight: FontWeight.bold, color: _blue),
          ),
          const SizedBox(height: 8),
          ..._results!.map((m) => Card(
                margin: const EdgeInsets.only(bottom: 10),
                shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
                child: InkWell(
                  borderRadius: BorderRadius.circular(12),
                  onTap: () => _showDetails(context, m.disease,
                      selected: _selected.toList()),
                  child: Padding(
                    padding: const EdgeInsets.all(14),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Row(children: [
                          Expanded(
                            child: Text(m.disease.name,
                                style: const TextStyle(
                                    fontWeight: FontWeight.bold, fontSize: 15)),
                          ),
                          _Pill('${m.percent}% match', _blue),
                        ]),
                        const SizedBox(height: 8),
                        Text(m.disease.summary,
                            maxLines: 2,
                            overflow: TextOverflow.ellipsis,
                            style: const TextStyle(fontSize: 13)),
                        const SizedBox(height: 8),
                        Row(children: [
                          _Pill('${m.disease.severity} severity',
                              _severityColor(m.disease.severity)),
                          if (m.disease.reportImmediately) ...[
                            const SizedBox(width: 6),
                            const _Pill('Report immediately', Colors.red),
                          ],
                          const Spacer(),
                          const Text('Details',
                              style: TextStyle(
                                  color: _blue, fontWeight: FontWeight.bold)),
                          const Icon(Icons.chevron_right, color: _blue, size: 18),
                        ]),
                      ],
                    ),
                  ),
                ),
              )),
          const SizedBox(height: 8),
          const _Disclaimer(),
        ],
      ],
    );
  }
}

// ── Disease library ─────────────────────────────────────────────────────────

class _DiseaseLibrary extends StatefulWidget {
  const _DiseaseLibrary();

  @override
  State<_DiseaseLibrary> createState() => _DiseaseLibraryState();
}

class _DiseaseLibraryState extends State<_DiseaseLibrary> {
  String _query = '';
  String _species = 'All';

  @override
  Widget build(BuildContext context) {
    final q = _query.trim().toLowerCase();
    final list = kDiseases.where((d) {
      if (_species != 'All' && !d.species.contains(_species)) return false;
      if (q.isEmpty) return true;
      return d.name.toLowerCase().contains(q) ||
          d.summary.toLowerCase().contains(q) ||
          d.symptoms.any((s) => s.toLowerCase().contains(q)) ||
          d.species.any((s) => s.toLowerCase().contains(q));
    }).toList()
      ..sort((a, b) => a.name.compareTo(b.name));

    return StreamBuilder<QuerySnapshot<Map<String, dynamic>>>(
      stream: FirebaseFirestore.instance.collection('disease_photos').snapshots(),
      builder: (context, photoSnap) {
        final thumbs = <String, String>{};
        for (final doc in photoSnap.data?.docs ?? const []) {
          final urls = List<String>.from(doc.data()['urls'] ?? const []);
          if (urls.isNotEmpty) thumbs[doc.id] = urls.first;
        }
        return _buildLibrary(list, thumbs);
      },
    );
  }

  Widget _buildLibrary(List<Disease> list, Map<String, String> thumbs) {
    return Column(
      children: [
        Padding(
          padding: const EdgeInsets.fromLTRB(16, 16, 16, 8),
          child: TextField(
            decoration: const InputDecoration(
              hintText: 'Search diseases, symptoms, animals...',
              prefixIcon: Icon(Icons.search),
              border: OutlineInputBorder(),
              isDense: true,
            ),
            onChanged: (v) => setState(() => _query = v),
          ),
        ),
        SizedBox(
          height: 44,
          child: ListView(
            scrollDirection: Axis.horizontal,
            padding: const EdgeInsets.symmetric(horizontal: 12),
            children: ['All', ...kDiseaseSpecies]
                .map((s) => Padding(
                      padding: const EdgeInsets.symmetric(horizontal: 4),
                      child: ChoiceChip(
                        label: Text(s),
                        selected: _species == s,
                        selectedColor: _blue,
                        labelStyle: TextStyle(
                            color: _species == s ? Colors.white : Colors.black87),
                        onSelected: (_) => setState(() => _species = s),
                      ),
                    ))
                .toList(),
          ),
        ),
        Expanded(
          child: list.isEmpty
              ? const Center(child: Text('No diseases found'))
              : ListView.builder(
                  padding: const EdgeInsets.all(16),
                  itemCount: list.length,
                  itemBuilder: (context, i) {
                    final d = list[i];
                    return Card(
                      margin: const EdgeInsets.only(bottom: 10),
                      shape: RoundedRectangleBorder(
                          borderRadius: BorderRadius.circular(12)),
                      child: InkWell(
                        borderRadius: BorderRadius.circular(12),
                        onTap: () => _showDetails(context, d),
                        child: Padding(
                          padding: const EdgeInsets.all(14),
                          child: Row(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              if (thumbs[_slug(d.name)] != null) ...[
                                ClipRRect(
                                  borderRadius: BorderRadius.circular(10),
                                  child: _netImage(thumbs[_slug(d.name)]!, size: 76),
                                ),
                                const SizedBox(width: 12),
                              ],
                              Expanded(
                                child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Text(d.name,
                                  style: const TextStyle(
                                      fontWeight: FontWeight.bold, fontSize: 15)),
                              const SizedBox(height: 6),
                              Text(d.summary,
                                  maxLines: 2,
                                  overflow: TextOverflow.ellipsis,
                                  style: const TextStyle(fontSize: 13)),
                              const SizedBox(height: 8),
                              Row(children: [
                                const Icon(Icons.pets, size: 14, color: Colors.grey),
                                const SizedBox(width: 4),
                                Expanded(
                                  child: Text(d.species.join(', '),
                                      style: const TextStyle(
                                          fontSize: 12, color: Colors.black54)),
                                ),
                                _Pill(d.severity, _severityColor(d.severity)),
                              ]),
                            ],
                          ),
                              ),
                            ],
                          ),
                        ),
                      ),
                    );
                  },
                ),
        ),
      ],
    );
  }
}