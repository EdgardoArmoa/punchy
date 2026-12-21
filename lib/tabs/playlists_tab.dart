import 'package:material_ui/material_ui.dart';
import 'package:on_audio_query/on_audio_query.dart' hide PlaylistModel;
import 'package:punchy/models/playlist_model.dart';
import 'package:punchy/theme/punchy_colors.dart';
import 'package:punchy/widgets/playlist_grid_card.dart';

class PlaylistsTab extends StatelessWidget {
  final List<PlaylistModel> playlists;
  final ValueChanged<PlaylistModel> onOpenPlaylist;
  final SongModel? currentSong;
  final bool isPlaying;

  const PlaylistsTab({super.key, required this.playlists, required this.onOpenPlaylist, this.currentSong, this.isPlaying = false});

  @override
  Widget build(BuildContext context) {
    if (playlists.isEmpty) {
      return const Center(
        child: Padding(
          padding: EdgeInsets.all(24),
          child: Text(
            'Todavía no tenés listas creadas. Usá "Crear Lista" para armar la primera.',
            textAlign: TextAlign.center,
            style: TextStyle(color: PunchyColors.graySoft, fontSize: 15),
          ),
        ),
      );
    }

    return CustomScrollView(
      slivers: [
        SliverPadding(
          padding: const EdgeInsets.fromLTRB(10, 10, 10, 170),
          sliver: SliverGrid(
            gridDelegate: const SliverGridDelegateWithFixedCrossAxisCount(
              crossAxisCount: 2,
              mainAxisSpacing: 12,
              crossAxisSpacing: 12,
              childAspectRatio: 1.55,
            ),
            delegate: SliverChildBuilderDelegate((context, index) {
              final playlist = playlists[index];
              final song = currentSong;
              final isCurrent = song != null && playlist.songIds.contains(song.id);

              return PlaylistGridCard(
                playlist: playlist,
                index: index,
                isCurrent: isCurrent,
                isPlaying: isPlaying,
                onTap: () => onOpenPlaylist(playlist),
              );
            }, childCount: playlists.length),
          ),
        ),
      ],
    );
  }
}
