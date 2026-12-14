import 'dart:io';

import 'package:flutter/material.dart';
import 'package:punchy/screens/crossfade_settings_screen.dart';
import 'package:punchy/screens/home_screen.dart';
import 'package:punchy/theme/punchy_colors.dart';

class NewDrawer extends StatelessWidget {
  final VoidCallback? onCrossfadeUpdated;

  const NewDrawer({super.key, this.onCrossfadeUpdated});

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
              // Mi cuenta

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

              // Cerrar/Iniciar sesión
              ListTile(onTap: () => exit(0), leading: const Icon(Icons.exit_to_app), title: const Text('Salir')),
            ],
          ),
          // Texto de versión pegado abajo
          Positioned(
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
