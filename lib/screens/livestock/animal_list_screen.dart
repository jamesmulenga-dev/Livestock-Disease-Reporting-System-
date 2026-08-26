import 'package:flutter/material.dart';
import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:firebase_auth/firebase_auth.dart';
import 'register_animal_screen.dart';
import '../../services/auth_service.dart';
import '../auth/login_screen.dart';
import '../reports/my_reports_screen.dart';
import '../alerts/alerts_screen.dart';
import '../../services/notification_service.dart';
import 'package:livestock_disease_reporting/screens/livestock/animal_health_history_screen.dart';

class AnimalListScreen extends StatefulWidget {
  const AnimalListScreen({super.key});

  @override
  State<AnimalListScreen> createState() => _AnimalListScreenState();
}

class _AnimalListScreenState extends State<AnimalListScreen> {
  final FirebaseFirestore _db = FirebaseFirestore.instance;
  final AuthService _authService = AuthService();
  String _userName = '';
  String _userRole = '';
  String _userDistrict = ''; // Added to prevent undefined variable errors

  @override
  void initState() {
    super.initState();
    _loadUserInfo();
    _setupNotifications(); // Call the async function without 'await'
  }

  // 1. Dedicated async method for setting up notifications safely
  Future<void> _setupNotifications() async {
    try {
      final notificationService = NotificationService();
      await notificationService.initialize(context);
      await notificationService.subscribeToDistrict(_userDistrict);
    } catch (e) {
      debugPrint('Error setting up notifications: $e');
    }
  }

  Future<void> _loadUserInfo() async {
    final uid = FirebaseAuth.instance.currentUser?.uid;
    if (uid != null) {
      final doc = await _db.collection('users').doc(uid).get();
      setState(() {
        _userName = doc['name'] ?? '';
        _userRole = doc['role'] ?? '';
        _userDistrict = doc.data()!.containsKey('district') ? doc['district'] : '';
      });

      // Optional: If district loads dynamically, re-subscribe here
      if (_userDistrict.isNotEmpty) {
        final notificationService = NotificationService();
        await notificationService.subscribeToDistrict(_userDistrict);
      }
    }
  }

  Future<void> _signOut() async {
    await _authService.signOut();
    Navigator.pushReplacement(
      context,
      MaterialPageRoute(builder: (_) => const LoginScreen()),
    );
  }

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

    return Scaffold(
      appBar: AppBar(
        backgroundColor: const Color(0xFF1F4E79),
        foregroundColor: Colors.white,
        title: const Text('My Livestock'),
        elevation: 0,
        actions: [
          IconButton(
            icon: const Icon(Icons.logout),
            onPressed: _signOut,
            tooltip: 'Sign Out',
          ),
        ],
      ),
      body: Column(
        children: [
          Container(
            width: double.infinity,
            padding: const EdgeInsets.fromLTRB(16, 12, 16, 20),
            decoration: const BoxDecoration(
              color: Color(0xFF1F4E79),
              borderRadius: BorderRadius.only(
                bottomLeft: Radius.circular(24),
                bottomRight: Radius.circular(24),
              ),
            ),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  'Welcome, $_userName',
                  style: const TextStyle(
                    color: Colors.white,
                    fontSize: 18,
                    fontWeight: FontWeight.bold,
                  ),
                ),
                const SizedBox(height: 4),
                Container(
                  padding: const EdgeInsets.symmetric(
                    horizontal: 10,
                    vertical: 4,
                  ),
                  decoration: BoxDecoration(
                    color: Colors.white24,
                    borderRadius: BorderRadius.circular(20),
                  ),
                  child: Text(
                    _userRole,
                    style: const TextStyle(
                      color: Colors.white,
                      fontSize: 12,
                    ),
                  ),
                ),
              ],
            ),
          ),
          Expanded(
            child: StreamBuilder<QuerySnapshot>(
              stream: _db
                  .collection('animals')
                  .where('ownerId', isEqualTo: uid)
                  .orderBy('createdAt', descending: true)
                  .snapshots(),
              builder: (context, snapshot) {
                if (snapshot.connectionState == ConnectionState.waiting) {
                  return const Center(child: CircularProgressIndicator());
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
                          style: TextStyle(
                              color: Colors.grey[500], fontSize: 16),
                        ),
                        const SizedBox(height: 8),
                        Text(
                          'Tap + to register your first animal',
                          style: TextStyle(
                              color: Colors.grey[400], fontSize: 13),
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
                    final data =
                        animals[index].data() as Map<String, dynamic>;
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
                          style: TextStyle(
                              color: Colors.grey[600], fontSize: 13),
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
            ),
          ),
        ],
      ),
      bottomNavigationBar: BottomNavigationBar(
        selectedItemColor: const Color(0xFF1F4E79),
        currentIndex: 0,
        items: const [
          BottomNavigationBarItem(
            icon: Icon(Icons.pets),
            label: 'My Animals',
          ),
          BottomNavigationBarItem(
            icon: Icon(Icons.article_outlined),
            label: 'My Reports',
          ),
          BottomNavigationBarItem(
            icon: Icon(Icons.warning_amber_rounded),
            label: 'Alerts',
          ),
        ],
        onTap: (index) {
          if (index == 1) {
            Navigator.push(
              context,
              MaterialPageRoute(builder: (_) => const MyReportsScreen()),
            );
          } else if (index == 2) {
            Navigator.push(
              context,
              MaterialPageRoute(builder: (_) => const AlertsScreen()),
            );
          }
        },
      ),
      floatingActionButton: FloatingActionButton.extended(
        onPressed: () => Navigator.push(
          context,
          MaterialPageRoute(builder: (_) => const RegisterAnimalScreen()),
        ),
        backgroundColor: const Color(0xFF1F4E79),
        foregroundColor: Colors.white,
        icon: const Icon(Icons.add),
        label: const Text('Register Animal'),
      ),
    );
  }
}