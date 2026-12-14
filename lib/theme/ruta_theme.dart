import 'package:flutter/material.dart';
import 'package:google_fonts/google_fonts.dart';

/// Paleta oficial do Ruta.
/// Para casar com o Figma, troque apenas os hex abaixo: todas as telas usam estas constantes.
class RutaCores {
  RutaCores._();

  /// Azul-asfalto noturno: marca, textos fortes e botões principais.
  static const Color tinta = Color(0xFF1B2B5E);

  /// Azul da rota traçada no mapa e destaques interativos.
  static const Color rota = Color(0xFF2F5BFF);
  static const Color rotaClara = Color(0xFFE8EEFF);

  /// Amarelo de sinalização viária: chamada para ação e favoritos.
  static const Color sinal = Color(0xFFFFC233);
  static const Color sinalClaro = Color(0xFFFFF4D6);

  /// Estados.
  static const Color verde = Color(0xFF12B76A);
  static const Color verdeClaro = Color(0xFFE3F8EE);
  static const Color perigo = Color(0xFFE5484D);

  /// Superfícies e textos do Modo Passageiro (claro).
  static const Color fundo = Color(0xFFF4F6FA);
  static const Color superficie = Color(0xFFFFFFFF);
  static const Color texto = Color(0xFF14182B);
  static const Color textoSuave = Color(0xFF667085);
  static const Color borda = Color(0xFFE3E7EF);

  /// Superfícies e textos do Modo Motorista (escuro).
  static const Color motoristaFundo = Color(0xFF0E1630);
  static const Color motoristaCartao = Color(0xFF18234A);
  static const Color motoristaBorda = Color(0xFF2A3766);
  static const Color motoristaTextoSuave = Color(0xFFA9B3D6);
}

/// Tema global do aplicativo.
class RutaTema {
  RutaTema._();

  static ThemeData claro() {
    final ColorScheme esquema = ColorScheme.fromSeed(
      seedColor: RutaCores.rota,
      primary: RutaCores.rota,
      secondary: RutaCores.sinal,
      surface: RutaCores.superficie,
      brightness: Brightness.light,
    );

    final ThemeData base = ThemeData(
      useMaterial3: true,
      colorScheme: esquema,
    );

    final TextTheme textos = GoogleFonts.plusJakartaSansTextTheme(base.textTheme).apply(
      bodyColor: RutaCores.texto,
      displayColor: RutaCores.texto,
    );

    return base.copyWith(
      scaffoldBackgroundColor: RutaCores.fundo,
      textTheme: textos,
      dividerColor: RutaCores.borda,
      appBarTheme: AppBarTheme(
        backgroundColor: RutaCores.fundo,
        foregroundColor: RutaCores.texto,
        elevation: 0,
        scrolledUnderElevation: 0,
        centerTitle: false,
        titleTextStyle: GoogleFonts.plusJakartaSans(
          fontSize: 20,
          fontWeight: FontWeight.w800,
          color: RutaCores.texto,
        ),
      ),
      filledButtonTheme: FilledButtonThemeData(
        style: FilledButton.styleFrom(
          backgroundColor: RutaCores.tinta,
          foregroundColor: Colors.white,
          minimumSize: const Size(64, 54),
          padding: const EdgeInsets.symmetric(horizontal: 20),
          shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(16)),
          textStyle: GoogleFonts.plusJakartaSans(fontSize: 16, fontWeight: FontWeight.w700),
        ),
      ),
      outlinedButtonTheme: OutlinedButtonThemeData(
        style: OutlinedButton.styleFrom(
          foregroundColor: RutaCores.tinta,
          minimumSize: const Size(64, 50),
          padding: const EdgeInsets.symmetric(horizontal: 18),
          side: const BorderSide(color: RutaCores.borda, width: 1.5),
          shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(16)),
          textStyle: GoogleFonts.plusJakartaSans(fontSize: 15, fontWeight: FontWeight.w700),
        ),
      ),
      navigationBarTheme: NavigationBarThemeData(
        height: 68,
        indicatorColor: RutaCores.sinal,
        labelTextStyle: WidgetStatePropertyAll<TextStyle>(
          GoogleFonts.plusJakartaSans(fontSize: 12, fontWeight: FontWeight.w700),
        ),
      ),
      snackBarTheme: const SnackBarThemeData(
        behavior: SnackBarBehavior.floating,
        backgroundColor: RutaCores.tinta,
      ),
    );
  }
}

/// Marca do Ruta: um bloco amarelo de sinalização com o ícone de bifurcação de rota.
class RutaLogo extends StatelessWidget {
  const RutaLogo({
    super.key,
    this.tamanho = 40,
    this.corFundo = RutaCores.sinal,
    this.corIcone = RutaCores.tinta,
  });

  final double tamanho;
  final Color corFundo;
  final Color corIcone;

  @override
  Widget build(BuildContext context) {
    return Container(
      width: tamanho,
      height: tamanho,
      decoration: BoxDecoration(
        color: corFundo,
        borderRadius: BorderRadius.circular(tamanho * 0.32),
      ),
      child: Icon(Icons.alt_route, color: corIcone, size: tamanho * 0.6),
    );
  }
}
