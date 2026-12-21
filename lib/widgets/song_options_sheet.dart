import 'dart:io';

import 'package:flutter/services.dart';
import 'package:image_picker/image_picker.dart';
import 'package:material_ui/material_ui.dart';
import 'package:on_audio_query/on_audio_query.dart' hide PlaylistModel;
import 'package:path_provider/path_provider.dart';
import 'package:punchy/models/playlist_model.dart';
import 'package:punchy/models/song_custom_meta.dart';
import 'package:punchy/theme/punchy_colors.dart';
import 'package:punchy/widgets/song_cover_thumb.dart';

class SongOptionsSheet {
  SongOptionsSheet._();

  static void _showComingSoon(BuildContext context, String optionName) {
    ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text('$optionName: próximamente disponible.')));
  }

  static Future<void> addSongToPlaylistAndNotify({
    required BuildContext context,
    required PlaylistModel playlist,
    required SongModel song,
    VoidCallback? onChanged,
  }) async {
    if (playlist.songIds.contains(song.id)) {
      ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text('"${song.title}" ya está en "${playlist.name}".')));
      return;
    }

    await PlaylistStorage().addSongToPlaylist(playlist.id, song.id);
    if (!context.mounted) return;

    onChanged?.call();

    ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text('Añadido a "${playlist.name}".')));
  }

  static Future<void> removeSongFromPlaylistAndNotify({
    required BuildContext context,
    required PlaylistModel playlist,
    required SongModel song,
    VoidCallback? onChanged,
  }) async {
    playlist.songIds.remove(song.id);
    await PlaylistStorage().updatePlaylist(playlist);
    if (!context.mounted) return;

    onChanged?.call();

    ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text('Se quitó "${song.title}" de "${playlist.name}".')));
  }

  static Future<void> openAddToPlaylistSheet({
    required BuildContext context,
    required SongModel song,
    VoidCallback? onPlaylistUpdated,
  }) async {
    final playlists = await PlaylistStorage().loadPlaylists();
    if (!context.mounted) return;

    await showModalBottomSheet<void>(
      context: context,
      backgroundColor: const Color(0xFF1C1C1E),
      shape: const RoundedRectangleBorder(borderRadius: BorderRadius.vertical(top: Radius.circular(18))),
      builder: (sheetContext) {
        return SafeArea(
          child: Padding(
            padding: const EdgeInsets.symmetric(vertical: 14),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Center(
                  child: Container(
                    width: 38,
                    height: 4,
                    margin: const EdgeInsets.only(bottom: 14),
                    decoration: BoxDecoration(color: PunchyColors.graySoft.withValues(alpha: 0.5), borderRadius: BorderRadius.circular(2)),
                  ),
                ),
                const Padding(
                  padding: EdgeInsets.symmetric(horizontal: 20, vertical: 4),
                  child: Text(
                    'Añadir a lista',
                    style: TextStyle(color: PunchyColors.white, fontSize: 18, fontWeight: FontWeight.bold),
                  ),
                ),
                Padding(
                  padding: const EdgeInsets.symmetric(horizontal: 20),
                  child: Text(
                    song.title,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: const TextStyle(color: PunchyColors.graySoft, fontSize: 13),
                  ),
                ),
                const Divider(color: Colors.white12, height: 20),
                if (playlists.isEmpty)
                  const Padding(
                    padding: EdgeInsets.all(20),
                    child: Text(
                      'Todavía no tenés listas creadas. Podés crear una desde la pestaña Crear.',
                      style: TextStyle(color: PunchyColors.graySoft),
                    ),
                  )
                else
                  Flexible(
                    child: ListView.builder(
                      shrinkWrap: true,
                      itemCount: playlists.length,
                      itemBuilder: (context, index) {
                        final playlist = playlists[index];
                        final alreadyInList = playlist.songIds.contains(song.id);

                        return ListTile(
                          leading: const Icon(Icons.queue_music, color: PunchyColors.pink),
                          title: Text(playlist.name, style: const TextStyle(color: PunchyColors.white)),
                          subtitle: Text(
                            alreadyInList ? 'Ya está en esta lista' : '${playlist.songIds.length} temas',
                            style: TextStyle(color: alreadyInList ? PunchyColors.pinkLight : PunchyColors.graySoft, fontSize: 12),
                          ),
                          trailing: alreadyInList
                              ? const Icon(Icons.check, color: PunchyColors.pink)
                              : const Icon(Icons.add, color: PunchyColors.white),
                          onTap: alreadyInList
                              ? null
                              : () async {
                                  Navigator.of(sheetContext).pop();
                                  await addSongToPlaylistAndNotify(
                                    context: context,
                                    playlist: playlist,
                                    song: song,
                                    onChanged: onPlaylistUpdated,
                                  );
                                },
                        );
                      },
                    ),
                  ),
              ],
            ),
          ),
        );
      },
    );
  }

  static Future<void> show({
    required BuildContext context,
    required SongModel song,
    PlaylistModel? currentPlaylist,
    Future<void> Function(SongModel)? onRemoveFromPlaylist,
    void Function()? onPlaylistChanged,
  }) async {
    final metaMap = await SongMetadataStorage.loadAll();
    if (!context.mounted) return;

    await showModalBottomSheet<void>(
      context: context,
      isScrollControlled: true,
      backgroundColor: const Color(0xFF1C1C1E),
      shape: const RoundedRectangleBorder(borderRadius: BorderRadius.vertical(top: Radius.circular(18))),
      builder: (sheetContext) {
        final maxHeight = MediaQuery.of(sheetContext).size.height * 0.80;
        final labels = resolveSongLabels(songId: song.id, rawTitle: song.title, rawArtist: song.artist, overrides: metaMap);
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
                        SizedBox(
                          width: 52,
                          height: 52,
                          child: SongCoverThumb(
                            songId: song.id,
                            customArtworkPath: metaMap[song.id]?.artworkPath,
                            size: 48,
                            radius: 8,
                            iconSize: 22,
                          ),
                        ),
                        const SizedBox(width: 12),
                        Expanded(
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Text(
                                labels.songTitle,
                                maxLines: 2,
                                overflow: TextOverflow.ellipsis,
                                style: const TextStyle(color: PunchyColors.white, fontSize: 18, fontWeight: FontWeight.bold),
                              ),
                              const SizedBox(height: 2),
                              Text(
                                '${labels.performer} ',
                                // song.artist ?? 'Artista desconocido',
                                maxLines: 1,
                                overflow: TextOverflow.ellipsis,
                                style: const TextStyle(color: PunchyColors.graySoft, fontSize: 13),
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
                      _showComingSoon(context, 'Compartir');
                    },
                  ),
                  ListTile(
                    dense: true,
                    leading: const Icon(Icons.add_circle_outline, color: PunchyColors.white),
                    title: const Text('Añadir a lista', style: TextStyle(color: PunchyColors.white, fontSize: 16)),
                    onTap: () async {
                      Navigator.of(sheetContext).pop();
                      await openAddToPlaylistSheet(context: context, song: song, onPlaylistUpdated: onPlaylistChanged);
                    },
                  ),
                  if (currentPlaylist != null)
                    ListTile(
                      dense: true,
                      leading: const Icon(Icons.remove_circle_outline, color: PunchyColors.white),
                      title: const Text('Quitar de esta lista', style: TextStyle(color: PunchyColors.white, fontSize: 16)),
                      onTap: () async {
                        Navigator.of(sheetContext).pop();
                        await removeSongFromPlaylistAndNotify(
                          context: context,
                          playlist: currentPlaylist,
                          song: song,
                          onChanged: () {
                            if (context.mounted) {
                              (context as Element).markNeedsBuild();
                            }
                            onPlaylistChanged?.call();
                          },
                        );
                      },
                    ),

                  ListTile(
                    dense: true,
                    leading: const Icon(Icons.playlist_add, color: PunchyColors.white),
                    title: const Text('Añadir a la cola', style: TextStyle(color: PunchyColors.white, fontSize: 16)),
                    onTap: () {
                      Navigator.of(sheetContext).pop();
                      _showComingSoon(context, 'Añadir a la cola');
                    },
                  ),
                  ListTile(
                    dense: true,
                    leading: const Icon(Icons.queue_play_next, color: PunchyColors.white),
                    title: const Text('Ir a la cola', style: TextStyle(color: PunchyColors.white, fontSize: 16)),
                    onTap: () {
                      Navigator.of(sheetContext).pop();
                      _showComingSoon(context, 'Ir a la cola');
                    },
                  ),
                  ListTile(
                    dense: true,
                    leading: const Icon(Icons.edit_outlined, color: PunchyColors.white),
                    title: const Text('Cambiar nombre', style: TextStyle(color: PunchyColors.white, fontSize: 16)),
                    onTap: () async {
                      Navigator.of(sheetContext).pop();
                      if (!context.mounted) return;
                      final updated = await _openEditSongMetadataModal(context, song);
                      if (updated && context.mounted) {
                        onPlaylistChanged?.call();
                      }
                    },
                  ),
                  ListTile(
                    dense: true,
                    leading: const Icon(Icons.delete_outline, color: PunchyColors.pink),
                    title: const Text('Eliminar del almacenamiento', style: TextStyle(color: PunchyColors.pink, fontSize: 16)),
                    onTap: () async {
                      Navigator.of(sheetContext).pop();
                      if (!context.mounted) return;
                      await _confirmAndDeleteSongFile(context, song, onPlaylistChanged: onPlaylistChanged);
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
}

// Mostrar antes de Eliminar el archivo
Future<void> _confirmAndDeleteSongFile(BuildContext context, SongModel song, {VoidCallback? onPlaylistChanged}) async {
  final confirmed = await showDialog<bool>(
    context: context,
    builder: (dialogContext) {
      return AlertDialog(
        backgroundColor: PunchyColors.grayDark,
        title: const Text(
          'Eliminar del almacenamiento',
          style: TextStyle(color: PunchyColors.white, fontWeight: FontWeight.bold),
        ),
        content: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(
              'Se eliminará permanentemente este archivo del dispositivo:',
              style: TextStyle(color: PunchyColors.white.withValues(alpha: 0.85)),
            ),
            const SizedBox(height: 10),
            Text(
              song.title,
              style: const TextStyle(color: PunchyColors.white, fontWeight: FontWeight.bold),
            ),
            const SizedBox(height: 6),
            Text(song.data, style: const TextStyle(color: PunchyColors.graySoft, fontSize: 12)),
          ],
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.of(dialogContext).pop(false),
            child: const Text('Cancelar', style: TextStyle(color: PunchyColors.graySoft)),
          ),
          ElevatedButton(
            style: ElevatedButton.styleFrom(backgroundColor: PunchyColors.pink, foregroundColor: PunchyColors.white),
            onPressed: () => Navigator.of(dialogContext).pop(true),
            child: const Text('Eliminar'),
          ),
        ],
      );
    },
  );

  if (confirmed != true || !context.mounted) return;

  final deleted = await _deleteAudioFileFromStorage(song);
  if (!context.mounted) return;

  if (deleted) {
    onPlaylistChanged?.call();
    ScaffoldMessenger.of(context).showSnackBar(const SnackBar(content: Text('Archivo eliminado del almacenamiento.')));
  } else {
    ScaffoldMessenger.of(context).showSnackBar(
      const SnackBar(content: Text('No se pudo borrar el archivo directamente. Revisá permisos o borralo desde el gestor de archivos.')),
    );
  }
}

const MethodChannel _mediaDeleteChannel = MethodChannel('punchy/media_delete');

Future<bool> _deleteAudioFileFromStorage(SongModel song) async {
  try {
    final file = File(song.data);
    if (await file.exists()) {
      await file.delete();
      if (!await file.exists()) {
        return true;
      }
    }
  } catch (_) {
    // Continúa al flujo nativo de MediaStore en Android
  }

  if (Platform.isAndroid) {
    try {
      final deleted = await _mediaDeleteChannel.invokeMethod<bool>('deleteSong', {'songId': song.id});
      return deleted ?? false;
    } catch (_) {
      return false;
    }
  }

  return false;
}

// Modal para Modificar los METADATOS DEL ARCHIVO DE AUDIO
Future<bool> _openEditSongMetadataModal(BuildContext context, SongModel song) async {
  final allMeta = await SongMetadataStorage.loadAll();
  final existing = allMeta[song.id];
  final initial = resolveSongLabels(songId: song.id, rawTitle: song.title, rawArtist: song.artist, overrides: allMeta);

  final titleController = TextEditingController(text: existing?.title ?? initial.songTitle);
  final artistController = TextEditingController(text: existing?.artist ?? initial.performer);
  String? draftArtworkPath = existing?.artworkPath;
  bool changed = false;

  if (!context.mounted) return false;

  await showModalBottomSheet<void>(
    context: context,
    isScrollControlled: true,
    backgroundColor: PunchyColors.grayDark,
    shape: const RoundedRectangleBorder(borderRadius: BorderRadius.vertical(top: Radius.circular(18))),
    builder: (modalContext) {
      return StatefulBuilder(
        builder: (sheetContext, setModalState) {
          final bottomInset = MediaQuery.of(sheetContext).viewInsets.bottom;

          return Padding(
            padding: EdgeInsets.fromLTRB(20, 20, 20, 20 + bottomInset),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                const Text(
                  'Cambiar nombre y datos',
                  style: TextStyle(color: PunchyColors.white, fontSize: 18, fontWeight: FontWeight.bold),
                ),
                const SizedBox(height: 14),
                TextField(
                  controller: titleController,
                  style: const TextStyle(color: PunchyColors.white),
                  decoration: InputDecoration(
                    labelText: 'Nombre del tema',
                    labelStyle: const TextStyle(color: PunchyColors.graySoft),
                    filled: true,
                    fillColor: PunchyColors.black,
                    enabledBorder: OutlineInputBorder(
                      borderRadius: BorderRadius.circular(10),
                      borderSide: BorderSide(color: PunchyColors.pink.withValues(alpha: 0.45)),
                    ),
                    focusedBorder: OutlineInputBorder(
                      borderRadius: BorderRadius.circular(10),
                      borderSide: const BorderSide(color: PunchyColors.pink),
                    ),
                  ),
                ),
                const SizedBox(height: 12),
                TextField(
                  controller: artistController,
                  style: const TextStyle(color: PunchyColors.white),
                  decoration: InputDecoration(
                    labelText: 'Intérprete / Artista',
                    labelStyle: const TextStyle(color: PunchyColors.graySoft),
                    filled: true,
                    fillColor: PunchyColors.black,
                    enabledBorder: OutlineInputBorder(
                      borderRadius: BorderRadius.circular(10),
                      borderSide: BorderSide(color: PunchyColors.pink.withValues(alpha: 0.45)),
                    ),
                    focusedBorder: OutlineInputBorder(
                      borderRadius: BorderRadius.circular(10),
                      borderSide: const BorderSide(color: PunchyColors.pink),
                    ),
                  ),
                ),
                const SizedBox(height: 14),
                const Text('Portada del tema', style: TextStyle(color: PunchyColors.graySoft, fontSize: 12)),
                const SizedBox(height: 8),
                Row(
                  children: [
                    SongCoverThumb(songId: song.id, customArtworkPath: draftArtworkPath, size: 60, radius: 8, iconSize: 26),
                    const SizedBox(width: 12),
                    Expanded(
                      child: Wrap(
                        spacing: 8,
                        runSpacing: 6,
                        children: [
                          OutlinedButton.icon(
                            style: OutlinedButton.styleFrom(
                              foregroundColor: PunchyColors.white,
                              side: BorderSide(color: PunchyColors.white.withValues(alpha: 0.25)),
                            ),
                            onPressed: () async {
                              final newPath = await _pickSongCoverImage(sheetContext, song.id);
                              if (newPath != null && sheetContext.mounted) {
                                setModalState(() => draftArtworkPath = newPath);
                              }
                            },
                            icon: const Icon(Icons.add_photo_alternate_outlined, size: 18),
                            label: const Text('Portada'),
                          ),
                          if (draftArtworkPath != null)
                            TextButton(
                              onPressed: () => setModalState(() => draftArtworkPath = null),
                              child: const Text('Quitar', style: TextStyle(color: PunchyColors.pink)),
                            ),
                        ],
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: 18),
                Row(
                  children: [
                    TextButton(
                      onPressed: () async {
                        FocusManager.instance.primaryFocus?.unfocus();
                        setModalState(() => draftArtworkPath = null);
                        await SongMetadataStorage.saveForSong(song.id, const SongCustomMeta(title: null, artist: null, artworkPath: null));
                        changed = true;
                        if (modalContext.mounted) {
                          Navigator.of(modalContext).pop();
                        }
                      },
                      child: const Text('Restablecer', style: TextStyle(color: PunchyColors.graySoft)),
                    ),
                    const Spacer(),
                    TextButton(
                      onPressed: () {
                        FocusManager.instance.primaryFocus?.unfocus();
                        Navigator.of(modalContext).pop();
                      },
                      child: const Text('Cancelar', style: TextStyle(color: PunchyColors.white)),
                    ),
                    const SizedBox(width: 8),
                    ElevatedButton(
                      style: ElevatedButton.styleFrom(backgroundColor: PunchyColors.pink, foregroundColor: PunchyColors.white),
                      onPressed: () async {
                        FocusManager.instance.primaryFocus?.unfocus();
                        await SongMetadataStorage.saveForSong(
                          song.id,
                          SongCustomMeta(title: titleController.text, artist: artistController.text, artworkPath: draftArtworkPath),
                        );
                        changed = true;
                        if (modalContext.mounted) {
                          Navigator.of(modalContext).pop();
                        }
                      },
                      child: const Text('Guardar'),
                    ),
                  ],
                ),
                const SizedBox(height: 28),
              ],
            ),
          );
        },
      );
    },
  );

  Future.delayed(const Duration(milliseconds: 400), () {
    titleController.dispose();
    artistController.dispose();
  });

  return changed;
}

// PICK Modelos para cargar magen de portada del tema
Future<String?> _pickSongCoverImage(BuildContext context, int songId) async {
  final source = await showModalBottomSheet<ImageSource>(
    context: context,
    backgroundColor: const Color(0xFF1C1C1E),
    shape: const RoundedRectangleBorder(borderRadius: BorderRadius.vertical(top: Radius.circular(18))),
    builder: (sheetContext) {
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
                onTap: () => Navigator.of(sheetContext).pop(ImageSource.camera),
              ),
              ListTile(
                leading: const Icon(Icons.photo_library_outlined, color: PunchyColors.white),
                title: const Text('Elegir foto', style: TextStyle(color: PunchyColors.white)),
                onTap: () => Navigator.of(sheetContext).pop(ImageSource.gallery),
              ),
            ],
          ),
        ),
      );
    },
  );

  if (source == null) return null;

  final picker = ImagePicker();
  final picked = await picker.pickImage(source: source, imageQuality: 85);
  if (picked == null) return null;

  final appDir = await getApplicationDocumentsDirectory();
  final coversDir = Directory('${appDir.path}/song_covers');
  if (!await coversDir.exists()) {
    await coversDir.create(recursive: true);
  }

  final savedPath = '${coversDir.path}/cover_$songId.jpg';
  final savedFile = await File(picked.path).copy(savedPath);
  return savedFile.path;
}
