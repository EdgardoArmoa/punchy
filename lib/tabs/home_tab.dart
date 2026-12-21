import 'dart:io';

import 'package:material_ui/material_ui.dart';
import 'package:on_audio_query/on_audio_query.dart' hide PlaylistModel;
import 'package:punchy/models/playlist_model.dart';
import 'package:punchy/models/song_custom_meta.dart';
import 'package:punchy/theme/punchy_colors.dart';
import 'package:punchy/widgets/playlist_grid_card.dart';
import 'package:punchy/widgets/song_cover_thumb.dart';
import 'package:punchy/widgets/song_options_sheet.dart';

enum _SortBy { title, artist }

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

// Delegado para el header pegajoso
class _StickyFilterBarDelegate extends SliverPersistentHeaderDelegate {
  final double height;
  final Widget child;

  _StickyFilterBarDelegate({required this.height, required this.child});

  @override
  double get minExtent => height;

  @override
  double get maxExtent => height;

  @override
  Widget build(BuildContext context, double shrinkOffset, bool overlapsContent) {
    return Container(color: PunchyColors.black, alignment: Alignment.centerLeft, child: child);
  }

  @override
  bool shouldRebuild(covariant _StickyFilterBarDelegate oldDelegate) {
    return oldDelegate.height != height || oldDelegate.child != child;
  }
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
      _visibleSongCount = _visibleSongCount + _pageSize;
      _isLoadingMore = false;
    });
  }

  final ScrollController _scrollController = ScrollController();
  int _visibleSongCount = _pageSize;

  // Estáticos para conservar la elección al cambiar de pestaña
  static _SortBy _sortBy = _SortBy.title;
  static bool _ascending = true;
  static bool _excludePlaylist = false;

  // Lista ya filtrada y ordenada (se calcula en build)
  List<SongModel> _sortedSongs = [];

  List<SongModel> get _visibleSongs => _sortedSongs.take(_visibleSongCount).toList();

  bool get _hasMoreSongs => _visibleSongCount < _sortedSongs.length;

  // Para que "Á" se ordene junto a "A"
  String _normalize(String text) {
    var result = text.toLowerCase().trim();
    const from = 'áàäâéèëêíìïîóòöôúùüû';
    const to = 'aaaaeeeeiiiioooouuuu';
    for (var i = 0; i < from.length; i++) {
      result = result.replaceAll(from[i], to[i]);
    }
    return result;
  }

  List<SongModel> _filterAndSort() {
    final inPlaylists = _excludePlaylist ? widget.playlists.expand((p) => p.songIds).toSet() : <int>{};

    // Ordena por lo que se ve en pantalla, incluidas tus ediciones
    final items = widget.songs.where((song) => !inPlaylists.contains(song.id)).map((song) {
      final labels = resolveSongLabels(songId: song.id, rawTitle: song.title, rawArtist: song.artist, overrides: _customMetaMap);
      final title = _normalize(labels.songTitle);
      final key = _sortBy == _SortBy.title ? title : '${_normalize(labels.performer)}\u0000$title';
      return (song: song, key: key);
    }).toList();

    items.sort((a, b) => _ascending ? a.key.compareTo(b.key) : b.key.compareTo(a.key));
    return items.map((e) => e.song).toList();
  }

  void _selectSort(_SortBy sortBy) {
    setState(() {
      // Tocar el botón activo invierte el orden
      _ascending = _sortBy == sortBy ? !_ascending : true;
      _sortBy = sortBy;
      _visibleSongCount = _pageSize;
    });
  }

  Widget _filterButton({required String label, required IconData icon, required bool active, required VoidCallback onTap}) {
    final color = active ? PunchyColors.black : PunchyColors.white;
    return Padding(
      padding: const EdgeInsets.only(right: 8),
      child: TextButton.icon(
        onPressed: onTap,
        icon: Icon(icon, size: 18, color: color),
        label: Text(label, style: TextStyle(color: color, fontSize: 13)),
        style: TextButton.styleFrom(
          backgroundColor: active ? PunchyColors.pinkLight : const Color(0xFF333333),
          shape: const StadiumBorder(),
          padding: const EdgeInsets.symmetric(horizontal: 14),
        ),
      ),
    );
  }

  Widget _buildFilterBar() {
    IconData sortIcon(_SortBy sortBy) {
      if (_sortBy != sortBy) return Icons.unfold_more;
      return _ascending ? Icons.arrow_downward : Icons.arrow_upward;
    }

    return SingleChildScrollView(
      scrollDirection: Axis.horizontal,
      padding: const EdgeInsets.fromLTRB(14, 8, 8, 8),
      child: Row(
        children: [
          _filterButton(
            label: 'Título',
            icon: sortIcon(_SortBy.title),
            active: _sortBy == _SortBy.title,
            onTap: () => _selectSort(_SortBy.title),
          ),
          _filterButton(
            label: 'Artistas',
            icon: sortIcon(_SortBy.artist),
            active: _sortBy == _SortBy.artist,
            onTap: () => _selectSort(_SortBy.artist),
          ),
          _filterButton(
            label: 'Excluir Playlist',
            icon: _excludePlaylist ? Icons.check : Icons.unfold_more,
            active: _excludePlaylist,
            onTap: () => setState(() {
              _excludePlaylist = !_excludePlaylist;
              _visibleSongCount = _pageSize;
            }),
          ),
        ],
      ),
    );
  }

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
    _scrollController.addListener(_onScroll);
    _loadCustomMeta();
  }

  @override
  void dispose() {
    _scrollController.removeListener(_onScroll);
    _scrollController.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    _sortedSongs = _filterAndSort();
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

        // Botonera para filtrar la lista de musicas
        SliverPersistentHeader(pinned: true, delegate: _StickyFilterBarDelegate(height: 54, child: _buildFilterBar())),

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
                Text('${_sortedSongs.length} temas', style: const TextStyle(color: PunchyColors.graySoft, fontSize: 12)),
              ],
            ),
          ),
        ),

        // 2. Lista de canciones o mensaje vacío
        if (_sortedSongs.isEmpty)
          SliverFillRemaining(
            hasScrollBody: false,
            child: Center(
              child: Padding(
                padding: const EdgeInsets.all(24),
                child: Text(
                  widget.songs.isEmpty ? 'No se encontraron canciones en el dispositivo.' : 'Todos los temas ya están en una playlist.',
                  style: const TextStyle(color: PunchyColors.graySoft),
                ),
              ),
            ),
          )
        else
          SliverPadding(
            padding: const EdgeInsets.fromLTRB(10, 0, 10, 100),
            sliver: SliverList(
              delegate: SliverChildBuilderDelegate((context, index) {
                _requestMoreSongsIfNeeded(index, visibleSongs.length);
                final song = visibleSongs[index];
                final isCurrent = widget.currentSong?.id == song.id;
                final labels = resolveSongLabels(songId: song.id, rawTitle: song.title, rawArtist: song.artist, overrides: _customMetaMap);
                return Column(
                  key: ValueKey(song.id),
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    ListTile(
                      dense: true,
                      visualDensity: const VisualDensity(horizontal: 0, vertical: 0),
                      selected: isCurrent,
                      selectedTileColor: PunchyColors.pinkLight.withValues(alpha: 0.15),
                      contentPadding: const EdgeInsets.symmetric(vertical: 0),
                      leading: SongCoverThumb(
                        songId: song.id,
                        customArtworkPath: _customMetaMap[song.id]?.artworkPath,
                        size: 48,
                        radius: 6,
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
                              style: TextStyle(
                                color: isCurrent ? PunchyColors.pink : PunchyColors.white,
                                fontWeight: FontWeight.normal,
                                fontSize: 16,
                              ),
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
                          await SongOptionsSheet.show(
                            context: context,
                            song: song,
                            onPlaylistChanged: () async {
                              await _loadCustomMeta();
                              widget.onPlaylistChanged?.call();
                              if (mounted) {
                                setState(() {});
                              }
                            },
                          );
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
