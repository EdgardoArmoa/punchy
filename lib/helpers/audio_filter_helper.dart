import 'package:on_audio_query/on_audio_query.dart' hide PlaylistModel;

class AudioFilterHelper {
  AudioFilterHelper._();

  static bool isWhatsAppAudio(SongModel song) {
    final path = song.data.toLowerCase();
    final displayName = song.displayName.toLowerCase();
    final title = song.title.toLowerCase();

    final hasWhatsAppPath = path.contains('whatsapp');
    final isWhatsAppAudioName =
        (displayName.startsWith('aud-') && displayName.contains('-wa')) || (title.startsWith('aud-') && title.contains('-wa'));
    final isWhatsAppVoiceName =
        (displayName.startsWith('ptt-') && displayName.contains('-wa')) || (title.startsWith('ptt-') && title.contains('-wa'));

    return hasWhatsAppPath || isWhatsAppAudioName || isWhatsAppVoiceName;
  }

  static List<SongModel> filterMusicLibrary(List<SongModel> songs, {int? minDurationMs}) {
    return songs.where((song) {
      if (isWhatsAppAudio(song)) return false;

      if (minDurationMs != null && (song.duration ?? 0) < minDurationMs) {
        return false;
      }

      return true;
    }).toList();
  }
}
