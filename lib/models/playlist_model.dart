import 'dart:convert';

import 'package:shared_preferences/shared_preferences.dart';

class PlaylistModel {
  final String id;
  final String name;
  final String? description;
  final String? coverPath;
  final List<int> songIds;
  final DateTime createdAt;

  PlaylistModel({required this.id, required this.name, this.description, this.coverPath, required this.songIds, required this.createdAt});

  PlaylistModel copyWith({String? id, String? name, String? description, String? coverPath, List<int>? songIds, DateTime? createdAt}) {
    return PlaylistModel(
      id: id ?? this.id,
      name: name ?? this.name,
      description: description ?? this.description,
      coverPath: coverPath ?? this.coverPath,
      songIds: songIds ?? this.songIds,
      createdAt: createdAt ?? this.createdAt,
    );
  }

  Map<String, dynamic> toMap() {
    return {
      'id': id,
      'name': name,
      'description': description,
      'coverPath': coverPath,
      'songIds': songIds,
      'createdAt': createdAt.toIso8601String(),
    };
  }

  factory PlaylistModel.fromMap(Map<String, dynamic> map) {
    final rawIds = map['songIds'];
    final parsedIds = rawIds is List ? rawIds.map((e) => e is int ? e : int.tryParse(e.toString())).whereType<int>().toList() : <int>[];

    final rawDesc = map['description'];
    final parsedDesc = rawDesc == null || rawDesc.toString().trim().isEmpty ? null : rawDesc.toString();

    final rawCover = map['coverPath'];
    final parsedCover = rawCover == null || rawCover.toString().trim().isEmpty ? null : rawCover.toString();

    return PlaylistModel(
      id: (map['id'] ?? '').toString(),
      name: (map['name'] ?? 'Sin nombre').toString(),
      description: parsedDesc,
      coverPath: parsedCover,
      songIds: parsedIds,
      createdAt: DateTime.tryParse(map['createdAt']?.toString() ?? '') ?? DateTime.now(),
    );
  }

  String toJson() => json.encode(toMap());

  factory PlaylistModel.fromJson(String source) => PlaylistModel.fromMap(json.decode(source) as Map<String, dynamic>);
}

class PlaylistStorage {
  static const String _storageKey = 'punchy_playlists_v1';

  Future<List<PlaylistModel>> loadPlaylists() async {
    final prefs = await SharedPreferences.getInstance();
    final rawList = prefs.getStringList(_storageKey);
    if (rawList != null && rawList.isNotEmpty) {
      final List<PlaylistModel> result = [];
      for (final item in rawList) {
        try {
          result.add(PlaylistModel.fromJson(item));
        } catch (_) {}
      }
      return result;
    }

    // Compatibilidad por si alguna versión previa guardó un string JSON único
    final legacyRaw = prefs.getString(_storageKey);
    if (legacyRaw == null || legacyRaw.trim().isEmpty) {
      return [];
    }

    try {
      final decoded = json.decode(legacyRaw);
      if (decoded is! List) return [];

      final List<PlaylistModel> result = [];
      for (final item in decoded) {
        try {
          if (item is String) {
            result.add(PlaylistModel.fromJson(item));
          } else if (item is Map<String, dynamic>) {
            result.add(PlaylistModel.fromMap(item));
          } else if (item is Map) {
            result.add(PlaylistModel.fromMap(Map<String, dynamic>.from(item)));
          }
        } catch (_) {}
      }
      return result;
    } catch (_) {
      return [];
    }
  }

  Future<void> addSongToPlaylist(String playlistId, int songId) async {
    final current = await loadPlaylists();
    final index = current.indexWhere((p) => p.id == playlistId);
    if (index == -1) return;

    final target = current[index];
    if (target.songIds.contains(songId)) return;

    final updatedSongIds = [...target.songIds, songId];
    current[index] = target.copyWith(songIds: updatedSongIds);
    await savePlaylists(current);
  }

  Future<void> updatePlaylist(PlaylistModel updatedPlaylist) async {
    final current = await loadPlaylists();
    final index = current.indexWhere((p) => p.id == updatedPlaylist.id);
    if (index == -1) return;

    current[index] = updatedPlaylist;
    await savePlaylists(current);
  }

  Future<void> savePlaylists(List<PlaylistModel> playlists) async {
    final prefs = await SharedPreferences.getInstance();
    final encodedList = playlists.map((p) => p.toJson()).toList();
    await prefs.setStringList(_storageKey, encodedList);
  }

  Future<void> addPlaylist(PlaylistModel playlist) async {
    final current = await loadPlaylists();
    current.insert(0, playlist);
    await savePlaylists(current);
  }

  Future<void> deletePlaylist(String id) async {
    final current = await loadPlaylists();
    current.removeWhere((p) => p.id == id);
    await savePlaylists(current);
  }
}
