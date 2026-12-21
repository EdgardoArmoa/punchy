import 'package:just_audio/just_audio.dart';
import 'package:material_ui/material_ui.dart';
import 'package:on_audio_query/on_audio_query.dart' hide PlaylistModel;
import 'package:punchy/models/playlist_model.dart';
import 'package:punchy/screens/create_playlist_screen.dart';
import 'package:punchy/screens/playlist_detail_screen.dart';
import 'package:punchy/services/playback_engine.dart';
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
  final FocusNode _searchFocusNode = FocusNode();
  final PlaybackEngine _engine = PlaybackEngine.instance;

  int _currentIndex = 0;

  final TextEditingController _searchController = TextEditingController();
  String _searchQuery = '';

  bool _hasPermission = false;
  bool _isLoading = true;

  // Estado que ahora viene del motor
  List<SongModel> get _songs => _engine.songs;
  List<PlaylistModel> get _playlists => _engine.playlists;
  ValueNotifier<SongModel?> get _currentSongNotifier => _engine.currentSongNotifier;
  SongModel? get _currentSong => _engine.currentSong;
  bool get _isPlaying => _engine.isPlaying;
  AudioPlayer get _audioPlayer => _engine.activePlayer;
  List<SongModel> get _queue => _engine.queue;

  @override
  void initState() {
    super.initState();
    _engine.currentSongNotifier.addListener(_onEngineChanged);
    _engine.isPlayingNotifier.addListener(_onEngineChanged);

    _initAudio();
    _loadPlaylists();
  }

  @override
  void dispose() {
    _engine.currentSongNotifier.removeListener(_onEngineChanged);
    _engine.isPlayingNotifier.removeListener(_onEngineChanged);
    _searchController.dispose();

    _searchFocusNode.dispose();
    super.dispose();
  }

  void _onEngineChanged() {
    if (mounted) setState(() {});
  }

  Future<void> _initAudio() async {
    setState(() => _isLoading = true);

    final granted = await _engine.loadSongs(requestPermission: true);

    if (!mounted) return;
    setState(() {
      _hasPermission = granted;
      _isLoading = false;
    });
  }

  Future<void> _loadPlaylists() async {
    await _engine.reloadPlaylists();
    if (!mounted) return;
    setState(() {});
  }

  Future<void> _playSong(SongModel song) async {
    try {
      await _engine.playSong(song);
    } catch (e) {
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text('No se pudo reproducir la pista: $e')));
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
          activePlayerListenable: _engine.crossfade.activePlayerListenable,
          currentSongListenable: _currentSongNotifier,
          currentSong: _currentSong,
          isPlaying: _isPlaying,
          onQueueChanged: _engine.setActiveQueue,
          onTogglePlayPause: _engine.togglePlayPause,
          currentIndex: _currentIndex,
          onSkipNext: _engine.skipNext,
          onTabSelected: (index) {
            if (!mounted) return;
            setState(() {
              _currentIndex = index;
            });
          },
          onSongSelected: _engine.setNowPlaying,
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
        focusNode: _searchFocusNode,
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
      PlaylistsTab(playlists: _playlists, onOpenPlaylist: _openPlaylist, currentSong: _currentSong, isPlaying: _isPlaying),

      CreatePlaylistScreen(
        songs: _songs,
        playlists: _playlists,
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
          _engine.crossfade.reloadSettings();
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
              onTogglePlayPause: _engine.togglePlayPause,
              onSkipNext: _engine.skipNext,
              audioPlayer: _audioPlayer,
              activePlayerListenable: _engine.crossfade.activePlayerListenable,
              currentSongListenable: _currentSongNotifier,
              sourceLabel: _engine.activeQueueLabel ?? 'Home',
              queue: _queue,
              onSongChanged: _engine.setNowPlaying,
            ),
          PunchyBottomNav(currentIndex: _currentIndex, onTap: _selectTab),
        ],
      ),
    );
  }

  // Helper
  void _selectTab(int index) {
    setState(() {
      _currentIndex = index;
    });
    if (index == 1) {
      WidgetsBinding.instance.addPostFrameCallback((_) {
        Future.delayed(const Duration(milliseconds: 60), () {
          if (!mounted || _currentIndex != 1) return;
          FocusScope.of(context).requestFocus(_searchFocusNode);
          _searchFocusNode.requestFocus();
        });
      });
    } else {
      _searchFocusNode.unfocus();
    }
  }
}
