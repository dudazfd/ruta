import 'dart:async';
import 'dart:math' as math;

import 'package:flutter/material.dart';
import 'package:flutter_map/flutter_map.dart';
import 'package:latlong2/latlong.dart';

import '../models/ruta_models.dart';
import '../services/rota_service.dart';
import '../services/storage_service.dart';
import '../theme/ruta_theme.dart';

/// Painel do Modo Motorista: taxa fixa transparente, 0% de comissão por corrida
/// e solicitações simuladas para aceitar e concluir.
class MotoristaHomeScreen extends StatefulWidget {
  const MotoristaHomeScreen({super.key});

  @override
  State<MotoristaHomeScreen> createState() => _MotoristaHomeScreenState();
}

class _MotoristaHomeScreenState extends State<MotoristaHomeScreen> {
  static const int _segundosParaAceitar = 15;

  /// Comissão média cobrada por apps tradicionais, usada só para comparação.
  static const double _comissaoReferencia = 0.25;

  static const List<String> _nomesPassageiros = <String>[
    'Ana Beatriz',
    'Lucas Ferreira',
    'Mariana Costa',
    'Gabriel Souza',
    'Beatriz Nunes',
    'Thiago Ramos',
    'Larissa Melo',
    'Rafael Teixeira',
  ];

  final StorageService _storage = StorageService.instancia;
  final math.Random _aleatorio = math.Random();

  bool _online = false;
  bool _carregando = true;
  PlanoMotorista _plano = PlanoMotorista.diario;
  List<CorridaMotorista> _corridas = <CorridaMotorista>[];

  CorridaMotorista? _solicitacaoPendente;
  CorridaMotorista? _corridaEmAndamento;
  int _segundosRestantes = _segundosParaAceitar;

  Timer? _timerSolicitacoes;
  Timer? _timerContagem;

  @override
  void initState() {
    super.initState();
    _carregar();
  }

  @override
  void dispose() {
    _timerSolicitacoes?.cancel();
    _timerContagem?.cancel();
    super.dispose();
  }

  Future<void> _carregar() async {
    final PlanoMotorista plano = await _storage.carregarPlanoMotorista();
    final List<CorridaMotorista> corridas = await _storage.carregarCorridasMotorista();
    if (!mounted) {
      return;
    }
    setState(() {
      _plano = plano;
      _corridas = corridas;
      _carregando = false;
    });
  }

  // -------------------------------------------------------------------------
  // Ganhos
  // -------------------------------------------------------------------------

  List<CorridaMotorista> get _corridasDeHoje {
    final DateTime agora = DateTime.now();
    return _corridas.where((CorridaMotorista corrida) => DateUtils.isSameDay(corrida.dataHora, agora)).toList();
  }

  double get _brutoHoje =>
      _corridasDeHoje.fold<double>(0, (double soma, CorridaMotorista corrida) => soma + corrida.valor);

  double get _liquidoHoje => _brutoHoje - _plano.custoPorDia;

  double get _comissaoEvitadaHoje => _brutoHoje * _comissaoReferencia;

  double get _brutoTotal => _corridas.fold<double>(0, (double soma, CorridaMotorista corrida) => soma + corrida.valor);

  // -------------------------------------------------------------------------
  // Online / plano
  // -------------------------------------------------------------------------

  void _alternarOnline(bool online) {
    setState(() => _online = online);
    _timerSolicitacoes?.cancel();
    if (online) {
      _timerSolicitacoes = Timer.periodic(const Duration(seconds: 8), (Timer timer) {
        if (_solicitacaoPendente == null && _corridaEmAndamento == null) {
          _gerarSolicitacao();
        }
      });
      Future<void>.delayed(const Duration(seconds: 2), () {
        if (mounted && _online && _solicitacaoPendente == null && _corridaEmAndamento == null) {
          _gerarSolicitacao();
        }
      });
    } else {
      _timerContagem?.cancel();
      setState(() => _solicitacaoPendente = null);
    }
  }

  Future<void> _alterarPlano(PlanoMotorista plano) async {
    setState(() => _plano = plano);
    await _storage.salvarPlanoMotorista(plano);
    if (!mounted) {
      return;
    }
    _mostrarAviso('Plano ${plano.rotulo} ativo: ${formatarReal(plano.valor)} ${plano.descricao}.');
  }

  // -------------------------------------------------------------------------
  // Solicitações simuladas
  // -------------------------------------------------------------------------

  void _gerarSolicitacao() {
    if (!mounted || !_online) {
      return;
    }
    final List<Lugar> lugares = LugaresSugeridos.saoPaulo;
    final int indiceOrigem = _aleatorio.nextInt(lugares.length);
    int indiceDestino = _aleatorio.nextInt(lugares.length);
    while (indiceDestino == indiceOrigem) {
      indiceDestino = _aleatorio.nextInt(lugares.length);
    }
    final Lugar origem = lugares[indiceOrigem];
    final Lugar destino = lugares[indiceDestino];
    final ResultadoRota estimativa =
        RotaService.rotaEstimada(LatLng(origem.lat, origem.lng), LatLng(destino.lat, destino.lng));

    final bool petFriendly = _aleatorio.nextInt(4) == 0;
    final bool silenciosa = _aleatorio.nextInt(3) == 0;
    final bool caronaExpress = _aleatorio.nextInt(3) == 0;
    final int pessoasDividindo = caronaExpress ? 1 + _aleatorio.nextInt(3) : 0;

    final double valorPorPassageiro = CalculadoraTarifa.aplicarDesconto(
      CalculadoraTarifa.valorBase(
        distanciaKm: estimativa.distanciaKm,
        duracaoMin: estimativa.duracaoMin,
        petFriendly: petFriendly,
      ),
      CalculadoraTarifa.percentualCarona(pessoasDividindo),
    );

    // Na Carona Express o motorista recebe a soma de todos que dividem o trajeto.
    final double valorTotal =
        double.parse((valorPorPassageiro * (caronaExpress ? pessoasDividindo + 1 : 1)).toStringAsFixed(2));

    setState(() {
      _solicitacaoPendente = CorridaMotorista(
        id: DateTime.now().microsecondsSinceEpoch.toString(),
        passageiro: _nomesPassageiros[_aleatorio.nextInt(_nomesPassageiros.length)],
        origem: origem,
        destino: destino,
        distanciaKm: estimativa.distanciaKm,
        duracaoMin: estimativa.duracaoMin,
        valor: valorTotal,
        silenciosa: silenciosa,
        petFriendly: petFriendly,
        caronaExpress: caronaExpress,
        pessoasDividindo: pessoasDividindo,
        dataHora: DateTime.now(),
      );
      _segundosRestantes = _segundosParaAceitar;
    });
    _iniciarContagem();
  }

  void _iniciarContagem() {
    _timerContagem?.cancel();
    _timerContagem = Timer.periodic(const Duration(seconds: 1), (Timer timer) {
      if (!mounted) {
        timer.cancel();
        return;
      }
      if (_segundosRestantes <= 1) {
        timer.cancel();
        _recusar(automatico: true);
        return;
      }
      setState(() => _segundosRestantes -= 1);
    });
  }

  void _aceitar() {
    final CorridaMotorista? pendente = _solicitacaoPendente;
    if (pendente == null) {
      return;
    }
    _timerContagem?.cancel();
    setState(() {
      _corridaEmAndamento = pendente;
      _solicitacaoPendente = null;
    });
  }

  void _recusar({bool automatico = false}) {
    _timerContagem?.cancel();
    setState(() => _solicitacaoPendente = null);
    _mostrarAviso(automatico ? 'Tempo esgotado. A solicitação foi para outro motorista.' : 'Solicitação recusada.');
  }

  Future<void> _concluir() async {
    final CorridaMotorista? emAndamento = _corridaEmAndamento;
    if (emAndamento == null) {
      return;
    }
    final CorridaMotorista concluida = CorridaMotorista(
      id: emAndamento.id,
      passageiro: emAndamento.passageiro,
      origem: emAndamento.origem,
      destino: emAndamento.destino,
      distanciaKm: emAndamento.distanciaKm,
      duracaoMin: emAndamento.duracaoMin,
      valor: emAndamento.valor,
      silenciosa: emAndamento.silenciosa,
      petFriendly: emAndamento.petFriendly,
      caronaExpress: emAndamento.caronaExpress,
      pessoasDividindo: emAndamento.pessoasDividindo,
      dataHora: DateTime.now(),
    );
    final List<CorridaMotorista> atualizadas = await _storage.registrarCorridaMotorista(concluida);
    if (!mounted) {
      return;
    }
    setState(() {
      _corridas = atualizadas;
      _corridaEmAndamento = null;
    });
    _mostrarAviso('Corrida concluída: ${formatarReal(concluida.valor)} são 100% seus.');
  }

  Future<void> _zerarGanhos() async {
    final bool? confirmar = await showDialog<bool>(
      context: context,
      builder: (BuildContext contextoDialogo) {
        return AlertDialog(
          title: const Text('Zerar ganhos de teste?'),
          content: const Text('O histórico de corridas do motorista salvo neste aparelho será apagado.'),
          actions: <Widget>[
            TextButton(onPressed: () => Navigator.of(contextoDialogo).pop(false), child: const Text('Manter')),
            TextButton(
              onPressed: () => Navigator.of(contextoDialogo).pop(true),
              style: TextButton.styleFrom(foregroundColor: RutaCores.perigo),
              child: const Text('Zerar'),
            ),
          ],
        );
      },
    );
    if (confirmar != true) {
      return;
    }
    await _storage.limparCorridasMotorista();
    if (!mounted) {
      return;
    }
    setState(() => _corridas = <CorridaMotorista>[]);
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
      backgroundColor: RutaCores.motoristaFundo,
      body: SafeArea(
        bottom: false,
        child: _carregando
            ? const Center(child: CircularProgressIndicator(color: RutaCores.sinal))
            : ListView(
                padding: const EdgeInsets.fromLTRB(16, 12, 16, 32),
                children: <Widget>[
                  _construirCabecalho(),
                  const SizedBox(height: 18),
                  _construirPainelGanhos(),
                  const SizedBox(height: 16),
                  _construirTransparencia(),
                  const SizedBox(height: 16),
                  _construirAreaSolicitacoes(),
                  const SizedBox(height: 22),
                  _construirPlanos(),
                  const SizedBox(height: 22),
                  _construirHistorico(),
                ],
              ),
      ),
    );
  }

  Widget _construirCabecalho() {
    return Row(
      children: <Widget>[
        const RutaLogo(tamanho: 42),
        const SizedBox(width: 12),
        const Expanded(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: <Widget>[
              Text(
                'Ruta Motorista',
                style: TextStyle(color: Colors.white, fontSize: 20, fontWeight: FontWeight.w800),
              ),
              Text(
                'Taxa fixa. Corrida 100% sua.',
                style: TextStyle(color: RutaCores.motoristaTextoSuave, fontSize: 12),
              ),
            ],
          ),
        ),
        GestureDetector(
          onTap: () => _alternarOnline(!_online),
          child: AnimatedContainer(
            duration: const Duration(milliseconds: 200),
            padding: const EdgeInsets.fromLTRB(12, 6, 4, 6),
            decoration: BoxDecoration(
              color: _online ? RutaCores.verde.withValues(alpha: 0.18) : RutaCores.motoristaCartao,
              borderRadius: BorderRadius.circular(30),
              border: Border.all(color: _online ? RutaCores.verde : RutaCores.motoristaBorda),
            ),
            child: Row(
              mainAxisSize: MainAxisSize.min,
              children: <Widget>[
                Text(
                  _online ? 'Online' : 'Offline',
                  style: TextStyle(
                    color: _online ? RutaCores.verde : RutaCores.motoristaTextoSuave,
                    fontWeight: FontWeight.w800,
                  ),
                ),
                Switch(
                  value: _online,
                  onChanged: _alternarOnline,
                  activeTrackColor: RutaCores.verde,
                  materialTapTargetSize: MaterialTapTargetSize.shrinkWrap,
                ),
              ],
            ),
          ),
        ),
      ],
    );
  }

  Widget _construirPainelGanhos() {
    final double liquido = _liquidoHoje;
    final bool cobriuTaxa = liquido >= 0;
    return Container(
      padding: const EdgeInsets.all(20),
      decoration: BoxDecoration(
        color: RutaCores.sinal,
        borderRadius: BorderRadius.circular(24),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: <Widget>[
          const Text(
            'Ganhos de hoje',
            style: TextStyle(color: RutaCores.tinta, fontWeight: FontWeight.w700),
          ),
          const SizedBox(height: 4),
          Text(
            formatarReal(_brutoHoje),
            style: const TextStyle(
              color: RutaCores.tinta,
              fontSize: 40,
              fontWeight: FontWeight.w800,
              letterSpacing: -1,
            ),
          ),
          Text(
            '${_corridasDeHoje.length} ${_corridasDeHoje.length == 1 ? 'corrida' : 'corridas'} • 0% de comissão em todas',
            style: TextStyle(color: RutaCores.tinta.withValues(alpha: 0.75), fontWeight: FontWeight.w600),
          ),
          const SizedBox(height: 16),
          Container(
            padding: const EdgeInsets.all(14),
            decoration: BoxDecoration(
              color: RutaCores.tinta,
              borderRadius: BorderRadius.circular(16),
            ),
            child: Column(
              children: <Widget>[
                _LinhaValor(rotulo: 'Recebido nas corridas', valor: formatarReal(_brutoHoje)),
                const SizedBox(height: 6),
                _LinhaValor(
                  rotulo: 'Taxa fixa do dia (${_plano.rotulo.toLowerCase()})',
                  valor: '− ${formatarReal(_plano.custoPorDia)}',
                ),
                const Padding(
                  padding: EdgeInsets.symmetric(vertical: 8),
                  child: Divider(height: 1, color: RutaCores.motoristaBorda),
                ),
                _LinhaValor(
                  rotulo: 'Seu líquido hoje',
                  valor: formatarReal(liquido),
                  destaque: true,
                  corValor: cobriuTaxa ? RutaCores.verde : RutaCores.sinal,
                ),
                if (!cobriuTaxa) ...<Widget>[
                  const SizedBox(height: 8),
                  Text(
                    'Faltam ${formatarReal(liquido.abs())} para cobrir a taxa de hoje. Depois disso, tudo é lucro.',
                    style: const TextStyle(color: RutaCores.motoristaTextoSuave, fontSize: 12),
                  ),
                ],
              ],
            ),
          ),
        ],
      ),
    );
  }

  Widget _construirTransparencia() {
    return Container(
      padding: const EdgeInsets.all(16),
      decoration: BoxDecoration(
        color: RutaCores.motoristaCartao,
        borderRadius: BorderRadius.circular(20),
        border: Border.all(color: RutaCores.motoristaBorda),
      ),
      child: Row(
        children: <Widget>[
          const Column(
            children: <Widget>[
              Text(
                '0%',
                style: TextStyle(color: RutaCores.sinal, fontSize: 34, fontWeight: FontWeight.w800),
              ),
              Text(
                'comissão',
                style: TextStyle(color: RutaCores.motoristaTextoSuave, fontSize: 12),
              ),
            ],
          ),
          const SizedBox(width: 16),
          Expanded(
            child: Text(
              _brutoHoje > 0
                  ? 'Com 25% de comissão, como em apps tradicionais, você teria deixado ${formatarReal(_comissaoEvitadaHoje)} hoje. No Ruta, esse dinheiro fica com você.'
                  : 'No Ruta você paga só a taxa fixa do plano. Cada real das corridas vai direto para você.',
              style: const TextStyle(color: Colors.white, height: 1.4),
            ),
          ),
        ],
      ),
    );
  }

  Widget _construirAreaSolicitacoes() {
    if (_corridaEmAndamento != null) {
      return _CartaoCorridaEmAndamento(corrida: _corridaEmAndamento!, aoConcluir: _concluir);
    }
    if (_solicitacaoPendente != null) {
      return _CartaoSolicitacao(
        corrida: _solicitacaoPendente!,
        segundosRestantes: _segundosRestantes,
        totalSegundos: _segundosParaAceitar,
        aoAceitar: _aceitar,
        aoRecusar: () => _recusar(),
      );
    }
    return Container(
      padding: const EdgeInsets.all(20),
      decoration: BoxDecoration(
        color: RutaCores.motoristaCartao,
        borderRadius: BorderRadius.circular(20),
        border: Border.all(color: RutaCores.motoristaBorda),
      ),
      child: Column(
        children: <Widget>[
          Icon(
            _online ? Icons.radar : Icons.power_settings_new,
            size: 40,
            color: _online ? RutaCores.verde : RutaCores.motoristaTextoSuave,
          ),
          const SizedBox(height: 10),
          Text(
            _online ? 'Procurando passageiros por perto...' : 'Você está offline',
            style: const TextStyle(color: Colors.white, fontWeight: FontWeight.w800, fontSize: 16),
          ),
          const SizedBox(height: 4),
          Text(
            _online
                ? 'As solicitações aparecem aqui. Você tem 15 segundos para aceitar cada uma.'
                : 'Fique online para receber solicitações de corrida.',
            textAlign: TextAlign.center,
            style: const TextStyle(color: RutaCores.motoristaTextoSuave),
          ),
          const SizedBox(height: 14),
          SizedBox(
            width: double.infinity,
            child: _online
                ? OutlinedButton.icon(
                    style: OutlinedButton.styleFrom(
                      foregroundColor: Colors.white,
                      side: const BorderSide(color: RutaCores.motoristaBorda, width: 1.5),
                    ),
                    onPressed: _gerarSolicitacao,
                    icon: const Icon(Icons.notifications_active_outlined),
                    label: const Text('Simular nova solicitação'),
                  )
                : FilledButton.icon(
                    style: FilledButton.styleFrom(
                      backgroundColor: RutaCores.verde,
                      foregroundColor: Colors.white,
                    ),
                    onPressed: () => _alternarOnline(true),
                    icon: const Icon(Icons.power_settings_new),
                    label: const Text('Ficar online'),
                  ),
          ),
        ],
      ),
    );
  }

  Widget _construirPlanos() {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: <Widget>[
        const Text(
          'Seu plano de taxa fixa',
          style: TextStyle(color: Colors.white, fontWeight: FontWeight.w800, fontSize: 17),
        ),
        const SizedBox(height: 4),
        const Text(
          'Você sabe exatamente quanto paga, antes de rodar. Sem comissão escondida por corrida.',
          style: TextStyle(color: RutaCores.motoristaTextoSuave, fontSize: 13),
        ),
        const SizedBox(height: 12),
        Row(
          children: <Widget>[
            for (final PlanoMotorista plano in PlanoMotorista.values) ...<Widget>[
              Expanded(
                child: _CartaoPlano(
                  plano: plano,
                  selecionado: plano == _plano,
                  aoTocar: () => _alterarPlano(plano),
                ),
              ),
              if (plano != PlanoMotorista.values.last) const SizedBox(width: 10),
            ],
          ],
        ),
      ],
    );
  }

  Widget _construirHistorico() {
    final List<CorridaMotorista> deHoje = _corridasDeHoje;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: <Widget>[
        Row(
          children: <Widget>[
            const Expanded(
              child: Text(
                'Corridas de hoje',
                style: TextStyle(color: Colors.white, fontWeight: FontWeight.w800, fontSize: 17),
              ),
            ),
            if (_corridas.isNotEmpty)
              TextButton(
                onPressed: _zerarGanhos,
                style: TextButton.styleFrom(foregroundColor: RutaCores.motoristaTextoSuave),
                child: const Text('Zerar testes'),
              ),
          ],
        ),
        Text(
          'Total acumulado no aparelho: ${formatarReal(_brutoTotal)} em ${_corridas.length} corridas',
          style: const TextStyle(color: RutaCores.motoristaTextoSuave, fontSize: 12),
        ),
        const SizedBox(height: 10),
        if (deHoje.isEmpty)
          Container(
            width: double.infinity,
            padding: const EdgeInsets.all(16),
            decoration: BoxDecoration(
              color: RutaCores.motoristaCartao,
              borderRadius: BorderRadius.circular(16),
            ),
            child: const Text(
              'Nenhuma corrida concluída hoje. Fique online e aceite uma solicitação.',
              style: TextStyle(color: RutaCores.motoristaTextoSuave),
            ),
          )
        else
          for (final CorridaMotorista corrida in deHoje)
            Padding(
              padding: const EdgeInsets.only(bottom: 8),
              child: Container(
                padding: const EdgeInsets.all(14),
                decoration: BoxDecoration(
                  color: RutaCores.motoristaCartao,
                  borderRadius: BorderRadius.circular(16),
                ),
                child: Row(
                  children: <Widget>[
                    const Icon(Icons.check_circle, color: RutaCores.verde),
                    const SizedBox(width: 12),
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: <Widget>[
                          Text(
                            '${corrida.origem.nomeCurto} → ${corrida.destino.nomeCurto}',
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style: const TextStyle(color: Colors.white, fontWeight: FontWeight.w700),
                          ),
                          Text(
                            '${corrida.passageiro} • ${doisDigitos(corrida.dataHora.hour)}:${doisDigitos(corrida.dataHora.minute)}'
                            '${corrida.caronaExpress ? ' • Carona Express' : ''}',
                            style: const TextStyle(color: RutaCores.motoristaTextoSuave, fontSize: 12),
                          ),
                        ],
                      ),
                    ),
                    Text(
                      formatarReal(corrida.valor),
                      style: const TextStyle(color: RutaCores.sinal, fontWeight: FontWeight.w800),
                    ),
                  ],
                ),
              ),
            ),
      ],
    );
  }
}

// ---------------------------------------------------------------------------
// Componentes do Modo Motorista
// ---------------------------------------------------------------------------

class _LinhaValor extends StatelessWidget {
  const _LinhaValor({
    required this.rotulo,
    required this.valor,
    this.destaque = false,
    this.corValor = Colors.white,
  });

  final String rotulo;
  final String valor;
  final bool destaque;
  final Color corValor;

  @override
  Widget build(BuildContext context) {
    return Row(
      children: <Widget>[
        Expanded(
          child: Text(
            rotulo,
            style: TextStyle(
              color: destaque ? Colors.white : RutaCores.motoristaTextoSuave,
              fontWeight: destaque ? FontWeight.w800 : FontWeight.w500,
            ),
          ),
        ),
        Text(
          valor,
          style: TextStyle(
            color: corValor,
            fontWeight: FontWeight.w800,
            fontSize: destaque ? 18 : 14,
          ),
        ),
      ],
    );
  }
}

class _EtiquetaEscura extends StatelessWidget {
  const _EtiquetaEscura({required this.icone, required this.texto});

  final IconData icone;
  final String texto;

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
      decoration: BoxDecoration(
        color: RutaCores.motoristaFundo,
        borderRadius: BorderRadius.circular(10),
        border: Border.all(color: RutaCores.motoristaBorda),
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: <Widget>[
          Icon(icone, size: 15, color: RutaCores.sinal),
          const SizedBox(width: 6),
          Text(texto, style: const TextStyle(color: Colors.white, fontSize: 12, fontWeight: FontWeight.w700)),
        ],
      ),
    );
  }
}

List<Widget> _etiquetasDaCorrida(CorridaMotorista corrida) {
  return <Widget>[
    if (corrida.silenciosa) const _EtiquetaEscura(icone: Icons.volume_off, texto: 'Viagem silenciosa'),
    if (corrida.petFriendly) const _EtiquetaEscura(icone: Icons.pets, texto: 'Leva pet'),
    if (corrida.caronaExpress)
      _EtiquetaEscura(
        icone: Icons.people_alt,
        texto: 'Carona Express: ${corrida.pessoasDividindo + 1} passageiros',
      ),
    if (!corrida.silenciosa && !corrida.petFriendly && !corrida.caronaExpress)
      const _EtiquetaEscura(icone: Icons.alt_route, texto: 'Corrida padrão'),
  ];
}

class _TrajetoResumo extends StatelessWidget {
  const _TrajetoResumo({required this.corrida});

  final CorridaMotorista corrida;

  @override
  Widget build(BuildContext context) {
    return Column(
      children: <Widget>[
        Row(
          children: <Widget>[
            const Icon(Icons.trip_origin, size: 18, color: Colors.white),
            const SizedBox(width: 10),
            Expanded(
              child: Text(
                corrida.origem.nome,
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: const TextStyle(color: Colors.white),
              ),
            ),
          ],
        ),
        const SizedBox(height: 8),
        Row(
          children: <Widget>[
            const Icon(Icons.flag, size: 18, color: RutaCores.sinal),
            const SizedBox(width: 10),
            Expanded(
              child: Text(
                corrida.destino.nome,
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: const TextStyle(color: Colors.white, fontWeight: FontWeight.w700),
              ),
            ),
          ],
        ),
      ],
    );
  }
}

class _CartaoSolicitacao extends StatelessWidget {
  const _CartaoSolicitacao({
    required this.corrida,
    required this.segundosRestantes,
    required this.totalSegundos,
    required this.aoAceitar,
    required this.aoRecusar,
  });

  final CorridaMotorista corrida;
  final int segundosRestantes;
  final int totalSegundos;
  final VoidCallback aoAceitar;
  final VoidCallback aoRecusar;

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.all(18),
      decoration: BoxDecoration(
        color: RutaCores.motoristaCartao,
        borderRadius: BorderRadius.circular(22),
        border: Border.all(color: RutaCores.sinal, width: 2),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: <Widget>[
          Row(
            children: <Widget>[
              const Icon(Icons.notifications_active, color: RutaCores.sinal),
              const SizedBox(width: 8),
              const Expanded(
                child: Text(
                  'Nova solicitação',
                  style: TextStyle(color: Colors.white, fontWeight: FontWeight.w800, fontSize: 16),
                ),
              ),
              Text(
                '${segundosRestantes}s',
                style: const TextStyle(color: RutaCores.sinal, fontWeight: FontWeight.w800, fontSize: 16),
              ),
            ],
          ),
          const SizedBox(height: 10),
          ClipRRect(
            borderRadius: BorderRadius.circular(4),
            child: LinearProgressIndicator(
              value: segundosRestantes / totalSegundos,
              minHeight: 6,
              color: RutaCores.sinal,
              backgroundColor: RutaCores.motoristaBorda,
            ),
          ),
          const SizedBox(height: 16),
          Row(
            crossAxisAlignment: CrossAxisAlignment.end,
            children: <Widget>[
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: <Widget>[
                    Text(
                      corrida.passageiro,
                      style: const TextStyle(color: Colors.white, fontWeight: FontWeight.w800, fontSize: 16),
                    ),
                    Text(
                      '${formatarDistancia(corrida.distanciaKm)} • ${formatarDuracao(corrida.duracaoMin)}',
                      style: const TextStyle(color: RutaCores.motoristaTextoSuave),
                    ),
                  ],
                ),
              ),
              Column(
                crossAxisAlignment: CrossAxisAlignment.end,
                children: <Widget>[
                  Text(
                    formatarReal(corrida.valor),
                    style: const TextStyle(color: RutaCores.sinal, fontWeight: FontWeight.w800, fontSize: 26),
                  ),
                  const Text(
                    '100% para você',
                    style: TextStyle(color: RutaCores.verde, fontWeight: FontWeight.w700, fontSize: 12),
                  ),
                ],
              ),
            ],
          ),
          const SizedBox(height: 14),
          _TrajetoResumo(corrida: corrida),
          const SizedBox(height: 14),
          Wrap(spacing: 8, runSpacing: 8, children: _etiquetasDaCorrida(corrida)),
          const SizedBox(height: 18),
          Row(
            children: <Widget>[
              Expanded(
                child: OutlinedButton(
                  style: OutlinedButton.styleFrom(
                    foregroundColor: Colors.white,
                    side: const BorderSide(color: RutaCores.motoristaBorda, width: 1.5),
                  ),
                  onPressed: aoRecusar,
                  child: const Text('Recusar'),
                ),
              ),
              const SizedBox(width: 10),
              Expanded(
                flex: 2,
                child: FilledButton.icon(
                  style: FilledButton.styleFrom(
                    backgroundColor: RutaCores.sinal,
                    foregroundColor: RutaCores.tinta,
                  ),
                  onPressed: aoAceitar,
                  icon: const Icon(Icons.check),
                  label: const Text('Aceitar corrida'),
                ),
              ),
            ],
          ),
        ],
      ),
    );
  }
}

class _CartaoCorridaEmAndamento extends StatelessWidget {
  const _CartaoCorridaEmAndamento({required this.corrida, required this.aoConcluir});

  final CorridaMotorista corrida;
  final VoidCallback aoConcluir;

  @override
  Widget build(BuildContext context) {
    final LatLng origem = LatLng(corrida.origem.lat, corrida.origem.lng);
    final LatLng destino = LatLng(corrida.destino.lat, corrida.destino.lng);
    final LatLng centro = LatLng((origem.latitude + destino.latitude) / 2, (origem.longitude + destino.longitude) / 2);
    final double distancia = RotaService.distanciaEmLinhaRetaKm(origem, destino);
    final double zoom = distancia < 3 ? 13.5 : (distancia < 7 ? 12.5 : 11.5);

    return Container(
      decoration: BoxDecoration(
        color: RutaCores.motoristaCartao,
        borderRadius: BorderRadius.circular(22),
        border: Border.all(color: RutaCores.verde, width: 2),
      ),
      clipBehavior: Clip.antiAlias,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: <Widget>[
          SizedBox(
            height: 180,
            child: FlutterMap(
              key: ValueKey<String>(corrida.id),
              options: MapOptions(
                initialCenter: centro,
                initialZoom: zoom,
                interactionOptions: const InteractionOptions(flags: InteractiveFlag.none),
              ),
              children: <Widget>[
                TileLayer(
                  urlTemplate: 'https://tile.openstreetmap.org/{z}/{x}/{y}.png',
                  userAgentPackageName: 'com.ruta.app',
                  maxZoom: 19,
                ),
                PolylineLayer(
                  polylines: <Polyline>[
                    Polyline(points: <LatLng>[origem, destino], color: RutaCores.rota, strokeWidth: 5),
                  ],
                ),
                MarkerLayer(
                  markers: <Marker>[
                    Marker(
                      point: origem,
                      width: 26,
                      height: 26,
                      child: Container(
                        decoration: BoxDecoration(
                          color: RutaCores.tinta,
                          shape: BoxShape.circle,
                          border: Border.all(color: Colors.white, width: 4),
                        ),
                      ),
                    ),
                    Marker(
                      point: destino,
                      width: 34,
                      height: 34,
                      child: Container(
                        decoration: BoxDecoration(
                          color: RutaCores.sinal,
                          shape: BoxShape.circle,
                          border: Border.all(color: RutaCores.tinta, width: 3),
                        ),
                        child: const Icon(Icons.flag, size: 18, color: RutaCores.tinta),
                      ),
                    ),
                  ],
                ),
              ],
            ),
          ),
          Padding(
            padding: const EdgeInsets.all(18),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: <Widget>[
                Row(
                  children: <Widget>[
                    const Icon(Icons.navigation, color: RutaCores.verde),
                    const SizedBox(width: 8),
                    Expanded(
                      child: Text(
                        'Em viagem com ${corrida.passageiro}',
                        style: const TextStyle(color: Colors.white, fontWeight: FontWeight.w800, fontSize: 16),
                      ),
                    ),
                    Text(
                      formatarReal(corrida.valor),
                      style: const TextStyle(color: RutaCores.sinal, fontWeight: FontWeight.w800, fontSize: 18),
                    ),
                  ],
                ),
                const SizedBox(height: 14),
                _TrajetoResumo(corrida: corrida),
                const SizedBox(height: 14),
                Wrap(spacing: 8, runSpacing: 8, children: _etiquetasDaCorrida(corrida)),
                const SizedBox(height: 18),
                SizedBox(
                  width: double.infinity,
                  child: FilledButton.icon(
                    style: FilledButton.styleFrom(
                      backgroundColor: RutaCores.verde,
                      foregroundColor: Colors.white,
                    ),
                    onPressed: aoConcluir,
                    icon: const Icon(Icons.flag),
                    label: const Text('Concluir corrida'),
                  ),
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }
}

class _CartaoPlano extends StatelessWidget {
  const _CartaoPlano({required this.plano, required this.selecionado, required this.aoTocar});

  final PlanoMotorista plano;
  final bool selecionado;
  final VoidCallback aoTocar;

  @override
  Widget build(BuildContext context) {
    return GestureDetector(
      onTap: aoTocar,
      child: AnimatedContainer(
        duration: const Duration(milliseconds: 180),
        padding: const EdgeInsets.all(16),
        decoration: BoxDecoration(
          color: selecionado ? RutaCores.superficie : RutaCores.motoristaCartao,
          borderRadius: BorderRadius.circular(20),
          border: Border.all(
            color: selecionado ? RutaCores.sinal : RutaCores.motoristaBorda,
            width: selecionado ? 3 : 1.4,
          ),
        ),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: <Widget>[
            Row(
              children: <Widget>[
                Text(
                  plano.rotulo,
                  style: TextStyle(
                    fontWeight: FontWeight.w800,
                    color: selecionado ? RutaCores.tinta : Colors.white,
                  ),
                ),
                const Spacer(),
                Icon(
                  selecionado ? Icons.check_circle : Icons.circle_outlined,
                  size: 20,
                  color: selecionado ? RutaCores.verde : RutaCores.motoristaTextoSuave,
                ),
              ],
            ),
            const SizedBox(height: 8),
            Text(
              formatarReal(plano.valor),
              style: TextStyle(
                fontSize: 22,
                fontWeight: FontWeight.w800,
                color: selecionado ? RutaCores.tinta : Colors.white,
              ),
            ),
            const SizedBox(height: 2),
            Text(
              plano.descricao,
              style: TextStyle(
                fontSize: 12,
                color: selecionado ? RutaCores.textoSuave : RutaCores.motoristaTextoSuave,
              ),
            ),
            if (plano == PlanoMotorista.mensal) ...<Widget>[
              const SizedBox(height: 6),
              Text(
                '≈ ${formatarReal(plano.custoPorDia)} por dia',
                style: TextStyle(
                  fontSize: 12,
                  fontWeight: FontWeight.w700,
                  color: selecionado ? RutaCores.verde : RutaCores.sinal,
                ),
              ),
            ],
          ],
        ),
      ),
    );
  }
}
