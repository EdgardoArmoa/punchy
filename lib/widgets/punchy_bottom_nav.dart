import 'package:flutter_svg/svg.dart';
import 'package:material_ui/material_ui.dart';
import 'package:punchy/theme/punchy_colors.dart';

class PunchyBottomNav extends StatelessWidget {
  final int currentIndex;
  final ValueChanged<int> onTap;

  const PunchyBottomNav({super.key, required this.currentIndex, required this.onTap});

  @override
  Widget build(BuildContext context) {
    final activeColor = PunchyColors.white;
    final inactiveColor = PunchyColors.white.withValues(alpha: 0.55);

    return BottomNavigationBar(
      currentIndex: currentIndex,
      type: BottomNavigationBarType.fixed,
      elevation: 0,
      backgroundColor: const Color.fromARGB(200, 0, 0, 0),
      selectedItemColor: activeColor,
      unselectedItemColor: inactiveColor,
      selectedLabelStyle: const TextStyle(fontWeight: FontWeight.normal, fontSize: 12),
      unselectedLabelStyle: const TextStyle(fontWeight: FontWeight.normal),
      onTap: onTap,
      items: [
        BottomNavigationBarItem(
          icon: _menuSvg('icon_home.svg', color: inactiveColor),
          activeIcon: _menuSvg('icon_home_active.svg', color: activeColor),
          label: 'Inicio',
        ),
        BottomNavigationBarItem(
          icon: _menuSvg('icon_search.svg', color: inactiveColor),
          activeIcon: _menuSvg('icon_search_active.svg', color: activeColor),
          label: 'Buscar',
        ),
        BottomNavigationBarItem(
          icon: _menuSvg('icon_queue_music.svg', color: inactiveColor),
          activeIcon: _menuSvg('icon_queue_music_active.svg', color: activeColor),
          label: 'Tu Biblioteca',
        ),
        BottomNavigationBarItem(
          icon: _menuSvg('icon_add.svg', color: inactiveColor),
          activeIcon: _menuSvg('icon_add_active.svg', color: activeColor),
          label: 'Crear',
        ),
      ],
    );
  }
}

Widget _menuSvg(String fileName, {Color? color}) {
  return Padding(
    padding: const EdgeInsets.only(bottom: 6), // espacio entre el icono y le label
    child: SvgPicture.asset(
      'assets/menu/$fileName',
      width: 24,
      height: 24,
      colorFilter: color != null ? ColorFilter.mode(color, BlendMode.srcIn) : null,
    ),
  );
}
