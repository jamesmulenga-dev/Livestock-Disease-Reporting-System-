import 'package:flutter/material.dart';
import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:firebase_auth/firebase_auth.dart';
import '../../services/notification_service.dart';
import 'farmer_dashboard.dart';
import 'camp_officer_dashboard.dart';
import 'district_officer_dashboard.dart';
import 'provincial_officer_dashboard.dart';
import 'national_admin_dashboard.dart';

class RoleRouter extends StatefulWidget {
  const RoleRouter({super.key});

  @override
  State<RoleRouter> createState() => _RoleRouterState();
}

class _RoleRouterState extends State<RoleRouter> {
  final FirebaseFirestore _db = FirebaseFirestore.instance;
  String _role = '';
  bool _isLoading = true;
  Map<String, dynamic> _userData = {};

  @override
  void initState() {
    super.initState();
    _loadUserRole();
  }

  Future<void> _loadUserRole() async {
    final uid = FirebaseAuth.instance.currentUser?.uid;
    if (uid == null) return;

    final doc = await _db.collection('users').doc(uid).get();

    if (doc.exists) {
      setState(() {
        _userData = doc.data() ?? {};
        _role = _userData['role'] ?? 'Farmer';
        _isLoading = false;
      });

      // Notification setup for every role: saves the FCM token (used by
      // vaccination reminders) and subscribes to the district topic (used
      // by outbreak alerts).
      await _setupNotifications();
    }
  }

  Future<void> _setupNotifications() async {
    if (!mounted) return;
    try {
      final notificationService = NotificationService();
      await notificationService.initialize(context);

      final district = (_userData['district'] as String?) ?? '';
      if (district.isNotEmpty) {
        await notificationService.subscribeToDistrict(district);
      }
    } catch (e) {
      debugPrint('Error setting up notifications: $e');
    }
  }

  @override
  Widget build(BuildContext context) {
    if (_isLoading) {
      return const Scaffold(
        backgroundColor: Color(0xFF1F4E79),
        body: Center(
          child: Column(
            mainAxisAlignment: MainAxisAlignment.center,
            children: [
              CircularProgressIndicator(color: Colors.white),
              SizedBox(height: 20),
              Text(
                'Loading your dashboard...',
                style: TextStyle(color: Colors.white, fontSize: 16),
              ),
            ],
          ),
        ),
      );
    }

    // Route to correct dashboard based on role
    switch (_role) {
      case 'Farmer':
        return FarmerDashboard(userData: _userData);
      case 'Camp Animal Health Officer':
        return CampOfficerDashboard(userData: _userData);
      case 'District Veterinary Officer':
        return DistrictOfficerDashboard(userData: _userData);
      case 'Provincial Officer':
        return ProvincialOfficerDashboard(userData: _userData);
      case 'National Administrator':
        return NationalAdminDashboard(userData: _userData);
      default:
        return FarmerDashboard(userData: _userData);
    }
  }
}