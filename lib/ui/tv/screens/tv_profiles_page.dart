import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../../../core/api/api_client.dart';
import '../../../core/auth/models.dart';
import '../../../core/auth/session.dart';
import '../../../screens/profiles/profile_avatar.dart';
import '../../../theme/app_theme.dart';
import '../tv_theme.dart';
import '../widgets/tv_focusable.dart';

/// "Who's watching?" on the big screen. Profiles are created and edited on the phone.
class TvProfilesPage extends StatefulWidget {
  const TvProfilesPage({super.key});

  @override
  State<TvProfilesPage> createState() => _TvProfilesPageState();
}

class _TvProfilesPageState extends State<TvProfilesPage> {
  String? _error;
  bool _busy = false;

  @override
  void initState() {
    super.initState();
    if (session.profiles.profiles.isEmpty) _load();
  }

  Future<void> _load() async {
    setState(() => _error = null);
    try {
      await session.loadProfiles();
    } on ApiException catch (e) {
      if (mounted) setState(() => _error = e.message);
    }
  }

  Future<void> _open(Profile p, {bool askPin = false}) async {
    if (_busy) return;
    setState(() {
      _busy = true;
      _error = null;
    });
    var retryWithPin = false;
    try {
      if ((p.requiresPin || askPin) && !await askTvPin(Navigator.of(context), p)) return;
      await session.selectProfile(p.id);
    } on ApiException catch (e) {
      // Locked since the list loaded: ask for the PIN and try once more.
      retryWithPin = e.code == 'PROFILE_LOCKED' && !p.requiresPin && !askPin;
      if (mounted && !retryWithPin) setState(() => _error = e.message);
    } finally {
      if (mounted) setState(() => _busy = false);
    }
    if (retryWithPin && mounted) await _open(p, askPin: true);
  }

  @override
  Widget build(BuildContext context) {
    final profiles = session.profiles.profiles;
    return Scaffold(
      backgroundColor: AppColors.bg,
      body: Center(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Text("Who's watching?", style: TvText.display),
            const SizedBox(height: 64),
            Row(
              mainAxisSize: MainAxisSize.min,
              children: [
                for (final (i, p) in profiles.indexed)
                  Padding(
                    padding: const EdgeInsets.symmetric(horizontal: 20),
                    child: Column(
                      children: [
                        TvFocusable(
                          key: ValueKey(p.id),
                          autofocus: i == 0,
                          onSelect: () => _open(p),
                          child: ProfileAvatar(avatar: p.avatar, kids: p.isKids, size: 220),
                        ),
                        const SizedBox(height: 20),
                        Row(
                          children: [
                            if (p.requiresPin) ...[
                              const Icon(Icons.lock_rounded, size: 24, color: AppColors.textMuted),
                              const SizedBox(width: 8),
                            ],
                            Text(p.name, style: TvText.bodyStrong),
                          ],
                        ),
                      ],
                    ),
                  ),
              ],
            ),
            const SizedBox(height: 48),
            if (_error != null) Text(_error!, style: TvText.bodyStrong.copyWith(color: AppColors.live)),
            if (profiles.isEmpty && _error != null) ...[
              const SizedBox(height: 24),
              TvButton(label: 'Try again', autofocus: true, onSelect: _load),
            ],
          ],
        ),
      ),
    );
  }
}

/// Asks for the PIN of [p] and unlocks it on this TV. False when cancelled (Back).
Future<bool> askTvPin(NavigatorState nav, Profile p) async =>
    await nav.push<bool>(PageRouteBuilder(pageBuilder: (_, _, _) => TvPinScreen(profile: p))) ?? false;

/// Remote-friendly PIN pad: arrows + OK, or the number keys when the remote has them.
class TvPinScreen extends StatefulWidget {
  const TvPinScreen({super.key, required this.profile});
  final Profile profile;

  @override
  State<TvPinScreen> createState() => _TvPinScreenState();
}

class _TvPinScreenState extends State<TvPinScreen> {
  String _pin = '';
  String? _error;
  bool _busy = false;

  Future<void> _digit(String d) async {
    if (_busy || _pin.length >= 4) return;
    setState(() {
      _pin += d;
      _error = null;
    });
    if (_pin.length < 4) return;
    setState(() => _busy = true);
    try {
      await session.unlockProfile(widget.profile.id, _pin);
      if (mounted) Navigator.of(context).pop(true);
    } on ApiException catch (e) {
      if (!mounted) return;
      final left = e.attemptsLeft;
      setState(() {
        _pin = '';
        _busy = false;
        _error = e.code == 'PIN_INVALID'
            ? 'Wrong PIN.${left == null ? '' : ' $left ${left == 1 ? 'try' : 'tries'} left.'}'
            : e.message;
      });
    }
  }

  void _delete() {
    if (!_busy && _pin.isNotEmpty) setState(() => _pin = _pin.substring(0, _pin.length - 1));
  }

  KeyEventResult _onKey(FocusNode _, KeyEvent e) {
    if (e is! KeyDownEvent) return KeyEventResult.ignored;
    final c = e.character;
    if (c != null && RegExp(r'^[0-9]$').hasMatch(c)) {
      _digit(c);
      return KeyEventResult.handled;
    }
    return KeyEventResult.ignored;
  }

  Widget _key(String label, VoidCallback onSelect, {bool autofocus = false}) => Padding(
    padding: const EdgeInsets.all(8),
    child: TvFocusable(
      autofocus: autofocus,
      onSelect: onSelect,
      child: Container(
        width: 120,
        height: 90,
        color: AppColors.surface,
        alignment: Alignment.center,
        child: Text(label, style: TvText.h1),
      ),
    ),
  );

  @override
  Widget build(BuildContext context) => Scaffold(
    backgroundColor: AppColors.bg,
    body: Focus(
      canRequestFocus: false,
      onKeyEvent: _onKey,
      child: Center(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Text("Enter the PIN for ${widget.profile.name}", style: TvText.h1),
            const SizedBox(height: 32),
            Row(
              mainAxisSize: MainAxisSize.min,
              children: [
                for (var i = 0; i < 4; i++)
                  Container(
                    width: 28,
                    height: 28,
                    margin: const EdgeInsets.symmetric(horizontal: 14),
                    decoration: BoxDecoration(
                      shape: BoxShape.circle,
                      color: i < _pin.length ? AppColors.gold : Colors.transparent,
                      border: Border.all(color: AppColors.gold, width: 3),
                    ),
                  ),
              ],
            ),
            const SizedBox(height: 20),
            SizedBox(
              height: 40,
              child: Text(_error ?? '', style: TvText.bodyStrong.copyWith(color: AppColors.live)),
            ),
            const SizedBox(height: 12),
            for (final row in const ['123', '456', '789'])
              Row(
                mainAxisSize: MainAxisSize.min,
                children: [for (final d in row.split('')) _key(d, () => _digit(d), autofocus: d == '1')],
              ),
            Row(
              mainAxisSize: MainAxisSize.min,
              children: [const SizedBox(width: 152), _key('0', () => _digit('0')), _key('⌫', _delete)],
            ),
          ],
        ),
      ),
    ),
  );
}
