import 'dart:convert';

import 'package:shared_preferences/shared_preferences.dart';

import '../models/ruta_models.dart';

/// Toda a persistência local do Ruta (shared_preferences).
/// Os dados ficam salvos no aparelho e são recarregados ao abrir o app.
class StorageService {
  StorageService._interno();

  static final StorageService instancia = StorageService._interno();

  static const String _chaveFavoritos = 'ruta.motoristas_favoritos';
  static const String _chavePreferencias = 'ruta.preferencias_padrao';
  static const String _chaveAgendamentos = 'ruta.agendamentos_recorrentes';
  static const String _chaveHistorico = 'ruta.historico_corridas';
  static const String _chavePlanoMotorista = 'ruta.motorista.plano';
  static const String _chaveCorridasMotorista = 'ruta.motorista.corridas';

  static const int _limiteHistorico = 100;

  SharedPreferences? _cache;

  Future<SharedPreferences> _preferencias() async {
    _cache ??= await SharedPreferences.getInstance();
    return _cache!;
  }

  // -------------------------------------------------------------------------
  // Motoristas favoritos
  // -------------------------------------------------------------------------

  Future<Set<String>> carregarFavoritos() async {
    final SharedPreferences preferencias = await _preferencias();
    return (preferencias.getStringList(_chaveFavoritos) ?? <String>[]).toSet();
  }

  Future<void> salvarFavoritos(Set<String> idsFavoritos) async {
    final SharedPreferences preferencias = await _preferencias();
    await preferencias.setStringList(_chaveFavoritos, idsFavoritos.toList());
  }

  /// Favorita ou desfavorita e devolve o conjunto atualizado.
  Future<Set<String>> alternarFavorito(String idMotorista) async {
    final Set<String> favoritos = await carregarFavoritos();
    if (favoritos.contains(idMotorista)) {
      favoritos.remove(idMotorista);
    } else {
      favoritos.add(idMotorista);
    }
    await salvarFavoritos(favoritos);
    return favoritos;
  }

  // -------------------------------------------------------------------------
  // Preferências padrão (Viagem silenciosa / Pet friendly)
  // -------------------------------------------------------------------------

  Future<PreferenciasCorrida> carregarPreferencias() async {
    final SharedPreferences preferencias = await _preferencias();
    final String? texto = preferencias.getString(_chavePreferencias);
    if (texto == null || texto.isEmpty) {
      return const PreferenciasCorrida();
    }
    try {
      return PreferenciasCorrida.fromJson(Map<String, dynamic>.from(jsonDecode(texto) as Map));
    } catch (_) {
      return const PreferenciasCorrida();
    }
  }

  Future<void> salvarPreferencias(PreferenciasCorrida preferenciasCorrida) async {
    final SharedPreferences preferencias = await _preferencias();
    await preferencias.setString(_chavePreferencias, jsonEncode(preferenciasCorrida.toJson()));
  }

  // -------------------------------------------------------------------------
  // Agendamentos recorrentes
  // -------------------------------------------------------------------------

  Future<List<Agendamento>> carregarAgendamentos() async {
    final List<Agendamento> agendamentos = await _lerLista<Agendamento>(_chaveAgendamentos, Agendamento.fromJson);
    agendamentos.sort((Agendamento a, Agendamento b) {
      final int porHora = a.hora.compareTo(b.hora);
      return porHora != 0 ? porHora : a.minuto.compareTo(b.minuto);
    });
    return agendamentos;
  }

  Future<void> salvarAgendamentos(List<Agendamento> agendamentos) async {
    await _gravarLista(
      _chaveAgendamentos,
      agendamentos.map((Agendamento agendamento) => agendamento.toJson()).toList(),
    );
  }

  Future<List<Agendamento>> adicionarAgendamento(Agendamento novo) async {
    final List<Agendamento> agendamentos = await carregarAgendamentos();
    agendamentos.add(novo);
    await salvarAgendamentos(agendamentos);
    return carregarAgendamentos();
  }

  Future<List<Agendamento>> atualizarAgendamento(Agendamento atualizado) async {
    final List<Agendamento> agendamentos = await carregarAgendamentos();
    final int indice = agendamentos.indexWhere((Agendamento item) => item.id == atualizado.id);
    if (indice >= 0) {
      agendamentos[indice] = atualizado;
      await salvarAgendamentos(agendamentos);
    }
    return carregarAgendamentos();
  }

  Future<List<Agendamento>> removerAgendamento(String id) async {
    final List<Agendamento> agendamentos = await carregarAgendamentos();
    agendamentos.removeWhere((Agendamento item) => item.id == id);
    await salvarAgendamentos(agendamentos);
    return carregarAgendamentos();
  }

  // -------------------------------------------------------------------------
  // Histórico de corridas do passageiro
  // -------------------------------------------------------------------------

  Future<List<Corrida>> carregarHistorico() async {
    final List<Corrida> historico = await _lerLista<Corrida>(_chaveHistorico, Corrida.fromJson);
    historico.sort((Corrida a, Corrida b) => b.dataHora.compareTo(a.dataHora));
    return historico;
  }

  Future<void> registrarCorrida(Corrida corrida) async {
    final List<Corrida> historico = await carregarHistorico();
    historico.insert(0, corrida);
    final List<Corrida> limitado = historico.take(_limiteHistorico).toList();
    await _gravarLista(_chaveHistorico, limitado.map((Corrida item) => item.toJson()).toList());
  }

  Future<void> limparHistorico() async {
    final SharedPreferences preferencias = await _preferencias();
    await preferencias.remove(_chaveHistorico);
  }

  // -------------------------------------------------------------------------
  // Modo Motorista
  // -------------------------------------------------------------------------

  Future<PlanoMotorista> carregarPlanoMotorista() async {
    final SharedPreferences preferencias = await _preferencias();
    return PlanoMotorista.porNome(preferencias.getString(_chavePlanoMotorista));
  }

  Future<void> salvarPlanoMotorista(PlanoMotorista plano) async {
    final SharedPreferences preferencias = await _preferencias();
    await preferencias.setString(_chavePlanoMotorista, plano.name);
  }

  Future<List<CorridaMotorista>> carregarCorridasMotorista() async {
    final List<CorridaMotorista> corridas =
        await _lerLista<CorridaMotorista>(_chaveCorridasMotorista, CorridaMotorista.fromJson);
    corridas.sort((CorridaMotorista a, CorridaMotorista b) => b.dataHora.compareTo(a.dataHora));
    return corridas;
  }

  Future<List<CorridaMotorista>> registrarCorridaMotorista(CorridaMotorista corrida) async {
    final List<CorridaMotorista> corridas = await carregarCorridasMotorista();
    corridas.insert(0, corrida);
    final List<CorridaMotorista> limitado = corridas.take(_limiteHistorico).toList();
    await _gravarLista(
      _chaveCorridasMotorista,
      limitado.map((CorridaMotorista item) => item.toJson()).toList(),
    );
    return limitado;
  }

  Future<void> limparCorridasMotorista() async {
    final SharedPreferences preferencias = await _preferencias();
    await preferencias.remove(_chaveCorridasMotorista);
  }

  // -------------------------------------------------------------------------
  // Utilitários internos
  // -------------------------------------------------------------------------

  Future<List<T>> _lerLista<T>(String chave, T Function(Map<String, dynamic> json) conversor) async {
    final SharedPreferences preferencias = await _preferencias();
    final String? texto = preferencias.getString(chave);
    if (texto == null || texto.isEmpty) {
      return <T>[];
    }
    try {
      final List<dynamic> dados = jsonDecode(texto) as List<dynamic>;
      final List<T> itens = <T>[];
      for (final dynamic item in dados) {
        try {
          itens.add(conversor(Map<String, dynamic>.from(item as Map)));
        } catch (_) {
          // Ignora um registro corrompido sem perder os demais.
        }
      }
      return itens;
    } catch (_) {
      return <T>[];
    }
  }

  Future<void> _gravarLista(String chave, List<Map<String, dynamic>> itens) async {
    final SharedPreferences preferencias = await _preferencias();
    await preferencias.setString(chave, jsonEncode(itens));
  }
}
