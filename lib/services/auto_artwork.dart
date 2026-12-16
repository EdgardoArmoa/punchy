import 'dart:io';

import 'package:flutter/foundation.dart';
import 'package:on_audio_query/on_audio_query.dart' hide PlaylistModel;
import 'package:path_provider/path_provider.dart';
import 'package:punchy/models/playlist_model.dart';
import 'package:punchy/models/song_custom_meta.dart';

/// Prepara las carátulas para Android Auto.
///
// ignore: unintended_html_in_doc_comment
/// Guarda cada imagen como JPG en <cache>/auto_art y devuelve un
// ignore: unintended_html_in_doc_comment
/// content://com.punchy.app.art/<archivo> que PunchyArtProvider (Kotlin)
/// sirve a otros procesos. Android Auto no puede leer rutas file:// privadas.
class AutoArtwork {
  AutoArtwork._();

  static const String authority = 'com.punchy.app.art';

  static Future<Directory> _dir() async {
    final dir = Directory('${(await getTemporaryDirectory()).path}/auto_art');
    if (!await dir.exists()) await dir.create(recursive: true);
    return dir;
  }

  static Uri _uri(String name, DateTime modified) =>
      // ?v= cambia cuando cambia la imagen, para que el coche no use una copia vieja
      Uri.parse('content://$authority/$name?v=${modified.millisecondsSinceEpoch}');

  static String _safe(String raw) => raw.replaceAll(RegExp(r'[^A-Za-z0-9_-]'), '_');

  /// Copia [source] a [dir]/[name] si hace falta y devuelve el archivo destino.
  static Future<File> _copyIfNeeded(Directory dir, File source, String name) async {
    final dest = File('${dir.path}/$name');
    if (!await dest.exists() || (await source.lastModified()).isAfter(await dest.lastModified())) {
      await source.copy(dest.path);
    }
    return dest;
  }

  /// Carátula de un tema: la personalizada si existe, si no la del archivo.
  /// Devuelve null si el tema no tiene imagen.
  static Future<({Uri uri, File file})?> forSong(SongModel song, Map<int, SongCustomMeta> meta) async {
    try {
      final dir = await _dir();

      final custom = meta[song.id]?.artworkPath?.trim();
      if (custom != null && custom.isNotEmpty) {
        final source = File(custom);
        if (await source.exists()) {
          final name = 'c_${song.id}.jpg';
          final file = await _copyIfNeeded(dir, source, name);
          return (uri: _uri(name, await file.lastModified()), file: file);
        }
      }

      final name = 's_${song.id}.jpg';
      final file = File('${dir.path}/$name');
      if (!await file.exists() || await file.length() == 0) {
        final bytes = await OnAudioQuery().queryArtwork(song.id, ArtworkType.AUDIO, format: ArtworkFormat.JPEG, size: 512, quality: 90);
        if (bytes == null || bytes.isEmpty) {
          debugPrint('AutoArtwork: el tema ${song.id} no tiene portada');
          return null;
        }
        await file.writeAsBytes(bytes, flush: true);
        debugPrint('AutoArtwork: portada creada para el tema ${song.id} (${bytes.length} bytes)');
      }
      return (uri: _uri(name, await file.lastModified()), file: file);
    } catch (e) {
      debugPrint('AutoArtwork.forSong(${song.id}): $e');
      return null;
    }
  }

  /// Portadas para una lista de temas. Genera de a 8 en paralelo y corta a los
  /// [budget] para no hacer esperar al coche; lo que falte sale en la próxima carga.
  static Future<Map<int, Uri>> forSongs(
    List<SongModel> songs,
    Map<int, SongCustomMeta> meta, {
    Duration budget = const Duration(seconds: 6),
  }) async {
    final result = <int, Uri>{};
    final clock = Stopwatch()..start();
    const chunkSize = 8;

    for (var i = 0; i < songs.length; i += chunkSize) {
      if (clock.elapsed > budget) break;
      final chunk = songs.skip(i).take(chunkSize).toList();
      final arts = await Future.wait(chunk.map((s) => forSong(s, meta)));
      for (var j = 0; j < chunk.length; j++) {
        final art = arts[j];
        if (art != null) result[chunk[j].id] = art.uri;
      }
    }
    return result;
  }

  /// Portada elegida para una playlist (si tiene).
  static Future<Uri?> forPlaylist(PlaylistModel playlist) async {
    try {
      final path = playlist.coverPath?.trim();
      if (path == null || path.isEmpty) return null;
      final source = File(path);
      if (!await source.exists()) return null;

      final dir = await _dir();
      final name = 'p_${_safe(playlist.id)}.jpg';
      final file = await _copyIfNeeded(dir, source, name);
      return _uri(name, await file.lastModified());
    } catch (e) {
      debugPrint('AutoArtwork.forPlaylist(${playlist.id}): $e');
      return null;
    }
  }
}
