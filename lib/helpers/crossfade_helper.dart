import 'dart:async';
import 'dart:math';

import 'package:flutter/foundation.dart';
import 'package:just_audio/just_audio.dart';
import 'package:on_audio_query/on_audio_query.dart';
import 'package:punchy/models/crossfade_settings.dart';

class CrossfadeController {
  static final Random _random = Random();

  final AudioPlayer playerA;
  final AudioPlayer playerB;
  final void Function(SongModel nextSong, AudioPlayer activePlayer)? onTrackTransitioned;

  // El reproductor activo vive en un notifier para que otras pantallas
  // (ej. NowPlayingScreen) puedan enterarse cuando cambia tras un crossfade.
  final ValueNotifier<AudioPlayer> _activeNotifier;
  ValueListenable<AudioPlayer> get activePlayerListenable => _activeNotifier;

  AudioPlayer get _activePlayer => _activeNotifier.value;
  AudioPlayer get activePlayer => _activeNotifier.value;
  AudioPlayer get _standbyPlayer => identical(_activePlayer, playerA) ? playerB : playerA;

  CrossfadeSettings _settings = const CrossfadeSettings();
  Timer? _monitorTimer;
  Timer? _fadeTimer;
  Completer<void>? _fadeCompleter;

  bool _isPreparingFade = false;
  bool _isFading = false;
  bool _isTickRunning = false;
  bool _isDisposed = false;

  SongModel? _currentSong;
  List<SongModel> _queue = const [];

  CrossfadeController({required this.playerA, required this.playerB, this.onTrackTransitioned})
    : _activeNotifier = ValueNotifier<AudioPlayer>(playerA);

  bool get isFading => _isFading;

  Future<void> reloadSettings() async {
    if (_isDisposed) return;
    _settings = await CrossfadeSettingsStorage().load();
  }

  /// shuffleEnabled y loopMode se mantienen en la firma por compatibilidad,
  /// pero ya no se usan: se leen directamente del reproductor activo.
  void updateContext({required SongModel? currentSong, required List<SongModel> queue, bool? shuffleEnabled, LoopMode? loopMode}) {
    _currentSong = currentSong;
    _queue = queue;
  }

  void startMonitoring() {
    _monitorTimer?.cancel();
    _monitorTimer = Timer.periodic(const Duration(milliseconds: 200), (_) {
      _checkAndTriggerCrossfade();
    });
  }

  void stopMonitoring() {
    _monitorTimer?.cancel();
    _monitorTimer = null;
  }

  Future<void> cancelFade({bool stopStandby = true}) async {
    _fadeTimer?.cancel();
    _fadeTimer = null;
    if (_fadeCompleter?.isCompleted == false) _fadeCompleter!.complete();
    _fadeCompleter = null;
    _isFading = false;
    _isPreparingFade = false;
    _isTickRunning = false;

    try {
      await _activePlayer.setVolume(1.0);
    } catch (_) {}

    if (stopStandby) {
      try {
        await _standbyPlayer.stop();
        await _standbyPlayer.setVolume(1.0);
      } catch (_) {}
    }
  }

  Future<void> setActivePlayer(AudioPlayer player, {bool cancelExistingFade = true}) async {
    if (cancelExistingFade) {
      await cancelFade(stopStandby: true);
    }

    // Si el activo anterior es otro reproductor, lo detenemos para evitar doble audio.
    final previous = _activePlayer;
    if (!identical(previous, player)) {
      try {
        await previous.stop();
        await previous.setVolume(1.0);
      } catch (_) {}
    }

    _activeNotifier.value = player;
    try {
      await player.setVolume(1.0);
    } catch (_) {}
  }

  SongModel? resolveNextSong() {
    final loopMode = _activePlayer.loopMode;
    final shuffleEnabled = _activePlayer.shuffleModeEnabled;

    if (loopMode == LoopMode.one) {
      return _currentSong;
    }
    if (_queue.isEmpty) return null;

    final currentIndex = _currentSong == null ? -1 : _queue.indexWhere((s) => s.id == _currentSong!.id);

    if (shuffleEnabled) {
      if (_queue.length == 1) return _queue.first;
      int nextIndex = _random.nextInt(_queue.length);
      if (nextIndex == currentIndex) {
        nextIndex = (nextIndex + 1) % _queue.length;
      }
      return _queue[nextIndex];
    }

    if (currentIndex >= 0 && currentIndex < _queue.length - 1) {
      return _queue[currentIndex + 1];
    }

    if (loopMode == LoopMode.all) {
      return _queue.first;
    }

    return null;
  }

  Future<void> _checkAndTriggerCrossfade() async {
    if (_isDisposed || _isFading || _isPreparingFade) return;
    if (!_settings.enabled || _settings.durationSeconds <= 0) return;
    if (!_activePlayer.playing) return;
    if (_activePlayer.processingState != ProcessingState.ready) return;

    final duration = _activePlayer.duration;
    final position = _activePlayer.position;
    if (duration == null || duration <= Duration.zero) return;

    final fadeDuration = Duration(seconds: _settings.durationSeconds);
    if (duration <= fadeDuration + const Duration(seconds: 1)) return;

    final remaining = duration - position;
    if (remaining <= fadeDuration && remaining > const Duration(milliseconds: 150)) {
      final nextSong = resolveNextSong();
      if (nextSong == null || nextSong.uri == null || nextSong.uri!.isEmpty) return;

      _isPreparingFade = true;
      try {
        await _runCrossfadeTo(nextSong: nextSong, fadeDuration: fadeDuration);
      } finally {
        _isPreparingFade = false;
      }
    }
  }

  Future<void> _runCrossfadeTo({required SongModel nextSong, required Duration fadeDuration}) async {
    if (_isDisposed || _isFading) return;
    _isFading = true;
    _isTickRunning = false;

    final outgoing = _activePlayer;
    final incoming = _standbyPlayer;
    var incomingStarted = false;

    try {
      await incoming.stop();
      await incoming.setVolume(0.0);

      // shuffle y loop son estado de cada AudioPlayer: los copiamos al entrante.
      await incoming.setLoopMode(outgoing.loopMode);
      await incoming.setShuffleModeEnabled(outgoing.shuffleModeEnabled);

      await incoming.setAudioSource(AudioSource.uri(Uri.parse(nextSong.uri!)));
      unawaited(incoming.play()); // no await: el Future termina al acabar el tema
      incomingStarted = true;

      _activeNotifier.value = incoming;
      _currentSong = nextSong;
      onTrackTransitioned?.call(nextSong, incoming);

      final totalMs = fadeDuration.inMilliseconds.clamp(300, 15000);
      const tickMs = 60;
      final steps = (totalMs / tickMs).ceil().clamp(1, 300);
      var currentStep = 0;

      final completer = Completer<void>();
      _fadeCompleter = completer;

      _fadeTimer?.cancel();
      _fadeTimer = Timer.periodic(const Duration(milliseconds: tickMs), (timer) async {
        if (_isDisposed) {
          timer.cancel();
          if (!completer.isCompleted) completer.complete();
          return;
        }

        if (_isTickRunning) return;
        _isTickRunning = true;

        try {
          currentStep++;
          final progress = (currentStep / steps).clamp(0.0, 1.0);

          await outgoing.setVolume((1.0 - progress).clamp(0.0, 1.0));
          await incoming.setVolume(progress.clamp(0.0, 1.0));

          if (currentStep >= steps) {
            timer.cancel();
            await incoming.setVolume(1.0);
            await outgoing.stop();
            await outgoing.setVolume(1.0);
            if (!completer.isCompleted) completer.complete();
          }
        } catch (_) {
          timer.cancel();
          if (!completer.isCompleted) completer.complete();
        } finally {
          _isTickRunning = false;
        }
      });

      await completer.future;
    } catch (_) {
      try {
        if (incomingStarted) {
          await incoming.setVolume(1.0);
        } else {
          await outgoing.setVolume(1.0);
        }
      } catch (_) {}
    } finally {
      _fadeTimer?.cancel();
      _fadeTimer = null;
      _fadeCompleter = null;
      _isTickRunning = false;
      _isFading = false;
    }
  }

  Future<void> dispose() async {
    _isDisposed = true;
    _monitorTimer?.cancel();
    _fadeTimer?.cancel();
    if (_fadeCompleter?.isCompleted == false) _fadeCompleter!.complete();
    await playerA.dispose();
    await playerB.dispose();
    _activeNotifier.dispose();
  }
}
