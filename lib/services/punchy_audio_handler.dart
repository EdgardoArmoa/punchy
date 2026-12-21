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

// -----------------------------------------------------------------------------
// Utilidades de texto para ordenar y agrupar
// -----------------------------------------------------------------------------

/// Minúsculas y sin tildes, para ordenar y agrupar ("Ángel" junto a "Angel").
String _fold(String input) {
  const from = 'áàäâãåéèëêíìïîóòöôõúùüûñç';
  const to = 'aaaaaaeeeeiiiiooooouuuunc';
  final buffer = StringBuffer();
  for (final rune in input.toLowerCase().trim().runes) {
    final ch = String.fromCharCode(rune);
    final i = from.indexOf(ch);
    buffer.write(i >= 0 ? to[i] : ch);
  }
  return buffer.toString();
}

/// Letra inicial de una clave ya plegada con [_fold]. Números y símbolos van a '#'.
String _letterOf(String foldedKey) {
  final t = foldedKey.replaceFirst(RegExp(r'^[^a-z0-9]+'), '');
  if (t.isEmpty) return '#';
  final c = t[0];
  return RegExp(r'[a-z]').hasMatch(c) ? c.toUpperCase() : '#';
}

/// Un tema con sus textos ya resueltos (nombre e intérprete editados por el usuario).
class _Entry {
  final SongModel song;
  final String title;
  final String artist;
  final String titleKey;

  _Entry(this.song, this.title, this.artist) : titleKey = _fold(title);
}

/// Un artista o un álbum con sus temas.
class _Group {
  final String key;
  final String name;
  final List<_Entry> entries = [];

  _Group(this.key, this.name);
}

/// Puente entre [PlaybackEngine] y Android (notificación, pantalla de bloqueo,
/// Android Auto). No reproduce nada por su cuenta: solo traduce.
class PunchyAudioHandler extends BaseAudioHandler with SeekHandler {
  /// Android Auto recorta las listas largas; mantenemos un tope razonable.
  /// Si una lista tiene más elementos, se divide por letra inicial.
  static const int autoListLimit = 100;

  static const String _songsId = 'songs';
  static const String _playlistsId = 'playlists';
  static const String _artistsId = 'artists';
  static const String _albumsId = 'albums';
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

    final Map<int, SongCustomMeta> meta = await SongMetadataStorage.loadAll();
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
  //   ├── songs                      -> song/lib/<id>
  //   │    └── songs/letter/<L>      (solo si hay más de 100 temas)
  //   ├── playlists
  //   │    └── playlist/<id>         -> song/<playlistId>/<id>
  //   ├── artists
  //   │    ├── artists/letter/<L>    (solo si hay más de 100 artistas)
  //   │    └── artist/<clave>        -> song/artist:<clave>/<id>
  //   └── albums
  //        ├── albums/letter/<L>     (solo si hay más de 100 álbumes)
  //        └── album/<clave>         -> song/album:<clave>/<id>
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
        MediaItem(id: _artistsId, title: 'Artistas', playable: false),
        MediaItem(id: _albumsId, title: 'Álbumes', playable: false),
      ];
    }

    final parts = parentMediaId.split('/');
    final kind = parts.first;

    if (kind == 'playlists' || kind == 'playlist') return _browsePlaylists(parts);

    await _engine.ensureSongsLoaded();
    final Map<int, SongCustomMeta> meta = await SongMetadataStorage.loadAll();
    final entries = _entriesOf(_engine.songs, meta);

    switch (kind) {
      case 'songs':
        return _browseSongs(parts, entries, meta);
      case 'artists':
        return _browseGroups('artist', parts, _groupBy(entries, (e) => e.artist), meta);
      case 'albums':
        return _browseGroups('album', parts, _groupBy(entries, (e) => e.song.album ?? ''), meta);
      case 'artist':
      case 'album':
        if (parts.length < 2) return [];
        final found = _groupSongs(kind, Uri.decodeComponent(parts[1]), entries);
        if (found == null) return [];
        return _songItems(found.songs.take(autoListLimit).toList(), '$kind:${parts[1]}', meta);
    }
    return [];
  }

  Future<List<MediaItem>> _browsePlaylists(List<String> parts) async {
    await _engine.reloadPlaylists();

    if (parts.first == 'playlists') {
      return [
        for (final p in _engine.playlists)
          MediaItem(
            id: 'playlist/${p.id}',
            title: p.name,
            displaySubtitle: '${p.songIds.length} temas',
            artUri: await AutoArtwork.forPlaylist(p),
            playable: false,
          ),
      ];
    }

    await _engine.ensureSongsLoaded();
    final Map<int, SongCustomMeta> meta = await SongMetadataStorage.loadAll();
    final playlistId = parts.sublist(1).join('/');
    return _songItems(_songsOfPlaylist(playlistId).take(autoListLimit).toList(), playlistId, meta);
  }

  Future<List<MediaItem>> _browseSongs(List<String> parts, List<_Entry> entries, Map<int, SongCustomMeta> meta) async {
    final sorted = [...entries]..sort((a, b) => a.titleKey.compareTo(b.titleKey));

    if (parts.length == 1) {
      if (sorted.length <= autoListLimit) {
        return _songItems([for (final e in sorted) e.song], 'lib', meta);
      }
      return _letterItems(_songsId, _countByLetter(sorted.map((e) => e.titleKey)), 'temas');
    }

    if (parts.length == 3 && parts[1] == 'letter') {
      final letter = Uri.decodeComponent(parts[2]);
      final inLetter = sorted.where((e) => _letterOf(e.titleKey) == letter).take(autoListLimit);
      return _songItems([for (final e in inLetter) e.song], 'lib', meta);
    }
    return [];
  }

  /// Artistas o álbumes: lista directa, o por letra si son demasiados.
  Future<List<MediaItem>> _browseGroups(String kind, List<String> parts, List<_Group> groups, Map<int, SongCustomMeta> meta) async {
    final listId = kind == 'artist' ? _artistsId : _albumsId;

    if (parts.length == 1) {
      if (groups.length <= autoListLimit) return _groupItems(kind, groups, meta);
      return _letterItems(listId, _countByLetter(groups.map((g) => g.key)), kind == 'artist' ? 'artistas' : 'álbumes');
    }

    if (parts.length == 3 && parts[1] == 'letter') {
      final letter = Uri.decodeComponent(parts[2]);
      final inLetter = groups.where((g) => _letterOf(g.key) == letter).take(autoListLimit).toList();
      return _groupItems(kind, inLetter, meta);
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
    } else if (context == 'lib') {
      // Biblioteca ordenada alfabéticamente: al terminar un tema sigue el siguiente.
      final Map<int, SongCustomMeta> meta = await SongMetadataStorage.loadAll();
      final sorted = _entriesOf(_engine.songs, meta)..sort((a, b) => a.titleKey.compareTo(b.titleKey));
      queue = [for (final e in sorted) e.song];
      label = 'Canciones';
    } else if (context.startsWith('artist:') || context.startsWith('album:')) {
      final kind = context.startsWith('artist:') ? 'artist' : 'album';
      final key = Uri.decodeComponent(context.substring(kind.length + 1));
      final Map<int, SongCustomMeta> meta = await SongMetadataStorage.loadAll();
      final found = _groupSongs(kind, key, _entriesOf(_engine.songs, meta));
      if (found == null) return;
      queue = found.songs;
      label = found.name;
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
    final Map<int, SongCustomMeta> meta = await SongMetadataStorage.loadAll();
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

  List<_Entry> _entriesOf(List<SongModel> songs, Map<int, SongCustomMeta> meta) {
    return [
      for (final s in songs)
        () {
          final labels = resolveSongLabels(songId: s.id, rawTitle: s.title, rawArtist: s.artist, overrides: meta);
          return _Entry(s, labels.songTitle, labels.performer);
        }(),
    ];
  }

  /// Agrupa temas por artista o álbum (sin distinguir mayúsculas ni tildes).
  List<_Group> _groupBy(List<_Entry> entries, String Function(_Entry) nameOf) {
    final map = <String, _Group>{};
    for (final e in entries) {
      final name = nameOf(e).trim();
      if (name.isEmpty) continue;
      final key = _fold(name);
      map.putIfAbsent(key, () => _Group(key, name)).entries.add(e);
    }
    return map.values.toList()..sort((a, b) => a.key.compareTo(b.key));
  }

  /// Temas de un artista o álbum. Los álbumes van en orden de pista.
  ({String name, List<SongModel> songs})? _groupSongs(String kind, String key, List<_Entry> entries) {
    final groups = _groupBy(entries, kind == 'artist' ? (e) => e.artist : (e) => e.song.album ?? '');
    for (final g in groups) {
      if (g.key != key) continue;
      final list = [...g.entries];
      if (kind == 'album') {
        list.sort((a, b) {
          final byTrack = (a.song.track ?? 0).compareTo(b.song.track ?? 0);
          return byTrack != 0 ? byTrack : a.titleKey.compareTo(b.titleKey);
        });
      } else {
        list.sort((a, b) => a.titleKey.compareTo(b.titleKey));
      }
      return (name: g.name, songs: [for (final e in list) e.song]);
    }
    return null;
  }

  Map<String, int> _countByLetter(Iterable<String> foldedKeys) {
    final counts = <String, int>{};
    for (final k in foldedKeys) {
      final l = _letterOf(k);
      counts[l] = (counts[l] ?? 0) + 1;
    }
    return counts;
  }

  List<MediaItem> _letterItems(String listId, Map<String, int> counts, String unit) {
    final letters = counts.keys.toList()
      ..sort((a, b) {
        if (a == '#') return 1; // los símbolos al final
        if (b == '#') return -1;
        return a.compareTo(b);
      });
    return [
      for (final l in letters)
        MediaItem(id: '$listId/letter/${Uri.encodeComponent(l)}', title: l, displaySubtitle: '${counts[l]} $unit', playable: false),
    ];
  }

  Future<List<MediaItem>> _groupItems(String kind, List<_Group> groups, Map<int, SongCustomMeta> meta) async {
    // La miniatura de un artista o álbum es la portada de su primer tema.
    final arts = await AutoArtwork.forSongs([for (final g in groups) g.entries.first.song], meta);
    return [
      for (final g in groups)
        MediaItem(
          id: '$kind/${Uri.encodeComponent(g.key)}',
          title: g.name,
          displaySubtitle: '${g.entries.length} temas',
          artUri: arts[g.entries.first.song.id],
          playable: false,
        ),
    ];
  }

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
