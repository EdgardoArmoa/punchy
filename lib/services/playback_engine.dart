import 'dart:async';

import 'package:flutter/foundation.dart';
import 'package:just_audio/just_audio.dart';
import 'package:on_audio_query/on_audio_query.dart' hide PlaylistModel;
import 'package:punchy/helpers/audio_filter_helper.dart';
import 'package:punchy/helpers/crossfade_helper.dart';
import 'package:punchy/helpers/playback_queue_helper.dart';
import 'package:punchy/models/playlist_model.dart';

/// Motor de reproducción de Punchy.
///
/// Antes vivía dentro de HomeScreen (dos AudioPlayer, crossfade, cola y
/// estado). Ahora es un singleton independiente de la pantalla, así que
/// Android Auto puede usarlo aunque la app no esté abierta en el teléfono.
/// HomeScreen y el handler de audio_service son solo clientes.
class PlaybackEngine {
  PlaybackEngine._() {
    crossfade = CrossfadeController(playerA: playerA, playerB: playerB, onTrackTransitioned: _onTrackTransitioned);
    _attachPlayerStateListener(playerA);
    crossfade.reloadSettings().then((_) {
      syncCrossfadeContext();
      crossfade.startMonitoring();
    });
  }

  static final PlaybackEngine instance = PlaybackEngine._();

  // ---------------------------------------------------------------------------
  // Reproductores y crossfade
  // ---------------------------------------------------------------------------
  final AudioPlayer playerA = AudioPlayer();
  final AudioPlayer playerB = AudioPlayer();
  late final CrossfadeController crossfade;

  AudioPlayer get activePlayer => crossfade.activePlayer;

  StreamSubscription<PlayerState>? _playerStateSub;
  bool _isHandlingCompletion = false;

  // ---------------------------------------------------------------------------
  // Estado observable
  // ---------------------------------------------------------------------------
  final ValueNotifier<SongModel?> currentSongNotifier = ValueNotifier<SongModel?>(null);
  final ValueNotifier<bool> isPlayingNotifier = ValueNotifier<bool>(false);

  SongModel? get currentSong => currentSongNotifier.value;
  set currentSong(SongModel? value) => currentSongNotifier.value = value;

  bool get isPlaying => isPlayingNotifier.value;
  set isPlaying(bool value) => isPlayingNotifier.value = value;

  // ---------------------------------------------------------------------------
  // Biblioteca y cola
  // ---------------------------------------------------------------------------
  List<SongModel> songs = [];
  List<PlaylistModel> playlists = [];

  List<SongModel>? _activeQueue;
  String? activeQueueLabel;
  List<SongModel> get queue => _activeQueue ?? songs;

  void setActiveQueue(List<SongModel>? queue, String? label) {
    _activeQueue = queue;
    activeQueueLabel = label;
  }

  /// Carga la biblioteca. Con requestPermission pide el permiso (solo desde
  /// la UI). Sin él, solo carga si el permiso ya está concedido (Android Auto).
  Future<bool> loadSongs({bool requestPermission = false}) async {
    try {
      final query = OnAudioQuery();
      var granted = await query.permissionsStatus();
      if (!granted && requestPermission) {
        granted = await query.permissionsRequest();
      }
      if (!granted) return false;

      final raw = await query.querySongs(sortType: null, orderType: OrderType.ASC_OR_SMALLER, uriType: UriType.EXTERNAL, ignoreCase: true);

      // Filtra audios de WhatsApp y temas cortos (mayores a 5 segundos)
      songs = AudioFilterHelper.filterMusicLibrary(raw, minDurationMs: 5000).where((s) => !_isCallRecording(s)).toList();
      syncCrossfadeContext();
      return true;
    } catch (e) {
      debugPrint('PlaybackEngine.loadSongs: $e');
      return false;
    }
  }

  /// Grabaciones de llamadas (Samsung y otras marcas): no son música.
  static bool _isCallRecording(SongModel song) {
    final title = song.title.toLowerCase();
    final path = song.data.toLowerCase();
    return title.startsWith('grabación de llamada') ||
        title.startsWith('grabacion de llamada') ||
        title.startsWith('call recording') ||
        title.startsWith('call_recording') ||
        path.contains('/recordings/call') ||
        path.contains('/call recordings/') ||
        path.contains('/callrecordings/');
  }

  Future<void> ensureSongsLoaded() async {
    if (songs.isEmpty) await loadSongs();
  }

  Future<void> reloadPlaylists() async {
    playlists = await PlaylistStorage().loadPlaylists();
  }

  // ---------------------------------------------------------------------------
  // Listeners internos (antes en HomeScreen)
  // ---------------------------------------------------------------------------
  void syncCrossfadeContext() {
    crossfade.updateContext(
      currentSong: currentSong,
      queue: queue,
      shuffleEnabled: activePlayer.shuffleModeEnabled,
      loopMode: activePlayer.loopMode,
    );
  }

  void _onTrackTransitioned(SongModel nextSong, AudioPlayer newActivePlayer) {
    _attachPlayerStateListener(newActivePlayer);
    currentSong = nextSong;
    isPlaying = true;
    syncCrossfadeContext();
  }

  void _attachPlayerStateListener(AudioPlayer player) {
    _playerStateSub?.cancel();
    _playerStateSub = player.playerStateStream.listen((state) async {
      if (!identical(player, crossfade.activePlayer)) return;

      isPlaying = state.playing;

      if (state.processingState != ProcessingState.completed) return;
      if (crossfade.isFading) return;
      if (currentSong == null || queue.isEmpty) return;
      if (_isHandlingCompletion) return;
      _isHandlingCompletion = true;

      try {
        final nextSong = await PlaybackQueueHelper.handleTrackCompleted(
          player: player,
          queue: queue,
          currentSong: currentSong,
          shuffleEnabled: player.shuffleModeEnabled,
          loopMode: player.loopMode,
        );

        if (nextSong == null) return;
        if (!identical(player, crossfade.activePlayer)) return;

        currentSong = nextSong;
        isPlaying = true;
        syncCrossfadeContext();
      } finally {
        _isHandlingCompletion = false;
      }
    });
  }

  // ---------------------------------------------------------------------------
  // Acciones
  // ---------------------------------------------------------------------------

  /// Marca como "sonando" una canción que otra pantalla ya cargó en el reproductor.
  void setNowPlaying(SongModel song) {
    currentSong = song;
    isPlaying = true;
    syncCrossfadeContext();
  }

  /// Tocar una canción en la biblioteca (alterna play/pausa si ya es la actual).
  Future<void> playSong(SongModel song) async {
    if (song.uri == null) return;

    if (currentSong?.id == song.id) {
      await togglePlayPause();
      return;
    }

    await crossfade.cancelFade(stopStandby: true);
    await crossfade.setActivePlayer(playerA, cancelExistingFade: false);
    _attachPlayerStateListener(playerA);

    setActiveQueue(null, null); // vuelve a la biblioteca completa
    currentSong = song;
    syncCrossfadeContext();

    await playerA.setAudioSource(AudioSource.uri(Uri.parse(song.uri!)));
    unawaited(playerA.play());
  }

  /// Reproduce [song] con [queue] como cola (usado por Android Auto).
  /// [label] null = biblioteca completa.
  Future<void> playQueue(List<SongModel> queue, SongModel song, String? label) async {
    if (song.uri == null) return;

    await crossfade.cancelFade(stopStandby: true);
    await crossfade.setActivePlayer(playerA, cancelExistingFade: false);
    _attachPlayerStateListener(playerA);

    setActiveQueue(label == null ? null : queue, label);
    currentSong = song;
    isPlaying = true;
    syncCrossfadeContext();

    await playerA.setAudioSource(AudioSource.uri(Uri.parse(song.uri!)));
    unawaited(playerA.play());
  }

  Future<void> play() async {
    if (currentSong == null) return;
    unawaited(activePlayer.play());
  }

  Future<void> pause() => activePlayer.pause();

  Future<void> togglePlayPause() async {
    if (currentSong == null) return;
    if (activePlayer.playing) {
      await activePlayer.pause();
    } else {
      unawaited(activePlayer.play());
    }
  }

  Future<void> seek(Duration position) => activePlayer.seek(position);

  Future<void> skipNext() async {
    final current = currentSong;
    final q = queue;
    if (current == null || q.isEmpty) return;

    await crossfade.cancelFade(stopStandby: true);

    final index = q.indexWhere((s) => s.id == current.id);
    final next = q[(index >= 0 && index < q.length - 1) ? index + 1 : 0];
    await _loadAndPlayOnActive(next);
  }

  Future<void> skipPrevious() async {
    final current = currentSong;
    final q = queue;
    if (current == null || q.isEmpty) return;

    // Si ya avanzó más de 3 s, "anterior" reinicia el tema actual.
    if (activePlayer.position > const Duration(seconds: 3)) {
      await activePlayer.seek(Duration.zero);
      return;
    }

    await crossfade.cancelFade(stopStandby: true);

    final index = q.indexWhere((s) => s.id == current.id);
    final prev = q[index > 0 ? index - 1 : q.length - 1];
    await _loadAndPlayOnActive(prev);
  }

  Future<void> _loadAndPlayOnActive(SongModel song) async {
    if (song.uri == null) return;
    final player = activePlayer;

    currentSong = song;
    isPlaying = true;
    syncCrossfadeContext();

    await player.setAudioSource(AudioSource.uri(Uri.parse(song.uri!)));
    unawaited(player.play());
  }
}
