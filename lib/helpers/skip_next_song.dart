import 'package:just_audio/just_audio.dart';
import 'package:on_audio_query/on_audio_query.dart';

Future<SongModel?> playNextSong({required AudioPlayer audioPlayer, required SongModel currentSong, required List<SongModel> queue}) async {
  if (queue.isEmpty) return null;

  final currentIndex = queue.indexWhere((s) => s.id == currentSong.id);
  final nextIndex = (currentIndex >= 0 && currentIndex < queue.length - 1) ? currentIndex + 1 : 0;
  final nextSong = queue[nextIndex];

  if (nextSong.uri == null) return null;

  await audioPlayer.setAudioSource(AudioSource.uri(Uri.parse(nextSong.uri!)));
  await audioPlayer.play();
  return nextSong;
}
