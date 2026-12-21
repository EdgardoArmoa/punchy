import 'dart:io';

import 'package:material_ui/material_ui.dart';
import 'package:on_audio_query/on_audio_query.dart';
import 'package:punchy/theme/punchy_colors.dart';

// importá tu archivo de PunchyColors

class SongCoverThumb extends StatelessWidget {
  final int songId;
  final String? customArtworkPath;
  final double size;
  final double radius;
  final double iconSize;

  const SongCoverThumb({super.key, required this.songId, this.customArtworkPath, this.size = 56, this.radius = 8, this.iconSize = 24});

  @override
  Widget build(BuildContext context) {
    final path = customArtworkPath?.trim();
    if (path != null && path.isNotEmpty) {
      final file = File(path);
      if (file.existsSync()) {
        return ClipRRect(
          borderRadius: BorderRadius.circular(radius),
          child: Image.file(file, width: size, height: size, fit: BoxFit.cover, errorBuilder: (_, __, ___) => _defaultArtwork()),
        );
      }
    }
    return _defaultArtwork();
  }

  Widget _defaultArtwork() {
    return QueryArtworkWidget(
      id: songId,
      type: ArtworkType.AUDIO,
      artworkWidth: size,
      artworkHeight: size,
      artworkBorder: BorderRadius.circular(radius),
      nullArtworkWidget: Container(
        width: size,
        height: size,
        decoration: BoxDecoration(color: PunchyColors.pinkLight.withValues(alpha: 0.2), borderRadius: BorderRadius.circular(radius)),
        child: Icon(Icons.music_note, color: PunchyColors.pink, size: iconSize),
      ),
    );
  }
}
