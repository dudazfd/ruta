import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:google_fonts/google_fonts.dart';

import 'screens/motorista_home_screen.dart';
import 'screens/passageiro_home_screen.dart';
import 'theme/ruta_theme.dart';

void main() {
  WidgetsFlutterBinding.ensureInitialized();
  SystemChrome.setPreferredOrientations(<DeviceOrientation>[DeviceOrientation.portraitUp]);
  runApp(const RutaApp());
}

class RutaApp extends StatelessWidget {
  const RutaApp({super.key});

  @override
  Widget build(BuildContext context) {
    return MaterialApp(
      title: 'Ruta',
      debugShowCheckedModeBanner: false,
      theme: RutaTema.claro(),
      home: const RutaSplashScreen(),
    );
  }
}

/// Abertura com a marca e o slogan.
class RutaSplashScreen extends StatefulWidget {
  const RutaSplashScreen({super.key});

  @override
  State<RutaSplashScreen> createState() => _RutaSplashScreenState();
}

class _RutaSplashScreenState extends State<RutaSplashScreen> {
  @override
  void initState() {
    super.initState();
    Future<void>.delayed(const Duration(milliseconds: 1500), () {
      if (!mounted) {
        return;
      }
      Navigator.of(context).pushReplacement(
        PageRouteBuilder<void>(
          transitionDuration: const Duration(milliseconds: 450),
          pageBuilder: (BuildContext context, Animation<double> animacao, Animation<double> secundaria) {
            return const RutaShell();
          },
          transitionsBuilder: (BuildContext context, Animation<double> animacao, Animation<double> secundaria,
              Widget filho) {
            return FadeTransition(opacity: animacao, child: filho);
          },
        ),
      );
    });
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: RutaCores.tinta,
      body: Center(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: <Widget>[
            const RutaLogo(tamanho: 84),
            const SizedBox(height: 22),
            Text(
              'Ruta',
              style: GoogleFonts.plusJakartaSans(
                fontSize: 44,
                fontWeight: FontWeight.w800,
                color: Colors.white,
                letterSpacing: -1.2,
              ),
            ),
            const SizedBox(height: 6),
            Text(
              'Sua rota, do seu jeito',
              style: GoogleFonts.plusJakartaSans(
                fontSize: 16,
                fontWeight: FontWeight.w500,
                color: Colors.white.withValues(alpha: 0.75),
              ),
            ),
          ],
        ),
      ),
    );
  }
}

/// Navegação principal entre Modo Passageiro e Modo Motorista.
/// O IndexedStack mantém o estado de cada modo ao alternar.
class RutaShell extends StatefulWidget {
  const RutaShell({super.key});

  @override
  State<RutaShell> createState() => _RutaShellState();
}

class _RutaShellState extends State<RutaShell> {
  int _indiceModo = 0;

  @override
  Widget build(BuildContext context) {
    final bool modoMotorista = _indiceModo == 1;
    return AnnotatedRegion<SystemUiOverlayStyle>(
      value: modoMotorista ? SystemUiOverlayStyle.light : SystemUiOverlayStyle.dark,
      child: Scaffold(
        body: IndexedStack(
          index: _indiceModo,
          children: const <Widget>[
            PassageiroHomeScreen(),
            MotoristaHomeScreen(),
          ],
        ),
        bottomNavigationBar: NavigationBarTheme(
          data: NavigationBarTheme.of(context).copyWith(
            labelTextStyle: WidgetStatePropertyAll<TextStyle>(
              GoogleFonts.plusJakartaSans(
                fontSize: 12,
                fontWeight: FontWeight.w700,
                color: modoMotorista ? Colors.white : RutaCores.texto,
              ),
            ),
          ),
          child: NavigationBar(
            selectedIndex: _indiceModo,
            backgroundColor: modoMotorista ? RutaCores.motoristaCartao : RutaCores.superficie,
            surfaceTintColor: Colors.transparent,
            onDestinationSelected: (int indice) => setState(() => _indiceModo = indice),
            destinations: <Widget>[
              NavigationDestination(
                icon: Icon(
                  Icons.person_pin_circle_outlined,
                  color: modoMotorista ? RutaCores.motoristaTextoSuave : RutaCores.textoSuave,
                ),
                selectedIcon: const Icon(Icons.person_pin_circle, color: RutaCores.tinta),
                label: 'Passageiro',
              ),
              NavigationDestination(
                icon: Icon(
                  Icons.directions_car_outlined,
                  color: modoMotorista ? RutaCores.motoristaTextoSuave : RutaCores.textoSuave,
                ),
                selectedIcon: const Icon(Icons.directions_car, color: RutaCores.tinta),
                label: 'Motorista',
              ),
            ],
          ),
        ),
      ),
    );
  }
}
