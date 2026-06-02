/// OAuth configuration for federated sign-in (Google, etc.).
///
/// [kGoogleServerClientId] must be the **Web client ID** of your Firebase
/// project (NOT the Android client ID). It is required on Android so that
/// google_sign_in returns an ID token whose audience Firebase will accept.
///
/// Where to find it:
///   1. Register your app's SHA-1 / SHA-256 in Firebase Console
///      (Project settings > Your apps > Android > Add fingerprint).
///   2. Re-download google-services.json — its `oauth_client` array will now
///      contain an entry with `"client_type": 3`. Copy that `client_id`.
///   (Alternatively: Google Cloud Console > APIs & Services > Credentials >
///    "Web client (auto created by Google Service)".)
///
/// Leave empty until you have it; web sign-in works without it.
const String kGoogleServerClientId = '';
