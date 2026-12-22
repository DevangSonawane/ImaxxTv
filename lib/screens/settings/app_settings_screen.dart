import 'package:flutter/material.dart';

import '../../core/auth/models.dart';
import '../../core/settings/playback_settings.dart';
import '../../theme/app_theme.dart';

/// My Space → App Settings: audio language, Dolby audio and subtitles for every video on
/// this device. The logic lives in `core/settings/playback_settings.dart`.
class AppSettingsScreen extends StatefulWidget {
  const AppSettingsScreen({super.key});

  @override
  State<AppSettingsScreen> createState() => _AppSettingsScreenState();
}

class _AppSettingsScreenState extends State<AppSettingsScreen> {
  @override
  void initState() {
    super.initState();
    playbackSettings.load();
  }

  static String audioName(String code) =>
      code == PlaybackSettings.original ? 'Original language' : (appLanguages[code] ?? code);

  static String subtitleName(String? code) => code == null ? 'Off' : (appLanguages[code] ?? code);

  Future<void> _pickAudio() async {
    final code = await _pick<String>('Audio language', [
      (PlaybackSettings.original, 'Original language'),
      for (final e in appLanguages.entries) (e.key, e.value),
    ], playbackSettings.audioLanguage);
    if (code != null) playbackSettings.setAudioLanguage(code);
  }

  Future<void> _pickSubtitles() async {
    final code = await _pick<String>('Subtitles', [
      ('off', 'Off'),
      for (final e in appLanguages.entries) (e.key, e.value),
    ], playbackSettings.subtitleLanguage ?? 'off');
    if (code != null) playbackSettings.setSubtitleLanguage(code == 'off' ? null : code);
  }

  Future<void> _pickQuality() async {
    final q = await _pick<String>('Download quality', [
      ('best', 'Best available'),
      for (final q in PlaybackSettings.downloadQualities) (q, q),
    ], playbackSettings.downloadQuality ?? 'best');
    if (q != null) playbackSettings.setDownloadQuality(q == 'best' ? null : q);
  }

  Future<T?> _pick<T>(String title, List<(T, String)> options, T current) => showModalBottomSheet<T>(
    context: context,
    backgroundColor: AppColors.surface,
    isScrollControlled: true,
    builder: (sheet) => SafeArea(
      child: ConstrainedBox(
        constraints: BoxConstraints(maxHeight: MediaQuery.sizeOf(sheet).height * 0.8),
        child: ListView(
          shrinkWrap: true,
          children: [
            Padding(padding: const EdgeInsets.fromLTRB(16, 16, 16, 4), child: Text(title, style: AppText.h2)),
            for (final (value, label) in options)
              ListTile(
                title: Text(label, style: AppText.bodyStrong),
                trailing: value == current ? const Icon(Icons.check_rounded, color: AppColors.gold) : null,
                onTap: () => Navigator.pop(sheet, value),
              ),
          ],
        ),
      ),
    ),
  );

  @override
  Widget build(BuildContext context) => Scaffold(
    backgroundColor: Colors.black,
    appBar: AppBar(backgroundColor: Colors.black, title: Text('App Settings', style: AppText.h2)),
    body: ListenableBuilder(
      listenable: playbackSettings,
      builder: (context, _) {
        final s = playbackSettings;
        final caps = s.capabilities;
        return ListView(
          padding: const EdgeInsets.fromLTRB(16, 8, 16, 40),
          children: [
            _Section(
              title: 'Audio',
              children: [
                ListTile(
                  leading: const Icon(Icons.record_voice_over_outlined, color: AppColors.textMuted),
                  title: Text('Audio language', style: AppText.bodyStrong),
                  subtitle: Text(audioName(s.audioLanguage), style: AppText.caption),
                  trailing: const Icon(Icons.chevron_right_rounded, color: AppColors.textDim),
                  onTap: _pickAudio,
                ),
                SwitchListTile(
                  secondary: const Icon(Icons.surround_sound_outlined, color: AppColors.textMuted),
                  title: Text('Dolby audio', style: AppText.bodyStrong),
                  subtitle: Text(
                    caps.anyDolby
                        ? 'This device plays ${caps.summary}. Used when a title has it.'
                        : 'This device can\'t play Dolby audio, so stereo is used.',
                    style: AppText.caption,
                  ),
                  value: s.dolby && caps.anyDolby,
                  activeThumbColor: AppColors.gold,
                  onChanged: caps.anyDolby ? s.setDolby : null,
                ),
              ],
            ),
            _Section(
              title: 'Subtitles',
              children: [
                ListTile(
                  leading: const Icon(Icons.closed_caption_outlined, color: AppColors.textMuted),
                  title: Text('Subtitles', style: AppText.bodyStrong),
                  subtitle: Text(subtitleName(s.subtitleLanguage), style: AppText.caption),
                  trailing: const Icon(Icons.chevron_right_rounded, color: AppColors.textDim),
                  onTap: _pickSubtitles,
                ),
              ],
            ),
            _Section(
              title: 'Playback',
              children: [
                SwitchListTile(
                  secondary: const Icon(Icons.skip_next_outlined, color: AppColors.textMuted),
                  title: Text('Autoplay next episode', style: AppText.bodyStrong),
                  subtitle: Text('When an episode ends', style: AppText.caption),
                  value: s.autoplayNext,
                  activeThumbColor: AppColors.gold,
                  onChanged: s.setAutoplayNext,
                ),
              ],
            ),
            _Section(
              title: 'Downloads',
              children: [
                ListTile(
                  leading: const Icon(Icons.download_outlined, color: AppColors.textMuted),
                  title: Text('Download quality', style: AppText.bodyStrong),
                  subtitle: Text(s.downloadQuality ?? 'Best available', style: AppText.caption),
                  trailing: const Icon(Icons.chevron_right_rounded, color: AppColors.textDim),
                  onTap: _pickQuality,
                ),
              ],
            ),
            Padding(
              padding: const EdgeInsets.fromLTRB(4, 16, 4, 0),
              child: Text(
                'Languages are applied when a video starts, when the title offers that language. '
                'You can still change audio and subtitles in the player.',
                style: AppText.caption.copyWith(color: AppColors.textDim),
              ),
            ),
          ],
        );
      },
    ),
  );
}

class _Section extends StatelessWidget {
  const _Section({required this.title, required this.children});
  final String title;
  final List<Widget> children;

  @override
  Widget build(BuildContext context) => Padding(
    padding: const EdgeInsets.only(top: 18),
    child: Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Padding(
          padding: const EdgeInsets.fromLTRB(4, 0, 4, 8),
          child: Text(title.toUpperCase(), style: AppText.label.copyWith(color: AppColors.textDim, letterSpacing: 1)),
        ),
        Container(
          decoration: BoxDecoration(color: AppColors.surface, borderRadius: BorderRadius.circular(12)),
          child: Column(children: children),
        ),
      ],
    ),
  );
}
