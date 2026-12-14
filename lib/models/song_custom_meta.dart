import 'dart:convert';

import 'package:shared_preferences/shared_preferences.dart';

class SongCustomMeta {
  final String? title;
  final String? artist;
  final String? artworkPath;

  const SongCustomMeta({this.title, this.artist, this.artworkPath});

  Map<String, dynamic> toMap() => {'title': title, 'artist': artist, 'artworkPath': artworkPath};

  factory SongCustomMeta.fromMap(Map<String, dynamic> map) =>
      SongCustomMeta(title: map['title'] as String?, artist: map['artist'] as String?, artworkPath: map['artworkPath'] as String?);
}

class SongMetadataStorage {
  static const _prefsKey = 'punchy_song_custom_meta_v1';

  static Future loadAll() async {
    final prefs = await SharedPreferences.getInstance();
    final raw = prefs.getString(_prefsKey);
    if (raw == null || raw.isEmpty) return <int, SongCustomMeta>{};

    final decoded = jsonDecode(raw);
    if (decoded is! Map) return <int, SongCustomMeta>{};

    final result = <int, SongCustomMeta>{};
    decoded.forEach((key, value) {
      final id = int.tryParse(key.toString());
      if (id != null && value is Map) {
        result[id] = SongCustomMeta.fromMap(Map<String, dynamic>.from(value));
      }
    });
    return result;
  }

  static Future<void> saveForSong(int songId, SongCustomMeta meta) async {
    final all = await loadAll();
    final cleanTitle = meta.title?.trim();
    final cleanArtist = meta.artist?.trim();
    final cleanArtwork = meta.artworkPath?.trim();

    final hasTitle = cleanTitle != null && cleanTitle.isNotEmpty;
    final hasArtist = cleanArtist != null && cleanArtist.isNotEmpty;
    final hasArtwork = cleanArtwork != null && cleanArtwork.isNotEmpty;

    if (!hasTitle && !hasArtist && !hasArtwork) {
      all.remove(songId);
    } else {
      all[songId] = SongCustomMeta(
        title: hasTitle ? cleanTitle : null,
        artist: hasArtist ? cleanArtist : null,
        artworkPath: hasArtwork ? cleanArtwork : null,
      );
    }

    final prefs = await SharedPreferences.getInstance();
    final encoded = jsonEncode(all.map((k, v) => MapEntry(k.toString(), v.toMap())));
    await prefs.setString(_prefsKey, encoded);
  }
}

// Helper para resolver la portada de cada tema
String? resolveCustomArtworkPath(int songId, Map<dynamic, dynamic>? overrides) {
  if (overrides == null) return null;
  final direct = overrides[songId] ?? overrides[songId.toString()];
  if (direct is SongCustomMeta) {
    final path = direct.artworkPath?.trim();
    return (path != null && path.isNotEmpty) ? path : null;
  }
  if (direct is Map) {
    final path = (direct['artworkPath'] as String?)?.trim();
    return (path != null && path.isNotEmpty) ? path : null;
  }
  return null;
}

class ResolvedSongLabels {
  final String songTitle;
  final String performer;

  const ResolvedSongLabels({required this.songTitle, required this.performer});
}

// Separar "Nombre del tema" arriba grande y "Intérprete" debajo
ResolvedSongLabels resolveSongLabels({required int songId, required String rawTitle, String? rawArtist, Map<dynamic, dynamic>? overrides}) {
  SongCustomMeta? custom;

  if (overrides != null) {
    final direct = overrides[songId] ?? overrides[songId.toString()];
    if (direct is SongCustomMeta) {
      custom = direct;
    } else if (direct is Map) {
      custom = SongCustomMeta.fromMap(Map<String, dynamic>.from(direct));
    }
  }

  String inferredArtist = (rawArtist ?? '').trim();
  String inferredTitle = rawTitle.trim();

  // Si rawArtist está vacío o genérico y el título tiene "Artista - Tema" / "Artista — Tema"
  final separatorMatch = RegExp(r'\s+(?:-+|—|–)\s+').firstMatch(inferredTitle);
  if (separatorMatch != null) {
    final left = inferredTitle.substring(0, separatorMatch.start).trim();
    final right = inferredTitle.substring(separatorMatch.end).trim();
    if (right.isNotEmpty) {
      if (inferredArtist.isEmpty || inferredArtist.toLowerCase() == '<unknown>' || inferredArtist.toLowerCase() == 'artista desconocido') {
        inferredArtist = left;
      }
      inferredTitle = right;
    }
  }

  final finalTitle = (custom?.title != null && custom!.title!.isNotEmpty) ? custom.title! : inferredTitle;

  final finalArtist = (custom?.artist != null && custom!.artist!.isNotEmpty)
      ? custom.artist!
      : (inferredArtist.isEmpty ? 'Artista desconocido' : inferredArtist);

  return ResolvedSongLabels(songTitle: finalTitle, performer: finalArtist);
}
