import 'dart:math';

import 'package:just_audio/just_audio.dart';
import 'package:on_audio_query/on_audio_query.dart';

class PlaybackQueueHelper {
  PlaybackQueueHelper._();

  static final Random _random = Random();
  static bool _isHandlingCompletion = false;

  static Future<SongModel?> handleTrackCompleted({
    required AudioPlayer player,
    required List<SongModel> queue,
    required SongModel? currentSong,
    bool shuffleEnabled = false,
    LoopMode loopMode = LoopMode.off,
  }) async {
    if (_isHandlingCompletion) return null;
    _isHandlingCompletion = true;

    try {
      // 1. Repetir el mismo tema
      if (loopMode == LoopMode.one) {
        await player.seek(Duration.zero);
        await player.play();
        return currentSong;
      }

      if (queue.isEmpty) {
        await player.seek(Duration.zero);
        await player.pause();
        return null;
      }

      final currentIndex = currentSong == null ? -1 : queue.indexWhere((s) => s.id == currentSong.id);

      // 2. Aleatorio dentro de la cola/lista
      if (shuffleEnabled) {
        SongModel nextSong;
        if (queue.length == 1) {
          nextSong = queue.first;
        } else {
          int nextIndex = _random.nextInt(queue.length);
          if (nextIndex == currentIndex) {
            nextIndex = (nextIndex + 1) % queue.length;
          }
          nextSong = queue[nextIndex];
        }

        if (nextSong.uri != null) {
          await player.setAudioSource(AudioSource.uri(Uri.parse(nextSong.uri!)));
          await player.play();
          return nextSong;
        }
        return null;
      }

      // 3. Siguiente en orden
      if (currentIndex >= 0 && currentIndex < queue.length - 1) {
        final nextSong = queue[currentIndex + 1];
        if (nextSong.uri != null) {
          await player.setAudioSource(AudioSource.uri(Uri.parse(nextSong.uri!)));
          await player.play();
          return nextSong;
        }
      } else if (loopMode == LoopMode.all) {
        final firstSong = queue.first;
        if (firstSong.uri != null) {
          await player.setAudioSource(AudioSource.uri(Uri.parse(firstSong.uri!)));
          await player.play();
          return firstSong;
        }
      } else {
        await player.seek(Duration.zero);
        await player.pause();
      }

      return null;
    } finally {
      // Pequeña pausa para que el cambio de source no dispare un segundo completed inmediato
      await Future<void>.delayed(const Duration(milliseconds: 250));
      _isHandlingCompletion = false;
    }
  }
}
