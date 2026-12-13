import 'dart:convert';
import 'dart:io';

import 'package:flutter/foundation.dart';
import 'package:google_sign_in/google_sign_in.dart';
import 'package:material_ui/material_ui.dart';

/// Minimal debug-only screen for live Google OAuth verification against local Dart backend.
class GoogleOAuthDebugPage extends StatefulWidget {
  const GoogleOAuthDebugPage({super.key});

  @override
  State<GoogleOAuthDebugPage> createState() => _GoogleOAuthDebugPageState();
}

class _GoogleOAuthDebugPageState extends State<GoogleOAuthDebugPage> {
  static const String _webClientId = String.fromEnvironment(
    'GOOGLE_WEB_CLIENT_ID',
    defaultValue:
        '824040835000-3j48pcc70sn9toqo2js1fs31ctsm1nft.apps.googleusercontent.com',
  );
  static const String _backendBaseUrl = String.fromEnvironment(
    'API_BASE_URL',
    defaultValue: 'http://10.0.2.2:8080',
  );

  bool _initialized = false;
  bool _loading = false;
  String _status = 'Ready. Tap "Sign in with Google" to pick a test account.';

  Future<void> _ensureInitialized() async {
    if (_initialized) return;
    await GoogleSignIn.instance.initialize(serverClientId: _webClientId);
    _initialized = true;
  }

  Future<void> _handleGoogleSignIn() async {
    if (!kDebugMode || _loading) return;
    setState(() {
      _loading = true;
      _status = 'Opening Google account picker...';
    });

    try {
      await _ensureInitialized();
      final account = await GoogleSignIn.instance.authenticate();
      final idToken = account.authentication.idToken;
      if (idToken == null || idToken.isEmpty) {
        setState(() {
          _status = 'Error: Google Sign-In returned empty idToken.';
        });
        return;
      }

      setState(() {
        _status =
            'Google account selected (${account.email}). Verifying with $_backendBaseUrl...';
      });

      final result = await _postIdTokenToBackend(idToken);
      setState(() {
        _status = result;
      });
    } on GoogleSignInException catch (e) {
      setState(() {
        _status = 'GoogleSignInException: ${e.code.name} (${e.description})';
      });
    } catch (e) {
      setState(() {
        _status = 'Error: $e';
      });
    } finally {
      if (mounted) {
        setState(() {
          _loading = false;
        });
      }
    }
  }

  Future<String> _postIdTokenToBackend(String idToken) async {
    final client = HttpClient()
      ..connectionTimeout = const Duration(seconds: 10);
    try {
      final uri = Uri.parse('$_backendBaseUrl/api/v1/auth/google');
      final request = await client.postUrl(uri);
      request.headers.contentType = ContentType.json;
      request.write(jsonEncode({'idToken': idToken}));

      final response = await request.close();
      final body = await response.transform(utf8.decoder).join();
      final decoded = jsonDecode(body) as Map<String, dynamic>;

      if (response.statusCode == 200 && decoded['success'] == true) {
        final data = decoded['data'] as Map<String, dynamic>;
        final user = data['user'] as Map<String, dynamic>;
        final access = (data['accessToken'] ?? '').toString();
        final refresh = (data['refreshToken'] ?? '').toString();
        return 'SUCCESS (HTTP 200)\n'
            'User ID: ${user['id']}\n'
            'Email: ${user['email']}\n'
            'Provider: ${user['authProvider']}\n'
            'AccessToken: issued (${access.length} chars)\n'
            'RefreshToken: issued (${refresh.length} chars)\n'
            'ExpiresIn: ${data['expiresInSeconds']}s';
      }

      return 'FAILED (HTTP ${response.statusCode})\n'
          'Code: ${decoded['code']}\n'
          'Message: ${decoded['message']}';
    } finally {
      client.close(force: true);
    }
  }

  Future<void> _handleSignOut() async {
    await _ensureInitialized();
    await GoogleSignIn.instance.signOut();
    setState(() {
      _status = 'Signed out from Google local session.';
    });
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(title: const Text('Debug: Google OAuth')),
      body: Padding(
        padding: const EdgeInsets.all(20),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Text(
              'Backend: $_backendBaseUrl',
              style: Theme.of(context).textTheme.bodySmall,
            ),
            const SizedBox(height: 16),
            ElevatedButton.icon(
              onPressed: _loading ? null : _handleGoogleSignIn,
              icon: const Icon(Icons.login),
              label: const Text('Sign in with Google'),
            ),
            const SizedBox(height: 8),
            OutlinedButton(
              onPressed: _loading ? null : _handleSignOut,
              child: const Text('Sign out Google'),
            ),
            const SizedBox(height: 20),
            Container(
              padding: const EdgeInsets.all(12),
              decoration: BoxDecoration(
                border: Border.all(color: Colors.grey.shade400),
                borderRadius: BorderRadius.circular(8),
              ),
              child: SelectableText(_status),
            ),
          ],
        ),
      ),
    );
  }
}
