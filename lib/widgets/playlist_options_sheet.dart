import 'dart:io';

import 'package:material_ui/material_ui.dart';
import 'package:punchy/models/playlist_model.dart';
import 'package:punchy/theme/punchy_colors.dart';

// Modal Superior APPBAR  | Opciones del PlayList
Future<void> showPlaylistOptionsSheet({
  required BuildContext context,
  required PlaylistModel playlist,
  required VoidCallback onShare,
  required VoidCallback onAddSongs,
  required VoidCallback onEditOrder,
  required VoidCallback onEditInfo,
  required VoidCallback onCreateCover,
  VoidCallback? onDeletePlaylist,
}) {
  return showModalBottomSheet<void>(
    context: context,
    isScrollControlled: true,
    backgroundColor: const Color(0xFF1C1C1E),
    shape: const RoundedRectangleBorder(borderRadius: BorderRadius.vertical(top: Radius.circular(18))),
    builder: (sheetContext) {
      final maxHeight = MediaQuery.of(sheetContext).size.height * 0.80;
      final path = playlist.coverPath;
      final hasCustomCover = path != null && path.isNotEmpty && File(path).existsSync();

      return SafeArea(
        child: ConstrainedBox(
          constraints: BoxConstraints(maxHeight: maxHeight),
          child: SingleChildScrollView(
            padding: const EdgeInsets.symmetric(vertical: 12),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                Container(
                  width: 38,
                  height: 4,
                  margin: const EdgeInsets.only(bottom: 14),
                  decoration: BoxDecoration(color: PunchyColors.graySoft.withValues(alpha: 0.5), borderRadius: BorderRadius.circular(2)),
                ),
                Padding(
                  padding: const EdgeInsets.symmetric(horizontal: 20, vertical: 4),
                  child: Row(
                    children: [
                      Container(
                        width: 48,
                        height: 48,
                        decoration: BoxDecoration(
                          color: PunchyColors.pinkLight.withValues(alpha: 0.2),
                          borderRadius: BorderRadius.circular(8),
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

                        // const Icon(Icons.queue_music, color: PunchyColors.pink),
                      ),
                      const SizedBox(width: 12),
                      Expanded(
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Text(
                              playlist.name,
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                              style: const TextStyle(color: PunchyColors.white, fontSize: 18, fontWeight: FontWeight.bold),
                            ),
                            const SizedBox(height: 2),
                            Text(
                              'Punchy • ${playlist.songIds.length} temas',
                              style: const TextStyle(color: PunchyColors.graySoft, fontSize: 12),
                            ),
                          ],
                        ),
                      ),
                    ],
                  ),
                ),
                const Divider(color: Colors.white12, height: 16),
                ListTile(
                  dense: true,
                  leading: const Icon(Icons.share_outlined, color: PunchyColors.white),
                  title: const Text('Compartir', style: TextStyle(color: PunchyColors.white, fontSize: 16)),
                  onTap: () {
                    Navigator.of(sheetContext).pop();
                    onShare();
                  },
                ),
                ListTile(
                  dense: true,
                  leading: const Icon(Icons.add_circle_outline, color: PunchyColors.white),
                  title: const Text('Añadir a esta lista', style: TextStyle(color: PunchyColors.white, fontSize: 16)),
                  onTap: () {
                    Navigator.of(sheetContext).pop();
                    onAddSongs();
                  },
                ),
                ListTile(
                  dense: true,
                  leading: const Icon(Icons.menu, color: PunchyColors.white),
                  title: const Text('Editar lista', style: TextStyle(color: PunchyColors.white, fontSize: 16)),
                  onTap: () {
                    Navigator.of(sheetContext).pop();
                    onEditOrder();
                  },
                ),
                ListTile(
                  dense: true,
                  leading: const Icon(Icons.edit_outlined, color: PunchyColors.white),
                  title: const Text('Nombre e información', style: TextStyle(color: PunchyColors.white, fontSize: 16)),
                  onTap: () {
                    Navigator.of(sheetContext).pop();
                    onEditInfo();
                  },
                ),
                ListTile(
                  dense: true,
                  leading: const Icon(Icons.auto_fix_high, color: PunchyColors.white),
                  title: const Text('Crear portada', style: TextStyle(color: PunchyColors.white, fontSize: 16)),
                  onTap: () {
                    Navigator.of(sheetContext).pop();
                    onCreateCover();
                  },
                ),
                if (onDeletePlaylist != null)
                  ListTile(
                    dense: true,
                    leading: const Icon(Icons.delete_outline, color: PunchyColors.pink),
                    title: const Text('Eliminar playlist', style: TextStyle(color: PunchyColors.pink, fontSize: 16)),
                    onTap: () {
                      Navigator.of(sheetContext).pop();
                      onDeletePlaylist();
                    },
                  ),
              ],
            ),
          ),
        ),
      );
    },
  );
}
