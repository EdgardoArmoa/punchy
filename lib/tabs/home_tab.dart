import 'dart:io';

import 'package:flutter/material.dart';
import 'package:on_audio_query/on_audio_query.dart' hide PlaylistModel;
import 'package:punchy/models/playlist_model.dart';
import 'package:punchy/models/song_custom_meta.dart';
import 'package:punchy/theme/punchy_colors.dart';
import 'package:punchy/widgets/playlist_grid_card.dart';
import 'package:punchy/widgets/song_cover_thumb.dart';
import 'package:punchy/widgets/song_options_sheet.dart';

class HomeTab extends StatefulWidget {
  final List<PlaylistModel> playlists;
  final ValueChanged<PlaylistModel> onOpenPlaylist;
  final VoidCallback? onPlaylistChanged;
  final bool isLoading;
  final bool hasPermission;
  final VoidCallback onRequestPermission;
  final List<SongModel> songs;
  final SongModel? currentSong;
  final bool isPlaying;
  final ValueChanged<SongModel> onSongTap;
  final String Function(int? milliseconds) formatDuration;

  const HomeTab({
    super.key,
    required this.playlists,
    required this.onOpenPlaylist,
    this.onPlaylistChanged,
    required this.isLoading,
    required this.hasPermission,
    required this.onRequestPermission,
    required this.songs,
    required this.currentSong,
    required this.isPlaying,
    required this.onSongTap,
    required this.formatDuration,
  });

  @override
  State<HomeTab> createState() => _HomeTabState();
}

class _HomeTabState extends State<HomeTab> {
  // Paginador Infinito
  static const int _pageSize = 50;
  bool _isLoadingMore = false;

  Future<void> _loadMoreSongs() async {
    if (!_hasMoreSongs || _isLoadingMore || !mounted) return;
    setState(() {
      _isLoadingMore = true;
    });

    await Future<void>.delayed(const Duration(milliseconds: 250));
    if (!mounted) return;

    setState(() {
      _visibleSongCount = (_visibleSongCount + _pageSize).clamp(0, widget.songs.length);
      _isLoadingMore = false;
    });
  }

  final ScrollController _scrollController = ScrollController();
  int _visibleSongCount = _pageSize;

  List<SongModel> get _visibleSongs {
    final end = _visibleSongCount.clamp(0, widget.songs.length);
    return widget.songs.take(end).toList();
  }

  bool get _hasMoreSongs => _visibleSongCount < widget.songs.length;

  void _onScroll() {
    if (!_scrollController.hasClients || !_hasMoreSongs) return;
    final position = _scrollController.position;
    // Dispara cuando faltan ~250 px para llegar al fondo
    if (position.pixels >= position.maxScrollExtent - 250) {
      _loadMoreSongs();
    }
  }

  // Mapa de Metadatos de los temas musicales
  Map<int, SongCustomMeta> _customMetaMap = <int, SongCustomMeta>{};

  Future<void> _loadCustomMeta() async {
    final loaded = await SongMetadataStorage.loadAll();
    if (!mounted) return;
    setState(() {
      _customMetaMap = loaded;
    });
  }

  @override
  void initState() {
    super.initState();
    _visibleSongCount = _pageSize.clamp(0, widget.songs.length);
    _scrollController.addListener(_onScroll);
    _loadCustomMeta();
  }

  @override
  void didUpdateWidget(covariant HomeTab oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.songs.length != widget.songs.length) {
      _visibleSongCount = _pageSize.clamp(0, widget.songs.length);
    }
  }

  @override
  void dispose() {
    _scrollController.removeListener(_onScroll);
    _scrollController.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final visibleSongs = _visibleSongs;

    final int maxAllowed = 6; // o 8, el tope que prefieras en Inicio
    int visibleCount = widget.playlists.length > maxAllowed ? maxAllowed : widget.playlists.length;
    if (visibleCount.isOdd) {
      visibleCount -= 1; // si es impar, baja 1 para que la grilla de 2 columnas cierre pareja
    }

    if (widget.isLoading) {
      return const Center(child: CircularProgressIndicator(color: PunchyColors.pink));
    }

    if (!widget.hasPermission) {
      return Center(
        child: Padding(
          padding: const EdgeInsets.all(24),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              const Text(
                'Necesitamos permiso para leer la música del dispositivo.',
                textAlign: TextAlign.center,
                style: TextStyle(color: PunchyColors.white),
              ),
              const SizedBox(height: 12),
              ElevatedButton(
                style: ElevatedButton.styleFrom(backgroundColor: PunchyColors.pink, foregroundColor: PunchyColors.white),
                onPressed: widget.onRequestPermission,
                child: const Text('Conceder permiso'),
              ),
            ],
          ),
        ),
      );
    }

    return CustomScrollView(
      slivers: [
        // 1. Bloque superior: últimas listas creadas + encabezado "Recientes"
        SliverToBoxAdapter(
          child: Padding(
            padding: const EdgeInsets.fromLTRB(0, 20, 0, 8),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                if (widget.playlists.isEmpty)
                  Container(
                    width: double.infinity,
                    padding: const EdgeInsets.all(14),
                    decoration: BoxDecoration(
                      color: PunchyColors.pinkLight.withValues(alpha: 0.15),
                      borderRadius: BorderRadius.circular(12),
                      border: Border.all(color: PunchyColors.pink.withValues(alpha: 0.3)),
                    ),
                    child: const Text(
                      'Aún no creaste listas. Tocá "Crear Lista" abajo para armar la primera.',
                      style: TextStyle(color: PunchyColors.white),
                    ),
                  )
                else
                  SizedBox(
                    height: 70,
                    child: ListView.separated(
                      scrollDirection: Axis.horizontal,
                      itemCount: widget.playlists.take(7).length,
                      separatorBuilder: (_, __) => const SizedBox(width: 6),
                      itemBuilder: (context, index) {
                        final playlist = widget.playlists[index];
                        return InkWell(
                          borderRadius: BorderRadius.circular(8),
                          onTap: () => widget.onOpenPlaylist(playlist),
                          child: Container(
                            width: 150,
                            padding: const EdgeInsets.all(10),
                            decoration: BoxDecoration(
                              color: PunchyColors.black,
                              borderRadius: BorderRadius.circular(8),
                              border: Border.all(color: PunchyColors.pink.withValues(alpha: 0.5)),
                            ),
                            child: Row(
                              children: [
                                _buildHorizontalPlaylistCover(playlist),
                                const SizedBox(width: 10),
                                Expanded(
                                  child: Column(
                                    crossAxisAlignment: CrossAxisAlignment.start,
                                    mainAxisAlignment: MainAxisAlignment.center,
                                    children: [
                                      Text(
                                        playlist.name,
                                        maxLines: 1,
                                        overflow: TextOverflow.ellipsis,
                                        style: const TextStyle(color: PunchyColors.white, fontWeight: FontWeight.bold, fontSize: 14),
                                      ),
                                      const SizedBox(height: 3),
                                      Text(
                                        '${playlist.songIds.length} temas',
                                        maxLines: 1,
                                        overflow: TextOverflow.ellipsis,
                                        style: const TextStyle(color: PunchyColors.pinkLight, fontSize: 12, fontWeight: FontWeight.w400),
                                      ),
                                    ],
                                  ),
                                ),
                              ],
                            ),
                          ),
                        );
                      },
                    ),
                  ),
              ],
            ),
          ),
        ),

        // Tarjetas Playlist
        if (visibleCount > 0)
          SliverPadding(
            padding: const EdgeInsets.fromLTRB(16, 14, 16, 20),
            sliver: SliverGrid(
              gridDelegate: const SliverGridDelegateWithFixedCrossAxisCount(
                crossAxisCount: 2,
                mainAxisSpacing: 12,
                crossAxisSpacing: 12,
                childAspectRatio: 1.55,
              ),
              delegate: SliverChildBuilderDelegate((context, index) {
                final playlist = widget.playlists[index];
                final currentSong = widget.currentSong;
                final isCurrent = currentSong != null && playlist.songIds.contains(currentSong.id);

                return PlaylistGridCard(
                  playlist: playlist,
                  index: index,
                  isCurrent: isCurrent,
                  isPlaying: widget.isPlaying,
                  onTap: () => widget.onOpenPlaylist(playlist),
                );
              }, childCount: visibleCount),
            ),
          ),

        SliverToBoxAdapter(
          child: Padding(
            padding: const EdgeInsets.fromLTRB(20, 0, 20, 0),
            child: Row(
              mainAxisAlignment: MainAxisAlignment.spaceBetween,
              children: [
                const Text(
                  'Recientes',
                  style: TextStyle(fontSize: 20, fontWeight: FontWeight.w900, color: PunchyColors.white),
                ),
                Text('${widget.songs.length} temas', style: const TextStyle(color: PunchyColors.graySoft, fontSize: 12)),
              ],
            ),
          ),
        ),

        // 2. Lista de canciones o mensaje vacío
        if (widget.songs.isEmpty)
          const SliverFillRemaining(
            hasScrollBody: false,
            child: Center(
              child: Padding(
                padding: EdgeInsets.all(24),
                child: Text('No se encontraron canciones en el dispositivo.', style: TextStyle(color: PunchyColors.graySoft)),
              ),
            ),
          )
        else
          SliverPadding(
            padding: const EdgeInsets.symmetric(horizontal: 16),
            sliver: SliverList(
              delegate: SliverChildBuilderDelegate((context, index) {
                _requestMoreSongsIfNeeded(index, visibleSongs.length);

                final song = visibleSongs[index];
                final isCurrent = widget.currentSong?.id == song.id;
                final labels = resolveSongLabels(songId: song.id, rawTitle: song.title, rawArtist: song.artist, overrides: _customMetaMap);

                return Column(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    ListTile(
                      selected: isCurrent,
                      selectedTileColor: PunchyColors.pinkLight.withValues(alpha: 0.15),
                      contentPadding: const EdgeInsets.symmetric(vertical: 4),
                      leading: SongCoverThumb(
                        songId: song.id,
                        customArtworkPath: _customMetaMap[song.id]?.artworkPath,
                        size: 48,
                        radius: 8,
                        iconSize: 22,
                      ),
                      title: Row(
                        children: [
                          if (isCurrent) ...[
                            Image.asset(
                              widget.isPlaying ? 'assets/punchy_equalizer.gif' : 'assets/punchy_equalizer_pause.png',
                              key: ValueKey(widget.isPlaying),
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
                              style: TextStyle(color: isCurrent ? PunchyColors.pink : PunchyColors.white, fontWeight: FontWeight.normal),
                            ),
                          ),
                        ],
                      ),
                      subtitle: Text(
                        '${labels.performer} • ${widget.formatDuration(song.duration)}',
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: const TextStyle(fontSize: 12, color: PunchyColors.graySoft),
                      ),
                      trailing: IconButton(
                        tooltip: 'Opciones del tema',
                        icon: const Icon(Icons.more_vert, color: PunchyColors.graySoft),
                        onPressed: () async {
                          await SongOptionsSheet.show(context: context, song: song, onPlaylistChanged: widget.onPlaylistChanged);
                          await _loadCustomMeta();
                        },
                      ),
                      onTap: () => widget.onSongTap(song),
                    ),
                  ],
                );
              }, childCount: visibleSongs.length),
            ),
          ),

        if (_hasMoreSongs)
          SliverToBoxAdapter(
            child: Padding(
              padding: const EdgeInsets.fromLTRB(16, 12, 16, 24),
              child: Center(
                child: TextButton(
                  onPressed: _loadMoreSongs,
                  child: const Text('Cargar 50 temas más', style: TextStyle(color: PunchyColors.pinkLight, fontSize: 13)),
                ),
              ),
            ),
          ),
      ],
    );
  }

  void _requestMoreSongsIfNeeded(int index, int totalVisible) {
    if (!_hasMoreSongs) return;
    if (index >= totalVisible - 5) {
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (mounted && _hasMoreSongs) {
          _loadMoreSongs();
        }
      });
    }
  }
}

Widget _buildHorizontalPlaylistCover(PlaylistModel playlist) {
  final path = playlist.coverPath;
  if (path != null && path.isNotEmpty && File(path).existsSync()) {
    return ClipRRect(
      borderRadius: BorderRadius.circular(6),
      child: Image.file(File(path), width: 48, height: 48, fit: BoxFit.cover),
    );
  }

  return Container(
    width: 48,
    height: 48,
    decoration: BoxDecoration(color: PunchyColors.pinkLight.withValues(alpha: 0.16), borderRadius: BorderRadius.circular(6)),
    child: const Icon(Icons.queue_music, color: PunchyColors.pinkLight, size: 24),
  );
}
