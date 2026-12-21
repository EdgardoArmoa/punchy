import 'package:material_ui/material_ui.dart';
import 'package:punchy/theme/punchy_colors.dart';

class NewAppBar extends StatelessWidget implements PreferredSizeWidget {
  const NewAppBar({super.key});

  static const Color _bgColor = Color.fromARGB(255, 226, 70, 171);

  @override
  Widget build(BuildContext context) {
    return AppBar(
      elevation: 0.0,
      backgroundColor: _bgColor,
      surfaceTintColor: Colors.transparent,
      toolbarHeight: 60,
      centerTitle: true,
      title: Row(mainAxisAlignment: MainAxisAlignment.center, children: [Image.asset("assets/logoApbar-dark.png", scale: 9.0)]),
      leading: Builder(
        builder: (context) {
          return InkWell(
            onTap: () => Scaffold.of(context).openDrawer(),
            child: const Padding(
              padding: EdgeInsets.all(8.0),
              child: Icon(
                Icons.sort,
                size: 36.0, // Tamaño del icono
              ),
            ),
          );
        },
      ),
      actions: [
        Padding(
          padding: const EdgeInsets.only(right: 8),
          child: IconButton(
            tooltip: 'Más opciones',
            style: IconButton.styleFrom(
              backgroundColor: PunchyColors.black.withValues(alpha: 0.22),
              foregroundColor: PunchyColors.white,
              shape: const CircleBorder(),
            ),
            icon: const Icon(Icons.more_vert),
            onPressed: () {},
          ),
        ),
      ],
    );
  }

  @override
  Size get preferredSize => const Size.fromHeight(60.0);
}

// decoration: BoxDecoration(color: Colors.amber, borderRadius: BorderRadius.circular(10)),
