import 'package:firebase_auth/firebase_auth.dart';

/// The single account treated as an administrator across the app.
///
/// This is a deliberately simple, demo-friendly approach: the app trusts this
/// email as the source of truth for admin access. It is NOT enforced
/// server-side (there are no Firestore security rules / custom claims yet), so
/// it should not be relied on for production-grade authorization.
const String kAdminEmail = 'moustafaeldalatony8@gmail.com';

/// Returns true when the signed-in user is the seeded administrator.
bool isAdmin(User? user) {
  final email = user?.email?.trim().toLowerCase();
  if (email == null || email.isEmpty) return false;
  return email == kAdminEmail.toLowerCase();
}
