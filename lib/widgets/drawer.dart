import 'dart:io';

import 'package:flutter/material.dart';
import 'package:punchy/screens/crossfade_settings_screen.dart';
import 'package:punchy/screens/home_screen.dart';
import 'package:punchy/services/backup_service.dart';
import 'package:punchy/theme/punchy_colors.dart';

class NewDrawer extends StatelessWidget {
  final VoidCallback? onCrossfadeUpdated;

  const NewDrawer({super.key, this.onCrossfadeUpdated});

  Future<void> _export(BuildContext context) async {
    // Se guardan antes del pop: después el contexto del drawer ya no existe
    final messenger = ScaffoldMessenger.of(context);
    Navigator.of(context).pop();
    try {
      if (await BackupService.exportBackup()) {
        messenger.showSnackBar(const SnackBar(content: Text('Copia guardada correctamente.')));
      }
    } catch (e) {
      messenger.showSnackBar(SnackBar(content: Text('No se pudo exportar: $e')));
    }
  }

  Future<void> _import(BuildContext context) async {
    final messenger = ScaffoldMessenger.of(context);
    final navigator = Navigator.of(context);
    navigator.pop();
    try {
      final result = await BackupService.importBackup();
      if (result == null) return;

      // Vuelve a crear el Home para que recargue los datos
      navigator.pushAndRemoveUntil(MaterialPageRoute(builder: (_) => const HomeScreen()), (route) => false);

      final missing = result.missingSongs > 0 ? ' Canciones no encontradas: ${result.missingSongs}.' : '';
      messenger.showSnackBar(SnackBar(content: Text('Listas importadas: ${result.playlists}.$missing')));
    } catch (e) {
      messenger.showSnackBar(SnackBar(content: Text('No se pudo importar: $e')));
    }
  }

  @override
  Widget build(BuildContext context) {
    return Drawer(
      child: Stack(
        children: [
          ListView(
            padding: EdgeInsets.zero,
            children: <Widget>[
              UserAccountsDrawerHeader(
                accountName: const Text("Punchy Music App", style: TextStyle(color: PunchyColors.white)),
                accountEmail: const Text('punchy@flatzi.com', style: TextStyle(color: PunchyColors.white)),
                currentAccountPicture: CircleAvatar(
                  radius: 30,
                  backgroundColor: Colors.transparent,
                  child: ClipOval(child: Image.asset('assets/logo-light.png', width: 60, height: 60, fit: BoxFit.cover)),
                ),
                decoration: const BoxDecoration(color: PunchyColors.pink),
              ),
              // Home
              ListTile(
                onTap: () {
                  Navigator.push(context, MaterialPageRoute(builder: (context) => const HomeScreen()));
                },
                leading: const Icon(Icons.store),
                title: const Text('Home'),
              ),
              // Crossfade
              ListTile(
                leading: const Icon(Icons.graphic_eq, color: PunchyColors.white),
                title: const Text('Crossfade', style: TextStyle(color: PunchyColors.white)),
                onTap: () async {
                  Navigator.of(context).pop(); // cierra el drawer
                  await Navigator.of(context).push(MaterialPageRoute(builder: (_) => const CrossfadeSettingsScreen()));
                  onCrossfadeUpdated?.call();
                },
              ),
              // Copia de seguridad
              ListTile(
                leading: const Icon(Icons.upload_file, color: PunchyColors.white),
                title: const Text('Exportar copia', style: TextStyle(color: PunchyColors.white)),
                onTap: () => _export(context),
              ),
              ListTile(
                leading: const Icon(Icons.restore, color: PunchyColors.white),
                title: const Text('Importar copia', style: TextStyle(color: PunchyColors.white)),
                onTap: () => _import(context),
              ),
              // Cerrar/Iniciar sesión
              ListTile(onTap: () => exit(0), leading: const Icon(Icons.exit_to_app), title: const Text('Salir')),
            ],
          ),
          // Texto de versión pegado abajo
          const Positioned(
            bottom: 18,
            left: 0,
            right: 0,
            child: Align(
              alignment: Alignment.center,
              child: Text("Versión 1.0.45", style: TextStyle(color: Colors.grey, fontSize: 12)),
            ),
          ),
        ],
      ),
    );
  }
}
