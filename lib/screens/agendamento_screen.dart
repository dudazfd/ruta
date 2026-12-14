import 'package:flutter/material.dart';

import '../models/ruta_models.dart';
import '../services/storage_service.dart';
import '../theme/ruta_theme.dart';

/// Criação e listagem persistente de corridas recorrentes.
class AgendamentoScreen extends StatefulWidget {
  const AgendamentoScreen({super.key});

  @override
  State<AgendamentoScreen> createState() => _AgendamentoScreenState();
}

class _AgendamentoScreenState extends State<AgendamentoScreen> {
  final StorageService _storage = StorageService.instancia;

  List<Agendamento> _agendamentos = <Agendamento>[];
  bool _carregando = true;

  Lugar _origem = LugaresSugeridos.saoPaulo[0];
  Lugar _destino = LugaresSugeridos.saoPaulo[4];
  TimeOfDay _horario = const TimeOfDay(hour: 7, minute: 30);
  final Set<int> _dias = <int>{1, 2, 3, 4, 5};
  bool _silenciosa = false;
  bool _petFriendly = false;
  bool _caronaExpress = false;

  @override
  void initState() {
    super.initState();
    _carregar();
  }

  Future<void> _carregar() async {
    final List<Agendamento> agendamentos = await _storage.carregarAgendamentos();
    final PreferenciasCorrida preferencias = await _storage.carregarPreferencias();
    if (!mounted) {
      return;
    }
    setState(() {
      _agendamentos = agendamentos;
      _silenciosa = preferencias.silenciosa;
      _petFriendly = preferencias.petFriendly;
      _carregando = false;
    });
  }

  Future<void> _escolherLugar({required bool paraOrigem}) async {
    final Lugar? escolhido = await showModalBottomSheet<Lugar>(
      context: context,
      isScrollControlled: true,
      backgroundColor: RutaCores.superficie,
      shape: const RoundedRectangleBorder(borderRadius: BorderRadius.vertical(top: Radius.circular(28))),
      builder: (BuildContext contextoSheet) {
        final Lugar atual = paraOrigem ? _origem : _destino;
        return SizedBox(
          height: MediaQuery.of(contextoSheet).size.height * 0.62,
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: <Widget>[
              const SizedBox(height: 10),
              Center(
                child: Container(
                  width: 44,
                  height: 5,
                  decoration: BoxDecoration(color: RutaCores.borda, borderRadius: BorderRadius.circular(3)),
                ),
              ),
              Padding(
                padding: const EdgeInsets.fromLTRB(20, 16, 20, 8),
                child: Text(
                  paraOrigem ? 'Saindo de' : 'Indo para',
                  style: Theme.of(contextoSheet).textTheme.titleLarge?.copyWith(fontWeight: FontWeight.w800),
                ),
              ),
              Expanded(
                child: ListView(
                  padding: const EdgeInsets.fromLTRB(8, 0, 8, 24),
                  children: <Widget>[
                    for (final Lugar lugar in LugaresSugeridos.saoPaulo)
                      ListTile(
                        leading: Icon(
                          lugar.mesmoLocal(atual) ? Icons.check_circle : Icons.place,
                          color: lugar.mesmoLocal(atual) ? RutaCores.verde : RutaCores.tinta,
                        ),
                        title: Text(lugar.nomeCurto, style: const TextStyle(fontWeight: FontWeight.w700)),
                        subtitle: Text(lugar.nome, maxLines: 1, overflow: TextOverflow.ellipsis),
                        onTap: () => Navigator.of(contextoSheet).pop(lugar),
                      ),
                  ],
                ),
              ),
            ],
          ),
        );
      },
    );
    if (escolhido == null || !mounted) {
      return;
    }
    setState(() {
      if (paraOrigem) {
        _origem = escolhido;
      } else {
        _destino = escolhido;
      }
    });
  }

  void _inverterTrajeto() {
    setState(() {
      final Lugar temporario = _origem;
      _origem = _destino;
      _destino = temporario;
    });
  }

  Future<void> _escolherHorario() async {
    final TimeOfDay? escolhido = await showTimePicker(
      context: context,
      initialTime: _horario,
      helpText: 'Horário da corrida',
      cancelText: 'Cancelar',
      confirmText: 'Confirmar',
      builder: (BuildContext contextoRelogio, Widget? filho) {
        return MediaQuery(
          data: MediaQuery.of(contextoRelogio).copyWith(alwaysUse24HourFormat: true),
          child: filho ?? const SizedBox.shrink(),
        );
      },
    );
    if (escolhido == null || !mounted) {
      return;
    }
    setState(() => _horario = escolhido);
  }

  void _definirAtalhoDias(Set<int> dias) {
    setState(() {
      _dias
        ..clear()
        ..addAll(dias);
    });
  }

  Future<void> _salvar() async {
    if (_origem.mesmoLocal(_destino)) {
      _mostrarAviso('Origem e destino precisam ser diferentes.');
      return;
    }
    if (_dias.isEmpty) {
      _mostrarAviso('Escolha pelo menos um dia da semana.');
      return;
    }
    final List<int> diasOrdenados = _dias.toList()..sort();
    final Agendamento novo = Agendamento(
      id: DateTime.now().microsecondsSinceEpoch.toString(),
      origem: _origem,
      destino: _destino,
      hora: _horario.hour,
      minuto: _horario.minute,
      dias: diasOrdenados,
      silenciosa: _silenciosa,
      petFriendly: _petFriendly,
      caronaExpress: _caronaExpress,
      ativo: true,
      criadoEm: DateTime.now(),
    );
    final List<Agendamento> atualizados = await _storage.adicionarAgendamento(novo);
    if (!mounted) {
      return;
    }
    setState(() => _agendamentos = atualizados);
    _mostrarAviso('Corrida agendada: ${novo.diasFormatados}, às ${novo.horarioFormatado}.');
  }

  Future<void> _alternarAtivo(Agendamento agendamento, bool ativo) async {
    final List<Agendamento> atualizados = await _storage.atualizarAgendamento(agendamento.copyWith(ativo: ativo));
    if (!mounted) {
      return;
    }
    setState(() => _agendamentos = atualizados);
  }

  Future<void> _excluir(Agendamento agendamento) async {
    final bool? confirmar = await showDialog<bool>(
      context: context,
      builder: (BuildContext contextoDialogo) {
        return AlertDialog(
          title: const Text('Excluir agendamento?'),
          content: Text(
            '${agendamento.origem.nomeCurto} → ${agendamento.destino.nomeCurto}\n'
            '${agendamento.diasFormatados}, às ${agendamento.horarioFormatado}',
          ),
          actions: <Widget>[
            TextButton(
              onPressed: () => Navigator.of(contextoDialogo).pop(false),
              child: const Text('Manter'),
            ),
            TextButton(
              onPressed: () => Navigator.of(contextoDialogo).pop(true),
              style: TextButton.styleFrom(foregroundColor: RutaCores.perigo),
              child: const Text('Excluir'),
            ),
          ],
        );
      },
    );
    if (confirmar != true) {
      return;
    }
    final List<Agendamento> atualizados = await _storage.removerAgendamento(agendamento.id);
    if (!mounted) {
      return;
    }
    setState(() => _agendamentos = atualizados);
    _mostrarAviso('Agendamento excluído.');
  }

  void _mostrarAviso(String mensagem) {
    ScaffoldMessenger.of(context)
      ..hideCurrentSnackBar()
      ..showSnackBar(SnackBar(content: Text(mensagem)));
  }

  @override
  Widget build(BuildContext context) {
    final TextTheme textos = Theme.of(context).textTheme;
    return Scaffold(
      appBar: AppBar(title: const Text('Corridas recorrentes')),
      body: _carregando
          ? const Center(child: CircularProgressIndicator())
          : ListView(
              padding: const EdgeInsets.fromLTRB(16, 4, 16, 32),
              children: <Widget>[
                Text(
                  'Programe a rotina uma vez e o Ruta chama seu carro nos dias e horários escolhidos.',
                  style: textos.bodyMedium?.copyWith(color: RutaCores.textoSuave),
                ),
                const SizedBox(height: 16),
                _construirFormulario(textos),
                const SizedBox(height: 26),
                Row(
                  children: <Widget>[
                    Expanded(
                      child: Text(
                        'Seus agendamentos',
                        style: textos.titleMedium?.copyWith(fontWeight: FontWeight.w800),
                      ),
                    ),
                    Container(
                      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
                      decoration: BoxDecoration(color: RutaCores.tinta, borderRadius: BorderRadius.circular(10)),
                      child: Text(
                        '${_agendamentos.length}',
                        style: const TextStyle(color: Colors.white, fontWeight: FontWeight.w800),
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: 12),
                if (_agendamentos.isEmpty)
                  Container(
                    padding: const EdgeInsets.all(20),
                    decoration: BoxDecoration(
                      color: RutaCores.superficie,
                      borderRadius: BorderRadius.circular(18),
                      border: Border.all(color: RutaCores.borda),
                    ),
                    child: const Column(
                      children: <Widget>[
                        Icon(Icons.event_repeat, size: 40, color: RutaCores.textoSuave),
                        SizedBox(height: 10),
                        Text('Nenhuma corrida programada', style: TextStyle(fontWeight: FontWeight.w800)),
                        SizedBox(height: 4),
                        Text(
                          'Preencha o formulário acima e toque em "Salvar agendamento".',
                          textAlign: TextAlign.center,
                          style: TextStyle(color: RutaCores.textoSuave),
                        ),
                      ],
                    ),
                  )
                else
                  for (final Agendamento agendamento in _agendamentos)
                    Padding(
                      padding: const EdgeInsets.only(bottom: 10),
                      child: _CartaoAgendamento(
                        agendamento: agendamento,
                        aoAlternarAtivo: (bool ativo) => _alternarAtivo(agendamento, ativo),
                        aoExcluir: () => _excluir(agendamento),
                      ),
                    ),
              ],
            ),
    );
  }

  Widget _construirFormulario(TextTheme textos) {
    return Container(
      padding: const EdgeInsets.all(16),
      decoration: BoxDecoration(
        color: RutaCores.superficie,
        borderRadius: BorderRadius.circular(22),
        border: Border.all(color: RutaCores.borda),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: <Widget>[
          Text('Nova corrida recorrente', style: textos.titleMedium?.copyWith(fontWeight: FontWeight.w800)),
          const SizedBox(height: 12),
          Container(
            decoration: BoxDecoration(color: RutaCores.fundo, borderRadius: BorderRadius.circular(16)),
            child: Row(
              children: <Widget>[
                Expanded(
                  child: Column(
                    children: <Widget>[
                      _CampoSelecao(
                        icone: Icons.trip_origin,
                        rotulo: 'Saindo de',
                        valor: _origem.nome,
                        aoTocar: () => _escolherLugar(paraOrigem: true),
                      ),
                      const Divider(height: 1, indent: 48),
                      _CampoSelecao(
                        icone: Icons.flag,
                        rotulo: 'Indo para',
                        valor: _destino.nome,
                        aoTocar: () => _escolherLugar(paraOrigem: false),
                      ),
                    ],
                  ),
                ),
                IconButton(
                  tooltip: 'Inverter trajeto',
                  onPressed: _inverterTrajeto,
                  icon: const Icon(Icons.swap_vert, color: RutaCores.tinta),
                ),
              ],
            ),
          ),
          const SizedBox(height: 12),
          Material(
            color: RutaCores.fundo,
            borderRadius: BorderRadius.circular(16),
            child: InkWell(
              borderRadius: BorderRadius.circular(16),
              onTap: _escolherHorario,
              child: Padding(
                padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 12),
                child: Row(
                  children: <Widget>[
                    const Icon(Icons.access_time, color: RutaCores.tinta),
                    const SizedBox(width: 12),
                    const Expanded(
                      child: Text('Horário de saída', style: TextStyle(fontWeight: FontWeight.w600)),
                    ),
                    Text(
                      '${doisDigitos(_horario.hour)}:${doisDigitos(_horario.minute)}',
                      style: const TextStyle(fontSize: 24, fontWeight: FontWeight.w800, color: RutaCores.tinta),
                    ),
                  ],
                ),
              ),
            ),
          ),
          const SizedBox(height: 16),
          Row(
            children: <Widget>[
              Expanded(child: Text('Dias da semana', style: textos.titleSmall?.copyWith(fontWeight: FontWeight.w800))),
              TextButton(onPressed: () => _definirAtalhoDias(<int>{1, 2, 3, 4, 5}), child: const Text('Úteis')),
              TextButton(onPressed: () => _definirAtalhoDias(<int>{1, 2, 3, 4, 5, 6, 7}), child: const Text('Todos')),
            ],
          ),
          const SizedBox(height: 4),
          Row(
            children: <Widget>[
              for (int dia = 1; dia <= 7; dia++) ...<Widget>[
                Expanded(
                  child: _BotaoDia(
                    rotulo: Agendamento.nomesDias[dia - 1],
                    selecionado: _dias.contains(dia),
                    aoTocar: () {
                      setState(() {
                        if (_dias.contains(dia)) {
                          _dias.remove(dia);
                        } else {
                          _dias.add(dia);
                        }
                      });
                    },
                  ),
                ),
                if (dia != 7) const SizedBox(width: 6),
              ],
            ],
          ),
          const SizedBox(height: 16),
          _LinhaPreferencia(
            icone: Icons.volume_off,
            titulo: 'Viagem silenciosa',
            valor: _silenciosa,
            aoAlterar: (bool valor) => setState(() => _silenciosa = valor),
          ),
          _LinhaPreferencia(
            icone: Icons.pets,
            titulo: 'Pet friendly',
            valor: _petFriendly,
            aoAlterar: (bool valor) => setState(() => _petFriendly = valor),
          ),
          _LinhaPreferencia(
            icone: Icons.people_alt,
            titulo: 'Carona Express (até 60% off)',
            valor: _caronaExpress,
            aoAlterar: (bool valor) => setState(() => _caronaExpress = valor),
          ),
          const SizedBox(height: 14),
          SizedBox(
            width: double.infinity,
            child: FilledButton.icon(
              onPressed: _salvar,
              icon: const Icon(Icons.event_available),
              label: const Text('Salvar agendamento'),
            ),
          ),
        ],
      ),
    );
  }
}

// ---------------------------------------------------------------------------
// Componentes
// ---------------------------------------------------------------------------

class _CampoSelecao extends StatelessWidget {
  const _CampoSelecao({
    required this.icone,
    required this.rotulo,
    required this.valor,
    required this.aoTocar,
  });

  final IconData icone;
  final String rotulo;
  final String valor;
  final VoidCallback aoTocar;

  @override
  Widget build(BuildContext context) {
    return InkWell(
      onTap: aoTocar,
      borderRadius: BorderRadius.circular(16),
      child: Padding(
        padding: const EdgeInsets.fromLTRB(14, 12, 4, 12),
        child: Row(
          children: <Widget>[
            Icon(icone, color: RutaCores.tinta, size: 20),
            const SizedBox(width: 14),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: <Widget>[
                  Text(rotulo, style: const TextStyle(fontSize: 11, color: RutaCores.textoSuave)),
                  Text(
                    valor,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: const TextStyle(fontWeight: FontWeight.w700),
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

class _BotaoDia extends StatelessWidget {
  const _BotaoDia({required this.rotulo, required this.selecionado, required this.aoTocar});

  final String rotulo;
  final bool selecionado;
  final VoidCallback aoTocar;

  @override
  Widget build(BuildContext context) {
    return GestureDetector(
      onTap: aoTocar,
      child: AnimatedContainer(
        duration: const Duration(milliseconds: 150),
        height: 44,
        alignment: Alignment.center,
        decoration: BoxDecoration(
          color: selecionado ? RutaCores.tinta : RutaCores.fundo,
          borderRadius: BorderRadius.circular(12),
          border: Border.all(color: selecionado ? RutaCores.tinta : RutaCores.borda),
        ),
        child: Text(
          rotulo,
          style: TextStyle(
            fontSize: 12,
            fontWeight: FontWeight.w800,
            color: selecionado ? RutaCores.sinal : RutaCores.texto,
          ),
        ),
      ),
    );
  }
}

class _LinhaPreferencia extends StatelessWidget {
  const _LinhaPreferencia({
    required this.icone,
    required this.titulo,
    required this.valor,
    required this.aoAlterar,
  });

  final IconData icone;
  final String titulo;
  final bool valor;
  final ValueChanged<bool> aoAlterar;

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 2),
      child: Row(
        children: <Widget>[
          Icon(icone, color: valor ? RutaCores.rota : RutaCores.textoSuave, size: 22),
          const SizedBox(width: 12),
          Expanded(child: Text(titulo, style: const TextStyle(fontWeight: FontWeight.w600))),
          Switch(value: valor, onChanged: aoAlterar),
        ],
      ),
    );
  }
}

class _CartaoAgendamento extends StatelessWidget {
  const _CartaoAgendamento({
    required this.agendamento,
    required this.aoAlternarAtivo,
    required this.aoExcluir,
  });

  final Agendamento agendamento;
  final ValueChanged<bool> aoAlternarAtivo;
  final VoidCallback aoExcluir;

  @override
  Widget build(BuildContext context) {
    final DateTime? proxima = agendamento.proximaOcorrencia(DateTime.now());
    final bool ativo = agendamento.ativo;
    return AnimatedOpacity(
      duration: const Duration(milliseconds: 200),
      opacity: ativo ? 1 : 0.55,
      child: Container(
        padding: const EdgeInsets.fromLTRB(16, 14, 8, 12),
        decoration: BoxDecoration(
          color: RutaCores.superficie,
          borderRadius: BorderRadius.circular(18),
          border: Border.all(color: ativo ? RutaCores.tinta.withValues(alpha: 0.25) : RutaCores.borda),
        ),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: <Widget>[
            Row(
              children: <Widget>[
                Text(
                  agendamento.horarioFormatado,
                  style: const TextStyle(fontSize: 28, fontWeight: FontWeight.w800, color: RutaCores.tinta),
                ),
                const SizedBox(width: 12),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: <Widget>[
                      Text(agendamento.diasFormatados, style: const TextStyle(fontWeight: FontWeight.w700)),
                      Text(
                        ativo && proxima != null
                            ? 'Próxima: ${Agendamento.nomesDias[proxima.weekday - 1]}, ${doisDigitos(proxima.day)}/${doisDigitos(proxima.month)}'
                            : 'Pausado',
                        style: const TextStyle(fontSize: 12, color: RutaCores.textoSuave),
                      ),
                    ],
                  ),
                ),
                Switch(value: ativo, onChanged: aoAlternarAtivo),
              ],
            ),
            const SizedBox(height: 8),
            Row(
              children: <Widget>[
                const Icon(Icons.trip_origin, size: 16, color: RutaCores.tinta),
                const SizedBox(width: 8),
                Expanded(
                  child: Text(agendamento.origem.nomeCurto, maxLines: 1, overflow: TextOverflow.ellipsis),
                ),
              ],
            ),
            const SizedBox(height: 4),
            Row(
              children: <Widget>[
                const Icon(Icons.flag, size: 16, color: Color(0xFFE0A100)),
                const SizedBox(width: 8),
                Expanded(
                  child: Text(
                    agendamento.destino.nomeCurto,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: const TextStyle(fontWeight: FontWeight.w700),
                  ),
                ),
              ],
            ),
            const SizedBox(height: 8),
            Row(
              children: <Widget>[
                Expanded(
                  child: Wrap(
                    spacing: 6,
                    runSpacing: 6,
                    children: <Widget>[
                      if (agendamento.silenciosa) const _Selo(icone: Icons.volume_off, texto: 'Silenciosa'),
                      if (agendamento.petFriendly) const _Selo(icone: Icons.pets, texto: 'Pet'),
                      if (agendamento.caronaExpress) const _Selo(icone: Icons.people_alt, texto: 'Carona Express'),
                    ],
                  ),
                ),
                IconButton(
                  tooltip: 'Excluir agendamento',
                  onPressed: aoExcluir,
                  icon: const Icon(Icons.delete_outline, color: RutaCores.perigo),
                ),
              ],
            ),
          ],
        ),
      ),
    );
  }
}

class _Selo extends StatelessWidget {
  const _Selo({required this.icone, required this.texto});

  final IconData icone;
  final String texto;

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
      decoration: BoxDecoration(color: RutaCores.rotaClara, borderRadius: BorderRadius.circular(8)),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: <Widget>[
          Icon(icone, size: 14, color: RutaCores.rota),
          const SizedBox(width: 4),
          Text(texto, style: const TextStyle(fontSize: 11, fontWeight: FontWeight.w700, color: RutaCores.tinta)),
        ],
      ),
    );
  }
}
