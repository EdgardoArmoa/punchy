import 'dart:io';

import 'package:image_picker/image_picker.dart';
import 'package:material_ui/material_ui.dart';
import 'package:on_audio_query/on_audio_query.dart' hide PlaylistModel;
import 'package:punchy/models/playlist_model.dart';
import 'package:punchy/services/backup_service.dart';
import 'package:punchy/theme/punchy_colors.dart';

// Método para editar el Nombre e Descripcion de PlayList
Future<bool> showPlaylistEditInfoSheet({
  required BuildContext context,
  required PlaylistModel playlist,
  required List<SongModel> songs,
}) async {
  final nameController = TextEditingController(text: playlist.name);
  final descController = TextEditingController(text: playlist.description ?? '');
  String? currentCoverPath = playlist.coverPath;

  Future<String?> pickCoverSource(BuildContext sheetContext) async {
    final source = await showModalBottomSheet<ImageSource>(
      context: sheetContext,
      backgroundColor: const Color(0xFF1C1C1E),
      shape: const RoundedRectangleBorder(borderRadius: BorderRadius.vertical(top: Radius.circular(18))),
      builder: (sourceContext) {
        return SafeArea(
          child: Padding(
            padding: const EdgeInsets.symmetric(vertical: 12),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                Container(
                  width: 38,
                  height: 4,
                  margin: const EdgeInsets.only(bottom: 12),
                  decoration: BoxDecoration(color: PunchyColors.graySoft.withValues(alpha: 0.5), borderRadius: BorderRadius.circular(2)),
                ),
                ListTile(
                  leading: const Icon(Icons.camera_alt_outlined, color: PunchyColors.white),
                  title: const Text('Hacer foto', style: TextStyle(color: PunchyColors.white)),
                  onTap: () => Navigator.of(sourceContext).pop(ImageSource.camera),
                ),
                ListTile(
                  leading: const Icon(Icons.photo_library_outlined, color: PunchyColors.white),
                  title: const Text('Elegir foto', style: TextStyle(color: PunchyColors.white)),
                  onTap: () => Navigator.of(sourceContext).pop(ImageSource.gallery),
                ),
              ],
            ),
          ),
        );
      },
    );

    if (source == null) return null;

    try {
      final picker = ImagePicker();
      final XFile? pickedFile = await picker.pickImage(source: source, imageQuality: 85, maxWidth: 1080);
      if (pickedFile == null) return null;
      return await BackupService.persistImage(pickedFile.path);
    } catch (e) {
      if (!context.mounted) return null;
      ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text('No se pudo obtener la imagen: $e')));
      return null;
    }
  }

  final result = await showModalBottomSheet(
    context: context,
    isScrollControlled: true,
    backgroundColor: const Color(0xFF1C1C1E),
    shape: const RoundedRectangleBorder(borderRadius: BorderRadius.vertical(top: Radius.circular(18))),
    builder: (sheetContext) {
      return StatefulBuilder(
        builder: (modalContext, setModalState) {
          return Padding(
            padding: EdgeInsets.fromLTRB(16, 14, 16, MediaQuery.of(sheetContext).viewInsets.bottom + 20),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                Row(
                  mainAxisAlignment: MainAxisAlignment.spaceBetween,
                  children: [
                    TextButton(
                      onPressed: () => Navigator.of(sheetContext).pop(),
                      child: const Text('Cancelar', style: TextStyle(color: PunchyColors.graySoft, fontSize: 14)),
                    ),
                    const Text(
                      'Nombre e información',
                      style: TextStyle(color: PunchyColors.white, fontSize: 16, fontWeight: FontWeight.bold),
                    ),
                    TextButton(
                      onPressed: () {
                        final trimmedName = nameController.text.trim();
                        if (trimmedName.isEmpty) return;

                        final trimmedDesc = descController.text.trim();
                        Navigator.of(sheetContext).pop({
                          'name': trimmedName,
                          'description': trimmedDesc.isEmpty ? null : trimmedDesc,
                          'coverPath': currentCoverPath,
                        });
                      },
                      child: const Text(
                        'Guardar',
                        style: TextStyle(color: PunchyColors.pink, fontWeight: FontWeight.bold, fontSize: 14),
                      ),
                    ),
                  ],
                ),
                const Divider(color: Colors.white12, height: 16),
                const SizedBox(height: 6),
                Row(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    InkWell(
                      borderRadius: BorderRadius.circular(10),
                      onTap: () async {
                        final pickedPath = await pickCoverSource(modalContext);
                        if (pickedPath == null) return;
                        setModalState(() {
                          currentCoverPath = pickedPath;
                        });
                      },
                      child: Stack(
                        alignment: Alignment.bottomRight,
                        children: [
                          Container(
                            width: 96,
                            height: 96,
                            decoration: BoxDecoration(
                              color: PunchyColors.pinkLight.withValues(alpha: 0.2),
                              borderRadius: BorderRadius.circular(10),
                              border: Border.all(color: PunchyColors.pink.withValues(alpha: 0.35)),
                            ),
                            child: _PlaylistModalCoverContent(
                              coverPath: currentCoverPath,
                              fallbackSongId: songs.isNotEmpty ? songs.first.id : null,
                              radius: 10,
                            ),
                          ),
                          Container(
                            margin: const EdgeInsets.all(6),
                            padding: const EdgeInsets.all(5),
                            decoration: BoxDecoration(color: PunchyColors.black.withValues(alpha: 0.72), shape: BoxShape.circle),
                            child: const Icon(Icons.camera_alt, size: 15, color: PunchyColors.white),
                          ),
                        ],
                      ),
                    ),
                    const SizedBox(width: 14),
                    Expanded(
                      child: Column(
                        children: [
                          TextField(
                            controller: nameController,
                            style: const TextStyle(color: PunchyColors.white),
                            decoration: InputDecoration(
                              labelText: 'Nombre',
                              labelStyle: const TextStyle(color: PunchyColors.graySoft, fontSize: 12),
                              filled: true,
                              fillColor: const Color(0xFF2A262A),
                              contentPadding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
                              border: OutlineInputBorder(borderRadius: BorderRadius.circular(8), borderSide: BorderSide.none),
                            ),
                          ),
                          const SizedBox(height: 10),
                          TextField(
                            controller: descController,
                            maxLines: 3,
                            style: const TextStyle(color: PunchyColors.white, fontSize: 14),
                            decoration: InputDecoration(
                              hintText: 'Añadir descripción',
                              hintStyle: const TextStyle(color: PunchyColors.graySoft, fontSize: 13),
                              filled: true,
                              fillColor: const Color(0xFF2A262A),
                              contentPadding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
                              border: OutlineInputBorder(borderRadius: BorderRadius.circular(8), borderSide: BorderSide.none),
                            ),
                          ),
                        ],
                      ),
                    ),
                    const SizedBox(height: 180),
                  ],
                ),
              ],
            ),
          );
        },
      );
    },
  );

  Future<void>.delayed(const Duration(milliseconds: 350), () {
    nameController.dispose();
    descController.dispose();
  });

  if (result == null || !context.mounted) return false;

  final updatedPlaylist = playlist.copyWith(
    name: result['name'] as String,
    description: result['description'] as String?,
    coverPath: result['coverPath'] as String?,
  );

  await PlaylistStorage().updatePlaylist(updatedPlaylist);
  if (!context.mounted) return true;

  ScaffoldMessenger.of(context).showSnackBar(const SnackBar(content: Text('Se actualizaron el nombre y la información de la lista.')));
  return true;
}

class _PlaylistModalCoverContent extends StatelessWidget {
  final String? coverPath;
  final int? fallbackSongId;
  final double radius;

  const _PlaylistModalCoverContent({required this.coverPath, required this.fallbackSongId, required this.radius});

  @override
  Widget build(BuildContext context) {
    final trimmed = coverPath?.trim();
    if (trimmed != null && trimmed.isNotEmpty && File(trimmed).existsSync()) {
      return ClipRRect(
        borderRadius: BorderRadius.circular(radius),
        child: Image.file(File(trimmed), width: 96, height: 96, fit: BoxFit.cover),
      );
    }

    if (fallbackSongId != null) {
      return QueryArtworkWidget(
        id: fallbackSongId!,
        type: ArtworkType.AUDIO,
        artworkBorder: BorderRadius.circular(radius),
        nullArtworkWidget: const Icon(Icons.queue_music, size: 42, color: PunchyColors.pink),
      );
    }

    return const Icon(Icons.queue_music, size: 42, color: PunchyColors.pink);
  }
}
