import 'dart:convert';

import 'package:flutter/foundation.dart';
import 'package:http/http.dart' as http;
import 'package:latlong2/latlong.dart';

import '../models/ruta_models.dart';

/// Resultado do cálculo de rota.
class ResultadoRota {
  const ResultadoRota({
    required this.pontos,
    required this.distanciaKm,
    required this.duracaoMin,
    required this.estimada,
  });

  final List<LatLng> pontos;
  final double distanciaKm;
  final double duracaoMin;

  /// true quando não houve internet/serviço e a rota foi estimada em linha reta.
  final bool estimada;
}

/// Serviços geográficos gratuitos e sem API key:
/// - OSRM público (router.project-osrm.org) para traçar a rota pelas ruas;
/// - Nominatim (OpenStreetMap) para buscar endereços.
class RotaService {
  RotaService._();

  /// A política do Nominatim pede que o app se identifique e informe um contato.
  static const String _userAgent = 'RutaApp/1.0 (+https://github.com/dudazfd/ruta)';
  static const Duration _tempoLimite = Duration(seconds: 8);
  static const Distance _distancia = Distance();

  /// O Nominatim público aceita no máximo 1 requisição por segundo.
  static const Duration _intervaloNominatim = Duration(seconds: 1);
  static DateTime? _proximaVagaNominatim;

  /// Reserva a próxima vaga livre e espera até ela. Chamadas simultâneas
  /// entram em fila, sempre com pelo menos 1 segundo entre uma e outra.
  static Future<void> _aguardarVezNominatim() async {
    final DateTime agora = DateTime.now();
    final DateTime? reservada = _proximaVagaNominatim;
    final DateTime minhaVez =
        (reservada == null || agora.isAfter(reservada)) ? agora : reservada;
    _proximaVagaNominatim = minhaVez.add(_intervaloNominatim);
    final Duration espera = minhaVez.difference(agora);
    if (espera > Duration.zero) {
      await Future<void>.delayed(espera);
    }
  }

  /// No navegador (web/iPhone) o cabeçalho User-Agent é bloqueado; só é enviado no app nativo.
  static Map<String, String> get _cabecalhos =>
      kIsWeb ? const <String, String>{} : const <String, String>{'User-Agent': _userAgent};

  /// Velocidade média urbana usada nas estimativas (km/h).
  static const double velocidadeMediaKmH = 22;

  static double distanciaEmLinhaRetaKm(LatLng origem, LatLng destino) {
    return _distancia.as(LengthUnit.Meter, origem, destino) / 1000.0;
  }

  /// Traça a rota real pelas ruas. Sem internet, devolve uma estimativa.
  static Future<ResultadoRota> calcularRota(LatLng origem, LatLng destino) async {
    final Uri endereco = Uri.parse(
      'https://router.project-osrm.org/route/v1/driving/'
      '${origem.longitude},${origem.latitude};${destino.longitude},${destino.latitude}'
      '?overview=full&geometries=geojson',
    );
    try {
      final http.Response resposta = await http
          .get(endereco, headers: _cabecalhos)
          .timeout(_tempoLimite);
      if (resposta.statusCode == 200) {
        final Map<String, dynamic> dados = jsonDecode(resposta.body) as Map<String, dynamic>;
        final List<dynamic>? rotas = dados['routes'] as List<dynamic>?;
        if (dados['code'] == 'Ok' && rotas != null && rotas.isNotEmpty) {
          final Map<String, dynamic> rota = rotas.first as Map<String, dynamic>;
          final Map<String, dynamic> geometria = rota['geometry'] as Map<String, dynamic>;
          final List<dynamic> coordenadas = geometria['coordinates'] as List<dynamic>;
          final List<LatLng> pontos = coordenadas.map((dynamic coordenada) {
            final List<dynamic> par = coordenada as List<dynamic>;
            return LatLng((par[1] as num).toDouble(), (par[0] as num).toDouble());
          }).toList();
          if (pontos.length >= 2) {
            return ResultadoRota(
              pontos: pontos,
              distanciaKm: (rota['distance'] as num).toDouble() / 1000.0,
              duracaoMin: (rota['duration'] as num).toDouble() / 60.0,
              estimada: false,
            );
          }
        }
      }
    } catch (_) {
      // Sem conexão ou serviço indisponível: segue para a estimativa.
    }
    return rotaEstimada(origem, destino);
  }

  /// Estimativa offline: linha reta x 1,3 (fator de ruas) a 22 km/h.
  static ResultadoRota rotaEstimada(LatLng origem, LatLng destino) {
    final double km = distanciaEmLinhaRetaKm(origem, destino) * 1.3;
    final double minutos = km / velocidadeMediaKmH * 60;
    return ResultadoRota(
      pontos: <LatLng>[origem, destino],
      distanciaKm: km,
      duracaoMin: minutos < 3 ? 3 : minutos,
      estimada: true,
    );
  }

  /// Busca endereços no Brasil pelo Nominatim (OpenStreetMap).
  static Future<List<Lugar>> buscarEnderecos(String termo) async {
    final String consulta = termo.trim();
    if (consulta.length < 3) {
      return <Lugar>[];
    }
    final Uri endereco = Uri.https('nominatim.openstreetmap.org', '/search', <String, String>{
      'q': consulta,
      'format': 'json',
      'limit': '6',
      'countrycodes': 'br',
      'accept-language': 'pt-BR',
    });
    try {
      await _aguardarVezNominatim();
      final http.Response resposta = await http
          .get(endereco, headers: _cabecalhos)
          .timeout(_tempoLimite);
      if (resposta.statusCode != 200) {
        return <Lugar>[];
      }
      final List<dynamic> dados = jsonDecode(resposta.body) as List<dynamic>;
      return dados.map((dynamic item) {
        final Map<String, dynamic> mapa = item as Map<String, dynamic>;
        return Lugar(
          nome: _resumirNome(mapa['display_name'] as String? ?? consulta, 3),
          lat: double.parse(mapa['lat'] as String),
          lng: double.parse(mapa['lon'] as String),
        );
      }).toList();
    } catch (_) {
      return <Lugar>[];
    }
  }

  /// Descobre o nome de um ponto tocado no mapa (geocodificação reversa).
  static Future<String> descreverPonto(LatLng ponto) async {
    final String reserva =
        'Ponto no mapa (${ponto.latitude.toStringAsFixed(4)}, ${ponto.longitude.toStringAsFixed(4)})';
    final Uri endereco = Uri.https('nominatim.openstreetmap.org', '/reverse', <String, String>{
      'lat': ponto.latitude.toString(),
      'lon': ponto.longitude.toString(),
      'format': 'json',
      'zoom': '17',
      'accept-language': 'pt-BR',
    });
    try {
      await _aguardarVezNominatim();
      final http.Response resposta = await http
          .get(endereco, headers: _cabecalhos)
          .timeout(_tempoLimite);
      if (resposta.statusCode != 200) {
        return reserva;
      }
      final Map<String, dynamic> dados = jsonDecode(resposta.body) as Map<String, dynamic>;
      final String? nome = dados['display_name'] as String?;
      if (nome == null || nome.isEmpty) {
        return reserva;
      }
      return _resumirNome(nome, 2);
    } catch (_) {
      return reserva;
    }
  }

  static String _resumirNome(String nomeCompleto, int partes) {
    final List<String> pedacos = nomeCompleto
        .split(',')
        .map((String pedaco) => pedaco.trim())
        .where((String pedaco) => pedaco.isNotEmpty)
        .toList();
    if (pedacos.isEmpty) {
      return nomeCompleto;
    }
    final String principal = pedacos.first;
    final String complemento = pedacos.skip(1).take(partes - 1).join(', ');
    return complemento.isEmpty ? principal : '$principal – $complemento';
  }
}
