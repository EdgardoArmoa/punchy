import 'dart:async';

import 'package:audio_service/audio_service.dart';
import 'package:just_audio/just_audio.dart';
import 'package:on_audio_query/on_audio_query.dart' hide PlaylistModel;
import 'package:punchy/models/playlist_model.dart';
import 'package:punchy/models/song_custom_meta.dart';

/// Handler global. Se inicializa una vez en main() con [initPunchyAudio].
late PunchyAudioHandler punchyAudioHandler;

Future<void> initPunchyAudio() async {
  punchyAudioHandler = await AudioService.init(
    builder: () => PunchyAudioHandler(),
    config: const AudioServiceConfig(
      androidNotificationChannelId: 'com.punchy.app.playback',
      androidNotificationChannelName: 'Reproducción de Punchy',
      androidStopForegroundOnPause: true,
    ),
  );
}

/// Funciones que HomeScreen le entrega al handler (Etapa 1).
/// El handler no reproduce nada por su cuenta: delega en HomeScreen,
/// que sigue siendo dueño de los AudioPlayer, el crossfade y la cola.
class PlaybackDelegate {
  final Future<void> Function() onPlay;
  final Future<void> Function() onPause;
  final Future<void> Function() onStop;
  final Future<void> Function() onSkipNext;
  final Future<void> Function() onSkipPrevious;
  final Future<void> Function(Duration position) onSeek;

  /// Reproduce [song] con [queue] como cola. [label] es el nombre de la
  /// lista de origen (null = biblioteca completa).
  final Future<void> Function(List<SongModel> queue, SongModel song, String? label) onPlayQueue;

  final List<SongModel> Function() songs;
  final List<PlaylistModel> Function() playlists;

  const PlaybackDelegate({
    required this.onPlay,
    required this.onPause,
    required this.onStop,
    required this.onSkipNext,
    required this.onSkipPrevious,
    required this.onSeek,
    required this.onPlayQueue,
    required this.songs,
    required this.playlists,
  });
}

class PunchyAudioHandler extends BaseAudioHandler with SeekHandler {
  /// Android Auto recorta las listas largas; mantenemos un tope razonable.
  static const int autoListLimit = 100;

  static const String _songsId = 'songs';
  static const String _playlistsId = 'playlists';
  static const String _playlistPrefix = 'playlist/';
  static const String _songPrefix = 'song/';

  PlaybackDelegate? _delegate;
  AudioPlayer? _player;
  StreamSubscription<PlaybackEvent>? _eventSub;
  int _songToken = 0;

  // ---------------------------------------------------------------------------
  // Conexión con HomeScreen
  // ---------------------------------------------------------------------------

  void attachDelegate(PlaybackDelegate delegate) => _delegate = delegate;

  void detachDelegate(PlaybackDelegate delegate) {
    if (identical(_delegate, delegate)) _delegate = null;
  }

  /// Llamar cada vez que cambia el reproductor activo (incluido el crossfade).
  void bindPlayer(AudioPlayer player) {
    if (identical(_player, player)) return;
    _eventSub?.cancel();
    _player = player;
    _eventSub = player.playbackEventStream.listen(_publish, onError: (Object _) {});
    _publish(player.playbackEvent);
  }

  /// Llamar cada vez que cambia la canción actual.
  Future<void> setCurrentSong(SongModel? song) async {
    final token = ++_songToken;
    if (song == null) {
      mediaItem.add(null);
      return;
    }
    final meta = await SongMetadataStorage.loadAll();
    if (token != _songToken) return; // llegó una canción más nueva

    final labels = resolveSongLabels(songId: song.id, rawTitle: song.title, rawArtist: song.artist, overrides: meta);

    mediaItem.add(
      MediaItem(
        id: '${_songPrefix}now/${song.id}',
        title: labels.songTitle,
        artist: labels.performer,
        album: song.album,
        duration: song.duration != null ? Duration(milliseconds: song.duration!) : null,
      ),
    );
  }

  // ---------------------------------------------------------------------------
  // Estado de reproducción -> notificación, pantalla de bloqueo y Android Auto
  // ---------------------------------------------------------------------------

  void _publish(PlaybackEvent event) {
    final p = _player;
    if (p == null) return;

    playbackState.add(
      PlaybackState(
        controls: [MediaControl.skipToPrevious, if (p.playing) MediaControl.pause else MediaControl.play, MediaControl.skipToNext],
        // systemActions: const {MediaAction.seek, MediaAction.seekForward, MediaAction.seekBackward},
        systemActions: const {MediaAction.seek},
        androidCompactActionIndices: const [0, 1, 2],
        processingState: switch (p.processingState) {
          ProcessingState.idle => AudioProcessingState.idle,
          ProcessingState.loading => AudioProcessingState.loading,
          ProcessingState.buffering => AudioProcessingState.buffering,
          ProcessingState.ready => AudioProcessingState.ready,
          // Entre un tema y el siguiente HomeScreen carga la nueva pista;
          // evitamos mostrar "completed" para que el servicio no parpadee.
          ProcessingState.completed => AudioProcessingState.ready,
        },
        playing: p.playing,
        updatePosition: p.position,
        bufferedPosition: p.bufferedPosition,
        speed: p.speed,
      ),
    );
  }

  // ---------------------------------------------------------------------------
  // Controles (teclas del coche, notificación, Google Assistant)
  // ---------------------------------------------------------------------------

  @override
  Future<void> play() async {
    await _delegate?.onPlay();
  }

  @override
  Future<void> pause() async {
    await _delegate?.onPause();
  }

  @override
  Future<void> stop() async {
    await _delegate?.onStop();
    playbackState.add(playbackState.value.copyWith(processingState: AudioProcessingState.idle, playing: false));
  }

  @override
  Future<void> skipToNext() async {
    await _delegate?.onSkipNext();
  }

  @override
  Future<void> skipToPrevious() async {
    await _delegate?.onSkipPrevious();
  }

  @override
  Future<void> seek(Duration position) async {
    await _delegate?.onSeek(position);
  }

  // ---------------------------------------------------------------------------
  // Navegador de Android Auto
  //
  //   root
  //   ├── songs                    -> song/all/<id>
  //   └── playlists
  //        └── playlist/<id>       -> song/<playlistId>/<id>
  // ---------------------------------------------------------------------------

  @override
  Future<List<MediaItem>> getChildren(String parentMediaId, [Map<String, dynamic>? options]) async {
    final d = _delegate;
    if (d == null) return [];

    if (parentMediaId == AudioService.browsableRootId) {
      return [
        MediaItem(id: _songsId, title: 'Canciones', playable: false),
        MediaItem(id: _playlistsId, title: 'Playlists', playable: false),
      ];
    }

    if (parentMediaId == _songsId) {
      final meta = await SongMetadataStorage.loadAll();
      return d.songs().take(autoListLimit).map((s) => _songItem(s, 'all', meta)).toList();
    }

    if (parentMediaId == _playlistsId) {
      return d
          .playlists()
          .map(
            (p) => MediaItem(id: '$_playlistPrefix${p.id}', title: p.name, displaySubtitle: '${p.songIds.length} temas', playable: false),
          )
          .toList();
    }

    if (parentMediaId.startsWith(_playlistPrefix)) {
      final playlistId = parentMediaId.substring(_playlistPrefix.length);
      final songs = _songsOfPlaylist(d, playlistId);
      final meta = await SongMetadataStorage.loadAll();
      return songs.take(autoListLimit).map((s) => _songItem(s, playlistId, meta)).toList();
    }

    return [];
  }

  @override
  Future<void> playFromMediaId(String mediaId, [Map<String, dynamic>? extras]) async {
    final d = _delegate;
    if (d == null || !mediaId.startsWith(_songPrefix)) return;

    // song/<contexto>/<songId>
    final rest = mediaId.substring(_songPrefix.length);
    final cut = rest.lastIndexOf('/');
    if (cut < 0) return;
    final context = rest.substring(0, cut);
    final songId = int.tryParse(rest.substring(cut + 1));
    if (songId == null) return;

    List<SongModel> queue;
    String? label;
    if (context == 'all') {
      queue = d.songs();
      label = null;
    } else {
      queue = _songsOfPlaylist(d, context);
      final matches = d.playlists().where((p) => p.id == context);
      label = matches.isEmpty ? null : matches.first.name;
    }

    final index = queue.indexWhere((s) => s.id == songId);
    if (index < 0) return;

    await d.onPlayQueue(queue, queue[index], label);
  }

  // ---------------------------------------------------------------------------
  // Búsqueda y comandos de voz ("Hey Google, pon X en Punchy")
  // ---------------------------------------------------------------------------

  @override
  Future<List<MediaItem>> search(String query, [Map<String, dynamic>? extras]) async {
    final d = _delegate;
    if (d == null) return [];
    final meta = await SongMetadataStorage.loadAll();
    return _matches(d.songs(), query).take(autoListLimit).map((s) => _songItem(s, 'all', meta)).toList();
  }

  @override
  Future<void> playFromSearch(String query, [Map<String, dynamic>? extras]) async {
    final d = _delegate;
    if (d == null) return;
    final all = d.songs();
    if (all.isEmpty) return;

    final isEmptyQuery = query.trim().isEmpty;
    final found = isEmptyQuery ? all : _matches(all, query).toList();
    if (found.isEmpty) return;

    await d.onPlayQueue(found, found.first, isEmptyQuery ? null : 'Búsqueda');
  }

  // ---------------------------------------------------------------------------
  // Utilidades
  // ---------------------------------------------------------------------------

  List<SongModel> _songsOfPlaylist(PlaybackDelegate d, String playlistId) {
    final matches = d.playlists().where((p) => p.id == playlistId);
    if (matches.isEmpty) return [];

    final byId = {for (final s in d.songs()) s.id: s};
    return [
      for (final id in matches.first.songIds)
        if (byId[id] != null) byId[id]!,
    ];
  }

  Iterable<SongModel> _matches(List<SongModel> songs, String query) {
    final q = query.trim().toLowerCase();
    if (q.isEmpty) return songs;
    return songs.where((s) => s.title.toLowerCase().contains(q) || (s.artist ?? '').toLowerCase().contains(q));
  }

  MediaItem _songItem(SongModel song, String context, Map<int, SongCustomMeta> meta) {
    final labels = resolveSongLabels(songId: song.id, rawTitle: song.title, rawArtist: song.artist, overrides: meta);
    return MediaItem(
      id: '$_songPrefix$context/${song.id}',
      title: labels.songTitle,
      artist: labels.performer,
      album: song.album,
      duration: song.duration != null ? Duration(milliseconds: song.duration!) : null,
      playable: true,
    );
  }
}
