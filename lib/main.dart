import 'package:material_ui/material_ui.dart';
import 'package:punchy/screens/splash_screen.dart';
import 'package:punchy/services/punchy_audio_handler.dart';

Future<void> main() async {
  WidgetsFlutterBinding.ensureInitialized();
  await initPunchyAudio(); // crea el servicio de medios (notificación + Android Auto)
  runApp(const MyApp());
}

class MyApp extends StatelessWidget {
  const MyApp({super.key});

  // This widget is the root of your application.
  @override
  Widget build(BuildContext context) {
    return MaterialApp(
      debugShowCheckedModeBanner: false,
      title: 'Punchy App',
      theme: ThemeData(
        colorScheme: ColorScheme.fromSeed(seedColor: Colors.deepPurple, brightness: Brightness.light),
      ),
      darkTheme: ThemeData(
        colorScheme: ColorScheme.fromSeed(seedColor: Colors.deepPurple, brightness: Brightness.dark),
      ),
      themeMode: ThemeMode.dark, // Mantiene el tema oscuro por defecto y de forma fija
      home: const SplashScreen(),
    );
  }
}
