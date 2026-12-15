import 'package:flutter/material.dart';
import 'package:on_audio_query/on_audio_query.dart' hide PlaylistModel;
import 'package:punchy/models/playlist_model.dart';
import 'package:punchy/models/song_custom_meta.dart';
import 'package:punchy/theme/punchy_colors.dart';
import 'package:punchy/widgets/song_cover_thumb.dart';

class CreatePlaylistScreen extends StatefulWidget {
  final List<SongModel> songs;
  final VoidCallback? onPlaylistCreated;

  const CreatePlaylistScreen({super.key, required this.songs, this.onPlaylistCreated});

  @override
  State<CreatePlaylistScreen> createState() => _CreatePlaylistScreenState();
}

class _CreatePlaylistScreenState extends State<CreatePlaylistScreen> {
  final TextEditingController _nameController = TextEditingController();
  final PlaylistStorage _storage = PlaylistStorage();
  final Set<int> _selectedSongIds = {};
  bool _isSaving = false;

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
          Row(
            mainAxisAlignment: MainAxisAlignment.spaceBetween,
            children: [
              const Text(
                'Seleccioná canciones',
                style: TextStyle(fontSize: 16, fontWeight: FontWeight.w600, color: PunchyColors.black),
              ),
              Text(
                '${_selectedSongIds.length} seleccionadas',
                style: const TextStyle(color: PunchyColors.pink, fontWeight: FontWeight.w600),
              ),
            ],
          ),
          const SizedBox(height: 8),
          Expanded(
            child: widget.songs.isEmpty
                ? const Center(
                    child: Text('No hay canciones disponibles en el dispositivo.', style: TextStyle(color: Colors.black54)),
                  )
                : ListView.separated(
                    itemCount: widget.songs.length,
                    separatorBuilder: (_, __) => const SizedBox.shrink(),
                    itemBuilder: (context, index) {
                      final song = widget.songs[index];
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
