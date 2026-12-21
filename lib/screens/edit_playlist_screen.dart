import 'package:material_ui/material_ui.dart';
import 'package:on_audio_query/on_audio_query.dart' hide PlaylistModel;
import 'package:punchy/models/playlist_model.dart';
import 'package:punchy/services/playback_engine.dart';
import 'package:punchy/theme/punchy_colors.dart';
import 'package:punchy/widgets/mini_player.dart';

// Editar Lista - Ordenar manualmente los temas dentro de un Playlist
class EditPlaylistScreen extends StatefulWidget {
  final PlaylistModel playlist;
  final List<SongModel> songs;

  const EditPlaylistScreen({super.key, required this.playlist, required this.songs});

  @override
  State<EditPlaylistScreen> createState() => _EditPlaylistScreenState();
}

class _EditPlaylistScreenState extends State<EditPlaylistScreen> {
  final PlaybackEngine _engine = PlaybackEngine.instance;

  late List<SongModel> _workingSongs;
  bool _isSaving = false;
  bool _hasChanges = false;

  @override
  void initState() {
    super.initState();
    _workingSongs = List<SongModel>.from(widget.songs);
    _engine.currentSongNotifier.addListener(_onEngineChanged);
    _engine.isPlayingNotifier.addListener(_onEngineChanged);
  }

  @override
  void dispose() {
    _engine.currentSongNotifier.removeListener(_onEngineChanged);
    _engine.isPlayingNotifier.removeListener(_onEngineChanged);
    super.dispose();
  }

  void _onEngineChanged() {
    if (mounted) setState(() {});
  }

  void _removeSongAt(int index) {
    setState(() {
      _workingSongs.removeAt(index);
      _hasChanges = true;
    });
  }

  void _onReorder(int oldIndex, int newIndex) {
    setState(() {
      if (newIndex > oldIndex) {
        newIndex -= 1;
      }
      final moved = _workingSongs.removeAt(oldIndex);
      _workingSongs.insert(newIndex, moved);
      _hasChanges = true;
    });
  }

  Future<void> _playSong(SongModel song) async {
    try {
      // Actualiza la cola activa al orden actual en edición y reproduce el tema
      _engine.setActiveQueue(List<SongModel>.from(_workingSongs), widget.playlist.name);
      await _engine.playSong(song);
    } catch (e) {
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text('No se pudo reproducir el tema: $e')));
    }
  }

  Future<void> _saveChanges() async {
    if (_isSaving) return;
    setState(() => _isSaving = true);

    try {
      widget.playlist.songIds
        ..clear()
        ..addAll(_workingSongs.map((s) => s.id));

      await PlaylistStorage().updatePlaylist(widget.playlist);
      if (!mounted) return;
      Navigator.of(context).pop(true);
    } finally {
      if (mounted) {
        setState(() => _isSaving = false);
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    final currentSong = _engine.currentSong;
    final isPlaying = _engine.isPlaying;

    return Scaffold(
      backgroundColor: PunchyColors.black,
      appBar: AppBar(
        backgroundColor: const Color(0xFF141114),
        surfaceTintColor: Colors.transparent,
        foregroundColor: PunchyColors.white,
        leading: IconButton(tooltip: 'Volver', icon: const Icon(Icons.arrow_back), onPressed: () => Navigator.of(context).pop(false)),
        title: const Text('Editar lista', style: TextStyle(fontWeight: FontWeight.bold, fontSize: 18)),
        actions: [
          TextButton(
            onPressed: (_hasChanges && !_isSaving) ? _saveChanges : null,
            child: _isSaving
                ? const SizedBox(width: 18, height: 18, child: CircularProgressIndicator(strokeWidth: 2, color: PunchyColors.pink))
                : Text(
                    'Guardar',
                    style: TextStyle(
                      color: _hasChanges ? PunchyColors.pink : PunchyColors.graySoft,
                      fontWeight: FontWeight.bold,
                      fontSize: 15,
                    ),
                  ),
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
        child: _workingSongs.isEmpty
            ? const Center(
                child: Padding(
                  padding: EdgeInsets.all(24),
                  child: Text(
                    'Esta lista no tiene temas.',
                    textAlign: TextAlign.center,
                    style: TextStyle(color: PunchyColors.graySoft),
                  ),
                ),
              )
            : ReorderableListView.builder(
                buildDefaultDragHandles: false,
                padding: const EdgeInsets.only(bottom: 34),
                itemCount: _workingSongs.length,
                onReorderItem: _onReorder,
                proxyDecorator: (child, index, animation) {
                  return Material(color: const Color(0xFF221D22), elevation: 6, borderRadius: BorderRadius.circular(10), child: child);
                },
                itemBuilder: (context, index) {
                  final song = _workingSongs[index];
                  final isCurrent = currentSong?.id == song.id;

                  return ListTile(
                    key: ValueKey(song.id),
                    contentPadding: const EdgeInsets.symmetric(horizontal: 6, vertical: 2),
                    leading: Row(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        IconButton(
                          tooltip: 'Quitar de la lista',
                          icon: const Icon(Icons.remove_circle_outline, color: PunchyColors.graySoft, size: 24),
                          onPressed: () => _removeSongAt(index),
                        ),
                        const SizedBox(width: 4),
                        QueryArtworkWidget(
                          id: song.id,
                          type: ArtworkType.AUDIO,
                          artworkBorder: BorderRadius.circular(6),
                          nullArtworkWidget: Container(
                            width: 46,
                            height: 46,
                            decoration: BoxDecoration(
                              color: PunchyColors.pinkLight.withValues(alpha: 0.2),
                              borderRadius: BorderRadius.circular(6),
                            ),
                            child: const Icon(Icons.music_note, color: PunchyColors.pink),
                          ),
                        ),
                      ],
                    ),
                    title: Text(
                      song.title,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: TextStyle(color: isCurrent ? PunchyColors.pink : PunchyColors.white),
                    ),
                    subtitle: Text(
                      song.artist ?? 'Artista desconocido',
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: const TextStyle(color: PunchyColors.graySoft, fontSize: 12),
                    ),
                    trailing: ReorderableDragStartListener(
                      index: index,
                      child: const Padding(
                        padding: EdgeInsets.all(8.0),
                        child: Icon(Icons.drag_handle, color: PunchyColors.graySoft),
                      ),
                    ),
                    onTap: () => _playSong(song),
                  );
                },
              ),
      ),
      bottomNavigationBar: currentSong == null
          ? null
          : SafeArea(
              child: MiniPlayer(
                song: currentSong,
                isPlaying: isPlaying,
                onTogglePlayPause: _engine.togglePlayPause,
                onSkipNext: _engine.skipNext,
                audioPlayer: _engine.activePlayer,
                activePlayerListenable: _engine.crossfade.activePlayerListenable,
                currentSongListenable: _engine.currentSongNotifier,
                sourceLabel: _engine.activeQueueLabel ?? widget.playlist.name,
                queue: _engine.queue.isNotEmpty ? _engine.queue : _workingSongs,
                onSongChanged: _engine.setNowPlaying,
              ),
            ),
    );
  }
}
