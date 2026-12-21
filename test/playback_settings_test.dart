import 'package:flutter_test/flutter_test.dart';
import 'package:imaxxtv/core/catalogue/models.dart';
import 'package:imaxxtv/core/settings/playback_settings.dart';
import 'package:video_player/video_player.dart';

VideoAudioTrack track(String id, String lang, {bool selected = false, String codec = 'mp4a.40.2', int ch = 2}) =>
    VideoAudioTrack(id: id, label: id, language: lang, isSelected: selected, codec: codec, channelCount: ch);

void main() {
  final hiStereo = track('hi-aac', 'hi', selected: true);
  final hiDolby = track('hi-ec3', 'hi', codec: 'ec-3', ch: 6);
  final enStereo = track('en-aac', 'en');
  final enDolby = track('en-ec3', 'en-IN', codec: 'ec-3', ch: 6);
  final all = [hiStereo, hiDolby, enStereo, enDolby];

  test('original language keeps the current language, Dolby when on', () {
    expect(PlaybackSettings.chooseAudio(all, dolby: true)?.id, 'hi-ec3');
    expect(PlaybackSettings.chooseAudio(all, dolby: false), isNull);
  });

  test('preferred language, Dolby or stereo', () {
    expect(PlaybackSettings.chooseAudio(all, language: 'en', dolby: true)?.id, 'en-ec3');
    expect(PlaybackSettings.chooseAudio(all, language: 'en', dolby: false)?.id, 'en-aac');
  });

  test('a language the title lacks keeps the current track', () {
    expect(PlaybackSettings.chooseAudio(all, language: 'ta', dolby: false), isNull);
    expect(PlaybackSettings.chooseAudio([hiStereo], language: 'en', dolby: true), isNull);
  });

  test('subtitles by language, off by default', () {
    const subs = [SubtitleTrack(label: 'English', url: 'e.vtt', languageCode: 'en'), SubtitleTrack(label: 'हिन्दी', url: 'h.vtt', languageCode: 'hi')];
    expect(PlaybackSettings.chooseSubtitle(subs, null), isNull);
    expect(PlaybackSettings.chooseSubtitle(subs, 'hi')?.url, 'h.vtt');
    expect(PlaybackSettings.chooseSubtitle(subs, 'ta'), isNull);
  });
}
