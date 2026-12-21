import 'dart:io';

import 'package:material_ui/material_ui.dart';
import 'package:package_info_plus/package_info_plus.dart';
import 'package:punchy/screens/crossfade_settings_screen.dart';
import 'package:punchy/screens/home_screen.dart';
import 'package:punchy/services/backup_service.dart';
import 'package:punchy/theme/punchy_colors.dart';

class NewDrawer extends StatefulWidget {
  final VoidCallback? onCrossfadeUpdated;

  const NewDrawer({super.key, this.onCrossfadeUpdated});

  @override
  State<NewDrawer> createState() => _NewDrawerState();
}

class _NewDrawerState extends State<NewDrawer> {
  String _versionLabel = 'Versión ...';

  @override
  void initState() {
    super.initState();
    _loadAppVersion();
  }

  Future<void> _loadAppVersion() async {
    try {
      final info = await PackageInfo.fromPlatform();
      if (!mounted) return;
      setState(() {
        _versionLabel = 'Versión ${info.version}';
      });
    } catch (_) {
      if (!mounted) return;
      setState(() {
        _versionLabel = 'Versión 1.0.45';
      });
    }
  }

  Future<void> _export(BuildContext context) async {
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
      child: SafeArea(
        top: false, // el UserAccountsDrawerHeader ya cubre arriba
        bottom: true, // respeta la barra inferior de Android
        child: Column(
          children: [
            Expanded(
              child: ListView(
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
                  ListTile(
                    onTap: () {
                      Navigator.push(context, MaterialPageRoute(builder: (context) => const HomeScreen()));
                    },
                    leading: const Icon(Icons.store),
                    title: const Text('Home'),
                  ),
                  ListTile(
                    leading: const Icon(Icons.graphic_eq, color: PunchyColors.white),
                    title: const Text('Crossfade', style: TextStyle(color: PunchyColors.white)),
                    onTap: () async {
                      Navigator.of(context).pop();
                      await Navigator.of(context).push(MaterialPageRoute(builder: (_) => const CrossfadeSettingsScreen()));
                      widget.onCrossfadeUpdated?.call();
                    },
                  ),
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
                  ListTile(onTap: () => exit(0), leading: const Icon(Icons.exit_to_app), title: const Text('Salir')),
                ],
              ),
            ),
            Padding(
              padding: const EdgeInsets.only(top: 8, bottom: 16),
              child: Center(
                child: Text(
                  _versionLabel, // ej: "Versión 1.0.45" desde PackageInfo
                  style: const TextStyle(color: Colors.grey, fontSize: 12),
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }
}
