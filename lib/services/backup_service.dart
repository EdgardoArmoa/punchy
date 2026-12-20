import 'dart:convert';
import 'dart:io';

import 'package:archive/archive.dart';
import 'package:file_picker/file_picker.dart';
import 'package:on_audio_query/on_audio_query.dart' hide PlaylistModel;
import 'package:path_provider/path_provider.dart';
import 'package:punchy/models/crossfade_settings.dart';
import 'package:punchy/models/playlist_model.dart';
import 'package:punchy/models/song_custom_meta.dart';

class ImportResult {
  final int playlists;
  final int missingSongs;

  const ImportResult(this.playlists, this.missingSongs);
}

class BackupService {
  static const int _version = 1;

  /// Copia una imagen a la carpeta permanente de la app y devuelve la nueva ruta.
  static Future<String> persistImage(String sourcePath) async {
    final target = await _newCoverPath(sourcePath);
    await File(sourcePath).copy(target);
    return target;
  }

  static Future<String> _newCoverPath(String originalName) async {
    final docs = await getApplicationDocumentsDirectory();
    final dir = await Directory('${docs.path}/covers').create(recursive: true);
    final dot = originalName.lastIndexOf('.');
    final ext = dot == -1 ? '.jpg' : originalName.substring(dot);
    return '${dir.path}/${DateTime.now().microsecondsSinceEpoch}$ext';
  }

  /// Devuelve false si el usuario cancela.
  static Future<bool> exportBackup() async {
    final archive = Archive();
    var coverCount = 0;

    // Mete la imagen dentro del ZIP y devuelve su nombre interno
    Future<String?> addCover(String? path) async {
      if (path == null || !await File(path).exists()) return null;
      final dot = path.lastIndexOf('.');
      final name = 'covers/${coverCount++}${dot == -1 ? '.jpg' : path.substring(dot)}';
      archive.addFile(ArchiveFile.bytes(name, await File(path).readAsBytes()));
      return name;
    }

    final playlists = <Map<String, dynamic>>[];
    final usedIds = <int>{};
    for (final p in await PlaylistStorage().loadPlaylists()) {
      usedIds.addAll(p.songIds);
      playlists.add(p.toMap()..['coverPath'] = await addCover(p.coverPath));
    }

    final Map<int, SongCustomMeta> meta = await SongMetadataStorage.loadAll();
    final metaJson = <String, dynamic>{};
    for (final entry in meta.entries) {
      usedIds.add(entry.key);
      metaJson['${entry.key}'] = entry.value.toMap()..['artworkPath'] = await addCover(entry.value.artworkPath);
    }

    // Datos del archivo de cada canción, para reconocerla aunque cambie su ID
    final songs = <String, dynamic>{};
    for (final s in await OnAudioQuery().querySongs()) {
      if (usedIds.contains(s.id)) {
        songs['${s.id}'] = {'name': s.displayName, 'size': s.size, 'duration': s.duration};
      }
    }

    final crossfade = await CrossfadeSettingsStorage().load();
    archive.addFile(
      ArchiveFile.string(
        'data.json',
        jsonEncode({
          'version': _version,
          'playlists': playlists,
          'meta': metaJson,
          'songs': songs,
          'crossfade': {'enabled': crossfade.enabled, 'seconds': crossfade.durationSeconds},
        }),
      ),
    );

    final date = DateTime.now().toIso8601String().substring(0, 10);
    final saved = await FilePicker.saveFile(
      dialogTitle: 'Guardar copia de Punchy',
      fileName: 'punchy_backup_$date.zip',
      bytes: ZipEncoder().encodeBytes(archive),
    );
    return saved != null;
  }

  /// Devuelve null si el usuario cancela. Combina la copia con lo que ya existe.
  static Future<ImportResult?> importBackup() async {
    final picked = await FilePicker.pickFiles(type: FileType.custom, allowedExtensions: ['zip']);
    final path = picked?.files.single.path;
    if (path == null) return null;

    final archive = ZipDecoder().decodeBytes(await File(path).readAsBytes());
    final dataFile = archive.findFile('data.json');
    if (dataFile == null) throw const FormatException('No es una copia de Punchy');

    final data = jsonDecode(utf8.decode(dataFile.readBytes()!)) as Map<String, dynamic>;
    if (data['version'] != _version) throw const FormatException('Versión de copia no compatible');

    // ID antiguo -> ID actual en este dispositivo
    final bySize = <String, int>{};
    final byDuration = <String, int>{};
    for (final s in await OnAudioQuery().querySongs()) {
      bySize['${s.displayName}|${s.size}'] = s.id;
      byDuration['${s.displayName}|${s.duration}'] = s.id;
    }

    final ids = <int, int>{};
    (data['songs'] as Map).forEach((oldId, s) {
      final newId = bySize['${s['name']}|${s['size']}'] ?? byDuration['${s['name']}|${s['duration']}'];
      if (newId != null) ids[int.parse(oldId as String)] = newId;
    });

    final missing = <int>{};
    int? mapId(int oldId) {
      final newId = ids[oldId];
      if (newId == null) missing.add(oldId);
      return newId;
    }

    Future<String?> restoreCover(dynamic name) async {
      if (name is! String) return null;
      final bytes = archive.findFile(name)?.readBytes();
      if (bytes == null) return null;
      final target = await _newCoverPath(name);
      await File(target).writeAsBytes(bytes);
      return target;
    }

    final storage = PlaylistStorage();
    final current = await storage.loadPlaylists();
    final imported = <PlaylistModel>[];

    for (final raw in data['playlists'] as List) {
      final map = Map<String, dynamic>.from(raw as Map);
      map['coverPath'] = await restoreCover(map['coverPath']);

      final seen = <int>{};
      final mappedSongIds = <int>[];
      for (final rawId in map['songIds'] as List) {
        final mapped = mapId(rawId as int);
        if (mapped != null && seen.add(mapped)) {
          mappedSongIds.add(mapped);
        }
      }
      map['songIds'] = mappedSongIds;

      imported.add(PlaylistModel.fromMap(map));
    }

    // for (final raw in data['playlists'] as List) {
    //   final map = Map<String, dynamic>.from(raw as Map);
    //   map['coverPath'] = await restoreCover(map['coverPath']);
    //   map['songIds'] = (map['songIds'] as List).map((e) => mapId(e as int)).whereType<int>().toList();
    //   imported.add(PlaylistModel.fromMap(map));
    // }

    final importedIds = imported.map((p) => p.id).toSet();
    await storage.savePlaylists([...imported, ...current.where((p) => !importedIds.contains(p.id))]);

    for (final entry in (data['meta'] as Map).entries) {
      final newId = mapId(int.parse(entry.key as String));
      if (newId == null) continue;
      final m = Map<String, dynamic>.from(entry.value as Map);
      m['artworkPath'] = await restoreCover(m['artworkPath']);
      await SongMetadataStorage.saveForSong(newId, SongCustomMeta.fromMap(m));
    }

    final cf = data['crossfade'] as Map;
    await CrossfadeSettingsStorage().save(CrossfadeSettings(enabled: cf['enabled'] as bool, durationSeconds: cf['seconds'] as int));

    return ImportResult(imported.length, missing.length);
  }
}
