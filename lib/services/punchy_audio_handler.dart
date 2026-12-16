import 'dart:async';

import 'package:audio_service/audio_service.dart';
import 'package:flutter/foundation.dart' show debugPrint;
import 'package:just_audio/just_audio.dart';
import 'package:on_audio_query/on_audio_query.dart' hide PlaylistModel;
import 'package:punchy/models/song_custom_meta.dart';
import 'package:punchy/services/auto_artwork.dart';
import 'package:punchy/services/playback_engine.dart';

/// Handler global. Se inicializa una vez en main() con [initPunchyAudio].
late PunchyAudioHandler punchyAudioHandler;

Future<void> initPunchyAudio() async {
  PlaybackEngine.instance; // crea los reproductores antes que el handler
  punchyAudioHandler = await AudioService.init(
    builder: () => PunchyAudioHandler(),
    config: const AudioServiceConfig(
      androidNotificationChannelId: 'com.punchy.app.playback',
      androidNotificationChannelName: 'Reproducción de Punchy',
      androidStopForegroundOnPause: true,
    ),
  );
}

/// Puente entre [PlaybackEngine] y Android (notificación, pantalla de bloqueo,
/// Android Auto). No reproduce nada por su cuenta: solo traduce.
class PunchyAudioHandler extends BaseAudioHandler with SeekHandler {
  /// Android Auto recorta las listas largas; mantenemos un tope razonable.
  static const int autoListLimit = 100;

  static const String _songsId = 'songs';
  static const String _playlistsId = 'playlists';
  static const String _playlistPrefix = 'playlist/';
  static const String _songPrefix = 'song/';

  final PlaybackEngine _engine = PlaybackEngine.instance;

  AudioPlayer? _player;
  StreamSubscription<PlaybackEvent>? _eventSub;
  int _songToken = 0;

  PunchyAudioHandler() {
    _bindPlayer(_engine.activePlayer);
    _engine.crossfade.activePlayerListenable.addListener(() => _bindPlayer(_engine.activePlayer));
    _engine.currentSongNotifier.addListener(() => setCurrentSong(_engine.currentSong));
    if (_engine.currentSong != null) setCurrentSong(_engine.currentSong);
  }

  // ---------------------------------------------------------------------------
  // Seguimiento del motor
  // ---------------------------------------------------------------------------

  /// El reproductor activo cambia en cada crossfade: seguimos al nuevo.
  void _bindPlayer(AudioPlayer player) {
    if (identical(_player, player)) return;
    _eventSub?.cancel();
    _player = player;
    _eventSub = player.playbackEventStream.listen(_publish, onError: (Object _) {});
    _publish(player.playbackEvent);
  }

  Future<void> setCurrentSong(SongModel? song) async {
    final token = ++_songToken;
    if (song == null) {
      mediaItem.add(null);
      return;
    }

    final meta = await SongMetadataStorage.loadAll();
    if (token != _songToken) return; // llegó una canción más nueva

    final labels = resolveSongLabels(songId: song.id, rawTitle: song.title, rawArtist: song.artist, overrides: meta);

    final item = MediaItem(
      id: '${_songPrefix}now/${song.id}',
      title: labels.songTitle,
      artist: labels.performer,
      album: song.album,
      duration: song.duration != null ? Duration(milliseconds: song.duration!) : null,
    );
    mediaItem.add(item); // primero título y artista, sin esperar la carátula

    final art = await AutoArtwork.forSong(song, meta);
    if (token != _songToken || art == null) return;

    // audio_service no sabe descargar content://, así que le dejamos la imagen
    // en su caché: así también la usa la notificación del teléfono.
    try {
      await AudioService.cacheManager.putFile(art.uri.toString(), await art.file.readAsBytes(), fileExtension: 'jpg');
    } catch (e) {
      debugPrint('Handler: no se pudo guardar la portada en la caché de audio_service: $e');
    }
    if (token != _songToken) return;

    mediaItem.add(item.copyWith(artUri: art.uri));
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
        systemActions: const {MediaAction.seek},
        androidCompactActionIndices: const [0, 1, 2],
        processingState: switch (p.processingState) {
          ProcessingState.idle => AudioProcessingState.idle,
          ProcessingState.loading => AudioProcessingState.loading,
          ProcessingState.buffering => AudioProcessingState.buffering,
          ProcessingState.ready => AudioProcessingState.ready,
          // Entre un tema y el siguiente el motor carga la nueva pista;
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
  Future<void> play() => _engine.play();

  @override
  Future<void> pause() => _engine.pause();

  @override
  Future<void> stop() async {
    await _engine.pause();
    playbackState.add(playbackState.value.copyWith(processingState: AudioProcessingState.idle, playing: false));
  }

  @override
  Future<void> skipToNext() => _engine.skipNext();

  @override
  Future<void> skipToPrevious() => _engine.skipPrevious();

  @override
  Future<void> seek(Duration position) => _engine.seek(position);

  // ---------------------------------------------------------------------------
  // Navegador de Android Auto
  //
  //   root
  //   ├── songs                    -> song/all/<id>
  //   └── playlists
  //        └── playlist/<id>       -> song/<playlistId>/<id>
  //
  // Funciona con la app cerrada: el motor carga la biblioteca y las
  // playlists por su cuenta (el permiso de audio ya debe estar concedido).
  // ---------------------------------------------------------------------------

  @override
  Future<List<MediaItem>> getChildren(String parentMediaId, [Map<String, dynamic>? options]) async {
    if (parentMediaId == AudioService.browsableRootId) {
      return [
        MediaItem(id: _songsId, title: 'Canciones', playable: false),
        MediaItem(id: _playlistsId, title: 'Playlists', playable: false),
      ];
    }

    await _engine.ensureSongsLoaded();

    if (parentMediaId == _songsId) {
      final meta = await SongMetadataStorage.loadAll();
      return _songItems(_engine.songs.take(autoListLimit).toList(), 'all', meta);
    }

    if (parentMediaId == _playlistsId) {
      await _engine.reloadPlaylists();
      return [
        for (final p in _engine.playlists)
          MediaItem(
            id: '$_playlistPrefix${p.id}',
            title: p.name,
            displaySubtitle: '${p.songIds.length} temas',
            artUri: await AutoArtwork.forPlaylist(p),
            playable: false,
          ),
      ];
    }

    if (parentMediaId.startsWith(_playlistPrefix)) {
      await _engine.reloadPlaylists();
      final playlistId = parentMediaId.substring(_playlistPrefix.length);
      final meta = await SongMetadataStorage.loadAll();
      return _songItems(_songsOfPlaylist(playlistId).take(autoListLimit).toList(), playlistId, meta);
    }

    return [];
  }

  @override
  Future<void> playFromMediaId(String mediaId, [Map<String, dynamic>? extras]) async {
    if (!mediaId.startsWith(_songPrefix)) return;

    // song/<contexto>/<songId>
    final rest = mediaId.substring(_songPrefix.length);
    final cut = rest.lastIndexOf('/');
    if (cut < 0) return;
    final context = rest.substring(0, cut);
    final songId = int.tryParse(rest.substring(cut + 1));
    if (songId == null) return;

    await _engine.ensureSongsLoaded();

    List<SongModel> queue;
    String? label;
    if (context == 'all') {
      queue = _engine.songs;
      label = null;
    } else {
      await _engine.reloadPlaylists();
      queue = _songsOfPlaylist(context);
      final matches = _engine.playlists.where((p) => p.id == context);
      label = matches.isEmpty ? null : matches.first.name;
    }

    final index = queue.indexWhere((s) => s.id == songId);
    if (index < 0) return;

    await _engine.playQueue(queue, queue[index], label);
  }

  // ---------------------------------------------------------------------------
  // Búsqueda y comandos de voz ("Hey Google, pon X en Punchy")
  // ---------------------------------------------------------------------------

  @override
  Future<List<MediaItem>> search(String query, [Map<String, dynamic>? extras]) async {
    await _engine.ensureSongsLoaded();
    final meta = await SongMetadataStorage.loadAll();
    return _songItems(_matches(_engine.songs, query).take(autoListLimit).toList(), 'all', meta);
  }

  @override
  Future<void> playFromSearch(String query, [Map<String, dynamic>? extras]) async {
    await _engine.ensureSongsLoaded();
    final all = _engine.songs;
    if (all.isEmpty) return;

    final isEmptyQuery = query.trim().isEmpty;
    final found = isEmptyQuery ? all : _matches(all, query).toList();
    if (found.isEmpty) return;

    await _engine.playQueue(found, found.first, isEmptyQuery ? null : 'Búsqueda');
  }

  // ---------------------------------------------------------------------------
  // Utilidades
  // ---------------------------------------------------------------------------

  List<SongModel> _songsOfPlaylist(String playlistId) {
    final matches = _engine.playlists.where((p) => p.id == playlistId);
    if (matches.isEmpty) return [];

    final byId = {for (final s in _engine.songs) s.id: s};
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

  Future<List<MediaItem>> _songItems(List<SongModel> songs, String context, Map<int, SongCustomMeta> meta) async {
    final arts = await AutoArtwork.forSongs(songs, meta);
    return [for (final s in songs) _songItem(s, context, meta, arts[s.id])];
  }

  MediaItem _songItem(SongModel song, String context, Map<int, SongCustomMeta> meta, Uri? art) {
    final labels = resolveSongLabels(songId: song.id, rawTitle: song.title, rawArtist: song.artist, overrides: meta);
    return MediaItem(
      id: '$_songPrefix$context/${song.id}',
      title: labels.songTitle,
      artist: labels.performer,
      album: song.album,
      duration: song.duration != null ? Duration(milliseconds: song.duration!) : null,
      artUri: art,
      playable: true,
    );
  }
}
