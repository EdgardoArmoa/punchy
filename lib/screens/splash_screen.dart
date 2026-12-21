import 'dart:async';
import 'dart:convert';
import 'dart:io';

import 'package:material_ui/material_ui.dart';
import 'package:package_info_plus/package_info_plus.dart';
import 'package:punchy/screens/home_screen.dart';
import 'package:punchy/theme/punchy_colors.dart';
import 'package:url_launcher/url_launcher.dart';

class SplashScreen extends StatefulWidget {
  const SplashScreen({super.key});

  @override
  State<SplashScreen> createState() => _SplashScreenState();
}

class _SplashScreenState extends State<SplashScreen> with SingleTickerProviderStateMixin {
  static const Color _barTrackColor = Color(0xFF6B6B6B);
  static const Color _barFillColor = Colors.white;
  static const String _versionUrl = 'https://flatzi.com/punchy/version.json';

  late final AnimationController _progressController;
  bool _sinConexion = false;
  bool _actualizacionRequerida = false;
  String _estadoTexto = 'C A R G A N D O';
  String _versionDisponible = '';
  String _urlDescarga = 'https://flatzi.com/punchy/punchy-latest.apk';

  @override
  void initState() {
    super.initState();
    _progressController = AnimationController(vsync: this, duration: const Duration(milliseconds: 1400));
    _iniciarVerificacion();
  }

  @override
  void dispose() {
    _progressController.dispose();
    super.dispose();
  }

  Future<bool> _hayConexionInternet() async {
    try {
      final result = await InternetAddress.lookup('flatzi.com').timeout(const Duration(seconds: 6));
      return result.isNotEmpty && result.first.rawAddress.isNotEmpty;
    } on SocketException {
      return false;
    } on TimeoutException {
      return false;
    } catch (_) {
      return false;
    }
  }

  /// Devuelve true si `current` es menor que `target` (ej: "1.0.45" < "1.0.46").
  bool _esVersionMenor(String current, String target) {
    final cParts = current.split('+').first.split('.').map((e) => int.tryParse(e.trim()) ?? 0).toList();
    final tParts = target.split('+').first.split('.').map((e) => int.tryParse(e.trim()) ?? 0).toList();
    final maxLen = cParts.length > tParts.length ? cParts.length : tParts.length;

    for (var i = 0; i < maxLen; i++) {
      final cVal = i < cParts.length ? cParts[i] : 0;
      final tVal = i < tParts.length ? tParts[i] : 0;
      if (cVal < tVal) return true;
      if (cVal > tVal) return false;
    }
    return false;
  }

  Future<({bool bloqueada, String latestVersion, String downloadUrl})> _verificarVersionRemota() async {
    final client = HttpClient()..connectionTimeout = const Duration(seconds: 6);
    try {
      final info = await PackageInfo.fromPlatform();
      final currentVersion = info.version;

      final request = await client.getUrl(Uri.parse(_versionUrl)).timeout(const Duration(seconds: 8));
      final response = await request.close().timeout(const Duration(seconds: 8));
      if (response.statusCode != 200) {
        return (bloqueada: false, latestVersion: '', downloadUrl: _urlDescarga);
      }

      final body = await response.transform(utf8.decoder).join();
      final data = jsonDecode(body) as Map<String, dynamic>;

      final latestVersion = (data['latest_version'] as String? ?? '').trim();
      final minVersion = (data['min_version'] as String? ?? latestVersion).trim();
      final forceUpdate = data['force_update'] as bool? ?? true;
      final downloadUrl = (data['download_url'] as String? ?? _urlDescarga).trim();

      final debeBloquear =
          (minVersion.isNotEmpty && _esVersionMenor(currentVersion, minVersion)) ||
          (forceUpdate && latestVersion.isNotEmpty && _esVersionMenor(currentVersion, latestVersion));

      return (
        bloqueada: debeBloquear,
        latestVersion: latestVersion.isNotEmpty ? latestVersion : minVersion,
        downloadUrl: downloadUrl.isNotEmpty ? downloadUrl : _urlDescarga,
      );
    } catch (_) {
      return (bloqueada: false, latestVersion: '', downloadUrl: _urlDescarga);
    } finally {
      client.close(force: true);
    }
  }

  Future<void> _abrirDescarga() async {
    final uri = Uri.tryParse(_urlDescarga);
    if (uri == null) return;

    final launched = await launchUrl(uri, mode: LaunchMode.externalApplication);
    if (!launched && mounted) {
      ScaffoldMessenger.of(context).showSnackBar(const SnackBar(content: Text('No se pudo abrir el enlace de descarga.')));
    }
  }

  Future<void> _iniciarVerificacion() async {
    setState(() {
      _sinConexion = false;
      _actualizacionRequerida = false;
      _estadoTexto = 'C A R G A N D O';
    });

    _progressController.reset();
    _progressController.forward();

    final resultados = await Future.wait([_hayConexionInternet(), Future.delayed(const Duration(milliseconds: 1200))]);

    if (!mounted) return;

    final conectado = resultados[0] as bool;
    if (!conectado) {
      _progressController.stop();
      setState(() {
        _sinConexion = true;
        _estadoTexto = 'S I N   C O N E X I Ó N';
      });
      return;
    }

    final checkVersion = await _verificarVersionRemota();
    if (!mounted) return;

    if (checkVersion.bloqueada) {
      _progressController.stop();
      setState(() {
        _actualizacionRequerida = true;
        _versionDisponible = checkVersion.latestVersion;
        _urlDescarga = checkVersion.downloadUrl;
        _estadoTexto = 'ACTUALIZACIÓN REQUERIDA';
      });
      return;
    }

    await _progressController.animateTo(1.0, duration: const Duration(milliseconds: 250), curve: Curves.easeOut);
    if (!mounted) return;

    Navigator.of(context).pushReplacement(
      PageRouteBuilder(
        pageBuilder: (_, __, ___) => const HomeScreen(),
        transitionsBuilder: (_, animation, __, child) {
          return FadeTransition(opacity: animation, child: child);
        },
        transitionDuration: const Duration(milliseconds: 300),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: const Color(0xFF1E2226),
      body: SafeArea(
        child: Center(
          child: Padding(
            padding: const EdgeInsets.symmetric(horizontal: 40),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                Text(
                  _estadoTexto,
                  textAlign: TextAlign.center,
                  style: const TextStyle(color: Colors.white, fontSize: 13, fontWeight: FontWeight.w500, letterSpacing: 3.0),
                ),
                const SizedBox(height: 14),
                if (!_actualizacionRequerida)
                  AnimatedBuilder(
                    animation: _progressController,
                    builder: (context, _) {
                      return ClipRRect(
                        borderRadius: BorderRadius.circular(2),
                        child: LinearProgressIndicator(
                          value: _sinConexion ? 0.0 : _progressController.value,
                          minHeight: 4,
                          backgroundColor: _barTrackColor,
                          valueColor: const AlwaysStoppedAnimation<Color>(_barFillColor),
                        ),
                      );
                    },
                  ),
                if (_actualizacionRequerida) ...[
                  const SizedBox(height: 10),
                  Text(
                    _versionDisponible.isNotEmpty
                        ? 'Hay una nueva versión disponible ($_versionDisponible). Debés actualizar para continuar usando Punchy.'
                        : 'Hay una nueva versión disponible. Debés actualizar para continuar usando Punchy.',
                    textAlign: TextAlign.center,
                    style: const TextStyle(color: Colors.white70, fontSize: 13, height: 1.4),
                  ),
                  const SizedBox(height: 24),
                  SizedBox(
                    width: double.infinity,
                    height: 46,
                    child: ElevatedButton.icon(
                      onPressed: _abrirDescarga,
                      style: ElevatedButton.styleFrom(
                        backgroundColor: PunchyColors.pink,
                        foregroundColor: Colors.white,
                        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(10)),
                      ),
                      icon: const Icon(Icons.download),
                      label: const Text('Descargar actualización', style: TextStyle(fontWeight: FontWeight.bold)),
                    ),
                  ),
                ] else if (_sinConexion) ...[
                  const SizedBox(height: 24),
                  const Text(
                    'Verifica tu conexión a Internet.',
                    textAlign: TextAlign.center,
                    style: TextStyle(color: Colors.white70, fontSize: 13),
                  ),
                  const SizedBox(height: 20),
                  Column(
                    children: [
                      OutlinedButton(
                        onPressed: _iniciarVerificacion,
                        style: OutlinedButton.styleFrom(
                          foregroundColor: Colors.white,
                          side: const BorderSide(color: Colors.white54),
                          padding: const EdgeInsets.symmetric(horizontal: 22, vertical: 10),
                        ),
                        child: const Text('Reintentar'),
                      ),
                      const SizedBox(height: 10),
                      ElevatedButton(
                        onPressed: () {
                          Navigator.of(context).pushReplacement(
                            PageRouteBuilder(
                              pageBuilder: (_, __, ___) => const HomeScreen(),
                              transitionsBuilder: (_, animation, __, child) {
                                return FadeTransition(opacity: animation, child: child);
                              },
                              transitionDuration: const Duration(milliseconds: 300),
                            ),
                          );
                        },
                        style: ElevatedButton.styleFrom(
                          backgroundColor: _barTrackColor,
                          foregroundColor: Colors.white,
                          padding: const EdgeInsets.symmetric(horizontal: 22, vertical: 10),
                        ),
                        child: const Text('Saltar'),
                      ),
                    ],
                  ),
                ],
              ],
            ),
          ),
        ),
      ),
    );
  }
}
