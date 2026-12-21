import 'package:just_audio/just_audio.dart';
import 'package:material_ui/material_ui.dart';
import 'package:on_audio_query/on_audio_query.dart' hide PlaylistModel;
import 'package:punchy/models/playlist_model.dart';
import 'package:punchy/models/song_custom_meta.dart';
import 'package:punchy/theme/punchy_colors.dart';
import 'package:punchy/widgets/song_cover_thumb.dart';

enum _SongFilterMode { all, notInPlaylist, selected }

class AddSongsToPlaylistScreen extends StatefulWidget {
  final PlaylistModel playlist;
  final List<SongModel> allSongs;

  const AddSongsToPlaylistScreen({super.key, required this.playlist, required this.allSongs});

  @override
  State<AddSongsToPlaylistScreen> createState() => _AddSongsToPlaylistScreenState();
}

class _AddSongsToPlaylistScreenState extends State<AddSongsToPlaylistScreen> {
  final TextEditingController _searchController = TextEditingController();
  final Set<int> _selectedSongIds = <int>{};
  final AudioPlayer _previewPlayer = AudioPlayer();
  int? _previewingSongId;
  bool _isPreviewPlaying = false;

  String _query = '';
  _SongFilterMode _filterMode = _SongFilterMode.all;
  bool _isSaving = false;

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
    _previewPlayer.playerStateStream.listen((state) {
      if (!mounted) return;
      final completed = state.processingState == ProcessingState.completed;
      setState(() {
        _isPreviewPlaying = state.playing && !completed;
        if (completed) {
          _previewingSongId = null;
        }
      });
    });
  }

  @override
  void dispose() {
    _searchController.dispose();
    _previewPlayer.dispose();
    super.dispose();
  }

  // Repoductor MiniPlayer
  Future<void> _togglePreviewSong(SongModel song) async {
    if (song.uri == null) return;

    final isSameSong = _previewingSongId == song.id;
    if (isSameSong && _isPreviewPlaying) {
      await _previewPlayer.pause();
      return;
    }

    if (isSameSong && !_isPreviewPlaying) {
      await _previewPlayer.play();
      return;
    }

    setState(() {
      _previewingSongId = song.id;
      _isPreviewPlaying = true;
    });

    try {
      await _previewPlayer.setAudioSource(AudioSource.uri(Uri.parse(song.uri!)));
      await _previewPlayer.play();
    } catch (_) {
      if (!mounted) return;
      setState(() {
        _previewingSongId = null;
        _isPreviewPlaying = false;
      });
    }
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

  List<SongModel> get _filteredSongs {
    final normalizedQuery = _query.trim().toLowerCase();

    return widget.allSongs.where((song) {
      final alreadyInPlaylist = widget.playlist.songIds.contains(song.id);
      final isSelected = _selectedSongIds.contains(song.id);

      if (_filterMode == _SongFilterMode.notInPlaylist && alreadyInPlaylist) {
        return false;
      }
      if (_filterMode == _SongFilterMode.selected && !isSelected) {
        return false;
      }

      if (normalizedQuery.isEmpty) return true;

      final titleMatch = song.title.toLowerCase().contains(normalizedQuery);
      final artistMatch = (song.artist ?? '').toLowerCase().contains(normalizedQuery);
      return titleMatch || artistMatch;
    }).toList();
  }

  // Método Guardar cambios del Playlist
  Future<void> _saveSelectedSongs() async {
    if (_selectedSongIds.isEmpty || _isSaving) return;

    setState(() => _isSaving = true);

    try {
      int addedCount = 0;
      for (final songId in _selectedSongIds) {
        if (!widget.playlist.songIds.contains(songId)) {
          widget.playlist.songIds.add(songId);
          addedCount++;
        }
      }

      if (addedCount > 0) {
        await PlaylistStorage().updatePlaylist(widget.playlist);
      }

      if (!mounted) return;
      Navigator.of(context).pop(addedCount);
    } finally {
      if (mounted) {
        setState(() => _isSaving = false);
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    final songs = _filteredSongs;

    return Scaffold(
      backgroundColor: PunchyColors.black,
      appBar: AppBar(
        backgroundColor: const Color(0xFF141114),
        surfaceTintColor: Colors.transparent,
        foregroundColor: PunchyColors.white,
        leading: IconButton(tooltip: 'Volver', icon: const Icon(Icons.arrow_back), onPressed: () => Navigator.of(context).pop(0)),
        title: const Text('Añadir a esta lista', style: TextStyle(fontWeight: FontWeight.bold, fontSize: 18)),
        actions: [
          if (_selectedSongIds.isNotEmpty)
            TextButton(
              onPressed: () => setState(() => _selectedSongIds.clear()),
              child: const Text('Limpiar', style: TextStyle(color: PunchyColors.graySoft, fontSize: 13)),
            ),
        ],
      ),
      body: Container(
        decoration: BoxDecoration(
          gradient: LinearGradient(
            begin: Alignment.topCenter,
            end: Alignment.bottomCenter,
            stops: const [0.0, 0.35, 1.0],
            colors: [PunchyColors.pink.withValues(alpha: 0.25), const Color(0xFF161215), PunchyColors.black],
          ),
        ),
        child: Column(
          children: [
            // Filtros rápidos superiores
            SingleChildScrollView(
              scrollDirection: Axis.horizontal,
              padding: const EdgeInsets.fromLTRB(16, 10, 16, 8),
              child: Row(
                children: [
                  _buildFilterChip(label: 'Canciones (${widget.allSongs.length})', mode: _SongFilterMode.all),
                  const SizedBox(width: 8),
                  _buildFilterChip(label: 'No añadidas', mode: _SongFilterMode.notInPlaylist),
                  const SizedBox(width: 8),
                  _buildFilterChip(label: 'Seleccionadas (${_selectedSongIds.length})', mode: _SongFilterMode.selected),
                ],
              ),
            ),

            // Listado general de canciones
            Expanded(
              child: songs.isEmpty
                  ? const Center(
                      child: Padding(
                        padding: EdgeInsets.all(24),
                        child: Text(
                          'No se encontraron canciones con ese criterio.',
                          textAlign: TextAlign.center,
                          style: TextStyle(color: PunchyColors.graySoft),
                        ),
                      ),
                    )
                  : ListView.builder(
                      padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 4),
                      itemCount: songs.length,
                      itemBuilder: (context, index) {
                        final song = songs[index];
                        final isSelected = _selectedSongIds.contains(song.id);
                        final alreadyInPlaylist = widget.playlist.songIds.contains(song.id);
                        final isPreviewingThis = _previewingSongId == song.id && _isPreviewPlaying;
                        final labels = resolveSongLabels(
                          songId: song.id,
                          rawTitle: song.title,
                          rawArtist: song.artist,
                          overrides: _customMetaMap,
                        );

                        return ListTile(
                          contentPadding: const EdgeInsets.symmetric(horizontal: 6, vertical: 2),
                          onTap: () => _togglePreviewSong(song),
                          leading: InkWell(
                            borderRadius: BorderRadius.circular(6),
                            onTap: () => _togglePreviewSong(song),
                            child: Stack(
                              alignment: Alignment.center,
                              children: [
                                SongCoverThumb(
                                  songId: song.id,
                                  customArtworkPath: _customMetaMap[song.id]?.artworkPath,
                                  size: 46,
                                  radius: 8,
                                  iconSize: 22,
                                ),

                                if (isPreviewingThis)
                                  Container(
                                    width: 46,
                                    height: 46,
                                    decoration: BoxDecoration(
                                      color: PunchyColors.black.withValues(alpha: 0.55),
                                      borderRadius: BorderRadius.circular(6),
                                    ),
                                    child: const Icon(Icons.volume_up, color: PunchyColors.pink, size: 22),
                                  ),
                              ],
                            ),
                          ),
                          title: InkWell(
                            borderRadius: BorderRadius.circular(4),
                            onTap: () => _togglePreviewSong(song),
                            child: Text(
                              labels.songTitle,
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                              style: TextStyle(
                                color: isPreviewingThis ? PunchyColors.pink : (isSelected ? PunchyColors.pinkLight : PunchyColors.white),
                                fontWeight: (isPreviewingThis || isSelected) ? FontWeight.w600 : FontWeight.normal,
                              ),
                            ),
                          ),
                          subtitle: Text(
                            alreadyInPlaylist ? '${song.artist ?? 'Artista desconocido'} • Ya en la lista' : (labels.performer),
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style: TextStyle(
                              color: alreadyInPlaylist ? PunchyColors.pink.withValues(alpha: 0.85) : PunchyColors.graySoft,
                              fontSize: 12,
                            ),
                          ),
                          trailing: IconButton(
                            tooltip: isSelected ? 'Quitar selección' : 'Seleccionar tema',
                            icon: Icon(
                              isSelected ? Icons.check_circle : Icons.add_circle_outline,
                              color: isSelected ? PunchyColors.pink : PunchyColors.graySoft,
                              size: 28,
                            ),
                            onPressed: () => _toggleSong(song.id),
                          ),
                        );
                      },
                    ),
            ),

            // Barra inferior de búsqueda + botón para confirmar selección múltiple
            SafeArea(
              top: false,
              child: Container(
                padding: const EdgeInsets.fromLTRB(16, 10, 16, 12),
                decoration: BoxDecoration(
                  color: const Color(0xFF141114),
                  border: Border(top: BorderSide(color: PunchyColors.white.withValues(alpha: 0.08))),
                ),
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    if (_selectedSongIds.isNotEmpty) ...[
                      SizedBox(
                        width: double.infinity,
                        child: ElevatedButton.icon(
                          style: ElevatedButton.styleFrom(
                            backgroundColor: PunchyColors.pink,
                            foregroundColor: PunchyColors.white,
                            padding: const EdgeInsets.symmetric(vertical: 12),
                            shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(24)),
                          ),
                          onPressed: _isSaving ? null : _saveSelectedSongs,
                          icon: _isSaving
                              ? const SizedBox(
                                  width: 18,
                                  height: 18,
                                  child: CircularProgressIndicator(strokeWidth: 2, color: PunchyColors.white),
                                )
                              : const Icon(Icons.playlist_add),
                          label: Text(
                            'Añadir ${_selectedSongIds.length} ${_selectedSongIds.length == 1 ? 'tema' : 'temas'}',
                            style: const TextStyle(fontWeight: FontWeight.bold),
                          ),
                        ),
                      ),
                      const SizedBox(height: 10),
                    ],
                    TextField(
                      controller: _searchController,
                      style: const TextStyle(color: PunchyColors.white),
                      onChanged: (value) => setState(() => _query = value),
                      decoration: InputDecoration(
                        hintText: '¿Qué querés añadir?',
                        hintStyle: const TextStyle(color: PunchyColors.graySoft),
                        prefixIcon: const Icon(Icons.search, color: PunchyColors.graySoft),
                        suffixIcon: _query.isNotEmpty
                            ? IconButton(
                                icon: const Icon(Icons.close, color: PunchyColors.graySoft),
                                onPressed: () {
                                  _searchController.clear();
                                  setState(() => _query = '');
                                },
                              )
                            : null,
                        filled: true,
                        fillColor: const Color(0xFF262226),
                        contentPadding: const EdgeInsets.symmetric(vertical: 10, horizontal: 16),
                        border: OutlineInputBorder(borderRadius: BorderRadius.circular(28), borderSide: BorderSide.none),
                      ),
                    ),
                  ],
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildFilterChip({required String label, required _SongFilterMode mode}) {
    final selected = _filterMode == mode;
    return ChoiceChip(
      label: Text(
        label,
        style: TextStyle(
          color: selected ? PunchyColors.black : PunchyColors.white,
          fontWeight: selected ? FontWeight.bold : FontWeight.normal,
          fontSize: 12,
        ),
      ),
      selected: selected,
      selectedColor: PunchyColors.pink,
      backgroundColor: const Color(0xFF262226),
      side: BorderSide(color: selected ? PunchyColors.pink : PunchyColors.white.withValues(alpha: 0.12)),
      onSelected: (_) => setState(() => _filterMode = mode),
    );
  }
}
