import 'package:flutter/material.dart';

import '../../core/api/api_client.dart';
import '../../core/auth/models.dart';
import '../../core/auth/session.dart';
import '../../theme/app_theme.dart';
import '../../widgets/art_image.dart';
import '../auth/auth_widgets.dart';
import '../payments/payment_widgets.dart';

/// My details and what to be notified about (`PATCH /me`). Only what changed is sent.
class EditAccountScreen extends StatefulWidget {
  const EditAccountScreen({super.key});

  @override
  State<EditAccountScreen> createState() => _EditAccountScreenState();
}

class _EditAccountScreenState extends State<EditAccountScreen> {
  final User _user = session.user!;
  late final _name = TextEditingController(text: _user.name);
  late final _phone = TextEditingController(text: _user.phone);
  late String _language = _user.language;
  late String? _avatar = _user.avatarUrl;
  late final Map<String, bool> _prefs = {for (final k in _labels.keys) k: _user.notificationPrefs[k] ?? true};
  bool _busy = false;
  String? _error;
  Map<String, String> _field = {};

  static const _labels = {
    'push': ('Push notifications', 'On this and your other phones'),
    'email': ('Email', 'Receipts and security emails are always sent'),
    'newReleases': ('New releases', 'New movies, shows and episodes'),
    'offers': ('Offers', 'Discounts and rewards'),
  };

  @override
  void dispose() {
    _name.dispose();
    _phone.dispose();
    super.dispose();
  }

  /// The fields that differ from the account.
  Map<String, dynamic> get _changes {
    final name = _name.text.trim(), phone = _phone.text.trim();
    final prefs = {
      for (final e in _prefs.entries)
        if (e.value != (_user.notificationPrefs[e.key] ?? true)) e.key: e.value,
    };
    return {
      if (name.isNotEmpty && name != _user.name) 'name': name,
      if (phone.isNotEmpty && phone != _user.phone) 'phone': phone,
      if (_language != _user.language) 'language': _language,
      if (_avatar != _user.avatarUrl) 'avatarUrl': _avatar,
      if (prefs.isNotEmpty) 'notificationPrefs': prefs,
    };
  }

  Future<void> _save() async {
    final phone = _phone.text.trim();
    setState(() {
      _error = null;
      _field = {
        if (_name.text.trim().isEmpty) 'name': 'Enter your name.',
        if (phone.isNotEmpty && phone != _user.phone && !isPhone(phone))
          'phone': 'Enter a 10-digit Indian mobile number.',
        if (phone.isEmpty && _user.phone != null) 'phone': 'Your number can be changed, but not removed.',
      };
    });
    if (_field.isNotEmpty) return;
    final changes = _changes;
    if (changes.isEmpty) return Navigator.of(context).pop();
    setState(() => _busy = true);
    try {
      await session.updateMe(changes);
      if (!mounted) return;
      showToast(context, 'Saved');
      Navigator.of(context).pop();
    } catch (e) {
      if (!mounted) return;
      setState(() {
        if (e is ApiException && e.code == 'PHONE_TAKEN') {
          _field = {'phone': friendlyError(e)};
        } else {
          if (e is ApiException && e.code == 'VALIDATION_ERROR') _field = e.fieldErrors;
          _error = friendlyError(e);
        }
      });
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  @override
  Widget build(BuildContext context) => PaymentScaffold(
    title: 'My details',
    bottom: AuthButton(label: 'Save', loading: _busy, onTap: _save),
    child: ListView(
      padding: const EdgeInsets.fromLTRB(16, 8, 16, 24),
      children: [
        if (_error != null) ErrorBanner(_error!),
        if (_avatar != null)
          Padding(
            padding: const EdgeInsets.only(bottom: 16),
            child: Column(
              children: [
                ClipOval(child: SizedBox(width: 84, height: 84, child: ArtImage(_avatar!))),
                TextButton(onPressed: () => setState(() => _avatar = null), child: const Text('Remove photo')),
              ],
            ),
          ),
        AuthField(controller: _name, label: 'Full name', keyboardType: TextInputType.name, errorText: _field['name']),
        AuthField(
          controller: _phone,
          label: 'Mobile number',
          keyboardType: TextInputType.phone,
          errorText: _field['phone'],
          helper: 'You can sign in with it and your password.',
        ),
        DropdownButtonFormField<String>(
          initialValue: appLanguages.containsKey(_language) ? _language : null,
          dropdownColor: AppColors.surfaceHigh,
          decoration: InputDecoration(
            labelText: 'Language',
            labelStyle: AppText.body,
            filled: true,
            fillColor: const Color(0xFF2A2A2E),
            border: OutlineInputBorder(borderRadius: BorderRadius.circular(8), borderSide: BorderSide.none),
          ),
          items: [
            for (final e in appLanguages.entries)
              DropdownMenuItem(
                value: e.key,
                child: Text(e.value, style: AppText.bodyStrong),
              ),
          ],
          onChanged: (v) => setState(() => _language = v ?? _language),
        ),
        const SizedBox(height: 24),
        Text('Notifications', style: AppText.railTitle),
        for (final MapEntry(:key, value: (title, sub)) in _labels.entries)
          SwitchListTile(
            contentPadding: EdgeInsets.zero,
            title: Text(title, style: AppText.bodyStrong),
            subtitle: Text(sub, style: AppText.caption),
            value: _prefs[key]!,
            activeThumbColor: AppColors.gold,
            onChanged: (v) => setState(() => _prefs[key] = v),
          ),
      ],
    ),
  );
}
