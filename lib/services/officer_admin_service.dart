import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:firebase_auth/firebase_auth.dart';
import 'package:firebase_core/firebase_core.dart';

/// Lets the National Administrator create officer accounts from inside the app.
///
/// A second Firebase app instance is used to create the login, so the
/// administrator stays signed in on the main instance. The profile document is
/// then written by the administrator (Firestore rules allow only a National
/// Administrator to create a profile for someone else).
class OfficerAdminService {
  static const _appName = 'officerCreator';

  Future<FirebaseApp> _secondaryApp() async {
    try {
      return Firebase.app(_appName);
    } catch (_) {
      return Firebase.initializeApp(
        name: _appName,
        options: Firebase.app().options,
      );
    }
  }

  /// Returns null on success, or an error message.
  Future<String?> createOfficer({
    required String name,
    required String email,
    required String password,
    required String role,
    required String phone,
    String? province,
    String? district,
  }) async {
    final adminUid = FirebaseAuth.instance.currentUser?.uid;
    if (adminUid == null) return 'You are not signed in.';

    final secondary = await _secondaryApp();
    final auth = FirebaseAuth.instanceFor(app: secondary);
    UserCredential? cred;
    try {
      cred = await auth.createUserWithEmailAndPassword(
        email: email,
        password: password,
      );
      final uid = cred.user!.uid;

      await FirebaseFirestore.instance.collection('users').doc(uid).set({
        'uid': uid,
        'name': name,
        'email': email,
        'role': role,
        'phone': phone,
        'district': district ?? '',
        if (province != null && province.isNotEmpty) 'province': province,
        'createdBy': adminUid,
        'createdAt': FieldValue.serverTimestamp(),
      });

      await auth.signOut();
      return null;
    } on FirebaseAuthException catch (e) {
      return e.code == 'email-already-in-use'
          ? 'An account with this email already exists.'
          : (e.message ?? 'Could not create the account.');
    } catch (e) {
      // The login was created but the profile was not: remove the login so
      // the administrator can simply try again.
      try {
        await cred?.user?.delete();
      } catch (_) {}
      try {
        await auth.signOut();
      } catch (_) {}
      return 'Could not save the officer profile: $e';
    }
  }
}