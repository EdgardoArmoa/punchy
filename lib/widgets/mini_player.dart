import 'package:flutter/foundation.dart';
import 'package:just_audio/just_audio.dart';
import 'package:material_ui/material_ui.dart';
import 'package:on_audio_query/on_audio_query.dart';
import 'package:punchy/models/song_custom_meta.dart';
import 'package:punchy/screens/now_playing_screen.dart';
import 'package:punchy/widgets/marquee_text.dart';
import 'package:punchy/widgets/song_cover_thumb.dart';

import '../theme/punchy_colors.dart';

class MiniPlayer extends StatefulWidget {
  final SongModel song;
  final bool isPlaying;
  final VoidCallback onTogglePlayPause;
  final VoidCallback onSkipNext;
  final AudioPlayer audioPlayer;
  final ValueListenable<AudioPlayer>? activePlayerListenable;
  final ValueListenable<SongModel?>? currentSongListenable;
  final String? sourceLabel;
  final List<SongModel>? queue;
  final ValueChanged<SongModel>? onSongChanged;

  const MiniPlayer({
    super.key,
    required this.song,
    required this.isPlaying,
    required this.onTogglePlayPause,
    required this.onSkipNext,
    required this.audioPlayer,
    this.activePlayerListenable, // ← NUEVO
    this.currentSongListenable,
    this.sourceLabel,
    this.queue,
    this.onSongChanged,
  });

  @override
  State<MiniPlayer> createState() => _MiniPlayerState();
}

class _MiniPlayerState extends State<MiniPlayer> {
  Map<int, SongCustomMeta> _customMetaById = {};

  @override
  void initState() {
    super.initState();
    _loadCustomMetadata();
  }

  @override
  void didUpdateWidget(covariant MiniPlayer oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.song.id != widget.song.id) {
      _loadCustomMetadata();
    }
  }

  Future<void> _loadCustomMetadata() async {
    final loaded = await SongMetadataStorage.loadAll();
    if (!mounted) return;
    setState(() {
      _customMetaById = loaded;
    });
  }

  Future<void> _openNowPlaying(BuildContext context) async {
    await Navigator.of(context).push(
      MaterialPageRoute(
        builder: (_) => NowPlayingScreen(
          audioPlayer: widget.audioPlayer,
          activePlayerListenable: widget.activePlayerListenable, // ← NUEVO
          currentSongListenable: widget.currentSongListenable,
          song: widget.song,
          sourceLabel: widget.sourceLabel,
          queue: widget.queue,
          onSongChanged: widget.onSongChanged,
        ),
      ),
    );

    await _loadCustomMetadata();
  }

  @override
  Widget build(BuildContext context) {
    final labels = resolveSongLabels(
      songId: widget.song.id,
      rawTitle: widget.song.title,
      rawArtist: widget.song.artist,
      overrides: _customMetaById,
    );

    return Container(
      decoration: BoxDecoration(color: PunchyColors.grayDark, borderRadius: BorderRadius.circular(8)),
      margin: const EdgeInsets.fromLTRB(8, 0, 8, 0),
      padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 6),
      child: Row(
        children: [
          Expanded(
            child: InkWell(
              borderRadius: BorderRadius.circular(6),
              onTap: () => _openNowPlaying(context),
              child: Row(
                children: [
                  SongCoverThumb(
                    songId: widget.song.id,
                    customArtworkPath: _customMetaById[widget.song.id]?.artworkPath,
                    size: 44,
                    radius: 6,
                    iconSize: 22,
                  ),
                  const SizedBox(width: 10),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        MarqueeText(
                          text: labels.songTitle,
                          style: const TextStyle(color: PunchyColors.white, fontWeight: FontWeight.bold),
                        ),
                        Text(
                          labels.performer,
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: TextStyle(color: PunchyColors.white.withValues(alpha: 0.7), fontSize: 12),
                        ),
                      ],
                    ),
                  ),
                ],
              ),
            ),
          ),
          IconButton(
            onPressed: widget.onTogglePlayPause,
            icon: Icon(widget.isPlaying ? Icons.pause : Icons.play_arrow, color: PunchyColors.white, size: 34),
          ),

          if (widget.isPlaying)
            IconButton(
              tooltip: 'Siguiente',
              onPressed: widget.onSkipNext,
              icon: const Icon(Icons.skip_next, color: PunchyColors.white, size: 30),
            ),
        ],
      ),
    );
  }
}
