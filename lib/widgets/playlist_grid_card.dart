import 'dart:io';

import 'package:material_ui/material_ui.dart';
import 'package:punchy/models/playlist_model.dart';
import 'package:punchy/theme/punchy_colors.dart';

class PlaylistGridCard extends StatelessWidget {
  final PlaylistModel playlist;
  final int index;
  final VoidCallback onTap;
  final bool isCurrent;
  final bool isPlaying;

  const PlaylistGridCard({
    super.key,
    required this.playlist,
    required this.index,
    required this.onTap,
    this.isCurrent = false,
    this.isPlaying = false,
  });

  @override
  Widget build(BuildContext context) {
    final bgColor = PunchyColors.playlistCardColor(playlist.id, index);
    final path = playlist.coverPath;
    final hasCustomCover = path != null && path.isNotEmpty && File(path).existsSync();

    return InkWell(
      borderRadius: BorderRadius.circular(10),
      onTap: onTap,
      child: Container(
        decoration: BoxDecoration(color: bgColor, borderRadius: BorderRadius.circular(10)),
        clipBehavior: Clip.antiAlias,
        child: Stack(
          children: [
            // Portada inclinada abajo a la derecha
            Positioned(
              right: -10,
              bottom: -10,
              child: Transform.rotate(
                angle: 0.36, // ~20 grados
                child: Container(
                  width: 78,
                  height: 78,
                  decoration: BoxDecoration(
                    color: PunchyColors.black.withValues(alpha: 0.25),
                    borderRadius: BorderRadius.circular(8),
                    boxShadow: [BoxShadow(color: PunchyColors.black.withValues(alpha: 0.35), blurRadius: 8, offset: const Offset(-2, 3))],
                  ),
                  child: ClipRRect(
                    borderRadius: BorderRadius.circular(8),
                    child: hasCustomCover
                        ? Image.file(File(path), fit: BoxFit.cover)
                        : Container(
                            color: PunchyColors.black.withValues(alpha: 0.3),
                            child: const Icon(Icons.queue_music, color: PunchyColors.white, size: 32),
                          ),
                  ),
                ),
              ),
            ),

            // Título y cantidad de temas arriba a la izquierda
            Padding(
              padding: const EdgeInsets.fromLTRB(12, 12, 40, 12),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    playlist.name,
                    maxLines: 2,
                    overflow: TextOverflow.ellipsis,
                    style: const TextStyle(color: PunchyColors.white, fontSize: 16, fontWeight: FontWeight.w800, height: 1.15),
                  ),
                  const SizedBox(height: 6),
                  Text(
                    '${playlist.songIds.length} temas',
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: TextStyle(color: PunchyColors.white.withValues(alpha: 0.85), fontSize: 12, fontWeight: FontWeight.w500),
                  ),
                ],
              ),
            ),
            // Ecualizador animado abajo a la izquierda
            if (isCurrent)
              Positioned(
                left: 12,
                bottom: 12,
                child: isPlaying
                    ? Image.asset(
                        'assets/punchy_equalizer_white.gif',
                        key: const ValueKey('eq_playing'),
                        width: 22,
                        height: 22,
                        fit: BoxFit.contain,
                      )
                    : Image.asset(
                        'assets/punchy_equalizer_pause.png',
                        key: const ValueKey('eq_paused'),
                        width: 22,
                        height: 22,
                        fit: BoxFit.contain,
                        color: PunchyColors.white, // tiñe el ícono de pausa de blanco
                        colorBlendMode: BlendMode.srcIn,
                      ),
              ),
          ],
        ),
      ),
    );
  }
}
