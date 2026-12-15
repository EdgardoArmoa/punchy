import 'dart:async';

import 'package:flutter/material.dart';
import 'package:just_audio/just_audio.dart';
import 'package:on_audio_query/on_audio_query.dart' hide PlaylistModel;
import 'package:punchy/helpers/audio_filter_helper.dart';
import 'package:punchy/helpers/crossfade_helper.dart';
import 'package:punchy/helpers/playback_queue_helper.dart';
import 'package:punchy/helpers/skip_next_song.dart';
import 'package:punchy/models/playlist_model.dart';
import 'package:punchy/screens/create_playlist_screen.dart';
import 'package:punchy/screens/playlist_detail_screen.dart';
import 'package:punchy/services/punchy_audio_handler.dart';
import 'package:punchy/tabs/home_tab.dart';
import 'package:punchy/tabs/playlists_tab.dart';
import 'package:punchy/tabs/search_tab.dart';
import 'package:punchy/theme/punchy_colors.dart';
import 'package:punchy/widgets/appbar.dart';
import 'package:punchy/widgets/drawer.dart';
import 'package:punchy/widgets/mini_player.dart';
import 'package:punchy/widgets/punchy_bottom_nav.dart';

class HomeScreen extends StatefulWidget {
  const HomeScreen({super.key});

  @override
  State<HomeScreen> createState() => _HomeScreenState();
}

class _HomeScreenState extends State<HomeScreen> {
  // Evitar que el relevo se dispare dos veces
  bool _isHandlingCompletion = false;

  // Crossfade
  final AudioPlayer _playerA = AudioPlayer();
  final AudioPlayer _playerB = AudioPlayer();
  CrossfadeController? _crossfadeController;
  StreamSubscription<PlayerState>? _playerStateSub;

  // Puente hacia el servicio de medios (notificación / Android Auto)
  late final PlaybackDelegate _autoDelegate;

  AudioPlayer get _audioPlayer => _crossfadeController?.activePlayer ?? _playerA;

  int _currentIndex = 0;

  final OnAudioQuery _audioQuery = OnAudioQuery();

  final TextEditingController _searchController = TextEditingController();
  String _searchQuery = '';

  final PlaylistStorage _playlistStorage = PlaylistStorage();
  List<PlaylistModel> _playlists = [];

  bool _hasPermission = false;
  bool _isLoading = true;

  List<SongModel> _songs = [];
  final ValueNotifier<SongModel?> _currentSongNotifier = ValueNotifier<SongModel?>(null);

  List<SongModel>? _activeQueue;
  String? _activeQueueLabel;
  List<SongModel> get _queue => _activeQueue ?? _songs;

  void _setActiveQueue(List<SongModel>? queue, String? label) {
    _activeQueue = queue;
    _activeQueueLabel = label;
  }

  SongModel? get _currentSong => _currentSongNotifier.value;
  set _currentSong(SongModel? value) => _currentSongNotifier.value = value;
  bool _isPlaying = false;

  void _syncCrossfadeContext() {
    _crossfadeController?.updateContext(
      currentSong: _currentSong,
      queue: _queue,
      shuffleEnabled: _audioPlayer.shuffleModeEnabled,
      loopMode: _audioPlayer.loopMode,
    );
  }

  void _attachPlayerStateListener(AudioPlayer player) {
    punchyAudioHandler.bindPlayer(player);
    _playerStateSub?.cancel();
    _playerStateSub = player.playerStateStream.listen((state) async {
      if (!mounted) return;

      final activePlayer = _crossfadeController?.activePlayer ?? _audioPlayer;
      if (!identical(player, activePlayer)) return;

      setState(() {
        _isPlaying = state.playing;
      });

      if (state.processingState != ProcessingState.completed) return;

      if (_crossfadeController?.isFading == true) return;

      if (_currentSong == null || _queue.isEmpty) return;
      if (_isHandlingCompletion) return;
      _isHandlingCompletion = true;

      try {
        final nextSong = await PlaybackQueueHelper.handleTrackCompleted(
          player: player,
          queue: _queue,
          currentSong: _currentSong,
          shuffleEnabled: player.shuffleModeEnabled,
          loopMode: player.loopMode,
        );

        if (!mounted || nextSong == null) return;

        // Verificamos de nuevo que sigamos en el reproductor activo antes de actualizar estado
        final currentActive = _crossfadeController?.activePlayer ?? _audioPlayer;
        if (!identical(player, currentActive)) return;

        setState(() {
          _currentSong = nextSong;
          _isPlaying = true;
        });
        _syncCrossfadeContext();
      } finally {
        _isHandlingCompletion = false;
      }
    });
  }

  @override
  void initState() {
    super.initState();

    _crossfadeController = CrossfadeController(
      playerA: _playerA,
      playerB: _playerB,
      onTrackTransitioned: (nextSong, newActivePlayer) {
        if (!mounted) return;
        _attachPlayerStateListener(newActivePlayer);

        setState(() {
          _currentSong = nextSong;
          _isPlaying = true;
        });
        _syncCrossfadeContext();
      },
    );

    _autoDelegate = PlaybackDelegate(
      onPlay: () => _audioPlayer.play(),
      onPause: () => _audioPlayer.pause(),
      onStop: () => _audioPlayer.pause(),
      onSkipNext: _skipNextSong,
      onSkipPrevious: _skipPreviousSong,
      onSeek: (position) => _audioPlayer.seek(position),
      onPlayQueue: _playQueueFromAuto,
      songs: () => _songs,
      playlists: () => _playlists,
    );
    punchyAudioHandler.attachDelegate(_autoDelegate);
    _currentSongNotifier.addListener(_publishCurrentSong);

    _attachPlayerStateListener(_playerA);

    _crossfadeController!.reloadSettings().then((_) {
      if (!mounted) return;
      _syncCrossfadeContext();
      _crossfadeController!.startMonitoring();
    });

    _initAudio();
    _loadPlaylists();
  }

  @override
  void dispose() {
    _currentSongNotifier.removeListener(_publishCurrentSong);
    punchyAudioHandler.detachDelegate(_autoDelegate);
    _playerStateSub?.cancel();
    _crossfadeController?.dispose();
    _searchController.dispose();
    _currentSongNotifier.dispose(); // ← NUEVO
    super.dispose();
  }

  // Mostrar el botón siguiente en el MiniPlayer
  Future<void> _skipNextSong() async {
    final current = _currentSong;
    if (current == null || _queue.isEmpty) return;

    await _crossfadeController?.cancelFade(stopStandby: true);

    final nextSong = await playNextSong(audioPlayer: _audioPlayer, currentSong: current, queue: _queue); // ← era _songs

    if (nextSong == null || !mounted) return;

    setState(() {
      _currentSong = nextSong;
      _isPlaying = true;
    });
    _syncCrossfadeContext();
  }

  void _publishCurrentSong() {
    punchyAudioHandler.setCurrentSong(_currentSong);
  }

  // Botón "anterior" (notificación / coche): si ya pasaron 3 s reinicia el tema.
  Future<void> _skipPreviousSong() async {
    final current = _currentSong;
    if (current == null || _queue.isEmpty) return;

    if (_audioPlayer.position > const Duration(seconds: 3)) {
      await _audioPlayer.seek(Duration.zero);
      return;
    }

    await _crossfadeController?.cancelFade(stopStandby: true);

    final index = _queue.indexWhere((s) => s.id == current.id);
    final prev = _queue[index > 0 ? index - 1 : _queue.length - 1];
    if (prev.uri == null) return;

    final player = _audioPlayer;
    await player.setAudioSource(AudioSource.uri(Uri.parse(prev.uri!)));
    if (!mounted) return;

    setState(() {
      _currentSong = prev;
      _isPlaying = true;
    });
    _syncCrossfadeContext();
    unawaited(player.play());
  }

  // Reproducir una canción con su cola, pedido desde el coche o por voz.
  Future<void> _playQueueFromAuto(List<SongModel> queue, SongModel song, String? label) async {
    if (song.uri == null || !mounted) return;

    await _crossfadeController?.cancelFade(stopStandby: true);
    await _crossfadeController?.setActivePlayer(_playerA, cancelExistingFade: false);
    _attachPlayerStateListener(_playerA);

    _setActiveQueue(label == null ? null : queue, label);

    setState(() {
      _currentSong = song;
      _isPlaying = true;
    });
    _syncCrossfadeContext();

    await _playerA.setAudioSource(AudioSource.uri(Uri.parse(song.uri!)));
    unawaited(_playerA.play());
  }

  Future<void> _initAudio() async {
    setState(() => _isLoading = true);

    bool granted = await _audioQuery.permissionsStatus();
    if (!granted) {
      granted = await _audioQuery.permissionsRequest();
    }

    if (!mounted) return;

    if (!granted) {
      setState(() {
        _hasPermission = false;
        _isLoading = false;
      });
      return;
    }

    final songs = await _audioQuery.querySongs(
      sortType: null,
      orderType: OrderType.ASC_OR_SMALLER,
      uriType: UriType.EXTERNAL,
      ignoreCase: true,
    );

    // Filtra audios de WhatsApp y temas cortos (mayores a 5 segundos)
    final filteredSongs = AudioFilterHelper.filterMusicLibrary(songs, minDurationMs: 5000);

    if (!mounted) return;
    setState(() {
      _hasPermission = true;
      _songs = filteredSongs;
      _isLoading = false;
    });
    _syncCrossfadeContext();
  }

  Future<void> _loadPlaylists() async {
    final loaded = await _playlistStorage.loadPlaylists();
    if (!mounted) return;
    setState(() {
      _playlists = loaded;
    });
  }

  Future<void> _playSong(SongModel song) async {
    if (song.uri == null) return;

    try {
      if (_currentSong?.id == song.id) {
        if (_audioPlayer.playing) {
          await _audioPlayer.pause();
        } else {
          await _audioPlayer.play();
        }
        return;
      }

      await _crossfadeController?.cancelFade(stopStandby: true);
      await _crossfadeController?.setActivePlayer(_playerA, cancelExistingFade: false);
      _attachPlayerStateListener(_playerA);

      _setActiveQueue(null, null); // ← NUEVO: vuelve a la biblioteca completa

      setState(() {
        _currentSong = song;
      });

      _crossfadeController?.updateContext(
        currentSong: song,
        queue: _queue, // ← era _songs
        shuffleEnabled: _playerA.shuffleModeEnabled,
        loopMode: _playerA.loopMode,
      );

      await _playerA.setAudioSource(AudioSource.uri(Uri.parse(song.uri!)));
      await _playerA.play();
    } catch (e) {
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text('No se pudo reproducir la pista: $e')));
    }
  }

  Future<void> _togglePlayPause() async {
    if (_currentSong == null) return;
    if (_audioPlayer.playing) {
      await _audioPlayer.pause();
    } else {
      await _audioPlayer.play();
    }
  }

  String _formatDuration(int? milliseconds) {
    if (milliseconds == null || milliseconds <= 0) return '0:00';
    final totalSeconds = milliseconds ~/ 1000;
    final minutes = totalSeconds ~/ 60;
    final seconds = totalSeconds % 60;
    return '$minutes:${seconds.toString().padLeft(2, '0')}';
  }

  Future<void> _openPlaylist(PlaylistModel playlist) async {
    await Navigator.of(context).push(
      MaterialPageRoute(
        builder: (_) => PlaylistDetailScreen(
          playlist: playlist,
          allSongs: _songs,
          audioPlayer: _audioPlayer,
          activePlayerListenable: _crossfadeController!.activePlayerListenable,
          currentSongListenable: _currentSongNotifier,
          currentSong: _currentSong,
          isPlaying: _isPlaying,
          onQueueChanged: _setActiveQueue, // ← NUEVO
          onTogglePlayPause: _togglePlayPause,
          currentIndex: _currentIndex,
          onSkipNext: _skipNextSong,
          onTabSelected: (index) {
            if (!mounted) return;
            setState(() {
              _currentIndex = index;
            });
          },
          onSongSelected: (song) {
            if (!mounted) return;
            setState(() {
              _currentSong = song;
              _isPlaying = true;
            });
            _syncCrossfadeContext();
          },
          onPlaylistDeleted: () async {
            await _loadPlaylists();
          },
        ),
      ),
    );

    if (mounted) {
      await _loadPlaylists();
    }
  }

  @override
  Widget build(BuildContext context) {
    final List<Widget> sections = [
      HomeTab(
        playlists: _playlists,
        onOpenPlaylist: _openPlaylist,
        onPlaylistChanged: () {
          _loadPlaylists();
        },
        isLoading: _isLoading,
        hasPermission: _hasPermission,
        onRequestPermission: _initAudio,
        songs: _songs,
        currentSong: _currentSong,
        isPlaying: _isPlaying,
        onSongTap: _playSong,
        formatDuration: _formatDuration,
      ),
      SearchTab(
        searchController: _searchController,
        searchQuery: _searchQuery,
        onSearchChanged: (value) {
          setState(() {
            _searchQuery = value;
          });
        },
        onClearSearch: () {
          _searchController.clear();
          setState(() {
            _searchQuery = '';
          });
        },
        songs: _songs,
        currentSong: _currentSong,
        isPlaying: _isPlaying,
        onSongTap: _playSong,
        onPlaylistChanged: () {
          _loadPlaylists();
        },
      ),
      PlaylistsTab(playlists: _playlists, onOpenPlaylist: _openPlaylist),
      CreatePlaylistScreen(
        songs: _songs,
        onPlaylistCreated: () async {
          await _loadPlaylists();
          setState(() {
            _currentIndex = 0;
          });
        },
      ),
    ];

    return Scaffold(
      extendBody: true,
      backgroundColor: PunchyColors.pink,
      appBar: NewAppBar(),
      drawer: NewDrawer(
        onCrossfadeUpdated: () {
          _crossfadeController?.reloadSettings();
        },
      ),
      body: Container(
        width: double.infinity,
        height: double.infinity,
        decoration: const BoxDecoration(
          color: PunchyColors.black,
          borderRadius: BorderRadius.vertical(top: Radius.circular(28)),
        ),
        clipBehavior: Clip.antiAlias,
        child: sections[_currentIndex],
      ),
      bottomNavigationBar: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          if (_currentSong != null)
            MiniPlayer(
              song: _currentSong!,
              isPlaying: _isPlaying,
              onTogglePlayPause: _togglePlayPause,
              onSkipNext: _skipNextSong,
              audioPlayer: _audioPlayer,
              activePlayerListenable: _crossfadeController!.activePlayerListenable,
              currentSongListenable: _currentSongNotifier, // ← NUEVO
              sourceLabel: _activeQueueLabel ?? 'Home', // ← era 'Home'
              queue: _queue,
              onSongChanged: (nextSong) {
                if (!mounted) return;
                setState(() {
                  _currentSong = nextSong;
                  _isPlaying = true;
                });
                _syncCrossfadeContext();
              },
            ),
          PunchyBottomNav(
            currentIndex: _currentIndex,
            onTap: (index) {
              setState(() {
                _currentIndex = index;
              });
            },
          ),
        ],
      ),
    );
  }
}
