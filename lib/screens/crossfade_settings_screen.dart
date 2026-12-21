import 'package:material_ui/material_ui.dart';
import 'package:punchy/models/crossfade_settings.dart';
import 'package:punchy/theme/punchy_colors.dart';

// Ajustá la ruta si PunchyColors o CrossfadeSettings están en otra carpeta:
// import 'package:punchy/models/crossfade_settings.dart';
// import 'package:punchy/theme/punchy_colors.dart';

class CrossfadeSettingsScreen extends StatefulWidget {
  final CrossfadeSettings? initialSettings;

  const CrossfadeSettingsScreen({super.key, this.initialSettings});

  @override
  State<CrossfadeSettingsScreen> createState() => _CrossfadeSettingsScreenState();
}

class _CrossfadeSettingsScreenState extends State<CrossfadeSettingsScreen> {
  final CrossfadeSettingsStorage _storage = CrossfadeSettingsStorage();

  bool _enabled = false;
  int _durationSeconds = CrossfadeSettings.defaultSeconds;
  bool _isLoading = true;

  @override
  void initState() {
    super.initState();
    if (widget.initialSettings != null) {
      _enabled = widget.initialSettings!.enabled;
      _durationSeconds = widget.initialSettings!.durationSeconds.clamp(CrossfadeSettings.minSeconds, CrossfadeSettings.maxSeconds);
      _isLoading = false;
    } else {
      _loadSettings();
    }
  }

  Future<void> _loadSettings() async {
    final loaded = await _storage.load();
    if (!mounted) return;
    setState(() {
      _enabled = loaded.enabled;
      _durationSeconds = loaded.durationSeconds;
      _isLoading = false;
    });
  }

  Future<void> _persistChanges() async {
    await _storage.save(CrossfadeSettings(enabled: _enabled, durationSeconds: _durationSeconds));
  }

  void _onToggleEnabled(bool value) {
    setState(() {
      _enabled = value;
    });
    _persistChanges();
  }

  void _onSliderChanged(double value) {
    final seconds = value.round().clamp(CrossfadeSettings.minSeconds, CrossfadeSettings.maxSeconds);
    if (seconds == _durationSeconds) return;
    setState(() {
      _durationSeconds = seconds;
    });
  }

  void _onSliderChangeEnd(double value) {
    _onSliderChanged(value);
    _persistChanges();
  }

  @override
  Widget build(BuildContext context) {
    final bool isSliderActive = _enabled;
    final String summaryText = !_enabled
        ? 'Desactivado: los temas cambiarán sin superposición.'
        : _durationSeconds == 0
        ? '0 s: entrada directa sin superposición entre canciones.'
        : 'El siguiente tema entrará $_durationSeconds s antes de que termine el actual.';

    return Scaffold(
      backgroundColor: PunchyColors.black,
      appBar: AppBar(
        backgroundColor: PunchyColors.black,
        surfaceTintColor: Colors.transparent,
        foregroundColor: PunchyColors.white,
        title: const Text('Crossfade', style: TextStyle(fontWeight: FontWeight.bold)),
      ),
      body: _isLoading
          ? const Center(child: CircularProgressIndicator(color: PunchyColors.pink))
          : ListView(
              padding: const EdgeInsets.all(16),
              children: [
                Container(
                  padding: const EdgeInsets.all(16),
                  decoration: BoxDecoration(
                    color: const Color(0xFF1C1C1E),
                    borderRadius: BorderRadius.circular(14),
                    border: Border.all(color: _enabled ? PunchyColors.pink.withValues(alpha: 0.45) : Colors.white12),
                  ),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Row(
                        children: [
                          Expanded(
                            child: Column(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                const Text(
                                  'Activar Crossfade',
                                  style: TextStyle(color: PunchyColors.white, fontSize: 16, fontWeight: FontWeight.bold),
                                ),
                                const SizedBox(height: 4),
                                Text(
                                  'Ajusta la duración de la entrada gradual y la superposición entre canciones.',
                                  style: TextStyle(color: PunchyColors.graySoft, fontSize: 13),
                                ),
                              ],
                            ),
                          ),
                          const SizedBox(width: 12),
                          Switch(
                            value: _enabled,
                            activeThumbColor: PunchyColors.black,
                            activeTrackColor: PunchyColors.pink,
                            onChanged: _onToggleEnabled,
                          ),
                        ],
                      ),
                      const SizedBox(height: 20),
                      Row(
                        mainAxisAlignment: MainAxisAlignment.spaceBetween,
                        children: [
                          const Text(
                            'Tiempo de superposición',
                            style: TextStyle(color: PunchyColors.white, fontSize: 14, fontWeight: FontWeight.w600),
                          ),
                          Container(
                            padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
                            decoration: BoxDecoration(
                              color: isSliderActive ? PunchyColors.pink.withValues(alpha: 0.18) : PunchyColors.grayDark,
                              borderRadius: BorderRadius.circular(20),
                            ),
                            child: Text(
                              '$_durationSeconds s',
                              style: TextStyle(
                                color: isSliderActive ? PunchyColors.pinkLight : PunchyColors.graySoft,
                                fontWeight: FontWeight.bold,
                                fontSize: 13,
                              ),
                            ),
                          ),
                        ],
                      ),
                      const SizedBox(height: 8),
                      SliderTheme(
                        data: SliderTheme.of(context).copyWith(
                          activeTrackColor: isSliderActive ? PunchyColors.pink : PunchyColors.graySoft.withValues(alpha: 0.35),
                          inactiveTrackColor: Colors.white12,
                          thumbColor: isSliderActive ? PunchyColors.pink : PunchyColors.graySoft,
                          overlayColor: PunchyColors.pink.withValues(alpha: 0.18),
                        ),
                        child: Slider(
                          value: _durationSeconds.toDouble(),
                          min: CrossfadeSettings.minSeconds.toDouble(),
                          max: CrossfadeSettings.maxSeconds.toDouble(),
                          divisions: CrossfadeSettings.maxSeconds - CrossfadeSettings.minSeconds,
                          label: '$_durationSeconds s',
                          onChanged: isSliderActive ? _onSliderChanged : null,
                          onChangeEnd: isSliderActive ? _onSliderChangeEnd : null,
                        ),
                      ),
                      const Row(
                        mainAxisAlignment: MainAxisAlignment.spaceBetween,
                        children: [
                          Text('0 s', style: TextStyle(color: PunchyColors.graySoft, fontSize: 12)),
                          Text('12 s', style: TextStyle(color: PunchyColors.graySoft, fontSize: 12)),
                        ],
                      ),
                    ],
                  ),
                ),
                const SizedBox(height: 14),
                Container(
                  padding: const EdgeInsets.all(14),
                  decoration: BoxDecoration(
                    color: PunchyColors.black,
                    borderRadius: BorderRadius.circular(12),
                    border: Border.all(color: Colors.white10),
                  ),
                  child: Row(
                    children: [
                      Icon(Icons.graphic_eq, size: 20, color: _enabled ? PunchyColors.pink : PunchyColors.graySoft),
                      const SizedBox(width: 10),
                      Expanded(
                        child: Text(summaryText, style: const TextStyle(color: PunchyColors.graySoft, fontSize: 13)),
                      ),
                    ],
                  ),
                ),
              ],
            ),
    );
  }
}
