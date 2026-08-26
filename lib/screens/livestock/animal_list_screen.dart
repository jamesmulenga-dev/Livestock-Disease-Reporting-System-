import 'package:flutter/material.dart';
import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:firebase_auth/firebase_auth.dart';
import 'package:livestock_disease_reporting/screens/livestock/animal_health_history_screen.dart';

class AnimalListScreen extends StatefulWidget {
  const AnimalListScreen({super.key});

  @override
  State<AnimalListScreen> createState() => _AnimalListScreenState();
}

class _AnimalListScreenState extends State<AnimalListScreen> {
  final FirebaseFirestore _db = FirebaseFirestore.instance;

  Color _getSpeciesColor(String species) {
    switch (species.toLowerCase()) {
      case 'cattle':
        return Colors.brown;
      case 'pig':
        return Colors.pink;
      case 'goat':
        return Colors.orange;
      case 'sheep':
        return Colors.grey;
      case 'poultry':
        return Colors.amber;
      default:
        return const Color(0xFF1F4E79);
    }
  }

  IconData _getSpeciesIcon(String species) {
    switch (species.toLowerCase()) {
      case 'cattle':
      case 'pig':
        return Icons.pets;
      case 'poultry':
        return Icons.egg_outlined;
      default:
        return Icons.pets;
    }
  }

  @override
  Widget build(BuildContext context) {
    final uid = FirebaseAuth.instance.currentUser?.uid;

    // NOTE: no Scaffold/AppBar/BottomNavigationBar here — this widget is
    // embedded as a tab inside FarmerDashboard, which owns all of that chrome.
    return StreamBuilder<QuerySnapshot>(
      stream: _db
          .collection('animals')
          .where('ownerId', isEqualTo: uid)
          .orderBy('createdAt', descending: true)
          .snapshots(),
      builder: (context, snapshot) {
        if (snapshot.connectionState == ConnectionState.waiting) {
          return const Center(child: CircularProgressIndicator());
        }

        if (snapshot.hasError) {
          return Center(
            child: Padding(
              padding: const EdgeInsets.all(24),
              child: Text(
                'Error loading animals:\n${snapshot.error}',
                textAlign: TextAlign.center,
              ),
            ),
          );
        }

        if (!snapshot.hasData || snapshot.data!.docs.isEmpty) {
          return Center(
            child: Column(
              mainAxisAlignment: MainAxisAlignment.center,
              children: [
                Icon(Icons.pets, size: 80, color: Colors.grey[300]),
                const SizedBox(height: 16),
                Text(
                  'No animals registered yet',
                  style: TextStyle(color: Colors.grey[500], fontSize: 16),
                ),
                const SizedBox(height: 8),
                Text(
                  'Tap + to register your first animal',
                  style: TextStyle(color: Colors.grey[400], fontSize: 13),
                ),
              ],
            ),
          );
        }

        final animals = snapshot.data!.docs;

        return ListView.builder(
          padding: const EdgeInsets.all(16),
          itemCount: animals.length,
          itemBuilder: (context, index) {
            final data = animals[index].data() as Map<String, dynamic>;
            final species = data['species'] ?? 'Unknown';
            final tagNo = data['tagNumber'] ?? 'N/A';
            final breed = data['breed'] ?? 'Unknown';
            final sex = data['sex'] ?? 'Unknown';

            return Card(
              margin: const EdgeInsets.only(bottom: 12),
              shape: RoundedRectangleBorder(
                borderRadius: BorderRadius.circular(12),
              ),
              elevation: 2,
              child: ListTile(
                contentPadding: const EdgeInsets.symmetric(
                  horizontal: 16,
                  vertical: 8,
                ),
                leading: CircleAvatar(
                  backgroundColor: _getSpeciesColor(species),
                  child: Icon(
                    _getSpeciesIcon(species),
                    color: Colors.white,
                    size: 20,
                  ),
                ),
                title: Text(
                  '$species — Tag: $tagNo',
                  style: const TextStyle(
                    fontWeight: FontWeight.bold,
                    fontSize: 15,
                  ),
                ),
                subtitle: Text(
                  'Breed: $breed  •  Sex: $sex',
                  style: TextStyle(color: Colors.grey[600], fontSize: 13),
                ),
                trailing: const Icon(
                  Icons.chevron_right,
                  color: Color(0xFF1F4E79),
                ),
                onTap: () {
                  Navigator.push(
                    context,
                    MaterialPageRoute(
                      builder: (context) => AnimalHealthHistoryScreen(
                        animalId: animals[index].id,
                        animalData: data,
                      ),
                    ),
                  );
                },
              ),
            );
          },
        );
      },
    );
  }
}