import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:firebase_auth/firebase_auth.dart';
import 'package:flutter/foundation.dart';
import 'package:google_sign_in/google_sign_in.dart';

import '../services/user_repository.dart';
import 'user_role.dart';

/// The Google Cloud "Web client" OAuth ID for this Firebase project. Needed
/// as `serverClientId` so Google Sign-In returns an ID token that Firebase
/// Auth can verify — Android does not return one without it. Found in
/// android/app/google-services.json under the `client_type: 3` entry (also
/// visible in Firebase Console > Authentication > Sign-in method > Google >
/// Web SDK configuration).
const String _googleWebClientId =
    '84206729969-0iaf9fte8jgb71bg85iv1nalob8h81tc.apps.googleusercontent.com';

/// App-wide auth state, on the same singleton + [ChangeNotifier] pattern as
/// `appLocale` (see lib/l10n/locale_controller.dart) — screens listen via
/// `ListenableBuilder` and rebuild automatically on sign-in/out.
///
/// Users sign in with their Google account. The admin signs in with an
/// e-mail + password account created in the Firebase console (hidden entry,
/// see AdminLoginScreen) and is promoted by setting `users/{uid}.role =
/// "admin"` in Firestore.
class AuthController extends ChangeNotifier {
  User? _currentUser = FirebaseAuth.instance.currentUser;
  UserRole _role = UserRole.free;
  bool _busy = false;
  String? _lastError;

  User? get currentUser => _currentUser;
  UserRole get role => _role;
  bool get busy => _busy;
  String? get lastError => _lastError;

  /// Call once at startup, after `Firebase.initializeApp` and
  /// [initializeGoogleSignIn].
  void listenToAuthChanges() {
    FirebaseAuth.instance.authStateChanges().listen(_onAuthStateChanged);
  }

  Future<void> _onAuthStateChanged(User? user) async {
    _currentUser = user;
    if (user == null) {
      _role = UserRole.free;
      notifyListeners();
      return;
    }
    final role = await userRepository.ensureUserDocument(user);
    // Guard against a stale resolution: if the user changed again while this
    // was in flight, an older call could otherwise overwrite the role for
    // whoever is signed in now.
    if (_currentUser?.uid != user.uid) return;
    _role = role;
    notifyListeners();
  }

  Future<void> signInWithGoogle() async {
    _busy = true;
    _lastError = null;
    notifyListeners();
    try {
      final account = await GoogleSignIn.instance.authenticate();
      final idToken = account.authentication.idToken;
      final credential = GoogleAuthProvider.credential(idToken: idToken);
      await FirebaseAuth.instance.signInWithCredential(credential);
      // _onAuthStateChanged (via the authStateChanges stream) picks up the
      // rest — user doc creation/read and role resolution.
    } on GoogleSignInException catch (e) {
      if (e.code != GoogleSignInExceptionCode.canceled) {
        _lastError = e.description ?? e.code.name;
      }
    } catch (e) {
      _lastError = e.toString();
    } finally {
      _busy = false;
      notifyListeners();
    }
  }

  /// Signs the admin in with e-mail + password. Returns true on success; on
  /// failure, [lastError] holds a user-facing message.
  Future<bool> signInWithEmail(String email, String password) async {
    _busy = true;
    _lastError = null;
    notifyListeners();
    try {
      await FirebaseAuth.instance.signInWithEmailAndPassword(
        email: email.trim(),
        password: password,
      );
      return true;
    } on FirebaseAuthException catch (e) {
      _lastError = _messageFor(e.code);
      return false;
    } catch (_) {
      _lastError = 'Connexion impossible. Vérifiez votre connexion internet.';
      return false;
    } finally {
      _busy = false;
      notifyListeners();
    }
  }

  String _messageFor(String code) {
    switch (code) {
      case 'invalid-email':
        return 'Adresse e-mail invalide.';
      case 'user-disabled':
        return 'Ce compte est désactivé.';
      case 'user-not-found':
      case 'wrong-password':
      case 'invalid-credential':
        return 'E-mail ou mot de passe incorrect.';
      case 'too-many-requests':
        return 'Trop de tentatives. Réessayez plus tard.';
      case 'network-request-failed':
        return 'Pas de connexion internet.';
      default:
        return 'Connexion impossible ($code).';
    }
  }

  Future<void> signOut() async {
    try {
      await GoogleSignIn.instance.signOut();
    } catch (_) {
      // Signed in with e-mail (admin): nothing to sign out of on Google's side.
    }
    await FirebaseAuth.instance.signOut();
  }

  /// Deletes the signed-in user's profile and account. Returns null on
  /// success, or an error message for the user (e.g. they must sign in again
  /// first, which Firebase requires for this sensitive action).
  Future<String?> deleteAccount() async {
    final user = FirebaseAuth.instance.currentUser;
    if (user == null) return null;
    try {
      await FirebaseFirestore.instance.collection('users').doc(user.uid).delete();
      await user.delete();
      try {
        await GoogleSignIn.instance.signOut();
      } catch (_) {}
      return null;
    } on FirebaseAuthException catch (e) {
      if (e.code == 'requires-recent-login') {
        return 'Pour des raisons de sécurité, déconnectez-vous, reconnectez-vous, '
            'puis réessayez de supprimer votre compte.';
      }
      return 'Suppression impossible (${e.code}).';
    } catch (_) {
      return 'Suppression impossible. Vérifiez votre connexion internet.';
    }
  }
}

/// Initializes the Google Sign-In SDK. Must be awaited once at startup,
/// before any [AuthController] method is called.
Future<void> initializeGoogleSignIn() {
  return GoogleSignIn.instance.initialize(serverClientId: _googleWebClientId);
}

final AuthController authController = AuthController();
