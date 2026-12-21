import 'package:material_ui/material_ui.dart';
import 'package:on_audio_query/on_audio_query.dart' hide PlaylistModel;
import 'package:punchy/models/playlist_model.dart';
import 'package:punchy/models/song_custom_meta.dart';
import 'package:punchy/theme/punchy_colors.dart';
import 'package:punchy/widgets/song_cover_thumb.dart';

enum _SortBy { title, artist }

class CreatePlaylistScreen extends StatefulWidget {
  final List<SongModel> songs;
  final List<PlaylistModel> playlists;
  final VoidCallback? onPlaylistCreated;

  const CreatePlaylistScreen({super.key, required this.songs, this.playlists = const [], this.onPlaylistCreated});

  @override
  State<CreatePlaylistScreen> createState() => _CreatePlaylistScreenState();
}

class _CreatePlaylistScreenState extends State<CreatePlaylistScreen> {
  final TextEditingController _nameController = TextEditingController();
  final PlaylistStorage _storage = PlaylistStorage();
  final Set<int> _selectedSongIds = {};
  bool _isSaving = false;

  // Estado de ordenamiento y filtro
  _SortBy _sortBy = _SortBy.title;
  bool _ascending = true;
  bool _excludePlaylist = false;

  // Metadatos personalizados (nombre, artista, portada)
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
    _loadCustomMeta();
  }

  @override
  void dispose() {
    _nameController.dispose();
    super.dispose();
  }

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
      _ascending = _sortBy == sortBy ? !_ascending : true;
      _sortBy = sortBy;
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
      padding: const EdgeInsets.fromLTRB(0, 0, 0, 4),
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
            }),
          ),
        ],
      ),
    );
  }

  void _toggleSong(int songId) {
    setState(() {
      if (_selectedSongIds.contains(songId)) {
        _selectedSongIds.remove(songId);
      } else {
        _selectedSongIds.add(songId);
      }
    });
  }

  Future<void> _savePlaylist() async {
    final name = _nameController.text.trim();

    if (name.isEmpty) {
      ScaffoldMessenger.of(context).showSnackBar(const SnackBar(content: Text('Escribí un nombre para la lista.')));
      return;
    }

    if (_selectedSongIds.isEmpty) {
      ScaffoldMessenger.of(context).showSnackBar(const SnackBar(content: Text('Seleccioná al menos una canción.')));
      return;
    }

    setState(() => _isSaving = true);

    try {
      final newPlaylist = PlaylistModel(
        id: DateTime.now().millisecondsSinceEpoch.toString(),
        name: name,
        songIds: _selectedSongIds.toList(),
        createdAt: DateTime.now(),
      );

      await _storage.addPlaylist(newPlaylist);

      if (!mounted) return;

      _nameController.clear();
      setState(() {
        _selectedSongIds.clear();
        _isSaving = false;
      });

      widget.onPlaylistCreated?.call();

      ScaffoldMessenger.of(
        context,
      ).showSnackBar(SnackBar(backgroundColor: PunchyColors.black, content: Text('Lista "$name" guardada correctamente.')));
    } catch (e) {
      if (!mounted) return;
      setState(() => _isSaving = false);
      ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text('Error al guardar la lista: $e')));
    }
  }

  String _formatDuration(int? milliseconds) {
    if (milliseconds == null || milliseconds <= 0) return '0:00';
    final totalSeconds = milliseconds ~/ 1000;
    final minutes = totalSeconds ~/ 60;
    final seconds = totalSeconds % 60;
    return '$minutes:${seconds.toString().padLeft(2, '0')}';
  }

  @override
  Widget build(BuildContext context) {
    final filteredSongs = _filterAndSort();

    return Padding(
      padding: const EdgeInsets.all(16),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          const Text(
            'Crear nueva lista',
            style: TextStyle(fontSize: 22, fontWeight: FontWeight.bold, color: PunchyColors.white),
          ),
          const SizedBox(height: 12),
          TextField(
            controller: _nameController,
            textInputAction: TextInputAction.done,
            decoration: InputDecoration(
              labelText: 'Nombre de la lista',
              hintText: 'Ej: Clásicos 80s, Ruta, Entreno...',
              filled: true,
              fillColor: PunchyColors.grayDark,
              focusedBorder: OutlineInputBorder(
                borderRadius: BorderRadius.circular(12),
                borderSide: const BorderSide(color: PunchyColors.pink, width: 2),
              ),
              enabledBorder: OutlineInputBorder(
                borderRadius: BorderRadius.circular(12),
                borderSide: BorderSide(color: Colors.black.withValues(alpha: 0.2)),
              ),
            ),
          ),
          const SizedBox(height: 14),

          // Barra de filtros directa en la Column (sin SliverToBoxAdapter)
          _buildFilterBar(),

          const SizedBox(height: 14),
          Row(
            mainAxisAlignment: MainAxisAlignment.spaceBetween,
            children: [
              const Text(
                'Seleccioná canciones',
                style: TextStyle(fontSize: 16, fontWeight: FontWeight.w600, color: PunchyColors.white),
              ),
              Text(
                '${_selectedSongIds.length} seleccionadas',
                style: const TextStyle(color: PunchyColors.pink, fontWeight: FontWeight.w600),
              ),
            ],
          ),
          const SizedBox(height: 8),
          Expanded(
            child: filteredSongs.isEmpty
                ? Center(
                    child: Text(
                      widget.songs.isEmpty
                          ? 'No hay canciones disponibles en el dispositivo.'
                          : 'No hay temas disponibles con el filtro actual.',
                      style: const TextStyle(color: PunchyColors.graySoft),
                    ),
                  )
                : ListView.separated(
                    itemCount: filteredSongs.length,
                    separatorBuilder: (_, __) => const SizedBox.shrink(),
                    itemBuilder: (context, index) {
                      final song = filteredSongs[index];
                      final isChecked = _selectedSongIds.contains(song.id);

                      final labels = resolveSongLabels(
                        songId: song.id,
                        rawTitle: song.title,
                        rawArtist: song.artist,
                        overrides: _customMetaMap,
                      );

                      return CheckboxListTile(
                        value: isChecked,
                        activeColor: PunchyColors.pink,
                        contentPadding: EdgeInsets.zero,
                        onChanged: (_) => _toggleSong(song.id),
                        secondary: SongCoverThumb(
                          songId: song.id,
                          customArtworkPath: _customMetaMap[song.id]?.artworkPath,
                          size: 48,
                          radius: 8,
                          iconSize: 22,
                        ),
                        title: Text(
                          labels.songTitle,
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: const TextStyle(fontWeight: FontWeight.w500),
                        ),
                        subtitle: Text(
                          '${labels.performer} • ${_formatDuration(song.duration)}',
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                        ),
                      );
                    },
                  ),
          ),
          const SizedBox(height: 12),
          SizedBox(
            width: double.infinity,
            height: 48,
            child: ElevatedButton.icon(
              style: ElevatedButton.styleFrom(
                backgroundColor: PunchyColors.pink,
                foregroundColor: PunchyColors.white,
                shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
              ),
              onPressed: _isSaving ? null : _savePlaylist,
              icon: _isSaving
                  ? const SizedBox(width: 18, height: 18, child: CircularProgressIndicator(strokeWidth: 2, color: PunchyColors.white))
                  : const Icon(Icons.playlist_add_check),
              label: Text(_isSaving ? 'Guardando...' : 'Guardar lista', style: const TextStyle(fontSize: 16, fontWeight: FontWeight.bold)),
            ),
          ),
        ],
      ),
    );
  }
}
