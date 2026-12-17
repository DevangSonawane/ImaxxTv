import 'package:flutter/material.dart';

import '../../core/auth/models.dart';
import '../../core/auth/session.dart';
import '../../theme/app_theme.dart';
import '../../widgets/common.dart';
import '../account/parental_pin_screen.dart';
import '../auth/auth_widgets.dart';
import 'pin_sheet.dart';
import 'profile_avatar.dart';

/// Add a profile ([profile] null) or edit one: avatar, name, kids, maturity rating,
/// language, profile lock, delete. Changes that the parental PIN guards ask for it.
class EditProfileScreen extends StatefulWidget {
  const EditProfileScreen({super.key, this.profile});
  final Profile? profile;

  @override
  State<EditProfileScreen> createState() => _EditProfileScreenState();
}

class _EditProfileScreenState extends State<EditProfileScreen> {
  Profile? get _p => widget.profile;
  bool get _isNew => _p == null;

  late final _name = TextEditingController(text: _p?.name ?? '');
  late String _avatar = _p?.avatar ?? avatarIds[session.profiles.profiles.length % avatarIds.length];
  late bool _kids = _p?.isKids ?? false;
  late AgeRating _rating = _p?.maxAgeRating ?? AgeRating.a;
  late String _language = _p?.language ?? session.user?.language ?? 'en';
  late bool _locked = _p?.isLocked ?? false;
  bool _saving = false;
  String? _error, _nameError;

  @override
  void initState() {
    super.initState();
    _name.addListener(() => setState(() {}));
  }

  @override
  void dispose() {
    _name.dispose();
    super.dispose();
  }

  Map<String, dynamic> _changes() {
    final all = <String, dynamic>{
      'name': _name.text.trim(),
      'avatar': _avatar,
      'isKids': _kids,
      'maxAgeRating': _rating.code,
      'language': _language,
      'isLocked': _locked,
    };
    final p = _p;
    if (p == null) return all;
    return {
      if (all['name'] != p.name) 'name': all['name'],
      if (_avatar != p.avatar) 'avatar': _avatar,
      if (_kids != p.isKids) 'isKids': _kids,
      if (_rating != p.maxAgeRating) 'maxAgeRating': _rating.code,
      if (_language != p.language) 'language': _language,
      if (_locked != p.isLocked) 'isLocked': _locked,
    };
  }

  Future<void> _save() async {
    final name = _name.text.trim();
    if (name.isEmpty) return setState(() => _nameError = 'Enter a name.');
    final changes = _changes();
    if (changes.isEmpty) return Navigator.of(context).pop();
    setState(() {
      _saving = true;
      _error = _nameError = null;
    });
    try {
      final done = await withParentalPin(
        context,
        (pin) => _isNew ? session.createProfile(changes, pin: pin) : session.updateProfile(_p!.id, changes, pin: pin),
      );
      if (done != null && mounted) Navigator.of(context).pop();
    } catch (e) {
      if (mounted) setState(() => _error = friendlyError(e));
    } finally {
      if (mounted) setState(() => _saving = false);
    }
  }

  Future<void> _delete() async {
    final ok = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        backgroundColor: AppColors.surface,
        title: Text('Delete ${_p!.name}?', style: AppText.h2),
        content: Text('This profile\'s history, My List and settings will be gone forever.', style: AppText.body),
        actions: [
          TextButton(onPressed: () => Navigator.pop(ctx, false), child: const Text('Cancel')),
          TextButton(
            onPressed: () => Navigator.pop(ctx, true),
            child: const Text('Delete', style: TextStyle(color: AppColors.live)),
          ),
        ],
      ),
    );
    if (ok != true || !mounted) return;
    setState(() => _saving = true);
    try {
      final done = await withParentalPin(context, (pin) async {
        await session.deleteProfile(_p!.id, pin: pin);
        return true;
      }, reason: 'Enter your parental PIN to delete this profile.');
      if (done == true && mounted) Navigator.of(context).pop();
    } catch (e) {
      if (mounted) setState(() => _error = friendlyError(e));
    } finally {
      if (mounted) setState(() => _saving = false);
    }
  }

  Future<void> _toggleLock(bool v) async {
    if (v && !session.profiles.accountHasPin) {
      final set = await Navigator.of(context).push<bool>(SmoothRoute(const ParentalPinScreen()));
      if (set != true || !mounted) return;
    }
    setState(() => _locked = v);
  }

  void _pickAvatar() {
    showModalBottomSheet<void>(
      context: context,
      backgroundColor: AppColors.bgElevated,
      showDragHandle: true,
      builder: (ctx) => SafeArea(
        child: Padding(
          padding: const EdgeInsets.fromLTRB(20, 0, 20, 20),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text('Choose an icon', style: AppText.h2),
              const SizedBox(height: 16),
              GridView.count(
                crossAxisCount: 4,
                shrinkWrap: true,
                mainAxisSpacing: 12,
                crossAxisSpacing: 12,
                children: [
                  for (final id in avatarIds)
                    Pressable(
                      onTap: () {
                        setState(() => _avatar = id);
                        Navigator.pop(ctx);
                      },
                      child: Container(
                        padding: const EdgeInsets.all(2.5),
                        decoration: BoxDecoration(
                          borderRadius: BorderRadius.circular(8),
                          border: Border.all(color: id == _avatar ? Colors.white : Colors.transparent, width: 2.5),
                        ),
                        child: LayoutBuilder(
                          builder: (_, c) => ProfileAvatar(avatar: id, size: c.maxWidth),
                        ),
                      ),
                    ),
                ],
              ),
            ],
          ),
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final primary = _p?.isPrimary ?? false;
    final ratings = _kids ? AgeRating.values.where((r) => r.index <= AgeRating.kidsMax.index) : AgeRating.values;
    return Scaffold(
      backgroundColor: Colors.black,
      appBar: AppBar(
        backgroundColor: Colors.black,
        leading: IconButton(icon: const Icon(Icons.close_rounded), onPressed: () => Navigator.of(context).pop()),
        centerTitle: true,
        title: Text(_isNew ? 'Add Profile' : 'Edit Profile', style: AppText.h2),
        actions: [
          _saving
              ? const Padding(
                  padding: EdgeInsets.all(16),
                  child: SizedBox(
                    width: 20,
                    height: 20,
                    child: CircularProgressIndicator(strokeWidth: 2.2, color: AppColors.gold),
                  ),
                )
              : TextButton(
                  onPressed: _name.text.trim().isEmpty ? null : _save,
                  child: Text(
                    'Save',
                    style: AppText.chip.copyWith(color: _name.text.trim().isEmpty ? AppColors.textDim : AppColors.gold),
                  ),
                ),
        ],
      ),
      body: ListView(
        padding: const EdgeInsets.fromLTRB(24, 12, 24, 40),
        children: [
          Center(
            child: Pressable(
              onTap: _pickAvatar,
              child: Stack(
                clipBehavior: Clip.none,
                children: [
                  ProfileAvatar(avatar: _avatar, kids: _kids, size: 112),
                  Positioned(
                    right: -8,
                    bottom: -8,
                    child: Container(
                      padding: const EdgeInsets.all(7),
                      decoration: const BoxDecoration(color: Colors.white, shape: BoxShape.circle),
                      child: const Icon(Icons.edit_rounded, size: 18, color: Colors.black),
                    ),
                  ),
                ],
              ),
            ),
          ),
          const SizedBox(height: 28),
          if (_error != null) ErrorBanner(_error!),
          AuthField(
            controller: _name,
            label: 'Profile name',
            autofocus: _isNew,
            textInputAction: TextInputAction.done,
            errorText: _nameError,
          ),
          _SwitchRow(
            title: 'Kids profile',
            subtitle: primary
                ? 'The main profile can\'t be a kids profile.'
                : 'Only titles rated up to U/A 13+, with a simpler experience.',
            value: _kids,
            onChanged: primary
                ? null
                : (v) => setState(() {
                    _kids = v;
                    _rating = v ? AgeRating.ua7 : AgeRating.a;
                    if (v) _locked = false;
                  }),
          ),
          const _Divider(),
          _SectionLabel('Maturity rating'),
          Text('Show titles rated ${_rating.label} and below for this profile.', style: AppText.caption),
          const SizedBox(height: 12),
          Wrap(
            spacing: 8,
            runSpacing: 8,
            children: [
              for (final r in ratings)
                ChoiceChip(
                  label: Text(r.label),
                  selected: r == _rating,
                  onSelected: (_) => setState(() => _rating = r),
                  showCheckmark: false,
                  labelStyle: AppText.chip.copyWith(color: r == _rating ? AppColors.onGold : AppColors.text),
                  selectedColor: AppColors.gold,
                  backgroundColor: AppColors.surface,
                  side: BorderSide(color: r == _rating ? AppColors.gold : AppColors.stroke),
                  shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(20)),
                ),
            ],
          ),
          const SizedBox(height: 6),
          Text(_rating.description, style: AppText.caption.copyWith(color: AppColors.textDim)),
          const _Divider(),
          _SectionLabel('Display language'),
          DropdownButtonFormField<String>(
            initialValue: appLanguages.containsKey(_language) ? _language : 'en',
            dropdownColor: AppColors.surface,
            decoration: InputDecoration(
              filled: true,
              fillColor: const Color(0xFF2A2A2E),
              border: OutlineInputBorder(borderRadius: BorderRadius.circular(6), borderSide: BorderSide.none),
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
          if (!_kids) ...[
            const _Divider(),
            _SwitchRow(
              title: 'Profile lock',
              subtitle: session.profiles.accountHasPin
                  ? 'Require your parental PIN to open this profile.'
                  : 'Require a PIN to open this profile. You\'ll set one up first.',
              value: _locked,
              onChanged: _toggleLock,
            ),
          ],
          if (!_isNew && !primary) ...[
            const SizedBox(height: 36),
            Center(
              child: TextButton.icon(
                onPressed: _saving ? null : _delete,
                icon: const Icon(Icons.delete_outline_rounded, color: AppColors.textMuted),
                label: Text('Delete Profile', style: AppText.bodyStrong.copyWith(color: AppColors.textMuted)),
              ),
            ),
          ],
        ],
      ),
    );
  }
}

class _SwitchRow extends StatelessWidget {
  const _SwitchRow({required this.title, required this.subtitle, required this.value, this.onChanged});
  final String title, subtitle;
  final bool value;
  final ValueChanged<bool>? onChanged;

  @override
  Widget build(BuildContext context) => Padding(
    padding: const EdgeInsets.symmetric(vertical: 6),
    child: Row(
      children: [
        Expanded(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(title, style: AppText.bodyStrong.copyWith(fontSize: 15)),
              const SizedBox(height: 2),
              Text(subtitle, style: AppText.caption),
            ],
          ),
        ),
        Switch(
          value: value,
          onChanged: onChanged,
          activeThumbColor: AppColors.onGold,
          activeTrackColor: AppColors.gold,
        ),
      ],
    ),
  );
}

class _SectionLabel extends StatelessWidget {
  const _SectionLabel(this.text);
  final String text;
  @override
  Widget build(BuildContext context) => Padding(
    padding: const EdgeInsets.only(bottom: 6),
    child: Text(text, style: AppText.bodyStrong.copyWith(fontSize: 15)),
  );
}

class _Divider extends StatelessWidget {
  const _Divider();
  @override
  Widget build(BuildContext context) => const Padding(
    padding: EdgeInsets.symmetric(vertical: 18),
    child: Divider(color: AppColors.stroke, height: 1),
  );
}
