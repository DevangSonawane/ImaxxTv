import 'package:flutter/material.dart';

import '../../../core/auth/models.dart';
import '../../../core/settings/playback_settings.dart';
import '../../../theme/app_theme.dart';
import '../tv_theme.dart';
import '../widgets/tv_focusable.dart';

/// Account → Audio & subtitles on the big screen. OK moves a row to its next value.
class TvSettingsScreen extends StatefulWidget {
  const TvSettingsScreen({super.key});

  static Route<void> route() => PageRouteBuilder(pageBuilder: (_, _, _) => const TvSettingsScreen());

  @override
  State<TvSettingsScreen> createState() => _TvSettingsScreenState();
}

class _TvSettingsScreenState extends State<TvSettingsScreen> {
  static final _audio = [PlaybackSettings.original, ...appLanguages.keys];
  static final _subs = <String?>[null, ...appLanguages.keys];

  @override
  void initState() {
    super.initState();
    playbackSettings.load();
  }

  static T _next<T>(List<T> list, T current) => list[(list.indexOf(current) + 1) % list.length];

  void nextAudio() => playbackSettings.setAudioLanguage(_next(_audio, playbackSettings.audioLanguage));
  void nextSubtitles() => playbackSettings.setSubtitleLanguage(_next(_subs, playbackSettings.subtitleLanguage));
  void toggleAutoplay() => playbackSettings.setAutoplayNext(!playbackSettings.autoplayNext);
  void toggleDolby() {
    if (playbackSettings.capabilities.anyDolby) playbackSettings.setDolby(!playbackSettings.dolby);
  }

  Widget _row(String title, String value, String? note, VoidCallback onSelect, {bool autofocus = false}) => Padding(
    padding: const EdgeInsets.only(bottom: 16),
    child: TvFocusable(
      autofocus: autofocus,
      onSelect: onSelect,
      child: Container(
        width: 1100,
        padding: const EdgeInsets.symmetric(horizontal: 32, vertical: 22),
        color: AppColors.surface,
        child: Row(
          children: [
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(title, style: TvText.bodyStrong),
                  if (note != null) ...[const SizedBox(height: 6), Text(note, style: TvText.caption)],
                ],
              ),
            ),
            Text(value, style: TvText.bodyStrong.copyWith(color: AppColors.gold)),
          ],
        ),
      ),
    ),
  );

  @override
  Widget build(BuildContext context) => Scaffold(
    backgroundColor: AppColors.bg,
    body: ListenableBuilder(
      listenable: playbackSettings,
      builder: (context, _) {
        final s = playbackSettings;
        final caps = s.capabilities;
        return Padding(
          padding: const EdgeInsets.fromLTRB(TvSize.safeX, 60, TvSize.safeX, TvSize.safeY),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text('Playback settings', style: TvText.h1),
              const SizedBox(height: 8),
              Text('OK changes a setting. Applied when a video starts.', style: TvText.body),
              const SizedBox(height: 36),
              _row(
                'Audio language',
                s.audioLanguage == PlaybackSettings.original
                    ? 'Original'
                    : appLanguages[s.audioLanguage] ?? s.audioLanguage,
                null,
                nextAudio,
                autofocus: true,
              ),
              _row(
                'Dolby audio',
                !caps.anyDolby ? 'Not supported' : (s.dolby ? 'On' : 'Off (stereo)'),
                caps.anyDolby
                    ? 'This TV plays ${caps.summary}. Used when a title has it.'
                    : 'This TV and its speakers can\'t play Dolby audio.',
                toggleDolby,
              ),
              _row(
                'Subtitles',
                s.subtitleLanguage == null ? 'Off' : appLanguages[s.subtitleLanguage] ?? s.subtitleLanguage!,
                null,
                nextSubtitles,
              ),
              _row('Autoplay next episode', s.autoplayNext ? 'On' : 'Off', null, toggleAutoplay),
            ],
          ),
        );
      },
    ),
  );
}
