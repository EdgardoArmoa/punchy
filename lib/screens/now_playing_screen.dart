import 'dart:async';
import 'dart:io';

import 'package:flutter/foundation.dart';
import 'package:just_audio/just_audio.dart';
import 'package:material_ui/material_ui.dart';
import 'package:on_audio_query/on_audio_query.dart';
import 'package:punchy/models/song_custom_meta.dart';
import 'package:punchy/theme/punchy_colors.dart';
import 'package:punchy/widgets/song_options_sheet.dart';

// Pantalla de Reproducción
class NowPlayingScreen extends StatefulWidget {
  final AudioPlayer audioPlayer;
  final ValueListenable<AudioPlayer>? activePlayerListenable;
  final ValueListenable<SongModel?>? currentSongListenable; // ← NUEVO
  final SongModel song;
  final String? sourceLabel;
  final List<SongModel>? queue;
  final ValueChanged<SongModel>? onSongChanged;

  const NowPlayingScreen({
    super.key,
    required this.audioPlayer,
    this.activePlayerListenable,
    this.currentSongListenable, // ← NUEVO
    required this.song,
    this.sourceLabel,
    this.queue,
    this.onSongChanged,
  });

  @override
  State<NowPlayingScreen> createState() => _NowPlayingScreenState();
}

class _NowPlayingScreenState extends State<NowPlayingScreen> {
  late SongModel _currentSong;
  late AudioPlayer _player;
  bool _shuffleEnabled = false;
  LoopMode _loopMode = LoopMode.off;

  StreamSubscription<PlayerState>? _playerStateSub;
  Map<int, SongCustomMeta> _customMetaMap = <int, SongCustomMeta>{};

  @override
  void initState() {
    super.initState();
    _currentSong = widget.currentSongListenable?.value ?? widget.song;
    _player = widget.activePlayerListenable?.value ?? widget.audioPlayer;
    widget.activePlayerListenable?.addListener(_onActivePlayerChanged);
    widget.currentSongListenable?.addListener(_onCurrentSongChanged);
    _subscribeToPlayer();
    _loadCustomMetadata();
  }

  void _onCurrentSongChanged() {
    final next = widget.currentSongListenable?.value;
    if (next == null || !mounted || next.id == _currentSong.id) return;
    setState(() {
      _currentSong = next;
    });
  }

  void _subscribeToPlayer() {
    _playerStateSub?.cancel();
    _shuffleEnabled = _player.shuffleModeEnabled;
    _loopMode = _player.loopMode;

    _playerStateSub = _player.playerStateStream.listen((state) {
      if (!mounted) return;
      setState(() {
        _shuffleEnabled = _player.shuffleModeEnabled;
        _loopMode = _player.loopMode;
      });
    });
  }

  void _onActivePlayerChanged() {
    final next = widget.activePlayerListenable?.value;
    if (next == null || identical(next, _player) || !mounted) return;
    setState(() {
      _player = next;
    });
    _subscribeToPlayer();
  }

  @override
  void didUpdateWidget(covariant NowPlayingScreen oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (widget.song.id != _currentSong.id) {
      setState(() {
        _currentSong = widget.song;
      });
    }
  }

  @override
  void dispose() {
    widget.activePlayerListenable?.removeListener(_onActivePlayerChanged);
    widget.currentSongListenable?.removeListener(_onCurrentSongChanged);
    _playerStateSub?.cancel();
    super.dispose();
  }

  Future<void> _loadCustomMetadata() async {
    final loaded = await SongMetadataStorage.loadAll();
    if (!mounted) return;
    setState(() {
      _customMetaMap = loaded;
    });
  }

  String _formatDuration(Duration? duration) {
    if (duration == null || duration.inMilliseconds <= 0) return '0:00';
    final totalSeconds = duration.inSeconds;
    final minutes = totalSeconds ~/ 60;
    final seconds = totalSeconds % 60;
    return '$minutes:${seconds.toString().padLeft(2, '0')}';
  }

  Future<void> _playSongAtIndex(int newIndex) async {
    final list = widget.queue;
    if (list == null || list.isEmpty) return;
    if (newIndex < 0 || newIndex >= list.length) return;

    final nextSong = list[newIndex];
    if (nextSong.uri == null) return;

    setState(() {
      _currentSong = nextSong;
    });

    widget.onSongChanged?.call(nextSong);

    try {
      await _player.setAudioSource(AudioSource.uri(Uri.parse(nextSong.uri!)));
      await _player.play();
    } catch (e) {
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text('No se pudo reproducir la pista: $e')));
    }
  }

  Future<void> _skipPrevious() async {
    final position = _player.position;
    if (position.inSeconds > 3) {
      await _player.seek(Duration.zero);
      return;
    }

    final list = widget.queue;
    if (list == null || list.isEmpty) {
      await _player.seek(Duration.zero);
      return;
    }

    final currentIndex = list.indexWhere((s) => s.id == _currentSong.id);
    if (currentIndex > 0) {
      await _playSongAtIndex(currentIndex - 1);
    } else {
      await _playSongAtIndex(list.length - 1);
    }
  }

  Future<void> _skipNext() async {
    final list = widget.queue;
    if (list == null || list.isEmpty) return;

    final currentIndex = list.indexWhere((s) => s.id == _currentSong.id);
    if (currentIndex >= 0 && currentIndex < list.length - 1) {
      await _playSongAtIndex(currentIndex + 1);
    } else if (list.isNotEmpty) {
      await _playSongAtIndex(0);
    }
  }

  Future<void> _toggleShuffle() async {
    final next = !_shuffleEnabled;
    await _player.setShuffleModeEnabled(next);
    if (!mounted) return;
    setState(() => _shuffleEnabled = next);
  }

  Future<void> _cycleLoopMode() async {
    final nextMode = switch (_loopMode) {
      LoopMode.off => LoopMode.all,
      LoopMode.all => LoopMode.one,
      LoopMode.one => LoopMode.off,
    };
    await _player.setLoopMode(nextMode);
    if (!mounted) return;
    setState(() => _loopMode = nextMode);
  }

  @override
  Widget build(BuildContext context) {
    final labels = resolveSongLabels(
      songId: _currentSong.id,
      rawTitle: _currentSong.title,
      rawArtist: _currentSong.artist,
      overrides: _customMetaMap,
    );

    return Scaffold(
      backgroundColor: Colors.transparent,
      extendBodyBehindAppBar: true,
      appBar: AppBar(
        backgroundColor: Colors.transparent,
        surfaceTintColor: Colors.transparent,
        shadowColor: Colors.transparent,
        elevation: 0,
        foregroundColor: PunchyColors.white,
        leading: Padding(
          padding: const EdgeInsets.only(left: 8),
          child: IconButton(
            tooltip: 'Cerrar',
            style: IconButton.styleFrom(
              backgroundColor: PunchyColors.black.withValues(alpha: 0.28),
              foregroundColor: PunchyColors.white,
              shape: const CircleBorder(),
            ),
            icon: const Icon(Icons.keyboard_arrow_down, size: 28),
            onPressed: () => Navigator.of(context).pop(),
          ),
        ),
        title: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            const Text(
              'REPRODUCIENDO',
              style: TextStyle(color: PunchyColors.pinkLight, fontSize: 11, letterSpacing: 1.1, fontWeight: FontWeight.w600),
            ),
            if (widget.sourceLabel != null && widget.sourceLabel!.isNotEmpty)
              Text(
                widget.sourceLabel!,
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: const TextStyle(color: PunchyColors.white, fontSize: 13, fontWeight: FontWeight.w600),
              ),
          ],
        ),
        centerTitle: true,
        actions: [
          Padding(
            padding: const EdgeInsets.only(right: 8),
            child: IconButton(
              tooltip: 'Opciones del tema',
              style: IconButton.styleFrom(
                backgroundColor: PunchyColors.black.withValues(alpha: 0.22),
                foregroundColor: PunchyColors.white,
                shape: const CircleBorder(),
              ),
              icon: const Icon(Icons.more_vert),
              onPressed: () async {
                await SongOptionsSheet.show(context: context, song: _currentSong);
                await _loadCustomMetadata();
              },
            ),
          ),
        ],
      ),
      body: Container(
        width: double.infinity,
        height: double.infinity,
        decoration: BoxDecoration(
          gradient: LinearGradient(
            begin: Alignment.topCenter,
            end: Alignment.bottomCenter,
            stops: const [0.0, 0.45, 1.0],
            colors: [PunchyColors.pink.withValues(alpha: 0.42), const Color(0xFF1A1418), PunchyColors.black],
          ),
        ),
        child: SafeArea(
          child: Padding(
            padding: const EdgeInsets.fromLTRB(24, 16, 24, 24),
            child: Column(
              children: [
                const Spacer(),
                AspectRatio(
                  aspectRatio: 1,
                  child: Container(
                    decoration: BoxDecoration(
                      borderRadius: BorderRadius.circular(18),
                      boxShadow: [
                        BoxShadow(color: PunchyColors.black.withValues(alpha: 0.55), blurRadius: 24, offset: const Offset(0, 12)),
                      ],
                    ),
                    child: _buildLargeArtwork(_currentSong),
                  ),
                ),
                const Spacer(),
                Align(
                  alignment: Alignment.centerLeft,
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        labels.songTitle,
                        maxLines: 2,
                        overflow: TextOverflow.ellipsis,
                        style: const TextStyle(color: PunchyColors.white, fontSize: 22, fontWeight: FontWeight.bold),
                      ),
                      const SizedBox(height: 4),
                      Text(
                        labels.performer,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: const TextStyle(color: PunchyColors.graySoft, fontSize: 15),
                      ),
                    ],
                  ),
                ),
                const SizedBox(height: 20),
                StreamBuilder<Duration>(
                  stream: _player.positionStream,
                  builder: (context, positionSnapshot) {
                    final position = positionSnapshot.data ?? _player.position;
                    final totalDuration = _player.duration ?? Duration(milliseconds: _currentSong.duration ?? 0);
                    final maxMs = totalDuration.inMilliseconds > 0 ? totalDuration.inMilliseconds.toDouble() : 1.0;
                    final currentMs = position.inMilliseconds
                        .clamp(0, totalDuration.inMilliseconds > 0 ? totalDuration.inMilliseconds : 0)
                        .toDouble();

                    return Column(
                      children: [
                        SliderTheme(
                          data: SliderTheme.of(context).copyWith(
                            trackHeight: 4,
                            thumbShape: const RoundSliderThumbShape(enabledThumbRadius: 6),
                            overlayShape: const RoundSliderOverlayShape(overlayRadius: 14),
                            activeTrackColor: PunchyColors.pink,
                            inactiveTrackColor: PunchyColors.white.withValues(alpha: 0.22),
                            thumbColor: PunchyColors.white,
                            overlayColor: PunchyColors.pink.withValues(alpha: 0.25),
                          ),
                          child: Slider(
                            value: currentMs,
                            max: maxMs,
                            onChanged: (value) {
                              _player.seek(Duration(milliseconds: value.round()));
                            },
                          ),
                        ),
                        Padding(
                          padding: const EdgeInsets.symmetric(horizontal: 4),
                          child: Row(
                            mainAxisAlignment: MainAxisAlignment.spaceBetween,
                            children: [
                              Text(_formatDuration(position), style: const TextStyle(color: PunchyColors.graySoft, fontSize: 12)),
                              Text(_formatDuration(totalDuration), style: const TextStyle(color: PunchyColors.graySoft, fontSize: 12)),
                            ],
                          ),
                        ),
                      ],
                    );
                  },
                ),
                const SizedBox(height: 12),
                Row(
                  mainAxisAlignment: MainAxisAlignment.spaceBetween,
                  children: [
                    IconButton(
                      tooltip: 'Aleatorio',
                      icon: Icon(Icons.shuffle, color: _shuffleEnabled ? PunchyColors.pink : PunchyColors.graySoft),
                      onPressed: _toggleShuffle,
                    ),
                    IconButton(
                      tooltip: 'Anterior',
                      iconSize: 34,
                      icon: const Icon(Icons.skip_previous, color: PunchyColors.white),
                      onPressed: _skipPrevious,
                    ),
                    StreamBuilder<PlayerState>(
                      stream: _player.playerStateStream,
                      builder: (context, snapshot) {
                        final playing = snapshot.data?.playing ?? _player.playing;
                        return SizedBox(
                          width: 68,
                          height: 68,
                          child: ElevatedButton(
                            style: ElevatedButton.styleFrom(
                              padding: EdgeInsets.zero,
                              shape: const CircleBorder(),
                              backgroundColor: PunchyColors.pink,
                              foregroundColor: PunchyColors.white,
                            ),
                            onPressed: () async {
                              if (playing) {
                                await _player.pause();
                              } else {
                                await _player.play();
                              }
                            },
                            child: Icon(playing ? Icons.pause : Icons.play_arrow, size: 36),
                          ),
                        );
                      },
                    ),
                    IconButton(
                      tooltip: 'Siguiente',
                      iconSize: 34,
                      icon: const Icon(Icons.skip_next, color: PunchyColors.white),
                      onPressed: _skipNext,
                    ),
                    IconButton(
                      tooltip: 'Repetir',
                      icon: Icon(
                        _loopMode == LoopMode.one ? Icons.repeat_one : Icons.repeat,
                        color: _loopMode != LoopMode.off ? PunchyColors.pink : PunchyColors.graySoft,
                      ),
                      onPressed: _cycleLoopMode,
                    ),
                  ],
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }

  Widget _buildLargeArtwork(SongModel song) {
    final customPath = _customMetaMap[song.id]?.artworkPath?.trim();
    if (customPath != null && customPath.isNotEmpty) {
      final file = File(customPath);
      if (file.existsSync()) {
        return ClipRRect(
          borderRadius: BorderRadius.circular(18),
          child: Image.file(
            file,
            width: double.infinity,
            height: double.infinity,
            fit: BoxFit.cover,
            errorBuilder: (_, __, ___) => _defaultLargeQueryArtwork(song),
          ),
        );
      }
    }
    return _defaultLargeQueryArtwork(song);
  }

  Widget _defaultLargeQueryArtwork(SongModel song) {
    return QueryArtworkWidget(
      id: song.id,
      type: ArtworkType.AUDIO,
      artworkQuality: FilterQuality.high,
      artworkBorder: BorderRadius.circular(18),
      nullArtworkWidget: Container(
        decoration: BoxDecoration(
          color: PunchyColors.pinkLight.withValues(alpha: 0.20),
          borderRadius: BorderRadius.circular(18),
          border: Border.all(color: PunchyColors.pink.withValues(alpha: 0.35)),
        ),
        child: const Icon(Icons.music_note, size: 96, color: PunchyColors.pink),
      ),
    );
  }
}
