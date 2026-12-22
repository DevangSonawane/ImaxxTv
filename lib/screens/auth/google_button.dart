import 'package:flutter/material.dart';

import '../../core/auth/google_auth.dart';
import '../../core/auth/session.dart';
import 'auth_widgets.dart';

/// "Continue with Google": signs in, or creates the account. Nothing when this build has
/// no Google client ID.
class GoogleButton extends StatefulWidget {
  const GoogleButton({super.key, required this.onError});

  /// Null clears the last error.
  final ValueChanged<Object?> onError;

  @override
  State<GoogleButton> createState() => _GoogleButtonState();
}

class _GoogleButtonState extends State<GoogleButton> {
  bool _busy = false;

  Future<void> _go() async {
    if (_busy) return;
    setState(() => _busy = true);
    widget.onError(null);
    try {
      final token = await GoogleAuth.idToken();
      if (token != null) await session.signInWithGoogle(token);
    } catch (e) {
      await GoogleAuth.forget(); // so another account can be picked
      if (mounted) widget.onError(e);
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  @override
  Widget build(BuildContext context) => GoogleAuth.available
      ? Padding(
          padding: const EdgeInsets.only(top: 12),
          child: AuthButton(label: 'Continue with Google', primary: false, loading: _busy, onTap: _go),
        )
      : const SizedBox.shrink();
}

/// Message for a failed Google sign-in: the API's reason, or a plain one for Google's own.
String googleError(Object e) =>
    friendlyError(e) == 'Something went wrong. Please try again.' ? 'Google sign-in didn\'t work. Try again.' : friendlyError(e);
