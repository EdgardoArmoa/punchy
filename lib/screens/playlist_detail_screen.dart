import 'dart:async';

import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:image_picker/image_picker.dart';
import 'package:just_audio/just_audio.dart';
import 'package:on_audio_query/on_audio_query.dart' hide PlaylistModel;
import 'package:punchy/helpers/skip_next_song.dart';
import 'package:punchy/models/playlist_model.dart';
import 'package:punchy/models/song_custom_meta.dart';
import 'package:punchy/screens/add_songs_to_playlist_screen.dart';
import 'package:punchy/screens/edit_playlist_screen.dart';
import 'package:punchy/theme/punchy_colors.dart';
import 'package:punchy/widgets/mini_player.dart';
import 'package:punchy/widgets/playlist_edit_info_sheet.dart';
import 'package:punchy/widgets/playlist_options_sheet.dart';
import 'package:punchy/widgets/punchy_bottom_nav.dart';
import 'package:punchy/widgets/song_cover_thumb.dart';
import 'package:punchy/widgets/song_options_sheet.dart';

class PlaylistDetailScreen extends StatefulWidget {
  final PlaylistModel playlist;
  final List<SongModel> allSongs;
  final AudioPlayer audioPlayer;
  final ValueListenable<AudioPlayer>? activePlayerListenable; // ← NUEVO
  final ValueListenable<SongModel?>? currentSongListenable; // ← NUEVO
  final SongModel? currentSong;
  final bool isPlaying;
  final VoidCallback onTogglePlayPause;
  final ValueChanged<SongModel> onSongSelected;
  final VoidCallback? onPlaylistDeleted;
  final int currentIndex;
  final ValueChanged<int>? onTabSelected;
  final VoidCallback? onSkipNext;
  final void Function(List<SongModel> queue, String label)? onQueueChanged;

  const PlaylistDetailScreen({
    super.key,
    required this.playlist,
    required this.allSongs,
    required this.audioPlayer,
    this.activePlayerListenable, // ← NUEVO
    this.currentSongListenable, // ← NUEVO
    this.currentSong,
    this.isPlaying = false,
    required this.onTogglePlayPause,
    required this.onSongSelected,
    this.onPlaylistDeleted,
    this.currentIndex = 2,
    this.onTabSelected,
    this.onQueueChanged,
    this.onSkipNext,
  });

  @override
  State<PlaylistDetailScreen> createState() => _PlaylistDetailScreenState();
}

class _PlaylistDetailScreenState extends State<PlaylistDetailScreen> {
  SongModel? _currentSong;
  bool _isPlaying = false;
  StreamSubscription<PlayerState>? _playerStateSub;

  // Siempre devuelve el reproductor activo (sin `late`, no puede quedar sin inicializar)
  AudioPlayer get _player => widget.activePlayerListenable?.value ?? widget.audioPlayer;

  List<SongModel> get _playlistSongs {
    final songsById = <int, SongModel>{for (final s in widget.allSongs) s.id: s};
    return widget.playlist.songIds.map((id) => songsById[id]).whereType<SongModel>().toList();
  }

  final List<SongModel> _removedSongs = [];

  Map<int, SongCustomMeta> _customMetaMap = <int, SongCustomMeta>{};

  Future<void> _loadCustomMeta() async {
    final loaded = await SongMetadataStorage.loadAll();
    if (!mounted) return;
    setState(() {
      _customMetaMap = loaded;
    });
  }

  // Avisa a HomeScreen que ahora la cola activa es esta playlist
  void _announceQueue() {
    widget.onQueueChanged?.call(_playlistSongs, widget.playlist.name);
  }

  // Mostar el boton siguiente en el MiniPlayer
  Future<void> _skipNextSong() async {
    final current = _currentSong;
    if (current == null || _playlistSongs.isEmpty) return;

    final nextSong = await playNextSong(audioPlayer: _player, currentSong: current, queue: _playlistSongs);

    if (nextSong == null || !mounted) return;

    setState(() {
      _currentSong = nextSong;
      _isPlaying = true;
    });
    _announceQueue(); // ← NUEVO
    widget.onSongSelected.call(nextSong);
  }

  @override
  void initState() {
    super.initState();
    _currentSong = widget.currentSong;
    _isPlaying = widget.isPlaying;

    _loadCustomMeta();

    widget.activePlayerListenable?.addListener(_onActivePlayerChanged);
    widget.currentSongListenable?.addListener(_onCurrentSongChanged);
    _subscribeToPlayer(); // Nuevo Listener
  }

  void _subscribeToPlayer() {
    _playerStateSub?.cancel();
    final player = _player;

    _playerStateSub = player.playerStateStream.listen((state) {
      if (!mounted) return;
      if (!identical(player, _player)) return; // ignorar el reproductor que ya no es el activo
      if (_isPlaying == state.playing) return;

      setState(() {
        _isPlaying = state.playing;
      });
    });
  }

  // void _subscribeToPlayer() {
  //   _playerStateSub?.cancel();
  //   final player = _player;

  //   _playerStateSub = player.playerStateStream.listen((state) async {
  //     if (!mounted) return;
  //     if (!identical(player, _player)) return; // ignorar el reproductor que ya no es el activo

  //     setState(() {
  //       _isPlaying = state.playing;
  //     });

  //     if (state.processingState != ProcessingState.completed) return;

  //     final activeSong = _currentSong;
  //     if (activeSong == null) return;

  //     final queue = _playlistSongs;
  //     final inThisPlaylist = queue.any((s) => s.id == activeSong.id);
  //     if (!inThisPlaylist) return;

  //     final nextSong = await PlaybackQueueHelper.handleTrackCompleted(
  //       player: player,
  //       queue: queue,
  //       currentSong: activeSong,
  //       shuffleEnabled: player.shuffleModeEnabled,
  //       loopMode: player.loopMode,
  //     );

  //     if (!mounted || nextSong == null) return;
  //     if (!identical(player, _player)) return;

  //     setState(() {
  //       _currentSong = nextSong;
  //       _isPlaying = true;
  //     });
  //     widget.onSongSelected.call(nextSong);
  //   });
  // }

  void _onActivePlayerChanged() {
    if (!mounted) return;
    _subscribeToPlayer();
  }

  void _onCurrentSongChanged() {
    final next = widget.currentSongListenable?.value;
    if (next == null || !mounted || next.id == _currentSong?.id) return;
    setState(() {
      _currentSong = next;
    });
  }

  @override
  void dispose() {
    widget.activePlayerListenable?.removeListener(_onActivePlayerChanged);
    widget.currentSongListenable?.removeListener(_onCurrentSongChanged);
    _playerStateSub?.cancel();
    super.dispose();
  }

  @override
  void didUpdateWidget(covariant PlaylistDetailScreen oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.currentSong != widget.currentSong && widget.currentSong != null) {
      _currentSong = widget.currentSong;
    }
  }

  // Método para cambiar la imagen de portada
  Future<void> _openCreateCoverMenu() async {
    final source = await showModalBottomSheet<ImageSource>(
      context: context,
      backgroundColor: const Color(0xFF1C1C1E),
      shape: const RoundedRectangleBorder(borderRadius: BorderRadius.vertical(top: Radius.circular(18))),
      builder: (sheetContext) {
        return SafeArea(
          child: Padding(
            padding: const EdgeInsets.symmetric(vertical: 12),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                Container(
                  width: 38,
                  height: 4,
                  margin: const EdgeInsets.only(bottom: 12),
                  decoration: BoxDecoration(color: PunchyColors.graySoft.withValues(alpha: 0.5), borderRadius: BorderRadius.circular(2)),
                ),
                ListTile(
                  leading: const Icon(Icons.camera_alt_outlined, color: PunchyColors.white),
                  title: const Text('Hacer foto', style: TextStyle(color: PunchyColors.white)),
                  onTap: () => Navigator.of(sheetContext).pop(ImageSource.camera),
                ),
                ListTile(
                  leading: const Icon(Icons.photo_library_outlined, color: PunchyColors.white),
                  title: const Text('Elegir foto', style: TextStyle(color: PunchyColors.white)),
                  onTap: () => Navigator.of(sheetContext).pop(ImageSource.gallery),
                ),
              ],
            ),
          ),
        );
      },
    );

    if (source == null || !mounted) return;

    try {
      final picker = ImagePicker();
      final XFile? pickedFile = await picker.pickImage(source: source, imageQuality: 85, maxWidth: 1080);

      if (pickedFile == null || !mounted) return;

      final updatedPlaylist = widget.playlist.copyWith(coverPath: pickedFile.path);
      await PlaylistStorage().updatePlaylist(updatedPlaylist);

      if (!mounted) return;
      setState(() {});

      ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text('Portada actualizada para "${widget.playlist.name}".')));
    } catch (e) {
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text('No se pudo obtener la imagen: $e')));
    }
  }

  Future<void> _handleEditPlaylistInfo() async {
    final updated = await showPlaylistEditInfoSheet(context: context, playlist: widget.playlist, songs: _playlistSongs);
    if (updated && mounted) {
      setState(() {});
    }
  }

  // Método para "Añadir al Playlist
  Future<void> _openAddSongsToPlaylist() async {
    final addedCount = await Navigator.of(context).push<int>(
      MaterialPageRoute(
        builder: (_) => AddSongsToPlaylistScreen(playlist: widget.playlist, allSongs: widget.allSongs),
      ),
    );

    if (!mounted) return;
    if (addedCount != null && addedCount > 0) {
      setState(() {});
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text('Se ${addedCount == 1 ? 'añadió 1 tema' : 'añadieron $addedCount temas'} a "${widget.playlist.name}".')),
      );
    }
  }

  // Metodo para Compartir
  Future<void> _shareCurrentPlaylist() async {
    final songs = _resolveSongs();
    final buffer = StringBuffer()
      ..writeln('Playlist "${widget.playlist.name}" en Punchy (${songs.length} temas):')
      ..writeln();

    if (songs.isEmpty) {
      buffer.writeln('Sin temas disponibles por ahora.');
    } else {
      for (var i = 0; i < songs.length; i++) {
        final song = songs[i];
        final artist = song.artist ?? 'Artista desconocido';
        buffer.writeln('${i + 1}. ${song.title} — $artist');
      }
    }

    await Clipboard.setData(ClipboardData(text: buffer.toString().trim()));
    if (!mounted) return;

    ScaffoldMessenger.of(
      context,
    ).showSnackBar(SnackBar(content: Text('Se copió el resumen de "${widget.playlist.name}" al portapapeles.')));
  }

  List<SongModel> _resolveSongs() {
    final Map<int, SongModel> songMap = {for (final song in widget.allSongs) song.id: song};
    return widget.playlist.songIds.map((id) => songMap[id]).whereType<SongModel>().toList();
  }

  String _formatDuration(int? milliseconds) {
    if (milliseconds == null || milliseconds <= 0) return '0:00';
    final totalSeconds = milliseconds ~/ 1000;
    final minutes = totalSeconds ~/ 60;
    final seconds = totalSeconds % 60;
    return '$minutes:${seconds.toString().padLeft(2, '0')}';
  }

  Future<void> _playSong(BuildContext context, SongModel song) async {
    if (song.uri == null || song.uri!.isEmpty) {
      ScaffoldMessenger.of(context).showSnackBar(const SnackBar(content: Text('Esta canción no tiene una ruta de audio válida.')));
      return;
    }

    setState(() {
      _currentSong = song;
    });
    _announceQueue(); // ← NUEVO
    widget.onSongSelected(song);

    try {
      await _player.setAudioSource(AudioSource.uri(Uri.parse(song.uri!)));
      await _player.play();
    } catch (e) {
      if (!context.mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text('No se pudo reproducir el tema: $e')));
    }
  }

  Future<void> _removeSongFromPlaylist(SongModel song) async {
    final currentPlaylist = widget.playlist;
    final removed = currentPlaylist.songIds.remove(song.id);
    if (!removed) return;

    await PlaylistStorage().updatePlaylist(currentPlaylist);
    if (!mounted) return;

    setState(() {
      if (!_removedSongs.any((item) => item.id == song.id)) {
        _removedSongs.insert(0, song);
      }
    });

    ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text('Se quitó "${song.title}" de "${currentPlaylist.name}".')));
  }

  Future<void> _restoreSongToPlaylist(SongModel song) async {
    final currentPlaylist = widget.playlist;
    if (!currentPlaylist.songIds.contains(song.id)) {
      currentPlaylist.songIds.add(song.id);
      await PlaylistStorage().updatePlaylist(currentPlaylist);
    }

    if (!mounted) return;

    setState(() {
      _removedSongs.removeWhere((item) => item.id == song.id);
    });

    ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text('Se volvió a agregar "${song.title}" a "${currentPlaylist.name}".')));
  }

  // Método Borrar del Menu Play List
  Future<void> _deleteCurrentPlaylist() async {
    final bool? confirmed = await showDialog<bool>(
      context: context,
      builder: (dialogContext) {
        return AlertDialog(
          backgroundColor: const Color(0xFF1C1C1E),
          shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(14)),
          title: const Text(
            'Eliminar playlist',
            style: TextStyle(color: PunchyColors.white, fontWeight: FontWeight.bold),
          ),
          content: Text(
            '¿Seguro que querés eliminar "${widget.playlist.name}"? Esta acción no se puede deshacer.',
            style: const TextStyle(color: PunchyColors.graySoft),
          ),
          actions: [
            TextButton(
              onPressed: () => Navigator.of(dialogContext).pop(false),
              child: const Text('Cancelar', style: TextStyle(color: PunchyColors.graySoft)),
            ),
            ElevatedButton(
              style: ElevatedButton.styleFrom(backgroundColor: PunchyColors.pink, foregroundColor: PunchyColors.white),
              onPressed: () => Navigator.of(dialogContext).pop(true),
              child: const Text('Eliminar'),
            ),
          ],
        );
      },
    );

    if (confirmed != true) return;

    await PlaylistStorage().deletePlaylist(widget.playlist.id);
    if (!mounted) return;

    widget.onPlaylistDeleted?.call();
    Navigator.of(context).pop(true);
  }

  @override
  Widget build(BuildContext context) {
    final playlistSongs = _resolveSongs();

    return Scaffold(
      backgroundColor: Colors.transparent,
      extendBodyBehindAppBar: true,
      appBar: AppBar(
        backgroundColor: Colors.transparent,
        surfaceTintColor: Colors.transparent,
        shadowColor: Colors.transparent,
        elevation: 0,
        foregroundColor: PunchyColors.white,
        leading: Padding(
          padding: const EdgeInsets.only(left: 8),
          child: IconButton(
            tooltip: 'Volver',
            style: IconButton.styleFrom(
              backgroundColor: PunchyColors.black.withValues(alpha: 0.28),
              foregroundColor: PunchyColors.white,
              shape: const CircleBorder(),
            ),
            icon: const Icon(Icons.arrow_back),
            onPressed: () => Navigator.of(context).pop(),
          ),
        ),
        // title: Text(widget.playlist.name),
        actions: [
          Padding(
            padding: const EdgeInsets.only(right: 8),
            child: IconButton(
              tooltip: 'Más opciones',
              style: IconButton.styleFrom(
                backgroundColor: PunchyColors.black.withValues(alpha: 0.22),
                foregroundColor: PunchyColors.white,
                shape: const CircleBorder(),
              ),
              icon: const Icon(Icons.more_vert),
              onPressed: () {
                showPlaylistOptionsSheet(
                  context: context,
                  playlist: widget.playlist,
                  onShare: _shareCurrentPlaylist,
                  onAddSongs: _openAddSongsToPlaylist,
                  onEditOrder: () async {
                    final updated = await Navigator.of(context).push<bool>(
                      MaterialPageRoute(
                        builder: (_) => EditPlaylistScreen(playlist: widget.playlist, songs: _playlistSongs),
                      ),
                    );
                    if (updated == true && mounted) {
                      setState(() {});
                    }
                  },
                  onEditInfo: _handleEditPlaylistInfo,
                  onCreateCover: _openCreateCoverMenu,
                  onDeletePlaylist: widget.onPlaylistDeleted == null ? null : _deleteCurrentPlaylist,
                );
              },
            ),
          ),
        ],
      ),
      body: Container(
        width: double.infinity,
        height: double.infinity,
        decoration: BoxDecoration(
          gradient: LinearGradient(
            begin: Alignment.topCenter,
            end: Alignment.bottomCenter,
            stops: const [0.0, 0.45, 1.0],
            colors: [PunchyColors.pink.withValues(alpha: 0.42), const Color(0xFF1A1418), PunchyColors.black],
          ),
        ),
        child: SafeArea(
          child: Column(
            children: [
              Container(
                width: double.infinity,
                padding: const EdgeInsets.fromLTRB(16, 10, 16, 10),
                color: Colors.transparent,
                child: Row(
                  mainAxisAlignment: MainAxisAlignment.spaceBetween,
                  children: [
                    Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          widget.playlist.name,
                          style: const TextStyle(color: PunchyColors.white, fontSize: 24, fontWeight: FontWeight.bold),
                        ),
                        const SizedBox(height: 2),
                        Text(
                          '${playlistSongs.length} temas disponibles',
                          style: const TextStyle(color: PunchyColors.pinkLight, fontSize: 13),
                        ),
                      ],
                    ),

                    IconButton(
                      tooltip: 'Reproducir',
                      style: IconButton.styleFrom(
                        backgroundColor: PunchyColors.pink,
                        foregroundColor: PunchyColors.black,
                        disabledBackgroundColor: PunchyColors.grayDark,
                        disabledForegroundColor: PunchyColors.graySoft,
                      ),
                      onPressed: playlistSongs.isEmpty ? null : () => _playSong(context, playlistSongs.first),
                      icon: const Icon(Icons.play_arrow, size: 30),
                    ),
                  ],
                ),
              ),
              // Recuperar tema borrado
              if (_removedSongs.isNotEmpty)
                Container(
                  width: double.infinity,
                  margin: const EdgeInsets.fromLTRB(16, 4, 16, 8),
                  padding: const EdgeInsets.all(12),
                  decoration: BoxDecoration(
                    color: PunchyColors.black.withValues(alpha: 0.45),
                    borderRadius: BorderRadius.circular(12),
                    border: Border.all(color: PunchyColors.pink.withValues(alpha: 0.35)),
                  ),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Row(
                        mainAxisAlignment: MainAxisAlignment.spaceBetween,
                        children: [
                          const Text(
                            'Quitados recientemente',
                            style: TextStyle(color: PunchyColors.pinkLight, fontSize: 13, fontWeight: FontWeight.w600),
                          ),
                          TextButton(
                            onPressed: () {
                              setState(() => _removedSongs.clear());
                            },
                            style: TextButton.styleFrom(
                              padding: EdgeInsets.zero,
                              minimumSize: const Size(0, 28),
                              tapTargetSize: MaterialTapTargetSize.shrinkWrap,
                            ),
                            child: const Text('Ocultar', style: TextStyle(color: PunchyColors.graySoft, fontSize: 12)),
                          ),
                        ],
                      ),
                      const SizedBox(height: 6),
                      ..._removedSongs.map(
                        (removedSong) => Padding(
                          padding: const EdgeInsets.symmetric(vertical: 4),
                          child: Row(
                            children: [
                              Expanded(
                                child: Text(
                                  removedSong.title,
                                  maxLines: 1,
                                  overflow: TextOverflow.ellipsis,
                                  style: const TextStyle(color: PunchyColors.white, fontSize: 13),
                                ),
                              ),
                              const SizedBox(width: 8),
                              TextButton.icon(
                                onPressed: () => _restoreSongToPlaylist(removedSong),
                                icon: const Icon(Icons.add, size: 16, color: PunchyColors.pink),
                                label: const Text(
                                  'Reagregar',
                                  style: TextStyle(color: PunchyColors.pink, fontSize: 12, fontWeight: FontWeight.w600),
                                ),
                                style: TextButton.styleFrom(
                                  padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 2),
                                  minimumSize: const Size(0, 30),
                                  tapTargetSize: MaterialTapTargetSize.shrinkWrap,
                                ),
                              ),
                            ],
                          ),
                        ),
                      ),
                    ],
                  ),
                ),

              Expanded(
                child: playlistSongs.isEmpty
                    ? const Center(
                        child: Text(
                          'No se encontraron canciones de esta lista en el dispositivo.',
                          textAlign: TextAlign.center,
                          style: TextStyle(color: PunchyColors.graySoft),
                        ),
                      )
                    : ListView.separated(
                        padding: const EdgeInsets.all(0),
                        itemCount: playlistSongs.length,
                        separatorBuilder: (_, __) => const SizedBox.shrink(),
                        itemBuilder: (context, index) {
                          final song = playlistSongs[index];
                          final isCurrent = _currentSong?.id == song.id;
                          final labels = resolveSongLabels(
                            songId: song.id,
                            rawTitle: song.title,
                            rawArtist: song.artist,
                            overrides: _customMetaMap,
                          );

                          return ListTile(
                            leading: SongCoverThumb(
                              songId: song.id,
                              customArtworkPath: _customMetaMap[song.id]?.artworkPath,
                              size: 46,
                              radius: 8,
                              iconSize: 22,
                            ),
                            title: Row(
                              children: [
                                if (isCurrent) ...[
                                  Image.asset(
                                    _isPlaying ? 'assets/punchy_equalizer.gif' : 'assets/punchy_equalizer_pause.png',
                                    key: ValueKey(_isPlaying),
                                    width: 16,
                                    height: 16,
                                    fit: BoxFit.contain,
                                  ),
                                  const SizedBox(width: 6),
                                ],
                                Expanded(
                                  child: Text(
                                    labels.songTitle,
                                    maxLines: 1,
                                    overflow: TextOverflow.ellipsis,
                                    style: TextStyle(
                                      color: isCurrent ? PunchyColors.pink : PunchyColors.white,
                                      fontWeight: isCurrent ? FontWeight.normal : FontWeight.normal,
                                    ),
                                  ),
                                ),
                              ],
                            ),
                            subtitle: Text(
                              '${labels.performer} • ${_formatDuration(song.duration)}',
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                              style: const TextStyle(color: PunchyColors.graySoft),
                            ),
                            trailing: IconButton(
                              tooltip: 'Opciones del tema',
                              icon: const Icon(Icons.more_vert, color: PunchyColors.graySoft),
                              onPressed: () async {
                                await SongOptionsSheet.show(
                                  context: context,
                                  song: song,
                                  currentPlaylist: widget.playlist,
                                  onRemoveFromPlaylist: _removeSongFromPlaylist,
                                  onPlaylistChanged: () {
                                    if (mounted) {
                                      setState(() {});
                                    }
                                  },
                                );
                                await _loadCustomMeta();
                              },
                            ),
                            onTap: () => _playSong(context, song),
                          );
                        },
                      ),
              ),
            ],
          ),
        ),
      ),
      bottomNavigationBar: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          if (_currentSong != null)
            MiniPlayer(
              song: _currentSong!,
              isPlaying: _isPlaying,
              onTogglePlayPause: widget.onTogglePlayPause,
              onSkipNext: widget.onSkipNext ?? _skipNextSong,
              audioPlayer: _player,
              activePlayerListenable: widget.activePlayerListenable,
              currentSongListenable: widget.currentSongListenable,
              sourceLabel: widget.playlist.name,
              queue: _playlistSongs,
              onSongChanged: (nextSong) {
                if (!mounted) return;
                setState(() {
                  _currentSong = nextSong;
                  _isPlaying = true;
                });
                _announceQueue(); // ← NUEVO
                widget.onSongSelected.call(nextSong);
              },
            ),
          PunchyBottomNav(
            currentIndex: widget.currentIndex,
            onTap: (index) {
              Navigator.of(context).pop();
              widget.onTabSelected?.call(index);
            },
          ),
        ],
      ),
    );
  }
}
