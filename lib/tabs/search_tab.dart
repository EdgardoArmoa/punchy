import 'package:flutter/material.dart';
import 'package:on_audio_query/on_audio_query.dart' hide PlaylistModel;
import 'package:punchy/models/song_custom_meta.dart';
import 'package:punchy/theme/punchy_colors.dart';
import 'package:punchy/widgets/song_options_sheet.dart';

class SearchTab extends StatefulWidget {
  final TextEditingController searchController;
  final String searchQuery;
  final ValueChanged<String> onSearchChanged;
  final VoidCallback onClearSearch;
  final List<SongModel> songs;
  final SongModel? currentSong;
  final bool isPlaying;
  final ValueChanged<SongModel> onSongTap;
  final VoidCallback? onPlaylistChanged;

  const SearchTab({
    super.key,
    required this.searchController,
    required this.searchQuery,
    required this.onSearchChanged,
    required this.onClearSearch,
    required this.songs,
    required this.currentSong,
    required this.isPlaying,
    required this.onSongTap,
    this.onPlaylistChanged,
  });

  @override
  State<SearchTab> createState() => _SearchTabState();
}

class _SearchTabState extends State<SearchTab> {
  String _formatDuration(int? milliseconds) {
    if (milliseconds == null || milliseconds <= 0) return '0:00';
    final totalSeconds = milliseconds ~/ 1000;
    final minutes = totalSeconds ~/ 60;
    final seconds = totalSeconds % 60;
    return '$minutes:${seconds.toString().padLeft(2, '0')}';
  }

  // Mostrar los metadatos en cada cacion
  Map<int, SongCustomMeta> _customMetaById = {};

  Future<void> _loadCustomMetadata() async {
    final loaded = await SongMetadataStorage.loadAll();
    if (!mounted) return;
    setState(() {
      _customMetaById = loaded;
    });
  }

  @override
  void initState() {
    super.initState();
    _loadCustomMetadata();
  }

  @override
  Widget build(BuildContext context) {
    final query = widget.searchQuery.trim().toLowerCase();
    final filteredSongs = query.isEmpty
        ? widget.songs
        : widget.songs.where((song) {
            final labels = resolveSongLabels(songId: song.id, rawTitle: song.title, rawArtist: song.artist, overrides: _customMetaById);
            final rawTitle = song.title.toLowerCase();
            final rawArtist = (song.artist ?? '').toLowerCase();
            final resolvedTitle = labels.songTitle.toLowerCase();
            final resolvedPerformer = labels.performer.toLowerCase();

            return rawTitle.contains(query) ||
                rawArtist.contains(query) ||
                resolvedTitle.contains(query) ||
                resolvedPerformer.contains(query);
          }).toList();

    return Column(
      children: [
        Padding(
          padding: const EdgeInsets.fromLTRB(16, 16, 16, 8),
          child: TextField(
            controller: widget.searchController,
            style: const TextStyle(color: PunchyColors.white),
            onChanged: widget.onSearchChanged,
            decoration: InputDecoration(
              hintText: 'Buscar por canción o artista...',
              hintStyle: const TextStyle(color: PunchyColors.graySoft),
              prefixIcon: const Icon(Icons.search, color: PunchyColors.pink),
              suffixIcon: widget.searchQuery.isNotEmpty
                  ? IconButton(
                      icon: const Icon(Icons.clear, color: PunchyColors.graySoft),
                      onPressed: widget.onClearSearch,
                    )
                  : null,
              filled: true,
              fillColor: PunchyColors.pinkLight.withValues(alpha: 0.12),
              border: OutlineInputBorder(
                borderRadius: BorderRadius.circular(12),
                borderSide: BorderSide(color: PunchyColors.pink.withValues(alpha: 0.4)),
              ),
              enabledBorder: OutlineInputBorder(
                borderRadius: BorderRadius.circular(12),
                borderSide: BorderSide(color: PunchyColors.pink.withValues(alpha: 0.4)),
              ),
              focusedBorder: OutlineInputBorder(
                borderRadius: BorderRadius.circular(12),
                borderSide: const BorderSide(color: PunchyColors.pink, width: 2),
              ),
            ),
          ),
        ),
        Expanded(
          child: filteredSongs.isEmpty
              ? Center(
                  child: Padding(
                    padding: const EdgeInsets.all(24),
                    child: Text(
                      query.isEmpty ? 'No se encontraron canciones en el dispositivo.' : 'No hay resultados para "${widget.searchQuery}".',
                      textAlign: TextAlign.center,
                      style: const TextStyle(color: PunchyColors.graySoft, fontSize: 15),
                    ),
                  ),
                )
              : ListView.separated(
                  // padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
                  itemCount: filteredSongs.length,
                  separatorBuilder: (_, __) => const SizedBox.shrink(),
                  itemBuilder: (context, index) {
                    final song = filteredSongs[index];
                    final isCurrent = widget.currentSong?.id == song.id;
                    final labels = resolveSongLabels(
                      songId: song.id,
                      rawTitle: song.title,
                      rawArtist: song.artist,
                      overrides: _customMetaById,
                    );

                    return ListTile(
                      selected: isCurrent,
                      selectedTileColor: PunchyColors.pinkLight.withValues(alpha: 0.15),
                      leading: QueryArtworkWidget(
                        id: song.id,
                        type: ArtworkType.AUDIO,
                        artworkBorder: BorderRadius.circular(8),
                        nullArtworkWidget: Container(
                          width: 46,
                          height: 46,
                          decoration: BoxDecoration(
                            color: PunchyColors.pinkLight.withValues(alpha: 0.25),
                            borderRadius: BorderRadius.circular(8),
                          ),
                          child: const Icon(Icons.music_note, color: PunchyColors.pink),
                        ),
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
                            onPlaylistChanged: () {
                              widget.onPlaylistChanged?.call();
                              if (mounted) {
                                setState(() {});
                              }
                            },
                          );
                          await _loadCustomMetadata();
                        },
                      ),
                      onTap: () => widget.onSongTap(song),
                    );
                  },
                ),
        ),
      ],
    );
  }
}
