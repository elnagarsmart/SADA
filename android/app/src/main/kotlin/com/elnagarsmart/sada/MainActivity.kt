package com.elnagarsmart.sada

import io.flutter.embedding.android.FlutterFragmentActivity

/// FlutterFragmentActivity, not FlutterActivity: the biometric prompt
/// (local_auth / BiometricPrompt) needs a FragmentActivity host, and with a
/// plain FlutterActivity every authenticate() call fails with
/// "no_fragment_activity" — which is why the fingerprint never worked on
/// Android while the app looked like it had the feature.
class MainActivity : FlutterFragmentActivity()
