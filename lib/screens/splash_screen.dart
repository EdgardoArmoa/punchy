import 'dart:async';
import 'dart:io';

import 'package:flutter/material.dart';
import 'package:punchy/screens/home_screen.dart';

class SplashScreen extends StatefulWidget {
  const SplashScreen({super.key});

  @override
  State<SplashScreen> createState() => _SplashScreenState();
}

class _SplashScreenState extends State<SplashScreen> with SingleTickerProviderStateMixin {
  // static const Color _bgColor = Color(0xFF424242);
  static const Color _barTrackColor = Color(0xFF6B6B6B);
  static const Color _barFillColor = Colors.white;

  late final AnimationController _progressController;
  bool _sinConexion = false;
  String _estadoTexto = 'C A R G A N D O';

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

  Future<void> _iniciarVerificacion() async {
    setState(() {
      _sinConexion = false;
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
      backgroundColor: Color(0xFF1E2226),
      body: SafeArea(
        child: Center(
          child: Padding(
            padding: const EdgeInsets.symmetric(horizontal: 56),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                Text(
                  _estadoTexto,
                  textAlign: TextAlign.center,
                  style: const TextStyle(color: Colors.white, fontSize: 13, fontWeight: FontWeight.w500, letterSpacing: 3.5),
                ),
                const SizedBox(height: 14),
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
                if (_sinConexion) ...[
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
                          backgroundColor: _barTrackColor, // Color de fondo del botón (ajústalo a tu diseño)
                          foregroundColor: Colors.white, // Color del texto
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
