import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_map/flutter_map.dart';
import 'package:latlong2/latlong.dart';
import 'package:share_plus/share_plus.dart';

import '../models/ruta_models.dart';
import '../services/rota_service.dart';
import '../services/storage_service.dart';
import '../theme/ruta_theme.dart';
import 'agendamento_screen.dart';

/// Etapas do pedido de corrida no Modo Passageiro.
enum EtapaCorrida { escolhendo, buscandoMotorista, motoristaACaminho }

class PassageiroHomeScreen extends StatefulWidget {
  const PassageiroHomeScreen({super.key});

  @override
  State<PassageiroHomeScreen> createState() => _PassageiroHomeScreenState();
}

class _PassageiroHomeScreenState extends State<PassageiroHomeScreen> {
  final MapController _mapController = MapController();
  final StorageService _storage = StorageService.instancia;

  Lugar _origem = LugaresSugeridos.origemPadrao;
  Lugar? _destino;
  ResultadoRota? _rota;
  bool _calculandoRota = false;

  PreferenciasCorrida _preferencias = const PreferenciasCorrida();

  bool _caronaExpress = false;
  int _pessoasCarona = 3;

  Set<String> _favoritos = <String>{};
  bool _somenteFavoritos = false;
  String? _motoristaSelecionadoId;

  EtapaCorrida _etapa = EtapaCorrida.escolhendo;
  Motorista? _motoristaDaCorrida;

  @override
  void initState() {
    super.initState();
    _carregarDadosSalvos();
  }

  Future<void> _carregarDadosSalvos() async {
    final Set<String> favoritos = await _storage.carregarFavoritos();
    final PreferenciasCorrida preferencias = await _storage.carregarPreferencias();
    if (!mounted) {
      return;
    }
    setState(() {
      _favoritos = favoritos;
      _preferencias = preferencias;
    });
  }

  // -------------------------------------------------------------------------
  // Dados derivados
  // -------------------------------------------------------------------------

  LatLng _ponto(Lugar lugar) => LatLng(lugar.lat, lugar.lng);

  Motorista? get _motoristaSelecionado => Motorista.buscarPorId(_motoristaSelecionadoId);

  List<Motorista> get _motoristasDisponiveis {
    final List<Motorista> lista = Motorista.catalogo.where((Motorista motorista) {
      if (_somenteFavoritos && !_favoritos.contains(motorista.id)) {
        return false;
      }
      if (_preferencias.petFriendly && !motorista.aceitaPet) {
        return false;
      }
      return true;
    }).toList();
    lista.sort((Motorista a, Motorista b) {
      final int favoritoA = _favoritos.contains(a.id) ? 0 : 1;
      final int favoritoB = _favoritos.contains(b.id) ? 0 : 1;
      if (favoritoA != favoritoB) {
        return favoritoA.compareTo(favoritoB);
      }
      return a.minutosAteVoce.compareTo(b.minutosAteVoce);
    });
    return lista;
  }

  double get _valorBase {
    final ResultadoRota? rota = _rota;
    if (rota == null) {
      return 0;
    }
    return CalculadoraTarifa.valorBase(
      distanciaKm: rota.distanciaKm,
      duracaoMin: rota.duracaoMin,
      petFriendly: _preferencias.petFriendly,
    );
  }

  int get _percentualDesconto => _caronaExpress ? CalculadoraTarifa.percentualCarona(_pessoasCarona) : 0;

  double get _valorFinal => CalculadoraTarifa.aplicarDesconto(_valorBase, _percentualDesconto);

  // -------------------------------------------------------------------------
  // Ações de rota
  // -------------------------------------------------------------------------

  Future<void> _definirDestino(Lugar destino) async {
    if (_etapa != EtapaCorrida.escolhendo) {
      return;
    }
    if (destino.mesmoLocal(_origem)) {
      _mostrarAviso('O destino precisa ser diferente da origem.');
      return;
    }
    setState(() {
      _destino = destino;
      _rota = null;
      _calculandoRota = true;
    });
    final ResultadoRota rota = await RotaService.calcularRota(_ponto(_origem), _ponto(destino));
    if (!mounted || _destino == null || !_destino!.mesmoLocal(destino)) {
      return;
    }
    setState(() {
      _rota = rota;
      _calculandoRota = false;
    });
    _enquadrarRota();
    if (rota.estimada) {
      _mostrarAviso('Sem conexão com o serviço de rotas. Mostrando uma estimativa em linha reta.');
    }
  }

  Future<void> _definirOrigem(Lugar origem) async {
    if (_etapa != EtapaCorrida.escolhendo) {
      return;
    }
    setState(() {
      _origem = origem;
      _rota = null;
    });
    final Lugar? destinoAtual = _destino;
    if (destinoAtual != null && !destinoAtual.mesmoLocal(origem)) {
      await _definirDestino(destinoAtual);
    } else {
      setState(() => _destino = null);
      _moverMapa(LatLng(origem.lat - 0.008, origem.lng), 14);
    }
  }

  Future<void> _aoTocarNoMapa(LatLng ponto) async {
    if (_etapa != EtapaCorrida.escolhendo) {
      return;
    }
    final Lugar provisorio = Lugar(nome: 'Buscando endereço...', lat: ponto.latitude, lng: ponto.longitude);
    unawaited(_definirDestino(provisorio));
    final String nome = await RotaService.descreverPonto(ponto);
    if (!mounted || _destino == null || !_destino!.mesmoLocal(provisorio)) {
      return;
    }
    setState(() => _destino = Lugar(nome: nome, lat: ponto.latitude, lng: ponto.longitude));
  }

  Future<void> _aoSegurarNoMapa(LatLng ponto) async {
    if (_etapa != EtapaCorrida.escolhendo) {
      return;
    }
    final String nome = await RotaService.descreverPonto(ponto);
    if (!mounted) {
      return;
    }
    await _definirOrigem(Lugar(nome: nome, lat: ponto.latitude, lng: ponto.longitude));
    if (!mounted) {
      return;
    }
    _mostrarAviso('Origem alterada para $nome');
  }

  void _enquadrarRota() {
    final ResultadoRota? rota = _rota;
    if (rota == null || rota.pontos.isEmpty) {
      return;
    }
    double latMin = rota.pontos.first.latitude;
    double latMax = rota.pontos.first.latitude;
    double lngMin = rota.pontos.first.longitude;
    double lngMax = rota.pontos.first.longitude;
    for (final LatLng ponto in rota.pontos) {
      if (ponto.latitude < latMin) latMin = ponto.latitude;
      if (ponto.latitude > latMax) latMax = ponto.latitude;
      if (ponto.longitude < lngMin) lngMin = ponto.longitude;
      if (ponto.longitude > lngMax) lngMax = ponto.longitude;
    }
    final double extensao = (latMax - latMin) > (lngMax - lngMin) ? (latMax - latMin) : (lngMax - lngMin);
    double zoom;
    if (extensao < 0.01) {
      zoom = 15;
    } else if (extensao < 0.025) {
      zoom = 14;
    } else if (extensao < 0.05) {
      zoom = 13;
    } else if (extensao < 0.1) {
      zoom = 12;
    } else if (extensao < 0.25) {
      zoom = 11;
    } else {
      zoom = 9;
    }
    // Desloca o centro para baixo para a rota aparecer acima do painel inferior.
    final LatLng centro = LatLng(
      (latMin + latMax) / 2 - (extensao * 0.55) - 0.004,
      (lngMin + lngMax) / 2,
    );
    _moverMapa(centro, zoom);
  }

  void _moverMapa(LatLng centro, double zoom) {
    try {
      _mapController.move(centro, zoom);
    } catch (_) {
      // O mapa ainda não foi desenhado; ignora.
    }
  }

  // -------------------------------------------------------------------------
  // Preferências, favoritos e motoristas
  // -------------------------------------------------------------------------

  Future<void> _alterarPreferencias(PreferenciasCorrida novas) async {
    setState(() {
      _preferencias = novas;
      final Motorista? selecionado = _motoristaSelecionado;
      if (novas.petFriendly && selecionado != null && !selecionado.aceitaPet) {
        _motoristaSelecionadoId = null;
      }
    });
    await _storage.salvarPreferencias(novas);
  }

  Future<void> _alternarFavorito(Motorista motorista) async {
    final Set<String> atualizados = await _storage.alternarFavorito(motorista.id);
    if (!mounted) {
      return;
    }
    setState(() {
      _favoritos = atualizados;
      if (_somenteFavoritos && !atualizados.contains(motorista.id) && _motoristaSelecionadoId == motorista.id) {
        _motoristaSelecionadoId = null;
      }
    });
    _mostrarAviso(
      atualizados.contains(motorista.id)
          ? '${motorista.primeiroNome} agora está nos seus favoritos.'
          : '${motorista.primeiroNome} saiu dos seus favoritos.',
    );
  }

  void _selecionarMotorista(Motorista motorista) {
    if (_etapa != EtapaCorrida.escolhendo) {
      return;
    }
    setState(() {
      _motoristaSelecionadoId = _motoristaSelecionadoId == motorista.id ? null : motorista.id;
    });
  }

  // -------------------------------------------------------------------------
  // Pedido de corrida
  // -------------------------------------------------------------------------

  Future<void> _pedirCorrida() async {
    if (_destino == null || _rota == null) {
      _mostrarAviso('Escolha um destino nas sugestões, na busca ou tocando no mapa.');
      return;
    }
    final List<Motorista> disponiveis = _motoristasDisponiveis;
    Motorista? escolhido = _motoristaSelecionado;
    if (escolhido == null && disponiveis.isNotEmpty) {
      escolhido = disponiveis.first;
    }
    if (escolhido == null) {
      _mostrarAviso('Nenhum motorista atende aos filtros. Desative "Só favoritos" ou favorite mais motoristas.');
      return;
    }
    setState(() {
      _etapa = EtapaCorrida.buscandoMotorista;
      _motoristaDaCorrida = escolhido;
    });
    await Future<void>.delayed(const Duration(seconds: 2));
    if (!mounted || _etapa != EtapaCorrida.buscandoMotorista) {
      return;
    }
    setState(() => _etapa = EtapaCorrida.motoristaACaminho);
  }

  Corrida? _montarCorrida(String status) {
    final Lugar? destino = _destino;
    final ResultadoRota? rota = _rota;
    final Motorista? motorista = _motoristaDaCorrida;
    if (destino == null || rota == null || motorista == null) {
      return null;
    }
    return Corrida(
      id: DateTime.now().microsecondsSinceEpoch.toString(),
      origem: _origem,
      destino: destino,
      distanciaKm: rota.distanciaKm,
      duracaoMin: rota.duracaoMin,
      valorBase: _valorBase,
      percentualDesconto: _percentualDesconto,
      valorFinal: _valorFinal,
      caronaExpress: _caronaExpress,
      pessoasDividindo: _caronaExpress ? _pessoasCarona : 0,
      silenciosa: _preferencias.silenciosa,
      petFriendly: _preferencias.petFriendly,
      motoristaNome: motorista.nome,
      motoristaCarro: '${motorista.carro} • ${motorista.placa}',
      dataHora: DateTime.now(),
      status: status,
    );
  }

  Future<void> _finalizarCorrida({required bool concluida}) async {
    final Corrida? corrida = _montarCorrida(concluida ? 'concluida' : 'cancelada');
    if (corrida != null) {
      await _storage.registrarCorrida(corrida);
    }
    if (!mounted) {
      return;
    }
    setState(() {
      _etapa = EtapaCorrida.escolhendo;
      _motoristaDaCorrida = null;
      _motoristaSelecionadoId = null;
      if (concluida) {
        _origem = _destino ?? _origem;
        _destino = null;
        _rota = null;
      }
    });
    if (concluida) {
      _moverMapa(LatLng(_origem.lat - 0.008, _origem.lng), 14);
    }
    _mostrarAviso(concluida ? 'Corrida concluída e salva no histórico.' : 'Corrida cancelada.');
  }

  // -------------------------------------------------------------------------
  // Compartilhamento nativo
  // -------------------------------------------------------------------------

  String _textoCompartilhamento() {
    final Lugar destino = _destino!;
    final Motorista? motorista = _motoristaDaCorrida ?? _motoristaSelecionado;
    final ResultadoRota? rota = _rota;
    final List<String> linhas = <String>[
      '🚗 Ruta — Sua rota, do seu jeito',
      '',
      '📍 Origem: ${_origem.nome}',
      '🏁 Destino: ${destino.nome}',
      if (rota != null) '🛣️ ${formatarDistancia(rota.distanciaKm)} | ⏱️ ${formatarDuracao(rota.duracaoMin)}',
      '🧑‍✈️ Motorista: ${motorista == null ? 'a definir' : '${motorista.nome} (${motorista.carro} • ${motorista.placa})'}',
      '🤫 Viagem silenciosa: ${_preferencias.silenciosa ? 'Sim' : 'Não'}',
      '🐾 Pet friendly: ${_preferencias.petFriendly ? 'Sim' : 'Não'}',
      _caronaExpress
          ? '🤝 Carona Express: ativa, dividindo com $_pessoasCarona pessoa(s) — $_percentualDesconto% de desconto'
          : '🤝 Carona Express: não',
      if (rota != null)
        '💰 Valor: ${formatarReal(_valorFinal)}${_percentualDesconto > 0 ? ' (de ${formatarReal(_valorBase)})' : ''}',
      '',
      if (_caronaExpress) 'Bora dividir? Entre na minha Carona Express pelo Ruta e pague até 60% menos.',
      '🗺️ Ver rota: https://www.openstreetmap.org/directions?engine=fossgis_osrm_car&route='
          '${_origem.lat.toStringAsFixed(5)}%2C${_origem.lng.toStringAsFixed(5)}%3B'
          '${destino.lat.toStringAsFixed(5)}%2C${destino.lng.toStringAsFixed(5)}',
    ];
    return linhas.join('\n');
  }

  Future<void> _compartilhar(BuildContext contextoBotao) async {
    if (_destino == null) {
      _mostrarAviso('Escolha um destino para compartilhar a rota.');
      return;
    }
    final RenderObject? objeto = contextoBotao.findRenderObject();
    Rect? origemDoCompartilhamento;
    if (objeto is RenderBox && objeto.hasSize) {
      origemDoCompartilhamento = objeto.localToGlobal(Offset.zero) & objeto.size;
    }
    try {
      await SharePlus.instance.share(
        ShareParams(
          text: _textoCompartilhamento(),
          subject: _caronaExpress ? 'Convite para Carona Express no Ruta' : 'Minha rota no Ruta',
          sharePositionOrigin: origemDoCompartilhamento,
        ),
      );
    } catch (_) {
      if (mounted) {
        _mostrarAviso('Não foi possível abrir o compartilhamento neste aparelho.');
      }
    }
  }

  // -------------------------------------------------------------------------
  // Modais
  // -------------------------------------------------------------------------

  Future<void> _abrirBusca({required bool paraOrigem}) async {
    if (_etapa != EtapaCorrida.escolhendo) {
      return;
    }
    final Lugar? escolhido = await showModalBottomSheet<Lugar>(
      context: context,
      isScrollControlled: true,
      backgroundColor: RutaCores.superficie,
      shape: const RoundedRectangleBorder(borderRadius: BorderRadius.vertical(top: Radius.circular(28))),
      builder: (BuildContext contextoSheet) {
        return _BuscaEnderecoSheet(titulo: paraOrigem ? 'De onde você sai?' : 'Para onde vamos?');
      },
    );
    if (escolhido == null || !mounted) {
      return;
    }
    if (paraOrigem) {
      await _definirOrigem(escolhido);
    } else {
      await _definirDestino(escolhido);
    }
  }

  Future<void> _abrirHistorico() async {
    List<Corrida> itens = await _storage.carregarHistorico();
    if (!mounted) {
      return;
    }
    await showModalBottomSheet<void>(
      context: context,
      isScrollControlled: true,
      backgroundColor: RutaCores.superficie,
      shape: const RoundedRectangleBorder(borderRadius: BorderRadius.vertical(top: Radius.circular(28))),
      builder: (BuildContext contextoSheet) {
        return StatefulBuilder(
          builder: (BuildContext contextoInterno, StateSetter atualizarSheet) {
            return SizedBox(
              height: MediaQuery.of(contextoInterno).size.height * 0.72,
              child: Column(
                children: <Widget>[
                  const SizedBox(height: 10),
                  const _AlcaPainel(),
                  Padding(
                    padding: const EdgeInsets.fromLTRB(20, 14, 12, 6),
                    child: Row(
                      children: <Widget>[
                        Expanded(
                          child: Text(
                            'Suas corridas',
                            style: Theme.of(contextoInterno)
                                .textTheme
                                .titleLarge
                                ?.copyWith(fontWeight: FontWeight.w800),
                          ),
                        ),
                        if (itens.isNotEmpty)
                          TextButton(
                            onPressed: () async {
                              await _storage.limparHistorico();
                              atualizarSheet(() => itens = <Corrida>[]);
                            },
                            child: const Text('Limpar histórico'),
                          ),
                      ],
                    ),
                  ),
                  Expanded(
                    child: itens.isEmpty
                        ? const _EstadoVazio(
                            icone: Icons.history,
                            titulo: 'Nenhuma corrida ainda',
                            descricao: 'Quando você concluir ou cancelar uma corrida, ela aparece aqui.',
                          )
                        : ListView.separated(
                            padding: const EdgeInsets.fromLTRB(20, 4, 20, 24),
                            itemCount: itens.length,
                            separatorBuilder: (BuildContext context, int indice) => const SizedBox(height: 10),
                            itemBuilder: (BuildContext context, int indice) => _ItemHistorico(corrida: itens[indice]),
                          ),
                  ),
                ],
              ),
            );
          },
        );
      },
    );
  }

  void _abrirAgendamentos() {
    Navigator.of(context).push(
      MaterialPageRoute<void>(builder: (BuildContext context) => const AgendamentoScreen()),
    );
  }

  void _mostrarAviso(String mensagem) {
    ScaffoldMessenger.of(context)
      ..hideCurrentSnackBar()
      ..showSnackBar(SnackBar(content: Text(mensagem)));
  }

  // -------------------------------------------------------------------------
  // Interface
  // -------------------------------------------------------------------------

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: RutaCores.fundo,
      body: Stack(
        children: <Widget>[
          Positioned.fill(child: _construirMapa()),
          Positioned(
            top: 0,
            left: 0,
            right: 0,
            child: SafeArea(
              bottom: false,
              child: Padding(
                padding: const EdgeInsets.fromLTRB(16, 8, 16, 0),
                child: Column(
                  children: <Widget>[
                    _construirBarraSuperior(),
                    const SizedBox(height: 10),
                    _construirCartaoEnderecos(),
                  ],
                ),
              ),
            ),
          ),
          DraggableScrollableSheet(
            initialChildSize: 0.46,
            minChildSize: 0.2,
            maxChildSize: 0.9,
            builder: (BuildContext context, ScrollController controleRolagem) {
              return Container(
                decoration: BoxDecoration(
                  color: RutaCores.superficie,
                  borderRadius: const BorderRadius.vertical(top: Radius.circular(28)),
                  boxShadow: <BoxShadow>[
                    BoxShadow(
                      color: RutaCores.tinta.withValues(alpha: 0.18),
                      blurRadius: 24,
                      offset: const Offset(0, -6),
                    ),
                  ],
                ),
                child: ListView(
                  controller: controleRolagem,
                  padding: const EdgeInsets.fromLTRB(20, 10, 20, 28),
                  children: <Widget>[
                    const Center(child: _AlcaPainel()),
                    const SizedBox(height: 14),
                    ..._conteudoDoPainel(),
                    const SizedBox(height: 18),
                    Center(
                      child: Text(
                        'Mapa © colaboradores do OpenStreetMap',
                        style: TextStyle(fontSize: 11, color: RutaCores.textoSuave.withValues(alpha: 0.8)),
                      ),
                    ),
                  ],
                ),
              );
            },
          ),
        ],
      ),
    );
  }

  Widget _construirMapa() {
    final ResultadoRota? rota = _rota;
    return FlutterMap(
      mapController: _mapController,
      options: MapOptions(
        initialCenter: LatLng(_origem.lat - 0.008, _origem.lng),
        initialZoom: 14,
        minZoom: 4,
        maxZoom: 18,
        onTap: (TapPosition posicao, LatLng ponto) => _aoTocarNoMapa(ponto),
        onLongPress: (TapPosition posicao, LatLng ponto) => _aoSegurarNoMapa(ponto),
      ),
      children: <Widget>[
        TileLayer(
          urlTemplate: 'https://tile.openstreetmap.org/{z}/{x}/{y}.png',
          userAgentPackageName: 'com.ruta.app',
          maxZoom: 19,
        ),
        if (rota != null)
          PolylineLayer(
            polylines: <Polyline>[
              Polyline(
                points: rota.pontos,
                color: RutaCores.tinta.withValues(alpha: 0.25),
                strokeWidth: 10,
              ),
              Polyline(
                points: rota.pontos,
                color: RutaCores.rota,
                strokeWidth: 5,
              ),
            ],
          ),
        MarkerLayer(markers: _marcadores()),
        RichAttributionWidget(
          attributions: <SourceAttribution>[
            TextSourceAttribution('OpenStreetMap contributors'),
          ],
        ),
      ],
    );
  }

  List<Marker> _marcadores() {
    final List<Marker> marcadores = <Marker>[];
    final List<Motorista> motoristasNoMapa;
    if (_etapa == EtapaCorrida.escolhendo) {
      motoristasNoMapa = _motoristasDisponiveis;
    } else if (_motoristaDaCorrida != null) {
      motoristasNoMapa = <Motorista>[_motoristaDaCorrida!];
    } else {
      motoristasNoMapa = <Motorista>[];
    }
    for (final Motorista motorista in motoristasNoMapa) {
      final bool favorito = _favoritos.contains(motorista.id);
      final bool selecionado = motorista.id == _motoristaSelecionadoId || motorista.id == _motoristaDaCorrida?.id;
      marcadores.add(
        Marker(
          point: LatLng(_origem.lat + motorista.deslocamentoLat, _origem.lng + motorista.deslocamentoLng),
          width: 44,
          height: 44,
          child: GestureDetector(
            onTap: () => _selecionarMotorista(motorista),
            child: _MarcadorCarro(favorito: favorito, selecionado: selecionado),
          ),
        ),
      );
    }
    marcadores.add(
      Marker(
        point: _ponto(_origem),
        width: 30,
        height: 30,
        child: const _MarcadorOrigem(),
      ),
    );
    final Lugar? destino = _destino;
    if (destino != null) {
      marcadores.add(
        Marker(
          point: _ponto(destino),
          width: 44,
          height: 52,
          alignment: Alignment.topCenter,
          child: const _MarcadorDestino(),
        ),
      );
    }
    return marcadores;
  }

  Widget _construirBarraSuperior() {
    return Row(
      children: <Widget>[
        Container(
          padding: const EdgeInsets.fromLTRB(6, 6, 14, 6),
          decoration: BoxDecoration(
            color: RutaCores.superficie,
            borderRadius: BorderRadius.circular(18),
            boxShadow: _sombraLeve,
          ),
          child: Row(
            mainAxisSize: MainAxisSize.min,
            children: <Widget>[
              const RutaLogo(tamanho: 34),
              const SizedBox(width: 10),
              Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                mainAxisSize: MainAxisSize.min,
                children: const <Widget>[
                  Text(
                    'Ruta',
                    style: TextStyle(fontWeight: FontWeight.w800, fontSize: 16, color: RutaCores.tinta, height: 1.1),
                  ),
                  Text(
                    'Sua rota, do seu jeito',
                    style: TextStyle(fontSize: 11, color: RutaCores.textoSuave, height: 1.2),
                  ),
                ],
              ),
            ],
          ),
        ),
        const Spacer(),
        _BotaoRedondo(icone: Icons.event_repeat, dica: 'Corridas recorrentes', aoTocar: _abrirAgendamentos),
        const SizedBox(width: 10),
        _BotaoRedondo(icone: Icons.history, dica: 'Histórico de corridas', aoTocar: _abrirHistorico),
      ],
    );
  }

  Widget _construirCartaoEnderecos() {
    final bool editavel = _etapa == EtapaCorrida.escolhendo;
    return Container(
      decoration: BoxDecoration(
        color: RutaCores.superficie,
        borderRadius: BorderRadius.circular(20),
        boxShadow: _sombraLeve,
      ),
      child: Column(
        children: <Widget>[
          _LinhaEndereco(
            icone: Icons.trip_origin,
            corIcone: RutaCores.tinta,
            rotulo: 'Saindo de',
            valor: _origem.nome,
            aoTocar: editavel ? () => _abrirBusca(paraOrigem: true) : null,
          ),
          const Divider(height: 1, indent: 52, endIndent: 16),
          _LinhaEndereco(
            icone: Icons.flag,
            corIcone: const Color(0xFFE0A100),
            rotulo: 'Indo para',
            valor: _destino?.nome ?? 'Para onde?',
            destacado: _destino == null,
            aoTocar: editavel ? () => _abrirBusca(paraOrigem: false) : null,
          ),
        ],
      ),
    );
  }

  List<Widget> _conteudoDoPainel() {
    switch (_etapa) {
      case EtapaCorrida.escolhendo:
        return _conteudoEscolha();
      case EtapaCorrida.buscandoMotorista:
        return _conteudoBuscando();
      case EtapaCorrida.motoristaACaminho:
        return _conteudoMotoristaACaminho();
    }
  }

  List<Widget> _conteudoEscolha() {
    final TextTheme textos = Theme.of(context).textTheme;
    final List<Motorista> motoristas = _motoristasDisponiveis;
    final List<Lugar> sugestoes =
        LugaresSugeridos.saoPaulo.where((Lugar lugar) => !lugar.mesmoLocal(_origem)).toList();
    final Motorista? selecionado = _motoristaSelecionado;

    return <Widget>[
      Text('Para onde vamos?', style: textos.titleLarge?.copyWith(fontWeight: FontWeight.w800)),
      const SizedBox(height: 4),
      Text(
        'Toque em uma sugestão, busque um endereço ou toque no mapa. Segure no mapa para mudar a origem.',
        style: textos.bodySmall?.copyWith(color: RutaCores.textoSuave),
      ),
      const SizedBox(height: 12),
      SizedBox(
        height: 40,
        child: ListView.separated(
          scrollDirection: Axis.horizontal,
          itemCount: sugestoes.length,
          separatorBuilder: (BuildContext context, int indice) => const SizedBox(width: 8),
          itemBuilder: (BuildContext context, int indice) {
            final Lugar lugar = sugestoes[indice];
            final bool ativo = _destino != null && _destino!.mesmoLocal(lugar);
            return ChoiceChip(
              label: Text(lugar.nomeCurto),
              selected: ativo,
              showCheckmark: false,
              selectedColor: RutaCores.tinta,
              backgroundColor: RutaCores.fundo,
              side: BorderSide(color: ativo ? RutaCores.tinta : RutaCores.borda),
              shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
              labelStyle: TextStyle(
                fontWeight: FontWeight.w700,
                color: ativo ? Colors.white : RutaCores.texto,
              ),
              onSelected: (bool valor) => _definirDestino(lugar),
            );
          },
        ),
      ),
      if (_destino != null) ...<Widget>[
        const SizedBox(height: 14),
        _ResumoRota(rota: _rota, calculando: _calculandoRota),
      ],
      const SizedBox(height: 20),
      Text('Preferências da viagem', style: textos.titleMedium?.copyWith(fontWeight: FontWeight.w800)),
      const SizedBox(height: 2),
      Text(
        'Ficam salvas como padrão neste aparelho.',
        style: textos.bodySmall?.copyWith(color: RutaCores.textoSuave),
      ),
      const SizedBox(height: 10),
      Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: <Widget>[
          Expanded(
            child: _CartaoPreferencia(
              icone: Icons.volume_off,
              titulo: 'Viagem silenciosa',
              descricao: 'Sem conversa, só a rota.',
              ativo: _preferencias.silenciosa,
              aoAlterar: (bool valor) => _alterarPreferencias(_preferencias.copyWith(silenciosa: valor)),
            ),
          ),
          const SizedBox(width: 10),
          Expanded(
            child: _CartaoPreferencia(
              icone: Icons.pets,
              titulo: 'Pet friendly',
              descricao: 'Seu pet vai junto (+${formatarReal(CalculadoraTarifa.adicionalPet)}).',
              ativo: _preferencias.petFriendly,
              aoAlterar: (bool valor) => _alterarPreferencias(_preferencias.copyWith(petFriendly: valor)),
            ),
          ),
        ],
      ),
      const SizedBox(height: 16),
      _CartaoCaronaExpress(
        ativo: _caronaExpress,
        pessoas: _pessoasCarona,
        aoAlternar: (bool valor) => setState(() => _caronaExpress = valor),
        aoEscolherPessoas: (int pessoas) => setState(() => _pessoasCarona = pessoas),
      ),
      const SizedBox(height: 20),
      Row(
        children: <Widget>[
          Expanded(
            child: Text('Motoristas por perto', style: textos.titleMedium?.copyWith(fontWeight: FontWeight.w800)),
          ),
          FilterChip(
            avatar: Icon(Icons.star, size: 18, color: _somenteFavoritos ? RutaCores.tinta : RutaCores.textoSuave),
            label: Text('Só favoritos (${_favoritos.length})'),
            selected: _somenteFavoritos,
            showCheckmark: false,
            selectedColor: RutaCores.sinal,
            backgroundColor: RutaCores.fundo,
            side: BorderSide(color: _somenteFavoritos ? RutaCores.sinal : RutaCores.borda),
            labelStyle: const TextStyle(fontWeight: FontWeight.w700, color: RutaCores.texto),
            shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
            onSelected: (bool valor) {
              setState(() {
                _somenteFavoritos = valor;
                final Motorista? atual = _motoristaSelecionado;
                if (valor && atual != null && !_favoritos.contains(atual.id)) {
                  _motoristaSelecionadoId = null;
                }
              });
            },
          ),
        ],
      ),
      const SizedBox(height: 4),
      Text(
        'Toque na estrela para favoritar. Toque no cartão para pedir direto com essa pessoa.',
        style: textos.bodySmall?.copyWith(color: RutaCores.textoSuave),
      ),
      const SizedBox(height: 10),
      if (motoristas.isEmpty)
        Container(
          padding: const EdgeInsets.all(16),
          decoration: BoxDecoration(
            color: RutaCores.fundo,
            borderRadius: BorderRadius.circular(16),
          ),
          child: Text(
            _somenteFavoritos
                ? 'Você ainda não tem favoritos disponíveis com essas preferências. Desative o filtro e toque na estrela de quem você confia.'
                : 'Nenhum motorista com essas preferências por perto agora.',
            style: textos.bodyMedium?.copyWith(color: RutaCores.textoSuave),
          ),
        )
      else
        SizedBox(
          height: 178,
          child: ListView.separated(
            scrollDirection: Axis.horizontal,
            itemCount: motoristas.length,
            separatorBuilder: (BuildContext context, int indice) => const SizedBox(width: 10),
            itemBuilder: (BuildContext context, int indice) {
              final Motorista motorista = motoristas[indice];
              return _CartaoMotorista(
                motorista: motorista,
                favorito: _favoritos.contains(motorista.id),
                selecionado: motorista.id == _motoristaSelecionadoId,
                aoSelecionar: () => _selecionarMotorista(motorista),
                aoFavoritar: () => _alternarFavorito(motorista),
              );
            },
          ),
        ),
      const SizedBox(height: 20),
      _ResumoValor(
        temDestino: _destino != null,
        calculando: _calculandoRota,
        valorBase: _valorBase,
        valorFinal: _valorFinal,
        percentualDesconto: _percentualDesconto,
        possuiRota: _rota != null,
      ),
      const SizedBox(height: 14),
      SizedBox(
        width: double.infinity,
        child: FilledButton.icon(
          style: FilledButton.styleFrom(
            backgroundColor: RutaCores.sinal,
            foregroundColor: RutaCores.tinta,
            disabledBackgroundColor: RutaCores.borda,
          ),
          onPressed: (_rota == null || _calculandoRota) ? null : _pedirCorrida,
          icon: const Icon(Icons.directions_car),
          label: Text(selecionado == null ? 'Pedir corrida' : 'Pedir com ${selecionado.primeiroNome}'),
        ),
      ),
      const SizedBox(height: 10),
      SizedBox(
        width: double.infinity,
        child: Builder(
          builder: (BuildContext contextoBotao) {
            return OutlinedButton.icon(
              onPressed: _destino == null ? null : () => _compartilhar(contextoBotao),
              icon: const Icon(Icons.share),
              label: Text(_caronaExpress ? 'Convidar para Carona Express' : 'Compartilhar rota'),
            );
          },
        ),
      ),
    ];
  }

  List<Widget> _conteudoBuscando() {
    final Motorista? motorista = _motoristaDaCorrida;
    return <Widget>[
      const SizedBox(height: 12),
      const Center(
        child: SizedBox(
          width: 46,
          height: 46,
          child: CircularProgressIndicator(strokeWidth: 4, color: RutaCores.rota),
        ),
      ),
      const SizedBox(height: 18),
      Text(
        motorista == null ? 'Procurando motorista...' : 'Chamando ${motorista.primeiroNome}...',
        textAlign: TextAlign.center,
        style: Theme.of(context).textTheme.titleLarge?.copyWith(fontWeight: FontWeight.w800),
      ),
      const SizedBox(height: 6),
      Text(
        'Suas preferências já foram enviadas para quem vai te buscar.',
        textAlign: TextAlign.center,
        style: Theme.of(context).textTheme.bodyMedium?.copyWith(color: RutaCores.textoSuave),
      ),
      const SizedBox(height: 22),
      SizedBox(
        width: double.infinity,
        child: OutlinedButton(
          onPressed: () => _finalizarCorrida(concluida: false),
          child: const Text('Cancelar pedido'),
        ),
      ),
    ];
  }

  List<Widget> _conteudoMotoristaACaminho() {
    final Motorista? motorista = _motoristaDaCorrida;
    final TextTheme textos = Theme.of(context).textTheme;
    if (motorista == null) {
      return <Widget>[];
    }
    return <Widget>[
      Container(
        padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 10),
        decoration: BoxDecoration(color: RutaCores.verdeClaro, borderRadius: BorderRadius.circular(14)),
        child: Row(
          children: <Widget>[
            const Icon(Icons.check_circle, color: RutaCores.verde),
            const SizedBox(width: 10),
            Expanded(
              child: Text(
                '${motorista.primeiroNome} aceitou e chega em ${motorista.minutosAteVoce} min',
                style: const TextStyle(fontWeight: FontWeight.w700, color: RutaCores.texto),
              ),
            ),
          ],
        ),
      ),
      const SizedBox(height: 16),
      Row(
        children: <Widget>[
          _Avatar(iniciais: motorista.iniciais, raio: 28),
          const SizedBox(width: 14),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: <Widget>[
                Row(
                  children: <Widget>[
                    Flexible(
                      child: Text(
                        motorista.nome,
                        overflow: TextOverflow.ellipsis,
                        style: textos.titleMedium?.copyWith(fontWeight: FontWeight.w800),
                      ),
                    ),
                    if (_favoritos.contains(motorista.id)) ...<Widget>[
                      const SizedBox(width: 6),
                      const Icon(Icons.star, size: 18, color: RutaCores.sinal),
                    ],
                  ],
                ),
                Text(motorista.carro, style: textos.bodyMedium?.copyWith(color: RutaCores.textoSuave)),
                const SizedBox(height: 2),
                Row(
                  children: <Widget>[
                    const Icon(Icons.star, size: 15, color: RutaCores.sinal),
                    const SizedBox(width: 3),
                    Text(
                      '${motorista.notaFormatada} • ${motorista.totalCorridas} corridas',
                      style: textos.bodySmall?.copyWith(color: RutaCores.textoSuave),
                    ),
                  ],
                ),
              ],
            ),
          ),
          Container(
            padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 8),
            decoration: BoxDecoration(
              color: RutaCores.fundo,
              borderRadius: BorderRadius.circular(10),
              border: Border.all(color: RutaCores.tinta, width: 1.5),
            ),
            child: Text(
              motorista.placa,
              style: const TextStyle(fontWeight: FontWeight.w800, letterSpacing: 1, color: RutaCores.tinta),
            ),
          ),
        ],
      ),
      const SizedBox(height: 16),
      Wrap(
        spacing: 8,
        runSpacing: 8,
        children: <Widget>[
          if (_preferencias.silenciosa) const _Etiqueta(icone: Icons.volume_off, texto: 'Viagem silenciosa'),
          if (_preferencias.petFriendly) const _Etiqueta(icone: Icons.pets, texto: 'Pet friendly'),
          if (_caronaExpress)
            _Etiqueta(icone: Icons.people_alt, texto: 'Carona Express −$_percentualDesconto%'),
          if (!_preferencias.silenciosa && !_preferencias.petFriendly && !_caronaExpress)
            const _Etiqueta(icone: Icons.alt_route, texto: 'Corrida padrão'),
        ],
      ),
      const SizedBox(height: 16),
      _ResumoValor(
        temDestino: true,
        calculando: false,
        valorBase: _valorBase,
        valorFinal: _valorFinal,
        percentualDesconto: _percentualDesconto,
        possuiRota: _rota != null,
      ),
      const SizedBox(height: 14),
      SizedBox(
        width: double.infinity,
        child: Builder(
          builder: (BuildContext contextoBotao) {
            return FilledButton.icon(
              onPressed: () => _compartilhar(contextoBotao),
              icon: const Icon(Icons.share),
              label: Text(_caronaExpress ? 'Convidar para Carona Express' : 'Compartilhar rota'),
            );
          },
        ),
      ),
      const SizedBox(height: 10),
      Row(
        children: <Widget>[
          Expanded(
            child: OutlinedButton(
              onPressed: () => _finalizarCorrida(concluida: false),
              style: OutlinedButton.styleFrom(foregroundColor: RutaCores.perigo),
              child: const Text('Cancelar'),
            ),
          ),
          const SizedBox(width: 10),
          Expanded(
            child: FilledButton(
              style: FilledButton.styleFrom(backgroundColor: RutaCores.verde),
              onPressed: () => _finalizarCorrida(concluida: true),
              child: const Text('Concluir corrida'),
            ),
          ),
        ],
      ),
    ];
  }
}

// ---------------------------------------------------------------------------
// Componentes visuais do Modo Passageiro
// ---------------------------------------------------------------------------

final List<BoxShadow> _sombraLeve = <BoxShadow>[
  BoxShadow(
    color: RutaCores.tinta.withValues(alpha: 0.12),
    blurRadius: 18,
    offset: const Offset(0, 6),
  ),
];

class _AlcaPainel extends StatelessWidget {
  const _AlcaPainel();

  @override
  Widget build(BuildContext context) {
    return Container(
      width: 44,
      height: 5,
      decoration: BoxDecoration(color: RutaCores.borda, borderRadius: BorderRadius.circular(3)),
    );
  }
}

class _BotaoRedondo extends StatelessWidget {
  const _BotaoRedondo({required this.icone, required this.dica, required this.aoTocar});

  final IconData icone;
  final String dica;
  final VoidCallback aoTocar;

  @override
  Widget build(BuildContext context) {
    return Tooltip(
      message: dica,
      child: Material(
        color: RutaCores.superficie,
        shape: const CircleBorder(),
        elevation: 0,
        child: InkWell(
          customBorder: const CircleBorder(),
          onTap: aoTocar,
          child: Container(
            width: 48,
            height: 48,
            decoration: BoxDecoration(shape: BoxShape.circle, boxShadow: _sombraLeve),
            child: Icon(icone, color: RutaCores.tinta),
          ),
        ),
      ),
    );
  }
}

class _LinhaEndereco extends StatelessWidget {
  const _LinhaEndereco({
    required this.icone,
    required this.corIcone,
    required this.rotulo,
    required this.valor,
    required this.aoTocar,
    this.destacado = false,
  });

  final IconData icone;
  final Color corIcone;
  final String rotulo;
  final String valor;
  final VoidCallback? aoTocar;
  final bool destacado;

  @override
  Widget build(BuildContext context) {
    return Material(
      color: Colors.transparent,
      child: InkWell(
        borderRadius: BorderRadius.circular(20),
        onTap: aoTocar,
        child: Padding(
          padding: const EdgeInsets.fromLTRB(16, 12, 12, 12),
          child: Row(
            children: <Widget>[
              Icon(icone, color: corIcone, size: 22),
              const SizedBox(width: 14),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: <Widget>[
                    Text(rotulo, style: const TextStyle(fontSize: 11, color: RutaCores.textoSuave)),
                    const SizedBox(height: 2),
                    Text(
                      valor,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: TextStyle(
                        fontSize: 15,
                        fontWeight: FontWeight.w700,
                        color: destacado ? RutaCores.textoSuave : RutaCores.texto,
                      ),
                    ),
                  ],
                ),
              ),
              if (aoTocar != null) const Icon(Icons.search, color: RutaCores.textoSuave, size: 20),
            ],
          ),
        ),
      ),
    );
  }
}

class _ResumoRota extends StatelessWidget {
  const _ResumoRota({required this.rota, required this.calculando});

  final ResultadoRota? rota;
  final bool calculando;

  @override
  Widget build(BuildContext context) {
    final ResultadoRota? resultado = rota;
    return Container(
      padding: const EdgeInsets.all(14),
      decoration: BoxDecoration(color: RutaCores.rotaClara, borderRadius: BorderRadius.circular(16)),
      child: calculando || resultado == null
          ? const Row(
              children: <Widget>[
                SizedBox(width: 18, height: 18, child: CircularProgressIndicator(strokeWidth: 2.5)),
                SizedBox(width: 12),
                Text('Traçando a melhor rota pelas ruas...', style: TextStyle(fontWeight: FontWeight.w600)),
              ],
            )
          : Row(
              children: <Widget>[
                const Icon(Icons.straighten, color: RutaCores.rota, size: 20),
                const SizedBox(width: 6),
                Text(
                  formatarDistancia(resultado.distanciaKm),
                  style: const TextStyle(fontWeight: FontWeight.w800, color: RutaCores.tinta),
                ),
                const SizedBox(width: 18),
                const Icon(Icons.timer_outlined, color: RutaCores.rota, size: 20),
                const SizedBox(width: 6),
                Text(
                  formatarDuracao(resultado.duracaoMin),
                  style: const TextStyle(fontWeight: FontWeight.w800, color: RutaCores.tinta),
                ),
                const Spacer(),
                Text(
                  resultado.estimada ? 'Estimativa' : 'Rota real',
                  style: const TextStyle(fontSize: 12, color: RutaCores.textoSuave, fontWeight: FontWeight.w600),
                ),
              ],
            ),
    );
  }
}

class _CartaoPreferencia extends StatelessWidget {
  const _CartaoPreferencia({
    required this.icone,
    required this.titulo,
    required this.descricao,
    required this.ativo,
    required this.aoAlterar,
  });

  final IconData icone;
  final String titulo;
  final String descricao;
  final bool ativo;
  final ValueChanged<bool> aoAlterar;

  @override
  Widget build(BuildContext context) {
    return GestureDetector(
      onTap: () => aoAlterar(!ativo),
      child: AnimatedContainer(
        duration: const Duration(milliseconds: 180),
        padding: const EdgeInsets.fromLTRB(14, 8, 8, 14),
        decoration: BoxDecoration(
          color: ativo ? RutaCores.tinta : RutaCores.superficie,
          borderRadius: BorderRadius.circular(18),
          border: Border.all(color: ativo ? RutaCores.tinta : RutaCores.borda, width: 1.4),
        ),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: <Widget>[
            Row(
              children: <Widget>[
                Icon(icone, color: ativo ? RutaCores.sinal : RutaCores.tinta),
                const Spacer(),
                Switch(
                  value: ativo,
                  onChanged: aoAlterar,
                  activeTrackColor: RutaCores.sinal,
                  materialTapTargetSize: MaterialTapTargetSize.shrinkWrap,
                ),
              ],
            ),
            const SizedBox(height: 4),
            Text(
              titulo,
              style: TextStyle(
                fontWeight: FontWeight.w800,
                fontSize: 14,
                color: ativo ? Colors.white : RutaCores.texto,
              ),
            ),
            const SizedBox(height: 2),
            Text(
              descricao,
              maxLines: 2,
              overflow: TextOverflow.ellipsis,
              style: TextStyle(
                fontSize: 12,
                color: ativo ? Colors.white.withValues(alpha: 0.75) : RutaCores.textoSuave,
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class _CartaoCaronaExpress extends StatelessWidget {
  const _CartaoCaronaExpress({
    required this.ativo,
    required this.pessoas,
    required this.aoAlternar,
    required this.aoEscolherPessoas,
  });

  final bool ativo;
  final int pessoas;
  final ValueChanged<bool> aoAlternar;
  final ValueChanged<int> aoEscolherPessoas;

  @override
  Widget build(BuildContext context) {
    return AnimatedContainer(
      duration: const Duration(milliseconds: 200),
      padding: const EdgeInsets.fromLTRB(16, 12, 10, 16),
      decoration: BoxDecoration(
        color: ativo ? RutaCores.sinalClaro : RutaCores.superficie,
        borderRadius: BorderRadius.circular(20),
        border: Border.all(color: ativo ? RutaCores.sinal : RutaCores.borda, width: 1.6),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: <Widget>[
          Row(
            children: <Widget>[
              Container(
                width: 38,
                height: 38,
                decoration: BoxDecoration(color: RutaCores.sinal, borderRadius: BorderRadius.circular(12)),
                child: const Icon(Icons.people_alt, color: RutaCores.tinta, size: 22),
              ),
              const SizedBox(width: 12),
              const Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: <Widget>[
                    Text(
                      'Carona Express',
                      style: TextStyle(fontWeight: FontWeight.w800, fontSize: 16, color: RutaCores.texto),
                    ),
                    Text(
                      'Até 60% mais barato',
                      style: TextStyle(fontSize: 12, fontWeight: FontWeight.w700, color: Color(0xFFB07A00)),
                    ),
                  ],
                ),
              ),
              Switch(value: ativo, onChanged: aoAlternar, activeTrackColor: RutaCores.tinta),
            ],
          ),
          const SizedBox(height: 8),
          const Text(
            'Divida o trajeto com quem vai para o mesmo lado. Quanto mais gente dividindo, maior o desconto.',
            style: TextStyle(fontSize: 13, color: RutaCores.textoSuave, height: 1.35),
          ),
          if (ativo) ...<Widget>[
            const SizedBox(height: 12),
            Row(
              children: <Widget>[
                for (final int opcao in <int>[1, 2, 3]) ...<Widget>[
                  Expanded(
                    child: _OpcaoCarona(
                      pessoas: opcao,
                      percentual: CalculadoraTarifa.percentualCarona(opcao),
                      selecionada: pessoas == opcao,
                      aoTocar: () => aoEscolherPessoas(opcao),
                    ),
                  ),
                  if (opcao != 3) const SizedBox(width: 8),
                ],
              ],
            ),
          ],
        ],
      ),
    );
  }
}

class _OpcaoCarona extends StatelessWidget {
  const _OpcaoCarona({
    required this.pessoas,
    required this.percentual,
    required this.selecionada,
    required this.aoTocar,
  });

  final int pessoas;
  final int percentual;
  final bool selecionada;
  final VoidCallback aoTocar;

  @override
  Widget build(BuildContext context) {
    return GestureDetector(
      onTap: aoTocar,
      child: AnimatedContainer(
        duration: const Duration(milliseconds: 160),
        padding: const EdgeInsets.symmetric(vertical: 10),
        decoration: BoxDecoration(
          color: selecionada ? RutaCores.tinta : RutaCores.superficie,
          borderRadius: BorderRadius.circular(14),
          border: Border.all(color: selecionada ? RutaCores.tinta : RutaCores.borda),
        ),
        child: Column(
          children: <Widget>[
            Text(
              '−$percentual%',
              style: TextStyle(
                fontWeight: FontWeight.w800,
                fontSize: 18,
                color: selecionada ? RutaCores.sinal : RutaCores.tinta,
              ),
            ),
            Text(
              '+$pessoas ${pessoas == 1 ? 'pessoa' : 'pessoas'}',
              style: TextStyle(
                fontSize: 12,
                fontWeight: FontWeight.w600,
                color: selecionada ? Colors.white : RutaCores.textoSuave,
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class _Avatar extends StatelessWidget {
  const _Avatar({required this.iniciais, this.raio = 20});

  final String iniciais;
  final double raio;

  @override
  Widget build(BuildContext context) {
    return CircleAvatar(
      radius: raio,
      backgroundColor: RutaCores.tinta,
      child: Text(
        iniciais,
        style: TextStyle(color: Colors.white, fontWeight: FontWeight.w800, fontSize: raio * 0.7),
      ),
    );
  }
}

class _CartaoMotorista extends StatelessWidget {
  const _CartaoMotorista({
    required this.motorista,
    required this.favorito,
    required this.selecionado,
    required this.aoSelecionar,
    required this.aoFavoritar,
  });

  final Motorista motorista;
  final bool favorito;
  final bool selecionado;
  final VoidCallback aoSelecionar;
  final VoidCallback aoFavoritar;

  @override
  Widget build(BuildContext context) {
    return GestureDetector(
      onTap: aoSelecionar,
      child: AnimatedContainer(
        duration: const Duration(milliseconds: 180),
        width: 170,
        padding: const EdgeInsets.fromLTRB(12, 10, 6, 12),
        decoration: BoxDecoration(
          color: selecionado ? RutaCores.rotaClara : RutaCores.superficie,
          borderRadius: BorderRadius.circular(18),
          border: Border.all(
            color: selecionado ? RutaCores.rota : RutaCores.borda,
            width: selecionado ? 2 : 1.2,
          ),
        ),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: <Widget>[
            Row(
              children: <Widget>[
                _Avatar(iniciais: motorista.iniciais, raio: 19),
                const Spacer(),
                IconButton(
                  onPressed: aoFavoritar,
                  tooltip: favorito ? 'Remover dos favoritos' : 'Adicionar aos favoritos',
                  visualDensity: VisualDensity.compact,
                  icon: Icon(
                    favorito ? Icons.star : Icons.star_border,
                    color: favorito ? RutaCores.sinal : RutaCores.textoSuave,
                    size: 28,
                  ),
                ),
              ],
            ),
            const SizedBox(height: 6),
            Text(
              motorista.nome,
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: const TextStyle(fontWeight: FontWeight.w800, fontSize: 14, color: RutaCores.texto),
            ),
            Text(
              motorista.carro,
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: const TextStyle(fontSize: 12, color: RutaCores.textoSuave),
            ),
            const SizedBox(height: 8),
            Row(
              children: <Widget>[
                const Icon(Icons.star, size: 14, color: RutaCores.sinal),
                const SizedBox(width: 3),
                Text(
                  motorista.notaFormatada,
                  style: const TextStyle(fontSize: 12, fontWeight: FontWeight.w700, color: RutaCores.texto),
                ),
                const SizedBox(width: 10),
                const Icon(Icons.access_time, size: 14, color: RutaCores.textoSuave),
                const SizedBox(width: 3),
                Text(
                  '${motorista.minutosAteVoce} min',
                  style: const TextStyle(fontSize: 12, fontWeight: FontWeight.w700, color: RutaCores.texto),
                ),
              ],
            ),
            const SizedBox(height: 6),
            Row(
              children: <Widget>[
                Icon(
                  Icons.pets,
                  size: 14,
                  color: motorista.aceitaPet ? RutaCores.verde : RutaCores.textoSuave.withValues(alpha: 0.5),
                ),
                const SizedBox(width: 4),
                Text(
                  motorista.aceitaPet ? 'Aceita pets' : 'Sem pets',
                  style: TextStyle(
                    fontSize: 12,
                    color: motorista.aceitaPet ? RutaCores.verde : RutaCores.textoSuave,
                    fontWeight: FontWeight.w600,
                  ),
                ),
              ],
            ),
          ],
        ),
      ),
    );
  }
}

class _ResumoValor extends StatelessWidget {
  const _ResumoValor({
    required this.temDestino,
    required this.calculando,
    required this.valorBase,
    required this.valorFinal,
    required this.percentualDesconto,
    required this.possuiRota,
  });

  final bool temDestino;
  final bool calculando;
  final double valorBase;
  final double valorFinal;
  final int percentualDesconto;
  final bool possuiRota;

  @override
  Widget build(BuildContext context) {
    if (!temDestino) {
      return Container(
        padding: const EdgeInsets.all(16),
        decoration: BoxDecoration(color: RutaCores.fundo, borderRadius: BorderRadius.circular(18)),
        child: const Row(
          children: <Widget>[
            Icon(Icons.payments_outlined, color: RutaCores.textoSuave),
            SizedBox(width: 10),
            Expanded(
              child: Text(
                'Escolha um destino para ver o preço fechado da corrida.',
                style: TextStyle(color: RutaCores.textoSuave),
              ),
            ),
          ],
        ),
      );
    }
    return Container(
      padding: const EdgeInsets.all(16),
      decoration: BoxDecoration(color: RutaCores.fundo, borderRadius: BorderRadius.circular(18)),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.end,
        children: <Widget>[
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: <Widget>[
                const Text(
                  'Preço fechado',
                  style: TextStyle(fontSize: 12, color: RutaCores.textoSuave, fontWeight: FontWeight.w600),
                ),
                const SizedBox(height: 2),
                if (calculando || !possuiRota)
                  const Text(
                    'Calculando...',
                    style: TextStyle(fontSize: 22, fontWeight: FontWeight.w800, color: RutaCores.textoSuave),
                  )
                else
                  Text(
                    formatarReal(valorFinal),
                    style: const TextStyle(fontSize: 28, fontWeight: FontWeight.w800, color: RutaCores.tinta),
                  ),
                if (percentualDesconto > 0 && possuiRota && !calculando)
                  Text(
                    formatarReal(valorBase),
                    style: const TextStyle(
                      fontSize: 14,
                      color: RutaCores.textoSuave,
                      decoration: TextDecoration.lineThrough,
                    ),
                  ),
              ],
            ),
          ),
          if (percentualDesconto > 0 && possuiRota && !calculando)
            Container(
              padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
              decoration: BoxDecoration(color: RutaCores.sinal, borderRadius: BorderRadius.circular(12)),
              child: Text(
                'Carona Express −$percentualDesconto%',
                style: const TextStyle(fontWeight: FontWeight.w800, color: RutaCores.tinta, fontSize: 12),
              ),
            ),
        ],
      ),
    );
  }
}

class _Etiqueta extends StatelessWidget {
  const _Etiqueta({required this.icone, required this.texto});

  final IconData icone;
  final String texto;

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
      decoration: BoxDecoration(
        color: RutaCores.rotaClara,
        borderRadius: BorderRadius.circular(10),
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: <Widget>[
          Icon(icone, size: 16, color: RutaCores.rota),
          const SizedBox(width: 6),
          Text(texto, style: const TextStyle(fontSize: 12, fontWeight: FontWeight.w700, color: RutaCores.tinta)),
        ],
      ),
    );
  }
}

class _MarcadorCarro extends StatelessWidget {
  const _MarcadorCarro({required this.favorito, required this.selecionado});

  final bool favorito;
  final bool selecionado;

  @override
  Widget build(BuildContext context) {
    return Stack(
      clipBehavior: Clip.none,
      children: <Widget>[
        Container(
          width: 44,
          height: 44,
          decoration: BoxDecoration(
            color: selecionado ? RutaCores.rota : RutaCores.superficie,
            shape: BoxShape.circle,
            border: Border.all(color: favorito ? RutaCores.sinal : RutaCores.tinta, width: favorito ? 3 : 2),
            boxShadow: _sombraLeve,
          ),
          child: Icon(Icons.directions_car, size: 22, color: selecionado ? Colors.white : RutaCores.tinta),
        ),
        if (favorito)
          Positioned(
            right: -2,
            top: -2,
            child: Container(
              padding: const EdgeInsets.all(2),
              decoration: const BoxDecoration(color: RutaCores.sinal, shape: BoxShape.circle),
              child: const Icon(Icons.star, size: 12, color: RutaCores.tinta),
            ),
          ),
      ],
    );
  }
}

class _MarcadorOrigem extends StatelessWidget {
  const _MarcadorOrigem();

  @override
  Widget build(BuildContext context) {
    return Container(
      decoration: BoxDecoration(
        color: RutaCores.tinta,
        shape: BoxShape.circle,
        border: Border.all(color: Colors.white, width: 4),
        boxShadow: _sombraLeve,
      ),
    );
  }
}

class _MarcadorDestino extends StatelessWidget {
  const _MarcadorDestino();

  @override
  Widget build(BuildContext context) {
    return Column(
      mainAxisSize: MainAxisSize.min,
      children: <Widget>[
        Container(
          width: 38,
          height: 38,
          decoration: BoxDecoration(
            color: RutaCores.sinal,
            shape: BoxShape.circle,
            border: Border.all(color: RutaCores.tinta, width: 3),
            boxShadow: _sombraLeve,
          ),
          child: const Icon(Icons.flag, size: 20, color: RutaCores.tinta),
        ),
        Container(width: 4, height: 12, color: RutaCores.tinta),
      ],
    );
  }
}

class _EstadoVazio extends StatelessWidget {
  const _EstadoVazio({required this.icone, required this.titulo, required this.descricao});

  final IconData icone;
  final String titulo;
  final String descricao;

  @override
  Widget build(BuildContext context) {
    return Center(
      child: Padding(
        padding: const EdgeInsets.all(32),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: <Widget>[
            Icon(icone, size: 48, color: RutaCores.textoSuave),
            const SizedBox(height: 12),
            Text(titulo, style: const TextStyle(fontWeight: FontWeight.w800, fontSize: 16)),
            const SizedBox(height: 6),
            Text(descricao, textAlign: TextAlign.center, style: const TextStyle(color: RutaCores.textoSuave)),
          ],
        ),
      ),
    );
  }
}

class _ItemHistorico extends StatelessWidget {
  const _ItemHistorico({required this.corrida});

  final Corrida corrida;

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.all(14),
      decoration: BoxDecoration(
        color: RutaCores.fundo,
        borderRadius: BorderRadius.circular(16),
      ),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: <Widget>[
          Icon(
            corrida.concluida ? Icons.check_circle : Icons.cancel,
            color: corrida.concluida ? RutaCores.verde : RutaCores.perigo,
          ),
          const SizedBox(width: 12),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: <Widget>[
                Text(
                  corrida.destino.nomeCurto,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: const TextStyle(fontWeight: FontWeight.w800, fontSize: 15),
                ),
                Text(
                  'De ${corrida.origem.nomeCurto}',
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: const TextStyle(fontSize: 12, color: RutaCores.textoSuave),
                ),
                const SizedBox(height: 4),
                Text(
                  '${formatarDataHora(corrida.dataHora)} • ${corrida.motoristaNome}',
                  style: const TextStyle(fontSize: 12, color: RutaCores.textoSuave),
                ),
                if (corrida.caronaExpress || corrida.silenciosa || corrida.petFriendly)
                  Padding(
                    padding: const EdgeInsets.only(top: 6),
                    child: Wrap(
                      spacing: 6,
                      runSpacing: 6,
                      children: <Widget>[
                        if (corrida.caronaExpress)
                          _Etiqueta(icone: Icons.people_alt, texto: 'Carona −${corrida.percentualDesconto}%'),
                        if (corrida.silenciosa) const _Etiqueta(icone: Icons.volume_off, texto: 'Silenciosa'),
                        if (corrida.petFriendly) const _Etiqueta(icone: Icons.pets, texto: 'Pet'),
                      ],
                    ),
                  ),
              ],
            ),
          ),
          const SizedBox(width: 8),
          Column(
            crossAxisAlignment: CrossAxisAlignment.end,
            children: <Widget>[
              Text(
                formatarReal(corrida.valorFinal),
                style: const TextStyle(fontWeight: FontWeight.w800, color: RutaCores.tinta),
              ),
              Text(
                corrida.concluida ? 'Concluída' : 'Cancelada',
                style: TextStyle(
                  fontSize: 12,
                  color: corrida.concluida ? RutaCores.verde : RutaCores.perigo,
                  fontWeight: FontWeight.w600,
                ),
              ),
            ],
          ),
        ],
      ),
    );
  }
}

/// Busca de endereço com Nominatim + sugestões rápidas.
class _BuscaEnderecoSheet extends StatefulWidget {
  const _BuscaEnderecoSheet({required this.titulo});

  final String titulo;

  @override
  State<_BuscaEnderecoSheet> createState() => _BuscaEnderecoSheetState();
}

class _BuscaEnderecoSheetState extends State<_BuscaEnderecoSheet> {
  final TextEditingController _controle = TextEditingController();
  Timer? _atraso;
  List<Lugar> _resultados = <Lugar>[];
  bool _buscando = false;
  bool _buscou = false;
  String _ultimaBusca = '';

  @override
  void dispose() {
    _atraso?.cancel();
    _controle.dispose();
    super.dispose();
  }

  void _aoDigitar(String texto) {
    _atraso?.cancel();
    _atraso = Timer(const Duration(milliseconds: 700), () => _buscar(texto));
  }

  Future<void> _buscar(String texto) async {
    final String termo = texto.trim();
    if (termo.length < 3) {
      setState(() {
        _resultados = <Lugar>[];
        _buscando = false;
        _buscou = false;
      });
      return;
    }
    setState(() {
      _buscando = true;
      _ultimaBusca = termo;
    });
    final List<Lugar> encontrados = await RotaService.buscarEnderecos(termo);
    if (!mounted || termo != _ultimaBusca) {
      return;
    }
    setState(() {
      _resultados = encontrados;
      _buscando = false;
      _buscou = true;
    });
  }

  @override
  Widget build(BuildContext context) {
    final MediaQueryData midia = MediaQuery.of(context);
    final bool mostrandoResultados = _controle.text.trim().length >= 3;
    return Padding(
      padding: EdgeInsets.only(bottom: midia.viewInsets.bottom),
      child: SizedBox(
        height: midia.size.height * 0.78,
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: <Widget>[
            const SizedBox(height: 10),
            const Center(child: _AlcaPainel()),
            Padding(
              padding: const EdgeInsets.fromLTRB(20, 16, 20, 10),
              child: Text(
                widget.titulo,
                style: Theme.of(context).textTheme.titleLarge?.copyWith(fontWeight: FontWeight.w800),
              ),
            ),
            Padding(
              padding: const EdgeInsets.symmetric(horizontal: 20),
              child: TextField(
                controller: _controle,
                autofocus: true,
                textInputAction: TextInputAction.search,
                onChanged: _aoDigitar,
                onSubmitted: _buscar,
                decoration: InputDecoration(
                  hintText: 'Digite rua, número, bairro ou lugar',
                  prefixIcon: const Icon(Icons.search),
                  filled: true,
                  fillColor: RutaCores.fundo,
                  border: OutlineInputBorder(
                    borderRadius: BorderRadius.circular(16),
                    borderSide: BorderSide.none,
                  ),
                ),
              ),
            ),
            if (_buscando)
              const Padding(
                padding: EdgeInsets.fromLTRB(20, 10, 20, 0),
                child: LinearProgressIndicator(),
              ),
            Expanded(
              child: ListView(
                padding: const EdgeInsets.fromLTRB(12, 12, 12, 24),
                children: <Widget>[
                  if (mostrandoResultados) ...<Widget>[
                    if (_buscou && _resultados.isEmpty && !_buscando)
                      const Padding(
                        padding: EdgeInsets.all(12),
                        child: Text(
                          'Nenhum endereço encontrado. Confira a grafia ou escolha uma sugestão abaixo.',
                          style: TextStyle(color: RutaCores.textoSuave),
                        ),
                      ),
                    for (final Lugar lugar in _resultados)
                      ListTile(
                        leading: const Icon(Icons.place, color: RutaCores.rota),
                        title: Text(lugar.nomeCurto, style: const TextStyle(fontWeight: FontWeight.w700)),
                        subtitle: Text(lugar.nome, maxLines: 1, overflow: TextOverflow.ellipsis),
                        onTap: () => Navigator.of(context).pop(lugar),
                      ),
                    const Divider(),
                  ],
                  const Padding(
                    padding: EdgeInsets.fromLTRB(12, 8, 12, 4),
                    child: Text(
                      'Sugestões em São Paulo',
                      style: TextStyle(fontWeight: FontWeight.w800, color: RutaCores.textoSuave),
                    ),
                  ),
                  for (final Lugar lugar in LugaresSugeridos.saoPaulo)
                    ListTile(
                      leading: const Icon(Icons.place, color: RutaCores.tinta),
                      title: Text(lugar.nomeCurto, style: const TextStyle(fontWeight: FontWeight.w700)),
                      subtitle: Text(lugar.nome, maxLines: 1, overflow: TextOverflow.ellipsis),
                      onTap: () => Navigator.of(context).pop(lugar),
                    ),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }
}
